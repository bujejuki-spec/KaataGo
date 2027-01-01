import 'package:flutter/material.dart';
import '../widgets/tombol_menu_cangkang.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../models/metode_bayar.dart';
import '../utils/saldo_merchant.dart';
import '../providers/auth_provider.dart';
import '../theme.dart';
import '../utils/akses_menu.dart';
import '../utils/pesan_galat.dart';
import '../widgets/responsive.dart';

/// Total saldo merchant, berikut apa yang membentuknya hari itu.
///
/// ── Kenapa satu layar, bukan tiga ────────────────────────────────────
///
/// Pertanyaan yang dibawa orang ke sini selalu satu: "uangnya sekarang
/// berapa, dan kenapa segitu?" Angka saldo sendirian menjawab separuh
/// pertama saja — dan separuh kedua, selama ini, tersebar di menu lain
/// yang harus dibuka satu per satu lalu dicocokkan sendiri di kepala.
///
/// Jadi ketiganya berdiri di halaman yang sama: saldonya, transaksi
/// yang memasukkan uang, dan pengeluaran yang mengeluarkannya.
class TotalSaldoScreen extends StatefulWidget {
  const TotalSaldoScreen({super.key});

  @override
  State<TotalSaldoScreen> createState() => _TotalSaldoScreenState();
}

class _TotalSaldoScreenState extends State<TotalSaldoScreen> {
  bool _memuat = true;
  String? _galat;

