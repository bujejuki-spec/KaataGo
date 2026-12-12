import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pos_app/utils/pesan_galat.dart';

/// Memeriksa isi galat SESUDAH disaring adalah cabang yang tidak pernah
/// benar.
///
/// Dua layar menulis `pesanGalat(e).contains('nama_indeks')`. pesanGalat
/// justru dibuat untuk MEMBUANG isi galatnya — yang keluar cuma kalimat
/// dari daftar tetap, paling banter ditambah kode lima angka. Nama
/// indeks tidak mungkin selamat melewatinya.
///
/// Yang dilihat orangnya: "Terjadi gangguan sesaat. Coba lagi sebentar
/// lagi. (23505)" — kalimat yang menyuruh mencoba lagi, padahal mencoba
/// lagi akan gagal persis sama selamanya.
///
/// Dua penjaga yang saling melengkapi di sini: satu memastikan
/// fungsinya memang bekerja atas galat asli, satu lagi memastikan
/// bentuk yang salah itu tidak lahir kembali di layar mana pun.
void main() {
  group('galatNilaiKembar membaca galat aslinya', () {
    const asli = 'PostgrestException(message: duplicate key value violates '
        'unique constraint "level_groups_resto_id_name_key", code: 23505)';

    test('kenal nama indeks yang disebut', () {
      expect(galatNilaiKembar(asli, indeks: 'level_groups_resto_id_name_key'),
          isTrue);
    });

    test('kode 23505 saja sudah cukup', () {
      expect(galatNilaiKembar(asli), isTrue);
    });

    test('penolakan lain tidak ikut terbawa', () {
      expect(galatNilaiKembar('PostgrestException(code: 23514)'), isFalse);
      expect(galatNilaiKembar('SocketException: Failed host lookup'), isFalse);
      expect(galatNilaiKembar(null), isFalse);
    });

    test('inilah yang dulu gagal: lewat pesanGalat, namanya hilang', () {
      // Bukan kekurangan pesanGalat — justru tugasnya. Yang salah
      // adalah memeriksa hasilnya.
      expect(
          pesanGalat(asli).contains('level_groups_resto_id_name_key'), isFalse);
    });
  });

  test('tidak ada layar yang memeriksa hasil saringan', () {
    final pelanggar = <String>[];
    final pola = RegExp(r'pesanGalat\([^)]*\)\s*\.\s*(contains|toLowerCase)');
    for (final f in Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))) {
      // pesan_galat.dart sendiri dilewati: bentuk yang salah itu
      // ditulis di catatannya sebagai contoh, dan penjaga yang ikut
      // menangkap prosa memaksa penjelasannya dihapus, bukan kodenya
      // diperbaiki.
      if (f.path.endsWith('utils/pesan_galat.dart')) continue;
      if (pola.hasMatch(f.readAsStringSync())) pelanggar.add(f.path);
    }
    expect(pelanggar, isEmpty,
        reason: 'Cabang ini tidak pernah benar. Periksa galat aslinya '
            'dengan galatNilaiKembar atau galatJaringan.');
  });
}
