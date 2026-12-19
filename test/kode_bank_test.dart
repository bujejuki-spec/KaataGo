// Kode bank.
//
// Yang dijaga: tidak ada kode yang dikarang, dan kode yang salah tidak
// menyelinap masuk lewat nama yang mirip.

import 'package:flutter_test/flutter_test.dart';
import 'package:pos_app/utils/daftar_bank.dart';

void main() {
  test('kode yang terkenal benar', () {
    expect(kodeBank('BCA'), '014');
    expect(kodeBank('Mandiri'), '008');
    expect(kodeBank('BRI'), '002');
    expect(kodeBank('BNI'), '009');
    expect(kodeBank('BSI'), '451');
    expect(kodeBank('Permata'), '013');
    expect(kodeBank('CIMB Niaga'), '022');
  });

  test('besar-kecil huruf diabaikan', () {
    expect(kodeBank('bca'), '014');
    expect(kodeBank('  Mandiri  '), '008');
  });

  test('yang belum terverifikasi kosong, bukan dikarang', () {
    // Kode bank yang dikarang mengirim uang ke tempat yang salah, dan
    // itu kesalahan yang tidak bisa ditarik kembali.
    for (final b in ['Citibank Indonesia', 'Kalsel', 'NTB Syariah']) {
      expect(kDaftarBank, contains(b));
      expect(kodeBank(b), isNull, reason: '$b tidak punya sumber.');
    }
  });

  test('bank yang tidak dikenal tidak dapat kode', () {
    expect(kodeBank('Bank Yang Tidak Ada'), isNull);
    expect(kodeBank(null), isNull);
    expect(kodeBank(''), isNull);
  });

  test('tiap kode tiga digit, dan tidak ada yang kembar', () {
    for (final e in kKodeBank.entries) {
      expect(e.value, matches(RegExp(r'^\d{3}$')), reason: e.key);
    }
    final kode = kKodeBank.values.toList();
    expect(kode.toSet().length, kode.length,
        reason: 'Ada dua bank dengan kode sama — salah satunya salah.');
  });

  test('tiap kode milik bank yang ada di daftar', () {
    for (final nama in kKodeBank.keys) {
      expect(kDaftarBank, contains(nama),
          reason: '$nama punya kode tapi tidak ada di daftar.');
    }
  });

  test('daftarnya urut A–Z', () {
    final urut = [...kDaftarBank]
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    expect(kDaftarBank, urut);
  });

  test('e-wallet tidak ada di daftar bank', () {
    for (final e in ['GoPay', 'OVO', 'DANA', 'ShopeePay', 'LinkAja']) {
      expect(kDaftarBank, isNot(contains(e)));
    }
  });

  test('nama yang sudah berganti tidak tertinggal', () {
    // Menurut daftar peserta SKNBI Bank Indonesia.
    expect(kDaftarBank, isNot(contains('BTPN')),
        reason: 'BTPN sudah menjadi Bank SMBC Indonesia.');
    expect(kDaftarBank, contains('SMBC'));
    expect(kDaftarBank, isNot(contains('Riau Kepri')),
        reason: 'Sudah menjadi Riau Kepri Syariah.');
    expect(kDaftarBank, isNot(contains('Commonwealth')),
        reason: 'Sudah dilebur ke OCBC.');
  });
}
