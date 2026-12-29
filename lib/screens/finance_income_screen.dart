import 'package:flutter/material.dart';
import '../utils/serah_berkas.dart' show serahkanBerkasLaluKabari, mimeXlsx;
import '../utils/pesan_galat.dart';
import '../utils/xlsx.dart';
import '../widgets/app_toast.dart';
import '../widgets/saringan_periode.dart';
import '../widgets/tombol_ekspor.dart';
import '../widgets/tombol_menu_cangkang.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../db/gl_account_repository.dart';
import '../db/gl_journal_repository.dart';
import '../models/gl_journal_entry.dart';
import '../utils/saldo_jurnal.dart';
import '../db/order_repository.dart';
import '../models/customer_order.dart';
import '../models/metode_bayar.dart';
import '../providers/auth_provider.dart';
import '../utils/id_time.dart';

/// Resto-wide daily income summary for Finance — pulls every PAID order
/// from Supabase `orders` (both Kasir walk-in sales and customer
/// self-orders, across every device), grouped by day, with a Cash/QRIS/
/// Transfer breakdown per day. Unlike the Kasir's local "Riwayat
/// Transaksi" (this device's SQLite only), this is the authoritative
/// resto-wide picture Finance needs.
class FinanceIncomeScreen extends StatefulWidget {
  /// Resto yang dibukukan. Kosong berarti resto tempat orangnya bekerja.
  ///
  /// Diisi hanya oleh menu Finance Super Admin, yang membukukan KaataGo
  /// sendiri — penyewa platform yang memakai mesin pembukuan yang sama
  /// persis dengan resto.
  final String? restoId;

  const FinanceIncomeScreen({super.key, this.restoId});

  @override
  State<FinanceIncomeScreen> createState() => _FinanceIncomeScreenState();
}

class _DayIncome {
  final DateTime day;
  final List<CustomerOrder> orders;

  /// Pendapatan lain-lain hari itu — selisih lebih kasir yang sudah
  /// ditelusuri dan diakui sebagai pendapatan.
  ///
  /// Uangnya masuk, tapi tidak lewat satu pesanan pun: tidak ada yang
  /// dijual. Karena itu ia tidak bisa dibaca dari `orders`, dan sebelum
  /// ini layar Pemasukan tidak pernah menyebutnya sama sekali —
  /// pendapatan yang sudah diakui di jurnal tapi tidak terlihat di
  /// layar yang justru bernama Pemasukan.
  final List<GlJournalEntry> lainLain;

  final int total;
  final Map<MetodeBayar, int> byMethod;

  _DayIncome(this.day, this.orders, this.lainLain)
      : total = orders.fold(0, (sum, o) => sum + o.total) +
            lainLain.fold(0, (sum, e) => sum + e.amount),
        byMethod = {
          for (final m in MetodeBayar.values)
            m: orders
                .where((o) => _methodKey(o) == m)
                .fold(0, (s, o) => s + o.total),
        };

  int get totalLainLain => lainLain.fold(0, (sum, e) => sum + e.amount);
}

/// Metode bayar sebuah pesanan — lewat [MetodeBayar.dariKode], bukan
/// daftar yang ditulis ulang di sini.
///
/// Dulu fungsi ini punya `switch` sendiri berisi 'QRIS'/'qris',
/// 'Transfer'/'transfer', 'Tunai'/'cash'. Daftar seperti itu harus
/// ditambahi tiap kali ada metode baru, dan saat QRIS Statis lahir ia
/// tidak ikut ditambahi: 'qris_static' jatuh ke baris terakhir dan
/// pesanan kasir yang dibayar lewat QR cetak tercatat sebagai TUNAI.
/// Laci kasir berbunyi lebih besar dari isinya, dan uang yang mendarat
/// di rekening merchant tidak pernah muncul sebagai non-tunai.
///
/// Kode lama 'tunai' huruf kecil juga luput — yang bertuliskan 'Tunai'
/// dikenali, yang bertuliskan 'tunai' tidak — sehingga pesanan mandiri
/// lama dengan kode itu justru digolongkan QRIS.
///
/// [MetodeBayar.dariKode] sudah tahu seluruh kodenya, mengabaikan
/// besar-kecil huruf, dan menyimpan kode warisan. Satu metode baru
/// cukup ditambahkan di sana.
MetodeBayar _methodKey(CustomerOrder o) {
  final m = MetodeBayar.dariKode(o.paymentMethod);
  if (m != null) return m;

  // Pesanan mandiri lama tidak pernah mengisi payment_method, dan saat
  // itu QRIS memang satu-satunya pilihannya. Tebakan ini hanya berlaku
  // untuk baris yang benar-benar bungkam — pesanan mandiri yang menyebut
  // 'cash' sekarang berarti dibayar di meja kasir, dan menghitungnya
  // sebagai QRIS akan membuat Finance mencari mutasi yang tidak ada.
  return o.source == OrderSource.customer
      ? MetodeBayar.qrisDinamis
      : MetodeBayar.tunai;
}

