import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;

import 'package:sqflite/sqflite.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'database_helper.dart';

import '../utils/gambar_unggah.dart';

/// Foto menu, tersimpan sebagai base64 di tabelnya sendiri.
///
/// ── Kenapa bukan di baris produknya ──────────────────────────────────
///
/// Kolom `products.photo_base64` masih ada, dan justru kolom itulah yang
/// dulu jadi masalah: aliran realtime Supabase tidak bisa memilih kolom.
/// `.stream()` selalu mengirim BARIS UTUH, dan payload perubahannya juga
/// baris utuh. Selama fotonya di sana, menandai satu barang habis
/// berarti mengirim ulang seluruh album ke setiap pelanggan yang sedang
/// membuka menu.
///
/// Dengan batas 2 MB per foto, menu berisi 30 produk berarti puluhan MB
/// terkirim ulang tiap kali stok berubah. Itu bukan kelambatan kecil;
/// itu kuota pelanggan.
///
/// Di tabel terpisah, baris produk tetap ringan: fotonya diambil sekali
/// per merchant lalu diingat, dan perubahan stok tidak membawanya.
class FotoMenuRepository {
  final _client = Supabase.instance.client;

  /// Foto yang sudah diambil, per id produk.
  ///
  /// Statis supaya satu layar yang memuatnya cukup untuk semua layar
  /// lain: menu pelanggan, daftar produk, dan layar kasir menggambar
  /// produk yang sama.
  static final Map<String, String> _ingatan = {};

  /// Merchant yang fotonya sudah pernah diambil seluruhnya.
  static final Set<String> _sudahMuat = {};

  static String? base64(String productId) => _ingatan[productId];

  static bool get kosong => _ingatan.isEmpty;

  /// Dilupakan saat merchant berganti atau foto diubah, supaya yang
  /// tergambar berikutnya bukan foto lama.
  static void lupakan([String? productId]) {
    if (productId == null) {
      _ingatan.clear();
      _sudahMuat.clear();
    } else {
      _ingatan.remove(productId);
    }
  }

  /// Mengambil seluruh foto milik satu merchant, sekali saja.
  ///
  /// Sekali per merchant, bukan sekali per produk: satu permintaan untuk
  /// tiga puluh foto jauh lebih murah daripada tiga puluh permintaan,
  /// dan menu dibuka dengan seluruh produknya sekaligus.
  Future<void> muat(String restoId, {bool paksa = false}) async {
    if (!paksa && _sudahMuat.contains(restoId)) return;

    // Yang diminta lebih dulu cuma penanda waktunya, bukan fotonya.
    //
    // 47 baris penanda ≈ 3 KB; 47 foto ≈ 1,3 MB. Tanpa langkah ini,
    // setiap kali aplikasinya dibuka seluruh album diunduh lagi — tiap
    // sesi, tiap perangkat, meski tidak ada satu foto pun yang berubah.
    final penanda = await _client
        .from('product_photos')
        .select('product_id, updated_at')
        .eq('resto_id', restoId);

    final tersimpan = await _Simpanan.semua();
    final perluDiambil = <String>[];

    for (final r in penanda) {
      final id = r['product_id']?.toString();
      if (id == null) continue;
      final waktu = r['updated_at']?.toString() ?? '';
      final lokal = tersimpan[id];
      if (lokal != null && lokal.updatedAt == waktu) {
        // Sudah dipegang perangkat ini, dan tidak berubah sejak itu.
        _ingatan[id] = lokal.base64;
      } else {
        perluDiambil.add(id);
      }
    }

    if (perluDiambil.isNotEmpty) {
      final rows = await _client
          .from('product_photos')
          .select('product_id, base64, updated_at')
          .inFilter('product_id', perluDiambil);
      for (final r in rows) {
        final id = r['product_id']?.toString();
        final b = r['base64']?.toString();
        if (id == null || b == null || b.isEmpty) continue;
        _ingatan[id] = b;
        await _Simpanan.tulis(id, r['updated_at']?.toString() ?? '', b,
            restoId: restoId);
      }
    }

    // Foto yang sudah tidak ada lagi di server dibuang dari perangkat.
    //
    // Dibiarkan, merchant yang menghapus foto menunya tetap melihatnya
    // di perangkat yang pernah menyimpannya — dan menolak mengakui
    // penghapusan itu sama salahnya dengan menghilangkan fotonya
    // sendiri.
    //
    // ── Hanya foto MERCHANT INI ──────────────────────────────────────
    //
    // `penanda` disaring `resto_id`, sementara simpanan lokal memuat
    // foto SEMUA merchant yang pernah dibuka di perangkat ini. Tanpa
    // penyaringan di sini, membuka merchant B menghapus seluruh foto
    // merchant A — dan `_sudahMuat` sudah berisi A, jadi kembali ke A
    // tidak mengambilnya lagi. Menunya kosong sampai aplikasinya
    // dimatikan, tanpa satu pun galat.
    //
    // Itu bentuk kegagalan yang paling sulit dilacak: yang melihatnya
    // cuma merchant dengan lebih dari satu cabang, dan fotonya kembali
    // sendiri begitu aplikasinya dibuka ulang.
    //
    // Baris lama (sebelum skema 19) belum punya pemiliknya. Null
    // berarti "belum diketahui punya siapa", dan yang tidak diketahui
    // tidak dihapus — ia akan tertulis ulang dengan pemiliknya pada
    // pengambilan berikutnya.
    final adaDiServer = {
      for (final r in penanda)
        if (r['product_id'] != null) r['product_id'].toString(),
    };
    for (final e in tersimpan.entries) {
      if (e.value.restoId != restoId) continue;
      if (adaDiServer.contains(e.key)) continue;
      _ingatan.remove(e.key);
      await _Simpanan.hapus(e.key);
    }

    _sudahMuat.add(restoId);
  }

