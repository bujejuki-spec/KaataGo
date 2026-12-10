import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Tautan unduh di landing page tidak boleh bisa basi.
///
/// ── Yang terjadi ────────────────────────────────────────────────────
///
/// Orang membuka landing page di HP, menekan Unduh, dan mendapat
/// halaman 404 GitHub.
///
/// Sebabnya dua hal yang masing-masing tidak terlihat salah:
///
///   release.sh menulis tautan bernomor versi ke halamannya —
///   .../releases/download/v3.24.6/KaataGo-3.24.6.apk — supaya berkas
///   yang mendarat di HP orang bisa dibedakan.
///
///   Rilis lama dihapus dari waktu ke waktu. v3.24.6 memang sudah
///   tidak ada.
///
/// Yang menyatukannya: halaman yang sudah tersimpan di cache HP orang
/// TIDAK ikut diperbarui saat halaman barunya terbit. Jadi yang
/// membuka halamannya minggu lalu memegang tautan ke rilis yang sudah
/// lenyap, dan tidak ada apa pun di layarnya yang memberi tahu bahwa
/// halamannya basi. Yang dia tahu: aplikasinya tidak bisa diunduh.
///
/// releases/latest/download/KaataGo.apk selalu menunjuk rilis terbaru
/// — apa pun isi cache-nya, berapa pun rilis lama yang sudah dihapus.
///
/// ── Catatan yang menjanjikan hal yang tidak dilakukan kodenya ───────
///
/// Pesan commit yang ditulis release.sh sendiri sudah berbunyi "link
/// unduh di halaman ini menunjuk ke releases/latest/download sehingga
/// tidak perlu ikut berubah" — selama berbulan-bulan, sementara
/// kodenya menulis URL bernomor versi.
///
/// Catatan yang menjanjikan sesuatu yang tidak dikerjakan kodenya
/// lebih berbahaya daripada tidak ada catatan sama sekali: ia membuat
/// orang berhenti memeriksa.
void main() {
  final skrip = File('scripts/release.sh').readAsStringSync();

  test('tautan yang ditulis ke halaman tanpa nomor versi', () {
    expect(skrip, contains('releases/latest/download/KaataGo.apk'),
        reason: 'release.sh tidak lagi menulis tautan yang kebal '
            'terhadap rilis yang dihapus dan halaman yang ter-cache');
  });

  test('tidak ada lagi tautan bernomor versi yang ditulis ke halaman', () {
    // Baris komentar dibuang: catatan yang MENJELASKAN kesalahan lama
    // justru harus boleh menuliskan bentuk URL-nya.
    final kode = skrip
        .split('\n')
        .where((l) => !l.trimLeft().startsWith('#'))
        .join('\n');

    expect(kode, isNot(contains(r'releases/download/{tag}')),
        reason: 'tautan bernomor versi ditulis lagi ke halaman. Ia '
            'mati begitu rilisnya dihapus, dan yang menemukannya '
            'adalah orang yang halamannya masih ter-cache');
  });

  test('aset bernama tetap masih ikut diunggah', () {
    // Tautan tanpa nomor versi BERGANTUNG pada adanya aset bernama
    // KaataGo.apk di tiap rilis. Berhenti mengunggahnya membuat
    // tautannya mati untuk semua orang sekaligus — kegagalan yang
    // jauh lebih besar daripada yang baru saja diperbaiki.
    expect(skrip, contains('KaataGo.apk'),
        reason: 'aset bernama tetap tidak diunggah lagi, padahal '
            'seluruh tautan unduh menunjuk ke namanya');
  });

  test('versinya tetap tampil di halaman', () {
    // Yang hilang cuma nomor di nama berkasnya. Halamannya tetap
    // harus mengatakan versi berapa yang akan diunduh.
    expect(skrip, contains('<code id="app-version">'));
    expect(skrip, contains('<span id="app-size">'));
  });
}
