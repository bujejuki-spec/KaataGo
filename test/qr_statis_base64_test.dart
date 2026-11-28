import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// `qris_static_url` tidak lagi berisi URL.
///
/// QR statis disimpan sebagai base64 — justru supaya CDN tidak terus
/// menyajikan QR lama sesudah merchant menggantinya, yang berarti
/// pelanggan membayar ke QR yang sudah tidak dipakai. Namanya saja yang
/// masih berbau URL.
///
/// Memberikan nilai itu ke `Image.network` berarti meminta gambar dari
/// alamat yang tidak ada, dan yang terlihat pelanggan "QR-nya gagal
/// dimuat" pada SETIAP transaksi QRIS statis.
void main() {
  test('tidak ada layar yang memuat QR statis lewat Image.network', () {
    final nakal = <String>[];
    for (final f in Directory('lib').listSync(recursive: true)) {
      if (f is! File || !f.path.endsWith('.dart')) continue;
      final isi = f.readAsStringSync();
      for (final m in RegExp(r'Image\.network\(\s*([^,)]+)').allMatches(isi)) {
        final arg = m.group(1)!;
        if (arg.contains('qrImageUrl') ||
            arg.contains('qrisStatisUrl') ||
            arg.contains('qris_static_url')) {
          nakal.add('${f.path}: $arg');
        }
      }
    }
    expect(nakal, isEmpty,
        reason: 'QR statis dimuat sebagai URL, padahal isinya base64: $nakal');
  });

  test('layar pelanggan memakai GambarTersimpan untuk QR statis', () {
    final isi =
        File('lib/screens/customer_display_screen.dart').readAsStringSync();
    expect(isi, contains('GambarTersimpan.dariRef('));
    // Dan QR-nya dibaca dari setelan merchant, bukan ikut dikirim di
    // tiap baris tampilan: base64-nya ratusan kilobita dan tidak pernah
    // berubah antar transaksi.
    expect(isi, contains('MetodeBayarRepository().baca('));
  });
}
