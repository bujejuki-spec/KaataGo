// Layar Kategori saat dibuka dari form produk.
//
// Yang dijaga: ia tidak pernah didorong telanjang sebagai halaman
// penuh, dan keberhasilan menambah ikut bersuara.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final form = File('lib/screens/product_form_screen.dart').readAsStringSync();
  final layar =
      File('lib/screens/category_management_screen.dart').readAsStringSync();

  test('didorong terbungkus KatalogSiap, bukan telanjang', () {
    // CategoryManagementScreen ditulis TANPA AppBar karena aslinya
    // sebuah tab — judul dan tombol kembalinya dipegang layar induk.
    // Didorong sebagai halaman penuh, tidak ada yang memegangnya: yang
    // muncul daftar tanpa judul dan tanpa jalan kembali.
    expect(form, contains('CategoryManagementScreen()'));
    expect(form, contains('KatalogSiap('));

    final i = form.indexOf('CategoryManagementScreen()');
    final sekitar = form.substring((i - 300).clamp(0, i), i);
    expect(sekitar, contains('KatalogSiap('),
        reason: 'Didorong tanpa KatalogSiap — tanpa AppBar, dan '
            'kategorinya tidak ada yang memuatkan.');
  });

  test('layarnya memang tanpa AppBar — itu disengaja', () {
    // Kalau suatu saat ia diberi AppBar sendiri, pemakaiannya sebagai
    // tab akan menampilkan dua judul bertumpuk. Tes ini yang akan
    // memberi tahu.
    expect(layar, isNot(contains('appBar:')));
  });

  test('berhasil menambah ikut bersuara, bukan cuma gagal', () {
    final i = layar.indexOf('addCategory(name)');
    final sesudah = layar.substring(i, i + 400);
    expect(sesudah, contains('showSnackBar'),
        reason: 'Kembar dan galat bersuara, berhasil diam.');
  });
}
