import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Daftar karyawan satu daftar rata, bukan dikelompokkan per merchant.
///
/// Di sisi merchant kelompoknya selalu satu — pintunya cuma satu
/// ketukan tambahan menuju satu-satunya isi.
///
/// Di sisi KaataGo Admin pengelompokannya justru menyembunyikan orang
/// yang bekerja di dua merchant: ia muncul dua kali di dua kelompok,
/// dan yang mengubahnya di salah satu mengira yang lain baris orang
/// lain.
void main() {
  final layar =
      File('lib/screens/employee_management_screen.dart').readAsStringSync();

  test('tidak ada lagi pengelompokan per merchant', () {
    expect(layar, isNot(contains('_groupByResto')));
    expect(layar, isNot(contains('ExpansionTile')));
  });

  test('daftarnya rata dan urut nama', () {
    expect(layar, contains('List<Employee> get _terlihat'));
    expect(layar,
        contains("a.name.toLowerCase().compareTo(b.name.toLowerCase())"));
    expect(layar, contains('for (final e in _terlihat)'));
  });

  test('nama merchantnya benar-benar digambar di tiap baris', () {
    // Versi pertama penjaga ini memeriksa parameternya DIOPER —
    // `restoName: _restoName(e.restoId)` — dan lolos selama
    // berbulan-bulan padahal barisnya tidak pernah menggambarnya.
    // Yang diperiksa sekarang: ada widget yang memakai nilainya.
    expect(layar, contains('for (final m in merchants)'));
    expect(layar, contains('child: Text(m,'));
  });

  test('pencariannya masih mencakup nama merchant', () {
    // Yang mencari seorang karyawan kadang cuma ingat dia kasir di
    // cabang mana.
    final blok = layar.substring(layar.indexOf('get _terlihat'));
    expect(blok.substring(0, blok.indexOf('return hasil;')),
        contains('e.restoIds.map(_restoName)'));
  });
}