  /// Menyimpan foto sebuah produk.
  ///
  /// Memeriksa format dan ukurannya lebih dulu — yang sampai ke basis
  /// data sudah JPG yang dikecilkan.
  Future<void> simpan({
    required String restoId,
    required String productId,
    required Uint8List bytes,
  }) async {
    // Foto menu boleh jauh lebih kecil daripada bukti transfer: ia
    // digambar seukuran kartu, dan tidak ada angka yang harus terbaca
    // di dalamnya. Yang besar cuma memperlambat menu tanpa menambah
    // satu pun yang terlihat.
    final b64 = GambarUnggah.siapkan(bytes, sisiMaks: 800, mutu: 78);
    await _client.from('product_photos').upsert({
      'product_id': productId,
      'resto_id': restoId,
      'base64': b64,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    });
    _ingatan[productId] = b64;
    await _Simpanan.tulis(
        productId, DateTime.now().toUtc().toIso8601String(), b64,
        restoId: restoId);
  }

  Future<void> hapus(String productId) async {
    await _client.from('product_photos').delete().eq('product_id', productId);
    _ingatan.remove(productId);
    await _Simpanan.hapus(productId);
  }
}

/// Salinan foto di perangkat ini, di tabel `foto_menu`.
///
/// Dipisah dari repositorinya supaya kegagalan menyimpan tidak pernah
/// menggagalkan pengambilan fotonya: cache yang rusak paling jauh
/// berarti satu unduhan tambahan, sementara galat yang naik berarti
/// menu tanpa gambar.
class _Simpanan {
  /// Di web tidak ada sqflite sama sekali.
  ///
  /// Tiap panggilan di bawah akan gagal dan ditelan diam-diam — benar,
  /// tapi berarti 30 pembukaan basis data yang pasti gagal tiap kali
  /// menu dimuat. Dihentikan di sini saja: yang tidak mungkin berhasil
  /// tidak perlu dicoba.
  ///
  /// Akibatnya di web fotonya diambil ulang tiap sesi — tidak ada
  /// tempat menyimpannya di antara dua kali buka halaman. `_sudahMuat`
  /// masih menjaga agar sekali per sesi, bukan sekali per layar.
  static bool get _mati => kIsWeb;

  static Future<Map<String, ({String updatedAt, String base64, String? restoId})>>
      semua() async {
    if (_mati) return {};
    try {
      final db = await DatabaseHelper.instance.database;
      final rows = await db.query('foto_menu');
      return {
        for (final r in rows)
          r['product_id'] as String: (
            updatedAt: r['updated_at'] as String,
            base64: r['base64'] as String,
            restoId: r['resto_id'] as String?,
          ),
      };
    } catch (_) {
      return {};
    }
  }

  static Future<void> tulis(String id, String updatedAt, String base64,
      {String? restoId}) async {
    if (_mati) return;
    try {
      final db = await DatabaseHelper.instance.database;
      await db.insert(
        'foto_menu',
        {
          'product_id': id,
          'updated_at': updatedAt,
          'base64': base64,
          'resto_id': restoId,
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    } catch (_) {}
  }

  static Future<void> hapus(String id) async {
    if (_mati) return;
    try {
      final db = await DatabaseHelper.instance.database;
      await db.delete('foto_menu', where: 'product_id = ?', whereArgs: [id]);
    } catch (_) {}
  }
}