class _FinanceIncomeScreenState extends State<FinanceIncomeScreen> {
  final _orderRepo = OrderRepository();
  List<CustomerOrder> _orders = [];
  List<GlJournalEntry> _lainLain = const [];
  bool _loading = true;

  /// Periode yang sedang disaring. Null berarti seluruh data.
  DateTimeRange? _periode;

  bool _mengekspor = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final restoId = widget.restoId ?? context.read<AuthProvider>().restoId!;
    final all = await _orderRepo.semua(restoId);

    // Pendapatan lain-lain dibaca dari jurnalnya, bukan dari baris
    // pesanan palsu. Membuatkannya pesanan supaya muncul di sini berarti
    // laporan menu terlaris ikut memuat penjualan yang tidak pernah
    // terjadi.
    var lain = <GlJournalEntry>[];
    try {
      final akun = await GlAccountRepository().getForResto(restoId);
      final kode = akun
          .where(
              (a) => a.paymentMethod == 'other_income' && a.glCode.isNotEmpty)
          .firstOrNull
          ?.glCode;
      if (kode != null) {
        final jurnal = await GlJournalRepository().getForResto(restoId);
        lain = [
          for (final e in barisBerlaku(jurnal))
            if (e.glCode == kode && e.entryType == JournalEntryType.credit) e,
        ];
      }
    } catch (_) {
      // Jurnalnya gagal dibaca: pemasukan penjualan tetap tampil. Layar
      // yang kosong seluruhnya lebih buruk daripada layar yang kurang
      // satu baris.
    }

