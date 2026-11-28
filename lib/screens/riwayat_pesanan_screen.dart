import 'package:flutter/material.dart';
import '../widgets/tombol_menu_cangkang.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../db/order_repository.dart';
import '../models/customer_order.dart';
import '../providers/auth_provider.dart';
import '../theme.dart';
import '../utils/akses_menu.dart';
import '../utils/id_time.dart';
import '../utils/pesan_galat.dart';
import '../widgets/daftar_riwayat_pesanan.dart';
import '../widgets/responsive.dart';
import 'customer_receipt_screen.dart';

/// Riwayat pesanan satu hari — kasir maupun pesanan mandiri, dalam satu
/// daftar.
///
/// ── Kenapa digabung ──────────────────────────────────────────────────
///
/// Dulu dua menu. "Riwayat Kasir" hanya memuat penjualan yang uangnya
/// lewat laci kasir; "Pesanan Masuk" hanya memuat pesanan yang masih
/// berjalan. Keduanya menjawab pertanyaan yang sama — "pesanan nomor
/// sekian itu apa isinya?" — tapi masing-masing menyimpan separuh
/// jawabannya, dan yang bertanya harus menebak lebih dulu di menu mana
/// ia harus mencari.
///
/// Satu daftar per tanggal menghilangkan tebakan itu. Yang memang cuma
/// ingin melihat antrean berjalan membuka Status Pesanan, yang memang
/// dibuat untuk itu.
class RiwayatPesananScreen extends StatefulWidget {
  const RiwayatPesananScreen({super.key});

  @override
  State<RiwayatPesananScreen> createState() => _RiwayatPesananScreenState();
}

class _RiwayatPesananScreenState extends State<RiwayatPesananScreen> {
  final _repo = OrderRepository();

  DateTime _tanggal = DateTime.now().toWib();
  List<CustomerOrder> _pesanan = const [];
  bool _memuat = true;
  String? _galat;

  /// Saringan metode bayar. Null berarti semuanya.
  String? _metode;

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
      final hasil = await _repo.padaTanggal(restoId, tanggal: _tanggal);
      if (!mounted) return;
      setState(() {
        // Yang dibatalkan atau hangus tidak ikut: ia bukan pesanan yang
        // pernah dilayani, dan angkanya akan mengacaukan total hari itu.
        _pesanan = [
          for (final o in hasil)
            if (!o.isVoid) o,
        ];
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

  List<CustomerOrder> get _terlihat => _metode == null
      ? _pesanan
      : [
          for (final o in _pesanan)
            if (labelMetodeBayar(o) == _metode) o,
        ];

  int get _total => _terlihat.fold(0, (a, o) => a + o.total);

  Future<void> _pilihTanggal() async {
    final kini = DateTime.now().toWib();
    final hasil = await showDatePicker(
      context: context,
      initialDate: _tanggal,
      firstDate: DateTime(kini.year - 2),
      lastDate: kini,
      helpText: 'Lihat pesanan tanggal',
    );
    if (hasil == null || !mounted) return;
    setState(() => _tanggal = hasil);
    await _muat();
  }

  @override
  Widget build(BuildContext context) {
    final rp =
        NumberFormat.currency(locale: 'id_ID', symbol: 'Rp ', decimalDigits: 0);
    final muted = KaataTheme.mutedOf(context);
    final tanggalFmt = DateFormat('EEEE, dd MMM yyyy', 'id_ID');

    // Metode yang benar-benar ada hari itu, bukan daftar tetap. Keping
    // saringan untuk metode yang nol hasilnya cuma mengajak orang
    // menekan sesuatu yang pasti mengosongkan layarnya.
    final metodeAda = <String>{for (final o in _pesanan) labelMetodeBayar(o)}
        .toList()
      ..sort();

    return berdasarkanAkses(
      context,
      'Riwayat Pesanan',
      Scaffold(
        backgroundColor: KaataTheme.backgroundOf(context),
        appBar: AppBar(
          leading: const TombolMenuCangkang(),
          title: const Text('Riwayat Pesanan'),
          actions: [
            IconButton(
              icon: const Icon(Icons.calendar_today_outlined),
              tooltip: 'Pilih tanggal',
              onPressed: _memuat ? null : _pilihTanggal,
            ),
          ],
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
                          InkWell(
                            onTap: _pilihTanggal,
                            borderRadius: BorderRadius.circular(12),
                            child: Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: KaataTheme.surfaceOf(context),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                    color: KaataTheme.borderOf(context)),
                              ),
                              child: Row(
                                children: [
                                  const Icon(Icons.calendar_today_outlined,
                                      size: 18),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(tanggalFmt.format(_tanggal),
                                        style: const TextStyle(
                                            fontWeight: FontWeight.w600)),
                                  ),
                                  const Icon(Icons.expand_more, size: 18),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                          if (metodeAda.length > 1)
                            Wrap(
                              spacing: 8,
                              children: [
                                ChoiceChip(
                                  label: const Text('Semua'),
                                  selected: _metode == null,
                                  onSelected: (_) =>
                                      setState(() => _metode = null),
                                ),
                                for (final m in metodeAda)
                                  ChoiceChip(
                                    label: Text(m),
                                    selected: _metode == m,
                                    onSelected: (_) =>
                                        setState(() => _metode = m),
                                  ),
                              ],
                            ),
                          const SizedBox(height: 12),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text('${_terlihat.length} pesanan',
                                  style: TextStyle(fontSize: 13, color: muted)),
                              Text(rp.format(_total),
                                  style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 15)),
                            ],
                          ),
                          const SizedBox(height: 12),
                          DaftarRiwayatPesanan(
                            pesanan: _terlihat,
                            kosong: 'Tidak ada pesanan pada tanggal ini.',
                            onKetuk: (o) => Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => CustomerReceiptScreen(
                                    order: o, forStaff: true),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
      ),
    );
  }
}
