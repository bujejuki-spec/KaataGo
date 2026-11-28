import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Jarak antar tombol di layar hub harus seragam.
///
/// Celah 24 di antara barisan yang semuanya berjarak 12 terbaca seperti
/// ada sesuatu yang gagal dimuat di situ — dan itu persis yang terjadi
/// saat sebuah tile dibuang tapi kedua SizedBox pengapitnya tertinggal.
void main() {
  test('tidak ada celah ganda di layar hub mana pun', () {
    final ganda = RegExp(
      r'const SizedBox\(height: 12\),\s*(?://[^\n]*\n\s*)*const SizedBox\(height: 12\),',
    );

    final temuan = <String>[];
    for (final f in Directory('lib/screens').listSync()) {
      if (f is! File || !f.path.endsWith('_home_screen.dart')) continue;
      final isi = f.readAsStringSync();
      for (final m in ganda.allMatches(isi)) {
        final baris = '\n'.allMatches(isi.substring(0, m.start)).length + 1;
        temuan.add('${f.path}:$baris');
      }
    }

    expect(temuan, isEmpty,
        reason: 'celah dobel bikin satu tombol terlihat terpisah sendiri');
  });

  /// Beranda yang menyusun daftar kartunya SENDIRI tidak boleh menulis
  /// jaraknya dengan tangan.
  ///
  /// Itu rapi selama semua menunya muncul. Begitu paket Basic mencabut
  /// beberapa menu, kartunya hilang tapi dua SizedBox pengapitnya tetap
  /// tinggal, dan yang terlihat lubang selebar dua kali jarak biasa.
  ///
  /// Dulu baris ini menyebut beranda Owner. Owner kini menampilkan
  /// layar Kasir dan tidak merender daftar sama sekali — jadi menyebut
  /// namanya berarti penjaga yang menjaga subjek yang sudah tidak ada.
  /// Yang dijaga sekarang SIFATNYA: berkas mana pun yang menyusun
  /// daftarnya sendiri, siapa pun namanya nanti.
  test('beranda yang menyusun daftarnya sendiri menyerahkan jaraknya', () {
    final sendiri = Directory('lib/screens')
        .listSync()
        .whereType<File>()
        .where((f) => f.path.endsWith('_home_screen.dart'))
        .where((f) {
          final s = f.readAsStringSync();
          return s.contains('tileBerjarak(') || s.contains('pakaiKartu(');
        })
        .toList();

    expect(sendiri, isNotEmpty, reason: 'tidak ada beranda yang diperiksa');

    for (final f in sendiri) {
      final s = f.readAsStringSync();
      expect(s, isNot(contains('const SizedBox(height: 12),')),
          reason: '${f.path}: jarak yang ditulis tangan tertinggal saat '
              'menunya dicabut UAM, dan meninggalkan lubang');
    }
  });
}
