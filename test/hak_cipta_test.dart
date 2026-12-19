// Keterangan hak cipta KaataGo.
//
// Yang dijaga: satu sumber, dan tahun yang tidak basi sendiri.

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pos_app/widgets/hak_cipta.dart';

void main() {
  group('Teksnya', () {
    test('tahun pertama: satu tahun saja', () {
      expect(teksHakCipta(sekarang: DateTime(2026, 6, 1)),
          '© 2026 PT Zero State Tech');
    });

    test('tahun berikutnya: jadi rentang, tanpa ada yang mengubah kode', () {
      // Tahun yang dipatok di dalam teks basi persis pada 1 Januari, dan
      // tidak ada yang mengingatnya sampai ada yang menyadari
      // aplikasinya mengaku terbit tahun lalu.
      expect(teksHakCipta(sekarang: DateTime(2027, 1, 1)),
          '© 2026–2027 PT Zero State Tech');
      expect(teksHakCipta(sekarang: DateTime(2031, 8, 9)),
          '© 2026–2031 PT Zero State Tech');
    });

    test('pakai en dash, bukan hyphen', () {
      // Rentang tahun ditulis dengan en dash. Ini bukan selera: hyphen
      // di antara dua tahun terbaca sebagai pengurangan.
      expect(teksHakCipta(sekarang: DateTime(2028)), contains('–'));
    });

    test('nama badan hukumnya persis', () {
      expect(pemilikKaataGo, 'PT Zero State Tech');
      expect(tahunMulaiKaataGo, 2026);
    });
  });

  group('Pemakaiannya', () {
    test('kedua layar memakai widget yang sama, bukan teks sendiri', () {
      // Ditulis ulang per layar, dua di antaranya akan berselisih suatu
      // saat — dan nama badan hukum yang berbeda di dua layar adalah
      // persis hal yang tidak boleh terjadi pada keterangan hak cipta.
      for (final berkas in [
        'lib/screens/about_screen.dart',
        'lib/screens/role_choice_screen.dart',
        // Laci menu: terbuka dari layar mana pun DI DALAM aplikasi.
        // Di layar awal hak cipta hanya terbaca sebelum masuk.
        //
        // Di sini ia memakai teksHakCipta() langsung, bukan widget
        // HakCipta, karena menyatu satu baris dengan nomor versi.
        'lib/widgets/cangkang_menu.dart',
      ]) {
        final isi = File(berkas).readAsStringSync();
        expect(isi, anyOf(contains('HakCipta('), contains('teksHakCipta(')),
            reason: berkas);
        expect(isi, isNot(contains('Zero State')),
            reason: '$berkas menulis namanya sendiri alih-alih memakai '
                'widget bersama.');
      }
    });

    test('di layar pilih peran tampil tanpa syarat', () {
      // Nomor versi boleh disembunyikan di mode merchant-web karena ia
      // keterangan teknis; hak cipta tidak.
      final layar =
          File('lib/screens/role_choice_screen.dart').readAsStringSync();
      // Barisnya sendiri yang diperiksa, bukan `if` terdekat sebelumnya:
      // `if` itu milik nomor versi di atasnya, dan memeriksanya membuat
      // tes ini berbunyi untuk kode yang justru sudah benar.
      //
      // Anak yang bersyarat di Dart ditulis `if (…) const HakCipta(…)`,
      // jadi baris yang diawali langsung oleh widget-nya berarti ia
      // anggota biasa daftar children — tanpa syarat.
      final baris = const LineSplitter()
          .convert(layar)
          .firstWhere((b) => b.contains('HakCipta('));
      expect(baris.trimLeft(), startsWith('const HakCipta('),
          reason: 'Hak cipta dipasang bersyarat: $baris');
    });
  });

  group('Di laci menu', () {
    final laci = File('lib/widgets/cangkang_menu.dart').readAsStringSync();

    test('satu baris dengan versinya, bukan bertumpuk', () {
      // Dua baris kecil bertumpuk di kaki laci terbaca seperti dua
      // keterangan yang saling bersaing.
      expect(laci, contains(r"'$_versi  ·  ${teksHakCipta()}'"));
    });

    test('nomor build tidak ikut', () {
      // Ia tetap ada di Tentang KaataGo, tempat orang mencari
      // keterangan teknis saat melapor masalah. Di kaki laci yang
      // dibaca sambil lalu, "(2241)" tidak berarti apa pun.
      final i = laci.indexOf('_versi = ');
      expect(laci.substring(i, i + 60), isNot(contains('buildNumber')));
    });

    test('Tentang KaataGo tetap memuat nomor build', () {
      final tentang = File('lib/screens/about_screen.dart').readAsStringSync();
      expect(tentang, contains('buildNumber'));
    });
  });
}
