import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Tiap peran yang bisa memegang lebih dari satu merchant harus punya
/// cara berpindah.
///
/// Waiters terlewat: Finance dan HR sudah punya sejak lama, tapi yang
/// bekerja di dua cabang sebagai Waiters tidak punya satu pun cara
/// berpindah — antrean cabang keduanya tidak pernah terlihat olehnya.
///
/// Penjaga ini membaca kode sebagai teks. Layar-layar ini membuka
/// stream Supabase begitu dibangun, jadi menggambarnya di tes butuh
/// basis data.
String _rapat(String p) =>
    File(p).readAsStringSync().replaceAll(RegExp(r'\s+'), ' ');

void main() {
  group('tiap layar beranda peran membawa pemindah merchant', () {
    // Owner, Admin, dan Kasir memakainya lewat aksiKepala cangkang
    // (lihat root_screen.dart); tiga sisanya memasangnya sendiri.
    const layar = {
      'lib/screens/chef_home_screen.dart': 'Waiters',
      'lib/screens/finance_home_screen.dart': 'Finance',
      'lib/screens/hr_home_screen.dart': 'HR',
    };
    layar.forEach((berkas, peran) {
      test(peran, () => expect(_rapat(berkas), contains('RestoSwitcher(')));
    });

    test('Owner, Admin, dan Kasir lewat cangkangnya', () {
      final root = _rapat('lib/screens/root_screen.dart');
      // Dua pemasangan: satu untuk Owner, satu dipakai bersama Admin
      // dan Kasir lewat _cangkang().
      expect(root.split('RestoSwitcher(diAtasGradien: false)').length - 1, 2);
    });
  });

  group('Waiters: pemindahnya di kepala, dan hanya saat berguna', () {
    final chef = _rapat('lib/screens/chef_home_screen.dart');

    test('Owner tidak kebagian', () {
      // Owner membuka layar ini dari hub-nya sendiri, yang sudah
      // membawa pemindah merchant di headernya. Dua tempat untuk satu
      // hal, dan yang kedua muncul di layar yang dia buka cuma untuk
      // mengintip antrean.
      expect(chef, contains('!auth.isOwner && auth.hasMultipleRestos'));
    });

    test('pemegang satu merchant tidak kebagian pita kosong', () {
      // Diputuskan di luar widgetnya. Kalau widgetnya yang memutuskan
      // menghilang, tingginya sudah terlanjur dicadangkan.
      expect(chef, contains('pemindah: (!auth.isOwner && auth.hasMultipleRestos) ? const RestoSwitcher'));
      expect(chef, contains('pemindah == null ? 0 : 44'));
    });

    test('duduk di AppBar, bukan di atas antrean', () {
      // Di area isi, ia mendorong pesanan ke bawah — padahal antrean
      // itu yang dibaca sambil berjalan membawa piring.
      expect(chef, contains('bottom: _KepalaBawah('));
      expect(chef, contains('implements PreferredSizeWidget'));
    });

    test('terbaca di atas kepala bergradasi', () {
      // Di AppBar latarnya pekat, jadi justru diAtasGradien: true yang
      // terlihat — kebalikan dari saat ia masih di area isi.
      expect(chef, contains('RestoSwitcher(diAtasGradien: true)'));
    });
  });
}
