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

  test('bilah Waiters menghilang bagi pemegang satu merchant', () {
    // Bilah yang menyebutkan satu-satunya pilihan cuma memakan tinggi
    // layar yang dipakai membaca antrean.
    final chef = _rapat('lib/screens/chef_home_screen.dart');
    expect(chef, contains('if (!context.watch<AuthProvider>().hasMultipleRestos)'));
  });

  test('bilahnya benar-benar digambar, bukan cuma dibuat', () {
    // Widget yang ditulis tapi tidak pernah masuk ke pohon tampilan
    // terlihat persis sama dengan widget yang tidak pernah ditulis.
    final chef = _rapat('lib/screens/chef_home_screen.dart');
    expect(chef, contains('const _BilahMerchant(),'));
  });

  test('pemindahnya tidak putih di atas putih', () {
    // Di tema terang, diAtasGradien: true membuatnya putih di atas
    // permukaan putih — ada, tapi tidak terlihat sama sekali.
    final chef = _rapat('lib/screens/chef_home_screen.dart');
    expect(chef, contains('RestoSwitcher(diAtasGradien: false)'));
  });
}
