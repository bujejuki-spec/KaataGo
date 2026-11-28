import 'package:flutter/material.dart';
import '../widgets/tombol_menu_cangkang.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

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

  SaldoMerchant _saldo =
      (cash: 0, nonCash: 0, masuk: 0, keluar: 0, perMetode: const {});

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
                                children: [
                                  for (final e in _saldo.perMetode.entries)
                                    Padding(
                                      padding: const EdgeInsets.symmetric(
                                          vertical: 3),
                                      child: Row(
                                        children: [
                                          Expanded(
                                              child: Text(e.key,
                                                  style: TextStyle(
                                                      fontSize: 13,
                                                      color: muted))),
                                          Text(rp.format(e.value),
                                              style: const TextStyle(
                                                  fontWeight: FontWeight.w600)),
                                        ],
                                      ),
                                    ),
                                ],
                              ),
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
