import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Total Saldo menjawab satu pertanyaan utuh: "uangnya sekarang berapa,
/// dan kenapa segitu?"
///
/// Angka saldo sendirian menjawab separuhnya saja. Separuh kedua —
/// transaksi yang memasukkan uang dan pengeluaran yang mengeluarkannya
/// — selama ini tersebar di menu lain yang harus dibuka satu per satu
/// lalu dicocokkan sendiri di kepala.
void main() {
  final layar = File('lib/screens/total_saldo_screen.dart').readAsStringSync();

  test('menampilkan saldo cash dan non-cash, berikut totalnya', () {
    expect(layar, contains("judul: 'Saldo Cash'"));
    expect(layar, contains("judul: 'Saldo Non-Cash'"));
    expect(layar, contains('rp.format(_saldo.cash + _saldo.nonCash)'));
  });

  test('saldonya dari uang merchant seluruhnya, bukan saldo perusahaan', () {
    // Rumusnya sendiri tinggal di saldoMerchant() — dijaga terpisah di
    // saldo_merchant_satu_sumber_test.dart. Yang diperiksa di sini:
    // layar ini memanggilnya, dan tidak menghitung versinya sendiri.
    expect(layar, isNot(contains('CompanyBalanceRepository')));
    expect(layar, contains('await saldoMerchant(restoId)'));
  });

  test('cuma angka saldonya, tanpa daftar transaksi dan pengeluaran', () {
    // Riwayatnya punya layarnya sendiri: Riwayat Pesanan untuk
    // transaksi, Pengeluaran untuk pengeluaran — keduanya dengan
    // saringan periode yang layar ini tidak punya. Menyalin potongannya
    // ke sini berarti dua daftar yang menjawab hal sama dengan aturan
    // berbeda.
    expect(layar, isNot(contains('DaftarRiwayatPesanan(')));
    expect(layar, isNot(contains('_Tab')));
    expect(layar, isNot(contains('SegmentedButton')));
  });

  test('tanpa saringan tanggal, dan tidak menarik seluruh riwayat', () {
    // Saringan hariannya dibuang: angkanya keseluruhan, dan itu yang
    // menjelaskan saldonya. Yang hendak melihat satu hari membuka
    // Riwayat Pesanan.
    expect(layar, isNot(contains('showDatePicker')));
    expect(layar, isNot(contains('padaTanggal(')));
    // Daftarnya tetap dibatasi: "seluruh transaksi" pada merchant yang
    // sudah setahun berjalan berarti puluhan ribu baris ditarik ke HP.
    expect(layar, isNot(contains('OrderRepository')));
  });

  test('pengeluaran tetap ikut mengurangi saldonya', () {
    // Daftarnya memang tidak ditampilkan lagi di sini, tapi angkanya
    // harus tetap terpotong — saldo yang mengabaikan pengeluaran naik
    // terus seolah tidak ada yang dibelanjakan.
    final helper = File('lib/utils/saldo_merchant.dart').readAsStringSync();
    expect(helper, contains('ExpenseRepository().getForResto'));
    expect(helper, contains('keluar: keluarTunai + keluarNonTunai'));
  });

  test('uang masuk dipecah menurut cara bayarnya', () {
    // Tunai masuk ke laci; QRIS dan transfer mendarat di rekening. Satu
    // angka gabungan menyembunyikan beda itu — dan beda itulah yang
    // dicari orang saat lacinya tidak cocok.
    expect(layar, contains('_saldo.perMetode'));
    final helper = File('lib/utils/saldo_merchant.dart').readAsStringSync();
    expect(helper, contains('labelMetodeDari(p.kunci)'));
    expect(helper, contains('perMetode: rekap'));
  });

  test('menunya terdaftar di beranda owner dan punya destination', () {
    final hub = File('lib/screens/owner_home_screen.dart').readAsStringSync();
    expect(hub, contains("title: 'Total Saldo'"));
    expect(hub, contains('destination: () => const TotalSaldoScreen()'));
  });
}
