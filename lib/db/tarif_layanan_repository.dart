import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../utils/tax_calculator.dart';

/// Tarif Biaya Layanan Aplikasi sebuah merchant.
///
/// ── Kenapa lewat fungsi, bukan membaca tabelnya ─────────────────────
///
/// Tarifnya hidup di `resto_billing`, dan tabel itu hanya boleh dibaca
/// owner, admin, dan finance — isinya kesepakatan harga antara KaataGo
/// dan merchant. Tapi yang perlu MENAMPILKAN biaya ini adalah kasir dan
/// pelanggan yang memindai QR di meja, dan pelanggan itu bahkan tidak
/// masuk akun. Jadi yang dibuka hanya tarifnya, lewat
/// `tarif_layanan_aplikasi()`.
///
/// ── Kenapa disimpan di perangkat ────────────────────────────────────
///
/// Angka yang MENAGIH dihitung server; yang di sini cuma untuk
/// ditampilkan. Tapi keduanya harus cocok: kalau aplikasi tidak tahu
/// tarifnya, total yang dikirimnya tidak memuat biaya itu, dan server
/// menambahkannya sendiri supaya barisnya tetap menjumlah — artinya
/// uang yang diterima kasir kurang sebesar biaya itu.
///
/// Tarif terakhir yang diketahui disimpan supaya kejadian itu terbatas
/// pada satu keadaan: perangkat yang BELUM PERNAH berhasil membacanya.
/// Jaringan yang mati di tengah jam sibuk tidak termasuk.
class TarifLayananRepository {
  static const _kunci = 'tarif_layanan_';

  SupabaseClient get _client => Supabase.instance.client;

  /// Membaca dari server, lalu menyimpannya. Jatuh ke salinan di
  /// perangkat kalau jaringannya tidak menjawab.
  Future<TarifLayananAplikasi> muat(String restoId) async {
    try {
      final hasil = await _client
          .rpc('tarif_layanan_aplikasi', params: {'p_resto_id': restoId});
      final baris = (hasil as List?)?.firstOrNull;
      if (baris == null) return await tersimpan(restoId);

      final tarif =
          TarifLayananAplikasi.fromMap(Map<String, dynamic>.from(baris as Map));
      await _simpan(restoId, tarif);
      return tarif;
    } catch (_) {
      return tersimpan(restoId);
    }
  }

  /// Tarif terakhir yang pernah berhasil dibaca di perangkat ini.
  ///
  /// Mengembalikan [TarifLayananAplikasi.mati] kalau belum pernah ada.
  /// Itu pilihan yang disengaja: menduga-duga tarif berarti memungut
  /// dari pelanggan angka yang belum tentu disepakati.
  Future<TarifLayananAplikasi> tersimpan(String restoId) async {
    try {
      final p = await SharedPreferences.getInstance();
      final mode = p.getString('$_kunci${restoId}_mode');
      if (mode == null) return TarifLayananAplikasi.mati;
      return TarifLayananAplikasi.fromMap({
        'mode': mode,
        'flat': p.getInt('$_kunci${restoId}_flat') ?? 0,
        'persen': p.getDouble('$_kunci${restoId}_persen') ?? 0,
      });
    } catch (_) {
      return TarifLayananAplikasi.mati;
    }
  }

  Future<void> _simpan(String restoId, TarifLayananAplikasi tarif) async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(
          '$_kunci${restoId}_mode',
          switch (tarif.mode) {
            ModeBiayaLayanan.tetap => 'flat',
            ModeBiayaLayanan.persen => 'percent',
            ModeBiayaLayanan.mati => 'off',
          });
      await p.setInt('$_kunci${restoId}_flat', tarif.tetap);
      await p.setDouble('$_kunci${restoId}_persen', tarif.persen);
    } catch (_) {
      // Gagal menyimpan bukan kegagalan transaksi. Tarifnya sudah
      // terbaca dan sudah dipakai; yang hilang cuma salinan untuk nanti.
    }
  }
}
