import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// `alter publication ... add table` gagal kalau tabelnya sudah
/// terdaftar, dan galatnya menghentikan sisa bagiannya.
///
/// Menjalankan ulang JALANKAN-INI.sql adalah hal biasa — dan seluruh
/// gagasan berkas itu bersandar pada aman-diulang.
void main() {
  test('setiap pendaftaran realtime dibungkus penangkap galat', () {
    final telanjang = <String>[];

    for (final f in Directory('supabase').listSync()) {
      if (f is! File || !f.path.endsWith('.sql')) continue;
      if (f.path.endsWith('JALANKAN-INI.sql')) continue;

      final isi = f.readAsStringSync();
      for (final baris in isi.split('\n')) {
        if (!baris.contains('alter publication')) continue;
        // Komentar dilewati.
        //
        // Penjaga ini memeriksa PERINTAH, dan komentar yang menjelaskan
        // kenapa perintahnya harus dibungkus adalah justru komentar yang
        // paling mungkin menyebut `alter publication` di rata kiri.
        // Tanpa baris ini, berkas yang mendokumentasikan aturannya
        // dengan benar dilaporkan sebagai pelanggarnya.
        if (baris.trimLeft().startsWith('--')) continue;
        // Yang dibungkus DO ditulis menjorok; yang telanjang rata kiri.
        if (!baris.startsWith('  ')) {
          telanjang.add('${f.path}: ${baris.trim()}');
        }
      }
    }

    expect(telanjang, isEmpty,
        reason: 'galat "already member of publication" menghentikan '
            'sisa bagiannya');
  });

  test('penjaganya memang menemukan perintahnya', () {
    // Anti-kosong. Dengan komentar dilewati, penjaga yang salah pangkas
    // bisa melewatkan SEMUA baris dan tetap lulus — yaitu lulus karena
    // tidak memeriksa apa pun.
    var perintah = 0;
    for (final f in Directory('supabase').listSync()) {
      if (f is! File || !f.path.endsWith('.sql')) continue;
      for (final baris in f.readAsStringSync().split('\n')) {
        if (baris.contains('alter publication') &&
            !baris.trimLeft().startsWith('--')) {
          perintah++;
        }
      }
    }
    expect(perintah, greaterThan(0),
        reason: 'Tidak ada satu pun perintah alter publication yang '
            'terlihat — penjaganya sudah tidak menjaga apa pun.');
  });

  test('yang dipakai menangkap duplicate_object', () {
    final display = File('supabase/customer_display.sql').readAsStringSync();
    expect(display, contains('exception when duplicate_object then null;'));
  });
}
