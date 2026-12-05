import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Konsol web dan aplikasi menawarkan menu yang sama.
///
/// Keduanya punya daftar menu sendiri — `web_menu.dart` dan tiap
/// `*_home_screen.dart`. Dua daftar yang ditulis terpisah akan berbeda
/// suatu saat, dan bedanya tidak berbunyi: yang memakai KaataGo di
/// laptop melihat susunan lain dari yang ia kenal di HP, lalu
/// menyimpulkan menunya memang tidak ada.
void main() {
  final web = File('lib/screens/web_menu.dart').readAsStringSync();

  test('tidak ada sisa dua menu lama di konsol web', () {
    expect(web, isNot(contains("judul: 'Riwayat Kasir'")));
    expect(web, isNot(contains("judul: 'Pesanan Masuk'")));
    expect(web, contains("judul: 'Riwayat Pesanan'"));
  });

  test('menu yang lahir di aplikasi ikut ada di web', () {
    final hub = File('lib/screens/owner_home_screen.dart').readAsStringSync();
    for (final judul in ['Total Saldo', 'Pengeluaran', 'Riwayat Pesanan']) {
      expect(hub, contains("title: '$judul'"), reason: 'aplikasi: $judul');
      expect(web, contains("judul: '$judul'"), reason: 'web: $judul');
    }
  });

  // Daftar judul yang ditulis tangan cuma menjaga yang sudah diingat
  // orang yang menulisnya. Menu yang lahir SESUDAHNYA — justru yang
  // paling mungkin terlupa — lewat tanpa berbunyi, dan memang pernah:
  // 'Nomor PKS' dan 'Pendapatan Biaya Layanan' hidup berminggu-minggu
  // di hub ponsel tanpa pernah muncul di sidebar web.
  //
  // Jadi yang dibandingkan di bawah bukan nama yang dihafal, melainkan
  // kedua daftarnya sendiri.
  group('hub dan sidebar menawarkan tujuan yang sama', () {
    /// Judul kartu di hub ponsel. Subjudul dan nama kelompok tidak
    /// ikut — keduanya bukan tujuan.
    Set<String> judulHub(String berkas) {
      final isi = File(berkas).readAsStringSync();
      // Lookbehind-nya penting: 'subtitle:' juga berakhiran 'title:',
      // dan tanpa ini tiap subjudul ikut terbaca sebagai tujuan.
      return RegExp(r"(?<![a-zA-Z])title: '([^']+)'")
          .allMatches(isi)
          .map((m) => m.group(1)!)
          .toSet();
    }

    /// Judul di satu blok daftar menu web, misalnya `_superAdmin`.
    Set<String> judulWeb(String nama) {
      final mulai = web.indexOf('const $nama = <MenuWeb>[');
      expect(mulai, isNot(-1), reason: 'blok $nama tidak ketemu');
      // Sampai deklarasi tingkat-atas berikutnya.
      var akhir = web.indexOf('\nconst _', mulai + 10);
      if (akhir == -1) akhir = web.length;
      return RegExp(r"judul: '([^']+)'")
          .allMatches(web.substring(mulai, akhir))
          .map((m) => m.group(1)!)
          .toSet();
    }

    /// Yang memang sengaja tidak dipindah ke sidebar.
    ///
    /// Keluar dan Printer punya tempatnya sendiri di kerangka web —
    /// Keluar di kaki sidebar, Printer tidak ada artinya di browser.
    /// Nama hub bertingkat juga bukan tujuan: isinya sudah dibongkar
    /// jadi butir-butir sidebar, jadi kartunya tidak punya padanan.
    const bukanTujuanWeb = {
      'Keluar',
      'Printer',
      'Finance',
      'Billing & Keuangan',
      'Merchant & Karyawan',
    };

    test('super admin', () {
      final kurang = judulHub('lib/screens/super_admin_home_screen.dart')
          .difference(judulWeb('_superAdmin'))
          .difference(bukanTujuanWeb);
      expect(kurang, isEmpty,
          reason: 'ada di hub ponsel tapi tidak di sidebar web: $kurang');
    });

    test('anti-kosong: keduanya memang terbaca', () {
      // Regex yang tidak cocok apa-apa membuat selisihnya kosong dan
      // tes di atas lulus tanpa membandingkan apa pun.
      expect(judulHub('lib/screens/super_admin_home_screen.dart').length,
          greaterThan(10));
      expect(judulWeb('_superAdmin').length, greaterThan(10));
      expect(judulWeb('_superAdmin'), contains('Nomor PKS'));
      expect(judulWeb('_superAdmin'), contains('Pendapatan Biaya Layanan'));
    });
  });

  test('layar lamanya tidak lagi dirujuk dari mana pun', () {
    // Berkasnya sendiri sengaja dibiarkan: notification_router masih
    // membuka Pesanan Masuk dari ketukan notifikasi, dan itu jalan yang
    // berbeda — bukan menu yang harus dicari orang.
    for (final f in [
      'lib/screens/owner_home_screen.dart',
      'lib/screens/admin_home_screen.dart',
      'lib/screens/kasir_home_screen.dart',
      'lib/screens/web_menu.dart',
    ]) {
      final isi = File(f).readAsStringSync();
      expect(isi, isNot(contains('TransactionHistoryScreen')), reason: f);
    }
  });
}
