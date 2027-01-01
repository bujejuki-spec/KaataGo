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

  group('daftarnya menjelaskan dirinya sendiri', () {
    // Jumlah daftar ini sama dengan MASUK, bukan dengan Total Saldo —
    // 3.056.913 + 2.103.000 + 290.500 = 5.450.413, sementara saldonya
    // 4.953.913. Berdiri di bawah kartu saldo tanpa mengatakan itu, ia
    // terbaca sebagai pecahan saldo, angkanya tidak berjumlah ke mana
    // pun yang terlihat, dan yang membacanya menyangka salah satunya
    // rusak.
    test('dikatakan ini rincian Masuk, bukan rincian saldo', () {
      expect(layar, contains('Uang masuk menurut cara bayar'));
      expect(layar, contains('jumlahnya sama dengan '));
      expect(layar, contains("'Masuk di atas.'"));
    });

    test('jumlahnya ikut ditulis, bukan disuruh dijumlahkan sendiri', () {
      expect(layar, contains("Text('Jumlah uang masuk'"));
      expect(layar, contains('rp.format(_saldo.masuk)'));
    });

    test('selisih Masuk ke Total dieja, bukan dibiarkan jadi teka-teki', () {
      // Yang mencari selisihnya tanpa penjelasan akan mengira uangnya
      // hilang, bukan terbelanja.
      expect(layar, contains('− Keluar '));
      expect(layar, contains('_saldo.cash + _saldo.nonCash'));
      expect(layar, contains('Transfer Saldo Cash memindahkan uang antara'));
    });

    test('dikelompokkan menurut kantong yang menampungnya', () {
      expect(layar, contains('Masuk ke laci — Saldo Cash'));
      expect(layar, contains('Masuk ke rekening — Saldo Non-Cash'));
      // Tunai dikenali dari daftar metode, bukan dari teks yang
      // ditulis ulang di sini — label yang diganti di satu tempat akan
      // membuat perbandingan teks diam-diam meleset, dan uang QRIS
      // akan terhitung masuk laci.
      expect(layar, contains('MetodeBayar.tunai.label'));
    });

    test('judul grupnya menyebut "masuk ke", bukan menjanjikan saldo', () {
      // QRIS Statis + Transfer TIDAK sama dengan Saldo Non-Cash:
      // pengeluaran bank dan Transfer Saldo Cash menggesernya. Judul
      // yang menjanjikan saldo membuat selisih itu terbaca sebagai
      // uang yang hilang.
      expect(layar, contains('Masuk ke laci'));
      expect(layar, contains('Masuk ke rekening'));
      // Kalau judulnya menyebut saldo begitu saja, selisih antara
      // sub-jumlah dan kartu saldo terbaca sebagai uang yang hilang.
      expect(layar, isNot(contains("Text('Saldo Non-Cash'")));
    });

    test('uang keluar ikut dipecah per kantong', () {
      // Satu angka gabungan tidak menjelaskan kantong mana yang
      // turun — dan itu pertanyaan pertama orang yang lacinya tidak
      // cocok.
      final helper = File('lib/utils/saldo_merchant.dart').readAsStringSync();
      expect(helper, contains('keluarCash: keluarTunai'));
      expect(helper, contains('keluarNonCash: keluarNonTunai'));
      expect(layar, contains('Uang keluar menurut kantong'));
      expect(layar, contains('_saldo.keluarCash'));
      expect(layar, contains('_saldo.keluarNonCash'));
      expect(layar, contains('Mengurangi \$kantong'));
    });

    test('sumber dananya yang menentukan, bukan jenis belanjanya', () {
      // Petty cash ikut laci: uangnya memang diambil dari sana.
      final helper = File('lib/utils/saldo_merchant.dart').readAsStringSync();
      expect(helper, contains("e.fundSource == 'bank'"));
    });

    test('kartu keluar tidak muncul saat belum ada pengeluaran', () {
      expect(layar, contains('if (_saldo.keluar > 0)'));
    });

    test('grup kosong tidak dibuat', () {
      // "Masuk ke rekening: Rp 0" terbaca seperti uangnya tidak sampai.
      expect(layar, contains('if (tunai.isNotEmpty)'));
      expect(layar, contains('if (nonTunai.isNotEmpty)'));
    });

    test('sub-jumlah hanya saat grupnya lebih dari satu baris', () {
      // Grup berisi satu baris sudah menyebut angkanya sendiri.
      expect(layar, contains('if (baris.length > 1)'));
    });
  });

  test('menunya terdaftar di beranda owner dan punya destination', () {
    final hub = File('lib/screens/owner_home_screen.dart').readAsStringSync();
    expect(hub, contains("title: 'Total Saldo'"));
    expect(hub, contains('destination: () => const TotalSaldoScreen()'));
  });
}