  SaldoMerchant _saldo = (
    cash: 0,
    nonCash: 0,
    masuk: 0,
    keluar: 0,
    keluarCash: 0,
    keluarNonCash: 0,
    perMetode: const {}
  );

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _muat());
  }

  Future<void> _muat() async {
    final restoId = context.read<AuthProvider>().restoId;
    if (restoId == null) {
      setState(() => _memuat = false);
      return;
    }
    setState(() {
      _memuat = true;
      _galat = null;
    });
    try {
      // Satu perhitungan, dipakai bersama Pengeluaran — lihat
      // saldoMerchant().
      final saldo = await saldoMerchant(restoId);
      if (!mounted) return;

      setState(() {
        _saldo = saldo;
        _memuat = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _galat = pesanGalat(e);
        _memuat = false;
      });
    }
  }

  /// Uang masuk, dikelompokkan menurut kantong yang menampungnya.
  ///
  /// Tunai sendirian di satu grup, sisanya di grup non-tunai. Yang
  /// menentukan kodenya lewat [MetodeBayar], bukan teks labelnya:
  /// label yang diganti di satu tempat akan membuat perbandingan teks
  /// diam-diam meleset, dan uang QRIS akan terhitung masuk laci.
  ///
  /// Grup yang kosong tidak dibuat. Merchant yang belum pernah
  /// menerima transfer tidak perlu melihat baris nol — dan "Masuk ke
  /// rekening: Rp 0" terbaca seperti uangnya tidak sampai.
  List<({String judul, List<MapEntry<String, int>> baris})> get _kelompok {
    final tunai = <MapEntry<String, int>>[];
    final nonTunai = <MapEntry<String, int>>[];
    for (final e in _saldo.perMetode.entries) {
      (e.key == MetodeBayar.tunai.label ? tunai : nonTunai).add(e);
    }
    return [
      if (tunai.isNotEmpty) (judul: 'Masuk ke laci — Saldo Cash', baris: tunai),
      if (nonTunai.isNotEmpty)
        (judul: 'Masuk ke rekening — Saldo Non-Cash', baris: nonTunai),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final rp =
        NumberFormat.currency(locale: 'id_ID', symbol: 'Rp ', decimalDigits: 0);
    final muted = KaataTheme.mutedOf(context);

    return berdasarkanAkses(
      context,
      'Total Saldo',
      Scaffold(
        backgroundColor: KaataTheme.backgroundOf(context),
        appBar: AppBar(
          leading: const TombolMenuCangkang(),
          title: const Text('Total Saldo'),
        ),
        body: _memuat
            ? const Center(child: CircularProgressIndicator())
            : _galat != null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(_galat!, textAlign: TextAlign.center),
                    ),
                  )
                : RefreshIndicator(
                    onRefresh: _muat,
                    child: ResponsiveCenter(
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(16, 14, 16, 30),
                        children: [
                          Text('Saldo saat ini',
                              style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.bold,
                                  color: muted)),
                          const SizedBox(height: 8),
                          // Totalnya PALING ATAS, bukan di bawah
                          // pecahannya.
                          //
                          // Itu angka yang dicari orang begitu layarnya
                          // terbuka; dua kartu di atasnya memaksa mata
                          // melewati rinciannya dulu untuk sampai ke
                          // jawaban yang sebenarnya ditanyakan.
                          _KartuAngka(
                            judul: 'Total',
                            nilai: rp.format(_saldo.cash + _saldo.nonCash),
                            warna: KaataTheme.brandOf(context),
                            ikon: Icons.account_balance_wallet_outlined,
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Expanded(
                                child: _KartuAngka(
                                  judul: 'Saldo Cash',
                                  nilai: rp.format(_saldo.cash),
                                  warna: const Color(0xFF10B981),
                                  ikon: Icons.payments_outlined,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: _KartuAngka(
                                  judul: 'Saldo Non-Cash',
                                  nilai: rp.format(_saldo.nonCash),
                                  warna: const Color(0xFF6366F1),
                                  ikon: Icons.account_balance_outlined,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 18),

                          // Tanpa saringan tanggal: angka di bawah ini
                          // keseluruhan, dan justru itu yang
                          // menjelaskan saldonya — masuk dikurangi
                          // keluar sama dengan saldo di atas. Yang
                          // hendak melihat satu hari membuka Riwayat
                          // Pesanan, yang memang punya saringannya.
                          Row(
                            children: [
                              Expanded(
                                child: _KartuAngka(
                                  judul: 'Masuk',
                                  nilai: rp.format(_saldo.masuk),
                                  warna: const Color(0xFF10B981),
                                  ikon: Icons.arrow_downward,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: _KartuAngka(
                                  judul: 'Keluar',
                                  nilai: rp.format(_saldo.keluar),
                                  warna: const Color(0xFFEF4444),
                                  ikon: Icons.arrow_upward,
                                ),
                              ),
                            ],
                          ),
                          if (_saldo.perMetode.isNotEmpty) ...[
                            const SizedBox(height: 12),
                            Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: KaataTheme.surfaceOf(context),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                    color: KaataTheme.borderOf(context)),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  // Daftar ini merinci MASUK, bukan saldo.
                                  //
                                  // Tanpa kalimat ini ia berdiri persis di
                                  // bawah kartu saldo dan terbaca seperti
                                  // pecahannya, lalu angkanya tidak berjumlah
                                  // ke mana pun yang terlihat. Yang membacanya
                                  // menghitung ulang, gagal, dan menyangka
                                  // salah satunya rusak.
                                  Text('Uang masuk menurut cara bayar',
                                      style: TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w600,
                                          color: KaataTheme.textOf(context))),
                                  const SizedBox(height: 2),
                                  Text(
                                      'Seluruh riwayat, sebelum dikurangi '
                                      'pengeluaran — jumlahnya sama dengan '
                                      'Masuk di atas.',
                                      style: TextStyle(
                                          fontSize: 11.5, color: muted)),

                                  // Dikelompokkan menurut kantong yang
                                  // menampungnya, supaya hubungannya dengan
                                  // Saldo Cash dan Saldo Non-Cash di atas
                                  // terlihat tanpa dijelaskan.
                                  //
                                  // Judul grupnya menyebut "masuk ke", BUKAN
                                  // nama saldonya. Sub-jumlah non-tunai di
                                  // sini tidak sama dengan Saldo Non-Cash —
                                  // pengeluaran bank dan Transfer Saldo Cash
                                  // menggesernya — dan judul yang menjanjikan
                                  // saldo membuat selisih itu terbaca sebagai
                                  // uang yang hilang.
                                  for (final g in _kelompok)
                                    _KelompokMasuk(
                                        judul: g.judul,
                                        baris: g.baris,
                                        rp: rp,
                                        muted: muted),

                                  const Divider(height: 18),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text('Jumlah uang masuk',
                                            style: TextStyle(
                                                fontSize: 12.5, color: muted)),
                                      ),
                                      Text(rp.format(_saldo.masuk),
                                          style: const TextStyle(
                                              fontWeight: FontWeight.w700)),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            if (_saldo.keluar > 0) ...[
                              const SizedBox(height: 12),
                              Container(
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(
                                  color: KaataTheme.surfaceOf(context),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                      color: KaataTheme.borderOf(context)),
                                ),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Text('Uang keluar menurut kantong',
                                        style: TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w600,
                                            color: KaataTheme.textOf(context))),
                                    const SizedBox(height: 2),
                                    // Sumber dananya yang menentukan, bukan
                                    // jenis belanjanya: pengeluaran petty
                                    // cash ikut laci, karena uangnya memang
                                    // diambil dari sana.
                                    Text(
                                        'Diambil dari kantong mana — '
                                        'jumlahnya sama dengan Keluar di '
                                        'atas.',
                                        style: TextStyle(
                                            fontSize: 11.5, color: muted)),
                                    const SizedBox(height: 12),
                                    _BarisKantong(
                                        nama: 'Dari laci',
                                        kantong: 'Saldo Cash',
                                        nilai: _saldo.keluarCash,
                                        rp: rp,
                                        muted: muted),
                                    const SizedBox(height: 8),
                                    _BarisKantong(
                                        nama: 'Dari rekening',
                                        kantong: 'Saldo Non-Cash',
                                        nilai: _saldo.keluarNonCash,
                                        rp: rp,
                                        muted: muted),
                                    const Divider(height: 18),
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Text('Jumlah uang keluar',
                                              style: TextStyle(
                                                  fontSize: 12.5,
                                                  color: muted)),
                                        ),
                                        Text(rp.format(_saldo.keluar),
                                            style: const TextStyle(
                                                fontWeight: FontWeight.w700)),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ],
                            const SizedBox(height: 10),
                            // Jalan dari Masuk ke Total, dieja.
                            //
                            // Tanpa ini tinggal dua angka besar yang tidak
                            // sama dan tidak ada yang menjelaskan selisihnya
                            // — dan yang mencarinya akan mengira uangnya
                            // hilang, bukan terbelanja.
                            Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 4),
                              child: Text(
                                  'Masuk ${rp.format(_saldo.masuk)} '
                                  '− Keluar ${rp.format(_saldo.keluar)} '
                                  '= Total ${rp.format(_saldo.cash + _saldo.nonCash)}. '
                                  'Transfer Saldo Cash memindahkan uang antara '
                                  'kedua kantong tanpa mengubah totalnya.',
                                  style: TextStyle(
                                      fontSize: 11.5,
                                      color: muted,
                                      height: 1.45)),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
      ),
    );
  }
}

