import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Empat fitur yang sengaja tidak dipajang di landing page.
///
/// ── Kenapa dijaga tes, bukan cuma dikomentari ───────────────────────
///
/// Kartunya dikomentari, bukan dihapus — fiturnya ada dan jalan di
/// aplikasi, yang ditunda cuma memajangnya. Tapi komentar adalah hal
/// yang paling mudah terbuka kembali tanpa disengaja: satu penyuntingan
/// yang memindahkan kartu, satu penggabungan, satu pencarian-dan-ganti.
///
/// Dan kalau terbuka, tidak ada yang berhenti bekerja. Halaman tetap
/// tampil rapi; yang berubah cuma calon merchant mulai menanyakan fitur
/// yang belum mau ditawarkan, kepada orang yang tidak tahu kenapa
/// pertanyaan itu muncul.
///
/// Yang dibaca di sini halaman SETELAH komentarnya dibuang — jadi
/// menyembunyikan dengan cara apa pun (dikomentari, dipindah ke berkas
/// lain, dihapus) sama-sama lulus, dan menampilkannya kembali sama-sama
/// gagal.
void main() {
  final web = File('web/landing-page/index.html').readAsStringSync();

  /// Halaman tanpa komentar HTML — yang benar-benar dirender.
  final dirender = web.replaceAll(RegExp(r'<!--.*?-->', dotAll: true), '');

  group('fitur yang disembunyikan tidak ikut dirender', () {
    // Judul kartunya, persis seperti yang pernah tertulis.
    for (final judul in const [
      'Rekening perusahaan',
      'QRIS Dinamis',
      'Payroll yang menghitung sendiri',
      'Absensi wajah',
    ]) {
      test(judul, () {
        expect(dirender, isNot(contains(judul)));
      });
    }

    // Kata-kata yang menyebutkannya tanpa menyebut judulnya. Kartu
    // boleh berganti judul; yang tidak boleh adalah fiturnya kembali
    // terbaca.
    for (final kata in const ['absensi', 'absen', 'payroll', 'gaji', 'BPJS']) {
      test('tidak ada kata "$kata"', () {
        expect(dirender.toLowerCase(), isNot(contains(kata.toLowerCase())));
      });
    }
  });

  group('anti-kosong', () {
    test('halamannya memang terbaca', () {
      // Berkas yang pindah atau gagal dibaca membuat seluruh tes di
      // atas memeriksa string kosong dan lulus tanpa menjaga apa pun.
      expect(web.length, greaterThan(50000));
      expect(dirender, contains('<section id="fitur">'));
    });

    test('komentarnya memang dibuang, bukan kebetulan tidak ada', () {
      expect(dirender.length, lessThan(web.length));
      // Kartu yang disembunyikan masih ADA di berkasnya — kalau tidak,
      // seseorang menghapusnya, dan menampilkannya kembali berarti
      // menulis ulang dari nol.
      expect(web, contains('Payroll yang menghitung sendiri'));
      expect(web, contains('Absensi wajah'));
      expect(web, contains('DISEMBUNYIKAN'));
    });
  });

  group('peran', () {
    test('tidak ada "chef" yang terbaca pembaca', () {
      // Nama kelas CSS dan komentarnya biarkan — yang dijaga teks dan
      // atribut yang sampai ke mata orang. Dulu ada empat: kartu
      // perannya, kartu akses peran, penanda adegan demo, dan satu
      // kalimat di bagian "Cara Kerja" yang paling mudah terlewat
      // karena ia huruf kecil di tengah paragraf.
      final tanpaGaya = dirender
          .replaceAll(RegExp(r'<style>.*?</style>', dotAll: true), '')
          .replaceAll(RegExp(r'<script>.*?</script>', dotAll: true), '')
          // Atribut class dan id memang bernama chef; itu tidak dibaca
          // siapa pun.
          .replaceAll(RegExp(r'class="[^"]*"'), '')
          .replaceAll(RegExp(r'id="[^"]*"'), '');
      expect(tanpaGaya.toLowerCase(), isNot(contains('chef')));
    });

    test('Chef sudah berganti nama jadi Waiters', () {
      // Di dalam aplikasi itulah sebutannya di setiap layar — yang
      // masih 'chef' cuma kunci peran di basis data, dan kunci itu
      // tidak pernah dibaca siapa pun.
      final peran =
          dirender.substring(dirender.indexOf('id="peran"'));
      final blok = peran.substring(0, peran.indexOf('<section id="cara">'));
      expect(blok, contains('>Waiters<'));
      expect(blok, isNot(contains('Chef')));
    });

    test('labelnya sama dengan yang dipakai aplikasi', () {
      // Dua sebutan untuk satu peran akan berpisah suatu saat, dan yang
      // menemukannya karyawan yang mencari "Chef" di layar yang
      // menyebutnya Waiters.
      final katalog =
          File('lib/utils/katalog_menu.dart').readAsStringSync();
      expect(katalog, contains("'chef': 'Waiters'"));
    });

    test('kartu peran HR ikut disembunyikan', () {
      // Tiga dari empat butirnya adalah dua fitur yang disembunyikan.
      // Ditinggalkan tampil, bagian peran memajang persis yang tidak
      // dipajang bagian fitur.
      expect(dirender, isNot(contains('Human Resource')));
      expect(web, contains('Human Resource'));
    });
  });
}
