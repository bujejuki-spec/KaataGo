// Penjaga: Penilaian Pelanggan ada di sidebar kasir, tepat di bawah
// Status Pesanan — bukan di dalam menu luapan layar antrean, dan bukan
// terkubur di dalam Pengaturan.
//
// Dulu kasir mencarinya di tiga ikon titik-tiga pada layar Status
// Pesanan. Menu itu dibuat untuk Dapur, yang memang tidak punya
// sidebar; kasir membuka layar yang sama dari DALAM cangkang, yang
// sudah membawa sidebar dan tiga ikon tema sendiri. Setelan yang sama
// di dua tempat membuat orang mencarinya lebih dulu di tempat yang
// salah.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final kasir = File('lib/screens/kasir_home_screen.dart').readAsStringSync();
  final antrean = File('lib/screens/chef_home_screen.dart').readAsStringSync();

  group('Penilaian ada di sidebar kasir', () {
    test('tilenya terpasang di daftar kartu', () {
      expect(kasir, contains('const PenilaianTile(),'));
    });

    test('letaknya tepat di bawah Status Pesanan', () {
      final status = kasir.indexOf("title: 'Status Pesanan'");
      final penilaian = kasir.indexOf('const PenilaianTile(),');
      expect(status, greaterThan(-1));
      expect(penilaian, greaterThan(status));

      // Tidak ada kartu lain yang menyelip di antaranya. Kartu
      // berikutnya setelah Status Pesanan harus Penilaian.
      final antara = kasir.substring(status, penilaian);
      for (final penanda in ['HubGroupTile(', 'BadgedHubTile(', 'InboxTile(']) {
        expect(antara, isNot(contains(penanda)), reason: penanda);
      }
    });

    test('bukan di dalam Pengaturan', () {
      final penilaian = kasir.indexOf('const PenilaianTile(),');
      final pengaturan = kasir.indexOf("title: 'Pengaturan'");
      if (pengaturan > -1) expect(penilaian, lessThan(pengaturan));
    });
  });

  group('Layar antrean tidak menyalin isi cangkang', () {
    test('ketiganya bergantung pada ada tidaknya cangkang', () {
      // Kotak Masuk, menu luapan, dan Keluar — satu syarat, dipakai
      // dua kali di berkas yang sama. Dulu syaratnya `!auth.isOwner`,
      // dan ketika Kasir dan Admin ikut terbungkus cangkang, syarat
      // itu tidak ikut melebar.
      expect('if (CangkangMenu.of(context) == null)'.allMatches(antrean).length,
          2);
      expect(antrean, isNot(contains('if (!auth.isOwner)')));
    });

    test('dapur tetap punya jalannya sendiri', () {
      // Dapur tidak dibungkus cangkang, jadi menunya harus tetap ada —
      // membuangnya berarti dapur kehilangan satu-satunya jalan ke
      // Penilaian dan Tampilan.
      expect(antrean, contains("case 'penilaian':"));
      expect(antrean, contains("case 'tampilan':"));
    });

    test('penjaga ini benar-benar membaca berkasnya', () {
      expect(antrean, contains('PopupMenuButton<String>'));
      expect(kasir, contains("title: 'Status Pesanan'"));
    });
  });
}