class _KartuAngka extends StatelessWidget {
  final String judul;
  final String nilai;
  final Color warna;
  final IconData ikon;

  const _KartuAngka({
    required this.judul,
    required this.nilai,
    required this.warna,
    required this.ikon,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: KaataTheme.surfaceOf(context),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: warna.withOpacity(0.35)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: warna.withOpacity(0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(ikon, size: 18, color: warna),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(judul,
                    style: TextStyle(
                        fontSize: 12, color: KaataTheme.mutedOf(context))),
                const SizedBox(height: 2),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(nilai,
                      style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: warna)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Satu kelompok cara bayar: judulnya, barisnya, dan sub-jumlahnya.
///
/// Sub-jumlahnya ikut karena itu yang menghubungkan daftar ini dengan
/// kartu saldo di atas. Tanpa itu, yang hendak mencocokkan harus
/// menjumlahkan sendiri di kepala — dan yang menjumlahkan akan
/// menemukan angka yang TIDAK sama dengan Saldo Non-Cash, lalu mengira
/// ada yang rusak. Judulnya yang menjelaskan kenapa: ini uang yang
/// masuk ke sana, bukan isi kantongnya sekarang.
class _KelompokMasuk extends StatelessWidget {
  final String judul;
  final List<MapEntry<String, int>> baris;
  final NumberFormat rp;
  final Color muted;

  const _KelompokMasuk({
    required this.judul,
    required this.baris,
    required this.rp,
    required this.muted,
  });

  @override
  Widget build(BuildContext context) {
    final jumlah = baris.fold<int>(0, (s, e) => s + e.value);

    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(judul,
              style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: muted,
                  letterSpacing: 0.2)),
          for (final e in baris)
            Padding(
              padding: const EdgeInsets.only(top: 6, left: 10),
              child: Row(
                children: [
                  Expanded(
                      child: Text(e.key, style: const TextStyle(fontSize: 13))),
                  Text(rp.format(e.value),
                      style: const TextStyle(fontWeight: FontWeight.w600)),
                ],
              ),
            ),
          // Sub-jumlah hanya kalau barisnya lebih dari satu: grup
          // berisi satu baris sudah menyebut angkanya sendiri, dan
          // mengulangnya cuma menambah baris yang tidak memberi tahu
          // apa pun.
          if (baris.length > 1)
            Padding(
              padding: const EdgeInsets.only(top: 6, left: 10),
              child: Row(
                children: [
                  Expanded(
                      child: Text('Jumlah',
                          style: TextStyle(fontSize: 11.5, color: muted))),
                  Text(rp.format(jumlah),
                      style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: muted)),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Satu baris "dari kantong mana", dipakai daftar uang keluar.
///
/// Nama kantongnya ikut disebut, bukan cuma "laci" dan "rekening":
/// itulah yang menghubungkan baris ini dengan kartu Saldo Cash dan
/// Saldo Non-Cash di atas, dan tanpa sebutan itu hubungannya harus
/// ditebak.
class _BarisKantong extends StatelessWidget {
  final String nama;
  final String kantong;
  final int nilai;
  final NumberFormat rp;
  final Color muted;

  const _BarisKantong({
    required this.nama,
    required this.kantong,
    required this.nilai,
    required this.rp,
    required this.muted,
  });

  @override
  Widget build(BuildContext context) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(nama, style: const TextStyle(fontSize: 13)),
                Text('Mengurangi $kantong',
                    style: TextStyle(fontSize: 11, color: muted)),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Text(rp.format(nilai),
              style: const TextStyle(fontWeight: FontWeight.w600)),
        ],
      );
}
