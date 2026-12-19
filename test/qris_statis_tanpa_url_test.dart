// Syarat menyalakan QRIS Statis.
//
// Yang dijaga: syaratnya bisa dipenuhi oleh cara penyimpanan yang
// dipakai sekarang.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final sql = File('supabase/qris_statis_tanpa_url.sql').readAsStringSync();
  final kode =
      sql.split('\n').where((b) => !b.trimLeft().startsWith('--')).join('\n');

  test('base64 diterima sebagai bukti ada QR', () {
    // Gambarnya pindah dari Storage ke base64, jadi `qris_static_url`
    // SELALU null. Aturan yang cuma menerima url membuat saklarnya
    // tidak pernah bisa menyala — dan QR yang baru diunggah terlihat
    // lenyap, padahal gambarnya tersimpan dengan selamat.
    expect(kode, contains('qris_static_base64 is not null'));
    expect(kode, contains('qris_static_url is not null'));
  });

  test('metode tetap tidak boleh menyala tanpa QR sama sekali', () {
    // Maksud aturan lamanya benar dan dipertahankan: pelanggan yang
    // memilih metode tanpa gambar berdiri memandangi layar kosong.
    expect(kode, contains('not allow_qris_static'));
  });

  test('aturan lamanya dibuang lebih dulu', () {
    // Tanpa drop, `add constraint` dengan nama yang sama galat dan
    // seluruh berkasnya berhenti di situ.
    final iDrop = kode.indexOf('drop constraint');
    final iAdd = kode.indexOf('add constraint');
    expect(iDrop, isNonNegative);
    expect(iAdd, greaterThan(iDrop));
    expect(kode, contains('if exists'));
  });

  test('aplikasi masih menulis salinan base64 ke settings', () {
    // Aturan itu hanya bisa dipenuhi selama salinannya ada: CHECK tidak
    // bisa melihat tabel `qris_statis_foto`. Kalau salinan ini
    // dihentikan, constraint-nya harus ikut dibuang.
    final repo = File('lib/db/metode_bayar_repository.dart').readAsStringSync();
    expect(repo, contains("'settings'"));
    final model = File('lib/models/metode_bayar.dart').readAsStringSync();
    expect(model, contains("'qris_static_base64': qrisStatisBase64"),
        reason: 'Salinannya berhenti ditulis — buang constraint-nya.');
  });
}
