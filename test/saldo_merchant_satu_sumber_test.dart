import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Saldo merchant dihitung di SATU tempat.
///
/// Total Saldo menampilkannya, dan Pengeluaran memakainya sebagai
/// batas: nominal yang boleh dibelanjakan. Dua perhitungan terpisah
/// akan berpisah suatu saat, dan bedanya tidak berbunyi — yang terlihat
/// cuma formulir yang menolak angka yang baru saja terbaca cukup di
/// layar sebelah.
void main() {
  final helper = File('lib/utils/saldo_merchant.dart').readAsStringSync();

  test('rumusnya tinggal di satu berkas', () {
    expect(helper, contains("dimensi: 'payment_method'"));
    expect(helper, contains("e.fundSource == 'bank'"));
    expect(helper, contains('cash: masukTunai - keluarTunai'));
    expect(helper, contains('nonCash: masukNonTunai - keluarNonTunai'));
  });

  test('kedua layar memanggilnya, bukan menghitung sendiri', () {
    for (final f in ['total_saldo_screen', 'pengeluaran_screen']) {
      final isi = File('lib/screens/$f.dart').readAsStringSync();
      expect(isi, contains('await saldoMerchant(restoId)'), reason: f);
      // Dan tidak ada sisa perhitungan kedua.
      expect(isi, isNot(contains('masukTunai')), reason: f);
      expect(isi, isNot(contains("dimensi: 'payment_method'")), reason: f);
    }
  });

  test('tidak ada lagi yang membaca saldo perusahaan', () {
    // Saldo Perusahaan dimatikan; membacanya berarti menampilkan angka
    // dari kantong yang sudah tidak dipakai.
    for (final f in ['total_saldo_screen', 'pengeluaran_screen']) {
      final isi = File('lib/screens/$f.dart').readAsStringSync();
      expect(isi, isNot(contains('CompanyBalanceRepository')), reason: f);
    }
  });
}
