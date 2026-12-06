import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/metode_bayar.dart';
import '../utils/gambar_unggah.dart';
import 'qris_statis_repository.dart';

/// Metode bayar yang ditawarkan merchant, berikut QR statisnya.
///
/// Dibaca dari baris `settings` yang sama dengan info pembayaran lain —
/// satu baris per merchant, dan sudah disiarkan realtime ke layar
/// pelanggan.
///
/// Gambar QR statisnya TIDAK di baris itu, dan alasan yang ditulis di
/// sini sejak dulu masih berlaku: tabel yang disiarkan mengirim ulang
/// seluruh barisnya tiap kali satu kolom berubah, ke semua orang yang
/// sedang membuka layarnya. Dulu gambarnya di Storage, lalu sempat
/// pindah ke kolom base64 di baris ini — dan kolom itulah yang jadi
/// 82 kB rata-rata, terkirim ke tiap pelanggan yang membuka checkout.
/// Sekarang ia di tabelnya sendiri; lihat [QrisStatisRepository].
class MetodeBayarRepository {
  static const ember = 'qris-statis';

  final _client = Supabase.instance.client;
  final _qris = QrisStatisRepository();

  Future<MetodeBayarMerchant> baca(String restoId) async {
    final rows = await _client
        .from('settings')
        .select()
        .eq('resto_id', restoId)
        .limit(1);
    if (rows.isEmpty) return const MetodeBayarMerchant();
    return _lengkapiGambar(restoId, MetodeBayarMerchant.fromMap(rows.first));
  }

  /// Menyisipkan gambar QRIS statis dari tabelnya sendiri.
  ///
  /// Disisipkan di sini, bukan diambil masing-masing oleh enam layar
  /// yang memakainya: dengan begini tidak ada satu pun pemanggil yang
  /// perlu tahu bahwa gambarnya pindah, dan tidak ada layar yang
  /// ketinggalan.
  ///
  /// Kolom lamanya masih dipakai lebih dulu kalau terisi — selama APK
  /// yang menulis ke sana belum habis, di sanalah yang paling baru.
  Future<MetodeBayarMerchant> _lengkapiGambar(
    String restoId,
    MetodeBayarMerchant metode,
  ) async {
    if (metode.qrisStatisBase64?.isNotEmpty ?? false) return metode;
    final gambar = await _qris.gambar(restoId);
    if (gambar == null) return metode;
    return metode.copyWith(qrisStatisBase64: gambar);
  }

  /// Aliran langsung, supaya layar pembayaran pelanggan ikut berubah
  /// saat merchant mematikan sebuah metode — tanpa pelanggan perlu
  /// memuat ulang halamannya.
  Stream<MetodeBayarMerchant> pantau(String restoId) => _client
      .from('settings')
      .stream(primaryKey: ['resto_id'])
      .eq('resto_id', restoId)
      .limit(1)
      // asyncMap, bukan map: gambarnya diambil dari tabel lain. Hampir
      // selalu dari ingatan, jadi tidak menambah permintaan — tapi
      // aliran setelan sendiri jadi tidak lagi membawa 82 kB tiap kali
      // ada perubahan sekecil apa pun padanya.
      .asyncMap((rows) async => rows.isEmpty
          ? const MetodeBayarMerchant()
          : _lengkapiGambar(restoId, MetodeBayarMerchant.fromMap(rows.first)));

  Future<void> simpan(String restoId, MetodeBayarMerchant metode) async {
    // Gambarnya ke tabelnya sendiri, dan untuk sementara ke kolom lama
    // juga: APK yang sudah terpasang membacanya dari sana, dan kolom
    // yang mendadak kosong berarti pelanggan melihat kotak putih di
    // layar pembayaran. Kolom lamanya dikosongkan nanti, lewat
    // qris_statis_kosongkan_kolom_lama.sql, setelah tidak ada lagi
    // yang membacanya.
    await _qris.simpan(restoId, metode.qrisStatisBase64);
    await _client.from('settings').upsert({
      'resto_id': restoId,
      ...metode.toMap(),
    });
  }

  /// Menyiapkan gambar QR statis sebagai base64.
  ///
  /// Dulu berkasnya naik ke Storage dan yang disimpan tautan publiknya,
  /// lengkap dengan penanda versi — karena nama berkasnya tetap, QR yang
  /// diganti punya tautan yang sama persis dan CDN terus menyajikan
  /// gambar lama. Yang menerima akibatnya pelanggan yang membayar ke QR
  /// yang sudah tidak dipakai.
  ///
  /// Base64 tidak punya masalah itu sama sekali: yang tersimpan gambarnya
  /// sendiri, bukan alamat yang menunjuk ke sesuatu yang bisa berubah
  /// di belakang.
  ///
  /// Mutunya dijaga tinggi dan tidak dikecilkan banyak: ini QR yang akan
  /// dipindai kamera HP pelanggan, dan kotak-kotak kecilnya adalah
  /// datanya — bukan hiasan yang boleh kabur.
  String siapkanQr(Uint8List bytes) =>
      GambarUnggah.siapkan(bytes, sisiMaks: 1200, mutu: 92);

  /// Membuang berkas QR lama di Storage, kalau merchant ini memang
  /// pernah memasangnya di sana.
  ///
  /// Dipanggil saat QR-nya dilepas. Yang base64 ikut hilang bersama
  /// barisnya; yang di Storage harus dibuang sendiri, kalau tidak ia
  /// tetap bisa dibuka siapa pun yang pernah menyimpan tautannya.
  Future<void> hapusQr(String restoId) async {
    try {
      await _client.storage.from(ember).remove(['$restoId.png']);
    } catch (_) {
      // Merchant yang QR-nya memang tidak pernah di Storage juga sampai
      // ke sini, dan itu keadaan yang benar.
    }
  }
}
