import '../db/cash_transfer_repository.dart';
import '../db/expense_repository.dart';
import '../db/merchant_report_repository.dart';
import '../models/metode_bayar.dart';
import '../widgets/daftar_riwayat_pesanan.dart' show labelMetodeDari;

/// Sebelum merchant mana pun ada.
///
/// Dipakai sebagai batas bawah "seluruh riwayat": RPC-nya menuntut
/// rentang, dan tanggal berdirinya aplikasi lebih jujur daripada angka
/// ajaib.
final _awalSegalanya = DateTime(2020);

/// Uang merchant: dua kantong, berikut yang membentuknya.
///
/// [masuk] dan [keluar] ikut dibawa supaya layar tidak perlu
/// menjumlahkannya sendiri hanya untuk menjelaskan angkanya —
/// penjumlahan kedua yang berdiri sendiri akan berpisah dari yang
/// pertama. [perMetode] memecah pemasukannya menurut cara bayar, yang
/// justru dicari orang saat laci kasirnya tidak cocok.
typedef SaldoMerchant = ({
  int cash,
  int nonCash,
  int masuk,
  int keluar,

  /// Pengeluaran yang diambil dari laci, dan yang ditransfer dari
  /// rekening. Dipecah karena keduanya menyusutkan kantong yang
  /// berbeda, dan satu angka gabungan tidak menjelaskan kantong mana
  /// yang turun.
  int keluarCash,
  int keluarNonCash,
  Map<String, int> perMetode,
});

/// Saldo merchant seluruhnya — satu perhitungan, dipakai bersama.
///
/// ── Kenapa di sini, bukan di tiap layar ──────────────────────────────
///
/// Total Saldo dan Pengeluaran menampilkan angka yang sama, dan
/// Pengeluaran memakainya sebagai BATAS: nominal yang boleh
/// dibelanjakan. Dua perhitungan terpisah akan berpisah suatu saat, dan
/// bedanya tidak berbunyi — yang terlihat cuma formulir yang menolak
/// angka yang baru saja terbaca cukup di layar sebelah.
///
/// ── Dari mana angkanya ───────────────────────────────────────────────
///
/// Dari uang merchant SELURUHNYA, bukan dari saldo perusahaan. Saldo
/// Perusahaan dan Saldo & Pengeluaran dimatikan: keduanya memotong uang
/// yang sama jadi beberapa kantong yang harus dicocokkan sendiri.
///
/// * tunai     = omzet tunai − pengeluaran petty cash & cash
/// * non-tunai = omzet QRIS + transfer − pengeluaran bank
///
/// Petty cash ikut tunai: uangnya memang diambil dari laci. Tanpa itu,
/// belanja harian merchant tidak pernah mengurangi angka mana pun dan
/// saldonya terus naik seolah tidak ada yang dibelanjakan.
///
/// Transfer Saldo Cash memindahkan uang antar kedua kantong: ia bukan
/// pemasukan dan bukan pengeluaran — jumlah uang merchant tidak berubah
/// sepeser pun, cuma tempatnya. Mencatatnya sebagai pengeluaran akan
/// menurunkan total saldo untuk uang yang masih utuh.
///
/// Omzetnya dijumlahkan SERVER lewat report_sales_breakdown, bukan
/// dengan menarik seluruh pesanan ke HP: merchant yang sudah setahun
/// berjalan punya puluhan ribu baris.
Future<SaldoMerchant> saldoMerchant(String restoId) async {
  final perMetode = await MerchantReportRepository().pembagian(
    restoId,
    _awalSegalanya,
    DateTime.now(),
    dimensi: 'payment_method',
  );

  var masukTunai = 0;
  var masukNonTunai = 0;
  final rekap = <String, int>{};
  for (final p in perMetode) {
    // Yang belum dibayar tidak sampai ke sini: RPC-nya sudah menyaring
    // `payment_status = 'paid'`. Pesanan lunas yang metodenya kosong
    // datang sebagai 'lainnya'.
    final label = labelMetodeDari(p.kunci);
    rekap[label] = (rekap[label] ?? 0) + p.omzet;

    // HANYA 'cash' yang tunai. Yang tidak dikenal masuk non-tunai,
    // bukan tunai — dan itu disengaja.
    //
    // Saldo tunai dipakai Pengeluaran sebagai BATAS belanja. Metode
    // yang salah digolongkan tunai mengizinkan merchant membelanjakan
    // uang yang tidak ada di lacinya, dan baru ketahuan waktu lacinya
    // dihitung. Salah ke arah sebaliknya cuma membuat batasnya terlalu
    // ketat — yang berbunyi di layar, bukan di uang.
    if (MetodeBayar.dariKode(p.kunci) == MetodeBayar.tunai) {
      masukTunai += p.omzet;
    } else {
      masukNonTunai += p.omzet;
    }
  }

  final biaya = await ExpenseRepository().getForResto(restoId);
  var keluarTunai = 0;
  var keluarNonTunai = 0;
  for (final e in biaya) {
    if (e.fundSource == 'bank') {
      keluarNonTunai += e.amount;
    } else {
      keluarTunai += e.amount;
    }
  }

  // Perpindahan tunai → rekening. Dikurangkan dari satu kantong dan
  // ditambahkan ke kantong lain, jadi totalnya tetap.
  var dipindah = 0;
  try {
    for (final t in await CashTransferRepository().untukResto(restoId)) {
      dipindah += t.amount;
    }
  } catch (_) {
    // Tabelnya belum dipasang di proyek ini: saldonya tetap terbaca,
    // cuma belum mengenal perpindahan. Lebih baik daripada layar yang
    // gagal seluruhnya karena satu fitur belum dijalankan SQL-nya.
  }

  return (
    cash: masukTunai - keluarTunai - dipindah,
    nonCash: masukNonTunai - keluarNonTunai + dipindah,
    masuk: masukTunai + masukNonTunai,
    keluar: keluarTunai + keluarNonTunai,
    keluarCash: keluarTunai,
    keluarNonCash: keluarNonTunai,
    perMetode: rekap,
  );
}
