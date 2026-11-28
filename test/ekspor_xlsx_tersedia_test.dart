import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Tiap laporan berisi TABEL yang bisa diekspor harus menawarkan .xlsx,
/// bukan PDF saja.
///
/// PDF bagus untuk dibaca dan diarsipkan; ia buruk untuk dipakai. Yang
/// meminta berkas biasanya hendak menjumlahkan, menyaring, atau
/// menggabungkannya dengan data lain — dan satu-satunya cara
/// melakukannya dari PDF adalah mengetik ulang.
void main() {
  /// Laporan bertabel. Slip gaji, struk, dan QR meja tidak termasuk:
  /// ketiganya dokumen untuk dicetak, bukan tabel untuk diolah.
  const laporan = [
    'finance_report_screen',
    'finance_journal_screen',
    'payroll_screen',
    'absensi_report_screen',
    // Laporan Penjualan belum punya versi PDF-nya — tombolnya memang
    // hanya menawarkan XLSX. Yang dijaga di sini bukan "punya dua
    // format", melainkan "angkanya bisa dibawa keluar tanpa diketik
    // ulang".
    'merchant_report_screen',
  ];

  test('semuanya bisa diekspor ke xlsx', () {
    for (final f in laporan) {
      final isi = File('lib/screens/$f.dart').readAsStringSync();
      expect(isi, contains('mimeXlsx'), reason: f);
      expect(isi, contains(".xlsx'"), reason: f);
    }
  });

  test('Laporan Penjualan mengekspor seluruh bagiannya, bukan ringkasan saja',
      () {
    // Empat tabel di layarnya menjawab empat pertanyaan berbeda.
    // Mengekspor ringkasannya saja berarti yang tiga lagi tetap harus
    // diketik ulang.
    final isi =
        File('lib/screens/merchant_report_screen.dart').readAsStringSync();
    for (final lembar in [
      "nama: 'Ringkasan'",
      "nama: 'Menu Terlaris'",
      "nama: 'Menu Tidak Laku'",
      "nama: 'Jam Ramai'",
      "nama: 'Tren'",
    ]) {
      expect(isi, contains(lembar), reason: lembar);
    }
  });

  test('angkanya ditulis sebagai angka, bukan teks ber-Rp', () {
    // Kolom berisi teks "Rp 23.310" tidak bisa dijumlah di Excel, dan
    // segitiga hijau yang muncul membuat orang mengira datanya rusak.
    for (final f in ['finance_report_screen', 'finance_journal_screen']) {
      final isi = File('lib/screens/$f.dart').readAsStringSync();
      final mulai = isi.indexOf('_exportXlsx');
      expect(mulai, greaterThan(0), reason: f);
      final blok = isi.substring(mulai, isi.indexOf('susunXlsx', mulai));
      expect(blok, contains('SelXlsx.angka('), reason: f);
      expect(blok, isNot(contains('currency.format')), reason: f);
    }
  });

  test('menunya satu, dipakai bersama', () {
    // Menu yang disalin ke tiap layar akan berbeda suatu saat: satu
    // layar mendapat pilihan baru dan yang lain tidak.
    final tombol = File('lib/widgets/tombol_ekspor.dart').readAsStringSync();
    expect(tombol, contains("value: 'xlsx'"));
    expect(tombol, contains("value: 'pdf'"));
    for (final f in ['finance_report_screen', 'finance_journal_screen']) {
      final isi = File('lib/screens/$f.dart').readAsStringSync();
      expect(isi, contains('TombolEkspor('), reason: f);
    }
  });
}
