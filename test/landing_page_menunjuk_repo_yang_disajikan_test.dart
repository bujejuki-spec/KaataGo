import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// release.sh harus memperbarui halaman yang BENAR-BENAR disajikan.
///
/// ── Kegagalan yang melapor sukses ───────────────────────────────────
///
/// Selama empat rilis, release.sh memperbarui repo KaataGo-LandingPage
/// — rapi, selalu terbaru, dan tidak pernah dibuka satu pun
/// pengunjung. Yang disajikan adalah bujejuki-spec.github.io, folder
/// landing-page/, dan halaman itu tertinggal di 3.24.0 dengan tombol
/// unduh yang menunjuk rilis yang sudah dihapus.
///
/// Tidak ada yang gagal saat itu terjadi. Skripnya melapor berhasil,
/// commit-nya terbit, halamannya memang berubah — cuma bukan halaman
/// yang dibuka orang. Kegagalan yang melapor sukses adalah kegagalan
/// yang bertahan paling lama: tidak ada galat untuk dicari, dan
/// satu-satunya cara menemukannya adalah membuka situsnya sendiri
/// lalu menyadari angkanya salah.
///
/// Yang menemukannya akhirnya adalah orang yang menekan Unduh dan
/// mendapat 404.
void main() {
  final skrip = File('scripts/release.sh').readAsStringSync();

  test('menunjuk repo yang disajikan, bukan yang rapi', () {
    expect(skrip, contains('KaataGo Landing'),
        reason: 'release.sh tidak lagi menunjuk repo yang disajikan '
            'ke pengunjung');
    expect(skrip, contains(r'WEB_PAGE="$WEB_DIR/landing-page"'),
        reason: 'halamannya ada di folder landing-page/, bukan di '
            'akar repo — akar repo itu berisi build konsol Flutter');
  });

  test('halamannya yang diperbarui, bukan akar repo', () {
    for (final jejak in const [
      r'"$WEB_PAGE/index.html"',
      r'"$WEB_PAGE/downloads.json"',
    ]) {
      expect(skrip, contains(jejak),
          reason: '$jejak tidak lagi ditulis ke folder halamannya');
    }
  });

  test('commit rilis tidak menyeret build konsol', () {
    // Akar repo yang disajikan berisi build konsol Flutter yang
    // diterbitkan alur lain. `git add -A` tanpa pembatas akan
    // memasukkannya ke commit rilis tanpa ada yang memintanya — dan
    // menerbitkan konsol yang mungkin setengah jadi.
    expect(skrip, contains('add -A landing-page'),
        reason: 'commit rilis menambahkan seluruh isi repo');
    expect(skrip, contains('diff --quiet -- landing-page'),
        reason: 'perubahan di luar halaman ikut dihitung sebagai '
            '"ada yang perlu di-commit"');
  });

  test('prasyaratnya diperiksa sebelum build, bukan sesudah', () {
    // Build APK makan beberapa menit. Gagal karena folder yang salah
    // SESUDAH itu berarti menunggu sia-sia, dan yang menunggu akan
    // tergoda menjalankan ulang tanpa membaca pesannya.
    final cekFolder = skrip.indexOf(r'[[ -d "$WEB_PAGE" ]]');
    final build = skrip.indexOf('flutter build');
    expect(cekFolder, isNot(-1));
    expect(build, isNot(-1));
    expect(cekFolder, lessThan(build),
        reason: 'folder halamannya baru diperiksa setelah APK dibuild');
  });
}