    if (!mounted) return;
    setState(() {
      _orders =
          all.where((o) => o.paymentStatus == OrderPaymentStatus.paid).toList();
      _lainLain = lain;
      _loading = false;
    });
  }

  /// Pesanan yang lolos saringan periodenya.
  List<CustomerOrder> get _pesananTerlihat => [
        for (final o in _orders)
          if (dalamPeriode(o.createdAt.toWib(), _periode)) o,
      ];

  /// Pendapatan lain-lain yang lolos saringannya.
  ///
  /// Dibandingkan dengan entryDate, bukan createdAt: itu tanggal saat
  /// selisihnya DIAKUI sebagai pendapatan, dan itu yang dipakai
  /// pengelompokan di bawah. Memakai dua tanggal berbeda untuk
  /// menyaring dan mengelompokkan membuat baris muncul di hari yang
  /// bukan hari ia disaring.
  List<GlJournalEntry> get _lainTerlihat => [
        for (final e in _lainLain)
          if (dalamPeriode(e.entryDate, _periode)) e,
      ];

  List<_DayIncome> _groupByDay() {
    final byDay = <DateTime, List<CustomerOrder>>{};
    for (final o in _pesananTerlihat) {
      final wib = o.createdAt.toWib();
      final day = DateTime(wib.year, wib.month, wib.day);
      byDay.putIfAbsent(day, () => []).add(o);
    }

    // Tanggalnya diambil dari entry_date jurnalnya — tanggal saat
    // selisihnya diakui sebagai pendapatan, bukan tanggal shift yang
    // melahirkannya. Itu tanggal keputusannya, dan itu yang dicari orang
    // saat menelusuri kenapa pemasukan hari itu naik.
    final lainByDay = <DateTime, List<GlJournalEntry>>{};
    for (final e in _lainTerlihat) {
      final d = DateTime(e.entryDate.year, e.entryDate.month, e.entryDate.day);
      lainByDay.putIfAbsent(d, () => []).add(e);
      byDay.putIfAbsent(d, () => []);
    }

    final days = byDay.keys.toList()..sort((a, b) => b.compareTo(a));
    return days
        .map((d) => _DayIncome(d, byDay[d]!, lainByDay[d] ?? const []))
        .toList();
  }

  static final _tglSingkat = DateFormat('d MMM', 'id_ID');



  /// Mengekspor APA YANG TERLIHAT, bukan seluruh riwayat.
  ///
  /// Berkas yang isinya berbeda dari layarnya adalah jebakan: yang
  /// menyaring satu bulan lalu menekan ekspor berharap mendapat bulan
  /// itu, dan yang mendapat tiga tahun tidak akan memeriksanya baris
  /// per baris sebelum mengirimkannya ke orang lain.
  Future<void> _ekspor({required bool pdf}) async {
    if (_mengekspor) return;
    setState(() => _mengekspor = true);
    try {
      final tgl = DateFormat('dd/MM/yyyy HH:mm');
      final pesanan = _pesananTerlihat;
      final lain = _lainTerlihat;

      final lembar = <LembarXlsx>[
        LembarXlsx(
          nama: 'Penjualan',
          lebarKolom: const [18, 12, 28, 14, 16],
          baris: [
            const [
              SelXlsx.teks('Tanggal'),
              SelXlsx.teks('No'),
              SelXlsx.teks('Pelanggan'),
              SelXlsx.teks('Metode'),
              SelXlsx.teks('Total'),
            ],
            for (final o in pesanan)
              [
                SelXlsx.teks(tgl.format(o.createdAt.toWib())),
                SelXlsx.teks(o.punyaNomor ? o.nomorTampil : ''),
                SelXlsx.teks(o.customerLabel),
                SelXlsx.teks(_methodKey(o).label),
                SelXlsx.angka(o.total),
              ],
            [
              const SelXlsx.kosong(),
              const SelXlsx.kosong(),
              const SelXlsx.kosong(),
              const SelXlsx.teks('TOTAL'),
              SelXlsx.angka(pesanan.fold(0, (s, o) => s + o.total)),
            ],
          ],
        ),
        // Lembar sendiri, bukan ditempel di bawah penjualan: pendapatan
        // lain-lain tidak punya pelanggan maupun metode bayar, dan
        // baris berkolom kosong di tengah tabel terbaca sebagai data
        // yang rusak.
        LembarXlsx(
          nama: 'Pendapatan Lain',
          lebarKolom: const [18, 14, 40, 16],
          baris: [
            const [
              SelXlsx.teks('Tanggal'),
              SelXlsx.teks('Kode GL'),
              SelXlsx.teks('Keterangan'),
              SelXlsx.teks('Nominal'),
            ],
            for (final e in lain)
              [
                SelXlsx.teks(DateFormat('dd/MM/yyyy').format(e.entryDate)),
                SelXlsx.teks(e.glCode),
                SelXlsx.teks(e.description ?? ''),
                SelXlsx.angka(e.amount),
              ],
          ],
        ),
      ];

      await serahkanBerkasLaluKabari(
        context,
        bytes: susunXlsx(lembar),
        nama: 'pemasukan-${namaPeriode(_periode)}.xlsx',
        tipe: mimeXlsx,
      );
    } catch (e) {
      if (mounted) showAppToast(context, pesanGalat(e), isError: true);
    } finally {
      if (mounted) setState(() => _mengekspor = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final currency =
        NumberFormat.currency(locale: 'id_ID', symbol: 'Rp ', decimalDigits: 0);
    final dayFmt = DateFormat('EEEE, dd MMM yyyy', 'id_ID');
    final groups = _groupByDay();
    final grandTotal = _pesananTerlihat.fold(0, (sum, o) => sum + o.total) +
        _lainTerlihat.fold(0, (sum, e) => sum + e.amount);

    return Scaffold(
      appBar: AppBar(
        leading: const TombolMenuCangkang(),
        title: const Text('Pemasukan'),
        actions: [
          if (!_loading)
            TombolEkspor(
              onEkspor: _ekspor,
              sedangBekerja: _mengekspor,
              adaPdf: false,
            ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _orders.isEmpty && _lainLain.isEmpty
              ? const Center(child: Text('Belum ada pemasukan.'))
              : Column(
                  children: [
                    // Kartu total DI ATAS, saringannya di bawah.
                    //
                    // Saringan bergaris yang melayang di atas blok
                    // gradasi penuh-lebar terlihat seperti dua halaman
                    // yang kebetulan bertumpuk. Diletakkan di bawahnya,
                    // ia jadi baris pertama daftarnya — pola yang sama
                    // dengan Laporan Penjualan.
                    //
                    // Judulnya menyebutkan periodenya, bukan "semua
                    // waktu" yang keliru begitu disaring: angka besar
                    // yang berubah tanpa menyebutkan sebabnya membuat
                    // orang mengira datanya hilang.
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [Color(0xFF10B981), Color(0xFF0F766E)],
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(Icons.trending_up,
                                  color: Colors.white.withOpacity(0.85),
                                  size: 18),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  _periode == null
                                      ? 'Total Pemasukan · semua waktu'
                                      : 'Total Pemasukan · '
                                          '${_tglSingkat.format(_periode!.start)}'
                                          ' – '
                                          '${_tglSingkat.format(_periode!.end)}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                      color: Colors.white.withOpacity(0.85)),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(currency.format(grandTotal),
                              style: const TextStyle(
                                  fontSize: 26,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.white)),
                          const SizedBox(height: 4),
                          Text(
                            '${groups.length} hari · '
                            '${_pesananTerlihat.length} transaksi',
                            style: TextStyle(
                                fontSize: 12.5,
                                color: Colors.white.withOpacity(0.8)),
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 12, 12, 2),
                      child: SaringanPeriode(
                        periode: _periode,
                        onGanti: (p) => setState(() => _periode = p),
                      ),
                    ),
                    Expanded(
                      child: ListView.builder(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        itemCount: groups.length,
                        itemBuilder: (context, i) {
                          final g = groups[i];
                          return Card(
                            margin: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 6),
                            child: ExpansionTile(
                              initiallyExpanded: false,
                              title: Text(dayFmt.format(g.day),
                                  style: const TextStyle(
                                      fontWeight: FontWeight.bold)),
                              subtitle: Padding(
                                padding: const EdgeInsets.only(top: 6),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('Total: ${currency.format(g.total)}',
                                        style: const TextStyle(
                                            fontWeight: FontWeight.w600,
                                            fontSize: 14)),
                                    const SizedBox(height: 6),
                                    Wrap(
                                      spacing: 6,
                                      runSpacing: 6,
                                      children: [
                                        if (g.totalLainLain > 0)
                                          Chip(
                                            visualDensity:
                                                VisualDensity.compact,
                                            label: Text(
                                              'Lain-lain: '
                                              '${currency.format(g.totalLainLain)}',
                                              style:
                                                  const TextStyle(fontSize: 12),
                                            ),
                                          ),
                                        ...MetodeBayar.values
                                            .where((m) => g.byMethod[m]! > 0)
                                            .map((m) => Chip(
                                                  visualDensity:
                                                      VisualDensity.compact,
                                                  label: Text(
                                                    '${m.label}: ${currency.format(g.byMethod[m])}',
                                                    style: const TextStyle(
                                                        fontSize: 12),
                                                  ),
                                                )),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              childrenPadding: const EdgeInsets.only(bottom: 8),
                              children: [
                                for (final e in g.lainLain)
                                  ListTile(
                                    dense: true,
                                    leading: const Icon(Icons.savings_outlined,
                                        size: 20, color: Color(0xFFF59E0B)),
                                    title: Text(currency.format(e.amount)),
                                    subtitle: Text(
                                      e.description?.isNotEmpty == true
                                          ? e.description!
                                          : 'Pendapatan lain-lain',
                                    ),
                                    trailing: const Text('lain-lain',
                                        style: TextStyle(fontSize: 12)),
                                  ),
                                for (final o in g.orders)
                                  ListTile(
                                    dense: true,
                                    title: Text(currency.format(o.total)),
                                    subtitle: Text(
                                      '${DateFormat('HH:mm').format(o.createdAt.toWib())} • '
                                      '${_methodKey(o).label} • #${o.id.substring(0, 8).toUpperCase()}',
                                    ),
                                    trailing: Text('${o.items.length} item'),
                                  ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
    );
  }
}
