// Gerbang tulis `products` dan `orders`.
//
// Yang dijaga: kunci paket tidak kembali ke gerbang itu.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final sql = File('supabase/buang_kunci_paket.sql').readAsStringSync();
  final kode =
      sql.split('\n').where((b) => !b.trimLeft().startsWith('--')).join('\n');

  test('penguncinya cuma menimbang tagihan', () {
    expect(kode, contains('is_resto_billing_locked'));
    expect(kode, contains('resto_billing_state'));
  });

  test('tidak lagi menimbang paket', () {
    // `terkunci_paket` berbunyi `not (sedang percobaan or punya paket
    // aktif)`. Sejak paket dibuang, `paket` selalu null dan tidak ada
    // merchant yang punya trial — jadi kuncinya menyala untuk SETIAP
    // merchant, selamanya, dan tidak ada satu pun pesanan yang bisa
    // masuk.
    expect(kode, isNot(contains('keadaan_langganan')));
    expect(kode, isNot(contains('terkunci_paket')));
  });

  test('super admin tetap kebal', () {
    expect(kode, contains('is_super_admin()'));
  });

  test('aplikasi tidak mengunci sendiri dari sisi UI', () {
    // Memperbaiki basis data tidak ada gunanya kalau layarnya masih
    // menimbang nilai yang sama sebelum mengirim apa pun.
    for (final dir in ['lib', 'supabase/functions']) {
      final berkas = Directory(dir)
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.dart') || f.path.endsWith('.ts'));
      for (final f in berkas) {
        expect(f.readAsStringSync(), isNot(contains('terkunci_paket')),
            reason: f.path);
      }
    }
  });
}
