// QRIS Dinamis: bawaannya mati.
//
// Tiga tempat memutuskan nilai bawaannya. Kalau cuma satu yang diubah,
// dua lainnya akan menyalakannya lagi.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pos_app/models/metode_bayar.dart';

void main() {
  test('konstruktor: mati', () {
    const m = MetodeBayarMerchant();
    expect(m.qrisDinamis, isFalse);
    // Yang lain tidak ikut berubah.
    expect(m.tunai, isTrue);
    expect(m.transfer, isTrue);
    expect(m.qrisStatis, isFalse);
  });

  test('baris tanpa kolomnya: mati', () {
    // Baris lama yang tidak punya kolom `allow_qris` sama sekali.
    final m = MetodeBayarMerchant.fromMap(const {});
    expect(m.qrisDinamis, isFalse);
    // Tunai dan transfer tetap dianggap menyala: merchant yang sudah
    // berjualan tidak boleh kehilangan metode bayarnya hanya karena
    // aplikasinya diperbarui.
    expect(m.tunai, isTrue);
    expect(m.transfer, isTrue);
  });

  test('yang sudah menyala tetap menyala', () {
    final m = MetodeBayarMerchant.fromMap(const {'allow_qris': true});
    expect(m.qrisDinamis, isTrue);
  });

  test('kolomnya ikut diubah, dan baris lama tidak disentuh', () {
    final sql =
        File('supabase/qris_dinamis_mati_bawaan.sql').readAsStringSync();
    final kode =
        sql.split('\n').where((b) => !b.trimLeft().startsWith('--')).join('\n');
    expect(kode, contains('allow_qris set default false'));
    // Tanpa ini, merchant yang memang sudah memakainya kehilangan
    // metode bayarnya karena perubahan bawaan.
    expect(kode, isNot(contains('update settings')));
  });
}
