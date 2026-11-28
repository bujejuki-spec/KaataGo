import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pos_app/utils/periode_laporan.dart';

/// Laporan berhenti di KEMARIN.
///
/// Jurnalnya masuk memakai tanggal sistem H-1, jadi hari berjalan belum
/// lengkap. Laporan yang memuatnya memberi angka berbeda antara dua
/// kali cetak di hari yang sama — dan yang membaca selisihnya mengira
/// ada uang yang hilang.
void main() {
  test('batasnya kemarin, bukan hari ini', () {
    final batas = batasHariLaporan();
    final kini = DateTime.now();
    final hariIni = DateTime(kini.year, kini.month, kini.day);

    expect(batas.isBefore(hariIni), isTrue,
        reason: 'batas=$batas masih jatuh pada hari berjalan');
    // Dan bukan dipotong terlalu jauh: tepat satu hari ke belakang.
    final kemarin = hariIni.subtract(const Duration(days: 1));
    expect(batas.year, kemarin.year);
    expect(batas.month, kemarin.month);
    expect(batas.day, kemarin.day);
    // Sampai ujung harinya, supaya transaksi sore kemarin ikut.
    expect(batas.hour, 23);
    expect(batas.minute, 59);
  });

  test('pemilih periode memakai batas itu, bukan DateTime.now()', () {
    final isi = File('lib/utils/periode_laporan.dart').readAsStringSync();
    final picker = isi.substring(isi.indexOf('showDateRangePicker'));
    expect(picker, contains('lastDate: batasHariLaporan()'));
    expect(picker.substring(0, picker.indexOf('helpText')),
        isNot(contains('DateTime.now()')),
        reason: 'lastDate kembali ke hari berjalan');
  });

  test('layar laporan memulai dengan akhir di kemarin', () {
    for (final f in [
      'finance_report_screen',
      'finance_journal_screen',
      'pembayaran_kaatago_screen',
    ]) {
      final isi = File('lib/screens/$f.dart').readAsStringSync();
      expect(isi, contains('= batasHariLaporan();'), reason: f);
    }
  });
}
