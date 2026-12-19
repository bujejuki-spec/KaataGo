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
    // Tanpa baris settings pun gambarnya tetap dicari.
    //
    // Dulu di sini `return const MetodeBayarMerchant()` — berhenti
    // sebelum sempat melihat tabel gambarnya. Padahal QR statis sudah
    // pindah ke tabelnya sendiri: ia bisa ada di sana sementara baris
    // settings-nya belum pernah tertulis, dan memang itu yang terjadi —
    // gambarnya tersimpan, barisnya tidak, lalu merchant melihat QR
    // yang baru diunggahnya lenyap begitu layarnya dimuat ulang.
    //
    // Keberadaan gambar tidak boleh bergantung pada baris di tabel
    // lain. Keduanya ditulis terpisah dan yang satu bisa gagal sendiri.
    final metode = rows.isEmpty
        ? const MetodeBayarMerchant()
        : MetodeBayarMerchant.fromMap(rows.first);
    return _lengkapiGambar(restoId, metode);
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
  /// Dikecilkan ke 800 px, mutu 85 — kira-kira sepertiga ukuran 1200/92
  /// yang dipakai sebelumnya.
  ///
  /// Ada batas bawahnya, dan batas itu bukan selera: kotak-kotak kecil
  /// QR adalah DATANYA, bukan hiasan yang boleh kabur. QRIS biasa punya
  /// 33–77 modul per sisi; di 800 px yang paling padat pun masih dapat
  /// sekitar 10 piksel per modul, jauh di atas ambang kamera HP. Di
  /// bawah 400 px barulah ia mulai gagal dipindai — dan yang menerima
  /// akibatnya pelanggan yang berdiri di depan kasir dengan kamera yang
  /// tidak mau mengunci.
  ///
  /// Yang dihemat bukan cuma ruang simpan: gambarnya ikut di setiap
  /// pembacaan layar pembayaran pelanggan.
  String siapkanQr(Uint8List bytes) =>
      GambarUnggah.siapkan(bytes, sisiMaks: 800, mutu: 85);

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
