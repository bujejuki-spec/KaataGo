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
