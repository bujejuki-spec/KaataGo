import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../db/category_repository.dart';
import '../db/category_sync_repository.dart';
import '../models/category.dart';
import '../utils/pesan_galat.dart';

/// Nama kategori yang sudah dipakai di restoran yang sama.
///
/// Punya kelas sendiri karena kalimatnya BOLEH menyebut sebabnya.
/// [pesanGalat] sengaja tidak pernah membocorkan isi galat server, jadi
/// kalau penolakan ini lewat sana yang terbaca cuma "Terjadi gangguan
/// sesaat" — dan orangnya akan menekan Tambah berulang kali.
class KategoriKembar implements Exception {
  const KategoriKembar();

  static const pesan = 'Nama kategori itu sudah ada. Pakai nama lain.';

  @override
  String toString() => pesan;
}

class CategoryProvider extends ChangeNotifier {
  final _repo = CategoryRepository();
  final _syncRepo = CategorySyncRepository();
  final _uuid = const Uuid();

  /// Set once by the Kelola Produk screen from AuthProvider.restoId,
  /// same pattern as ProductProvider.
  String? restoId;

  List<ProductCategory> _categories = [];
  List<ProductCategory> get categories => _categories;

  /// Sama seperti produk: di web tidak ada salinan lokal.
  ///
  /// Kategori yang berbeda antara HP dan web lebih buruk daripada
  /// katalog yang berbeda — produk menunjuk kategorinya lewat nama, jadi
  /// kategori yang cuma ada di satu sisi membuat produknya menggantung
  /// di sisi yang lain.
  bool get _tanpaSalinanLokal => kIsWeb;

  Future<void> load() async {
    if (_tanpaSalinanLokal) {
      if (restoId == null) {
        _categories = [];
      } else {
        _categories = await _syncRepo.getAllOnce(restoId!);
      }
      notifyListeners();
      return;
    }
    _categories = await _repo.getAll(restoId);
    notifyListeners();
  }

  Future<void> syncAllToSupabase() async {
    if (restoId == null || _tanpaSalinanLokal) return;
    for (final category in _categories) {
      _syncRepo.upsert(category, restoId!).catchError((_) {});
    }
  }

  /// Pulls down any categories that exist in Supabase but not yet in
  /// this device's local database — e.g. ones seeded directly via SQL.
  Future<void> pullNewFromSupabase() async {
    if (restoId == null || _tanpaSalinanLokal) return;
    // Kategori warisan diakui milik resto ini sekali saja — sama seperti
    // produk, supaya resto kedua tidak ikut mengklaimnya.
    await _repo.claimUnassigned(restoId!);
    try {
      final remote = await _syncRepo.getAllOnce(restoId!);
      final localIds = _categories.map((c) => c.id).toSet();
      for (final r in remote) {
        if (!localIds.contains(r.id)) {
          await _repo.insert(r, restoId);
        }
      }
      await load();
    } catch (_) {
      // Offline — nothing new to pull in.
    }
  }

  /// Menambah kategori.
  ///
  /// Melempar [KategoriKembar] kalau server menolak karena namanya
  /// sudah ada di restoran ini.
  ///
  /// ── Kenapa penolakan server TIDAK lagi ditelan ──────────────────
  ///
  /// Sebelum ini barisnya `_syncRepo.upsert(...).catchError((_) {})`.
  /// Artinya: kategori masuk ke salinan lokal, server menolaknya, dan
  /// layarnya menampilkan kategori yang tidak pernah ada di mana pun
  /// selain HP itu. Penjaga di database jadi tak kelihatan — dan yang
  /// paling buruk, kategori hantu itu bisa dipilih di form produk,
  /// sehingga produknya menunjuk nama yang tidak ada di server.
  ///
  /// Yang ditelan sekarang hanya galat JARINGAN. Itu memang harus
  /// ditelan: offline-first berarti kategori tetap tersimpan lokal dan
  /// menyusul naik nanti. Penolakan server bukan gangguan jaringan —
  /// ia jawaban, dan jawaban harus sampai ke orangnya.
  Future<void> addCategory(String name) async {
    final category = ProductCategory(id: _uuid.v4(), name: name);
    if (_tanpaSalinanLokal) {
      if (restoId == null) return;
      try {
        await _syncRepo.upsert(category, restoId!);
      } catch (e) {
        throw _terjemahkan(e);
      }
      await load();
      return;
    }
    await _repo.insert(category, restoId);
    if (restoId != null) {
      try {
        await _syncRepo.upsert(category, restoId!);
      } catch (e) {
        if (!galatJaringan(e)) {
          // Server menolak. Salinan lokalnya dibuang supaya daftar di
          // layar tidak berbeda dari daftar di server.
          await _repo.delete(category.id);
          await load();
          throw _terjemahkan(e);
        }
      }
    }
    await load();
  }

  /// Penolakan server jadi galat yang bisa dibedakan layar.
  Object _terjemahkan(Object galat) {
    final jejak = '$galat'.toLowerCase();
    // 23505 indeks unik, 23514 pesan dari pemicu. Keduanya bisa muncul
    // untuk sebab yang sama, tergantung mana yang menyentuh baris itu
    // lebih dulu.
    if (jejak.contains('sudah ada') ||
        jejak.contains('idx_categories_nama_unik') ||
        jejak.contains('23505')) {
      return const KategoriKembar();
    }
    return galat;
  }

  /// Berapa produk yang masih memakai kategori ini.
  ///
  /// Gagal atau timeout mengembalikan 0 — SENGAJA. Penjaga sebenarnya
  /// ada di server; kalau pemeriksaan ini mengembalikan angka palsu
  /// saat jaringan sedang buruk, yang terjadi adalah kategori yang
  /// sebenarnya kosong jadi tidak bisa dihapus selamanya, dan
  /// sebabnya tidak kelihatan dari mana pun.
  Future<int> produkPakaiKategori(String nama) async {
    final id = restoId;
    if (id == null) return 0;
    try {
      return await _syncRepo
          .produkPakaiKategori(id, nama)
          .timeout(const Duration(seconds: 8));
    } catch (_) {
      return 0;
    }
  }

  Future<void> deleteCategory(String id) async {
    if (_tanpaSalinanLokal) {
      await _syncRepo.delete(id);
      await load();
      return;
    }
    await _repo.delete(id);
    _syncRepo.delete(id).catchError((_) {});
    await load();
  }
}
