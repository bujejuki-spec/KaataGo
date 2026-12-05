import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../db/pendapatan_layanan_repository.dart';
import '../models/pendapatan_layanan.dart';
import '../theme.dart';
import '../utils/pesan_galat.dart';
import '../utils/tax_calculator.dart';
import '../widgets/app_toast.dart';
import '../widgets/kotak_cari.dart';
import '../widgets/responsive.dart';
import '../widgets/tombol_menu_cangkang.dart';

final _rupiah =
    NumberFormat.currency(locale: 'id_ID', symbol: 'Rp ', decimalDigits: 0);
final _tanggal = DateFormat('d MMM', 'id_ID');
final _tanggalPanjang = DateFormat('d MMM yyyy', 'id_ID');

/// Berapa yang sedang terkumpul untuk KaataGo, dan dari siapa.
///
/// ── Kenapa layar ini ada ─────────────────────────────────────────────
///
/// Sebelumnya satu-satunya cara tahu berapa yang terkumpul dari sebuah
/// merchant adalah membuka layar billing merchant itu, satu per satu.
/// Pertanyaan yang sebenarnya — "bulan ini KaataGo dapat berapa, dan
/// dari siapa" — tidak punya satu pun tempat untuk dijawab.
///
/// Periodenya sama persis dengan yang dilihat merchant di layar
/// Tagihan-nya. Dua perhitungan periode yang berbeda berarti angka di
/// sini tidak cocok dengan angka di sana, dan yang akan dipercaya
/// adalah yang lebih besar.
class SuperAdminPendapatanScreen extends StatefulWidget {
  const SuperAdminPendapatanScreen({super.key});

  @override
  State<SuperAdminPendapatanScreen> createState() =>
      _SuperAdminPendapatanScreenState();
}

class _SuperAdminPendapatanScreenState
    extends State<SuperAdminPendapatanScreen> {
  final _repo = PendapatanLayananRepository();
  final _cari = TextEditingController();

  List<PendapatanLayanan>? _baris;
  String? _galat;
  String _kata = '';

  @override
  void initState() {
    super.initState();
    _muat();
  }

  @override
  void dispose() {
    _cari.dispose();
    super.dispose();
  }

  Future<void> _muat() async {
    setState(() {
      _baris = null;
      _galat = null;
    });
    try {
      final b = await _repo.berjalan();
      if (!mounted) return;
      setState(() => _baris = b);
    } catch (e) {
      if (!mounted) return;
      // Layar kosong tanpa sebab membuat orang menyangka memang belum
      // ada pendapatan sama sekali — angka nol yang paling mahal.
      setState(() {
        _baris = const [];
        _galat = pesanGalat(e);
      });
    }
  }

  List<PendapatanLayanan> get _tersaring => [
        for (final b in _baris ?? const <PendapatanLayanan>[])
          if (cocokCari(_kata, [b.nama])) b,
      ];

  @override
  Widget build(BuildContext context) {
    final baris = _baris;
    final tersaring = _tersaring;
    final totalBiaya =
        tersaring.fold<int>(0, (s, b) => s + b.biaya);
    final totalPesanan =
        tersaring.fold<int>(0, (s, b) => s + b.pesanan);

    return Scaffold(
      appBar: AppBar(
        leading: TombolMenuCangkang.atau(context),
        title: const Text('Pendapatan Biaya Layanan'),
        actions: [
          IconButton(
            tooltip: 'Muat ulang',
            icon: const Icon(Icons.refresh),
            onPressed: _muat,
          ),
        ],
      ),
      body: baris == null
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _muat,
              child: ResponsiveCenter(
                child: Column(
                  children: [
                    if (_galat != null)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
                        child: _Pita(teks: _galat!),
                      ),
                    _Ringkasan(
                        biaya: totalBiaya,
                        pesanan: totalPesanan,
                        merchant: tersaring.where((b) => b.biaya > 0).length),
                    KotakCari(
                      controller: _cari,
                      petunjuk: 'Cari merchant',
                      onUbah: (v) => setState(() => _kata = v),
                      padding: const EdgeInsets.fromLTRB(14, 4, 14, 8),
                    ),
                    Expanded(
                      child: tersaring.isEmpty
                          ? ListView(
                              // Tetap ListView supaya tarik-untuk-muat
                              // ulang tetap bisa dilakukan saat kosong —
                              // dan keadaan kosong justru yang paling
                              // sering ingin dimuat ulang.
                              children: [
                                Padding(
                                  padding: const EdgeInsets.all(40),
                                  child: Text(
                                    _kata.isEmpty
                                        ? 'Belum ada merchant yang menghasilkan '
                                            'biaya layanan pada periode ini.'
                                        : 'Tidak ada merchant yang cocok '
                                            'dengan "$_kata".',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                        color: KaataTheme.mutedOf(context)),
                                  ),
                                ),
                              ],
                            )
                          : ListView.builder(
                              padding: const EdgeInsets.fromLTRB(14, 0, 14, 20),
                              itemCount: tersaring.length,
                              itemBuilder: (_, i) =>
                                  _KartuMerchant(data: tersaring[i]),
                            ),
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}

class _Pita extends StatelessWidget {
  final String teks;
  const _Pita({required this.teks});

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.red.withOpacity(0.1),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Text(teks,
            style: const TextStyle(fontSize: 12.5, color: Colors.red)),
      );
}

class _Ringkasan extends StatelessWidget {
  final int biaya;
  final int pesanan;
  final int merchant;

  const _Ringkasan({
    required this.biaya,
    required this.pesanan,
    required this.merchant,
  });

  @override
  Widget build(BuildContext context) {
    final muted = KaataTheme.mutedOf(context);
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(14, 12, 14, 4),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: KaataTheme.brand.withOpacity(0.09),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Terkumpul periode berjalan',
              style: TextStyle(fontSize: 12, color: muted)),
          const SizedBox(height: 2),
          Text(_rupiah.format(biaya),
              style: const TextStyle(
                  fontSize: 26, fontWeight: FontWeight.bold)),
          const SizedBox(height: 4),
          Text(
            '$pesanan pesanan · $merchant merchant menghasilkan',
            style: TextStyle(fontSize: 12, color: muted),
          ),
          const SizedBox(height: 6),
          // Periode tiap merchant bisa berbeda — tanggal tagihnya
          // disetel sendiri-sendiri. Angka di atas adalah jumlah dari
          // periode masing-masing, bukan satu rentang tanggal bersama,
          // dan itu harus tertulis: dibaca sebagai "bulan ini", ia akan
          // dibandingkan dengan angka bulan kalender yang tidak pernah
          // sama.
          Text(
            'Tiap merchant punya tanggal tagihnya sendiri, jadi ini '
            'jumlah dari periode masing-masing — bukan satu rentang '
            'tanggal yang sama.',
            style: TextStyle(fontSize: 11, height: 1.35, color: muted),
          ),
        ],
      ),
    );
  }
}

class _KartuMerchant extends StatefulWidget {
  final PendapatanLayanan data;
  const _KartuMerchant({required this.data});

  @override
  State<_KartuMerchant> createState() => _KartuMerchantState();
}

class _KartuMerchantState extends State<_KartuMerchant> {
  final _repo = PendapatanLayananRepository();

  bool _terbuka = false;
  bool _memuat = false;
  List<BiayaHarian>? _harian;

  Future<void> _buka() async {
    setState(() => _terbuka = !_terbuka);
    // Diambil sekali, saat pertama dibuka. Daftar 50 merchant yang
    // semuanya membawa rinciannya berarti 1.500 baris terkirim tiap
    // layarnya dibuka, dan 49 di antaranya tidak dibaca siapa pun.
    if (!_terbuka || _harian != null || _memuat) return;
    setState(() => _memuat = true);
    try {
      final h = await _repo.harian(
        widget.data.restoId,
        dari: widget.data.mulai,
        sampai: widget.data.sampai,
      );
      if (!mounted) return;
      setState(() {
        _harian = h;
        _memuat = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _memuat = false);
      showAppToast(context, pesanGalat(e), isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.data;
    final muted = KaataTheme.mutedOf(context);

    return Card(
      margin: const EdgeInsets.only(top: 10),
      child: Column(
        children: [
          ListTile(
            onTap: _buka,
            title: Text(d.nama,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.bold)),
            subtitle: Text(
              '${_tarifRingkas(d.tarif)} · '
              '${_tanggal.format(d.mulai)}–${_tanggal.format(d.sampai)}',
              style: TextStyle(fontSize: 11.5, color: muted),
            ),
            trailing: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(_rupiah.format(d.biaya),
                    style: const TextStyle(
                        fontSize: 15, fontWeight: FontWeight.bold)),
                Text('${d.pesanan} pesanan',
                    style: TextStyle(fontSize: 11, color: muted)),
              ],
            ),
          ),
          if (d.tarif.penanggung != PenanggungBiaya.pelanggan)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Align(
                alignment: Alignment.centerLeft,
                // Angkanya di kolom sebelah adalah yang DITAGIHKAN, dan
                // itu utuh untuk ketiga penanggung. Keterangan ini yang
                // membedakan berapa dari jumlah itu sudah dipungut dari
                // pelanggan — tanpanya, tiga merchant dengan angka yang
                // sama terlihat identik.
                child: Text(
                    d.tarif.penanggung == PenanggungBiaya.merchant
                        ? 'Ditanggung merchant — tidak muncul di struk'
                        : 'Split — '
                            '${formatPercent(d.tarif.bagianPelangganPersen)} '
                            'dari biaya ini muncul di struk pelanggan',
                    style: TextStyle(fontSize: 11, color: muted)),
              ),
            ),
          if (_terbuka) ...[
            const Divider(height: 1),
            if (_memuat)
              const Padding(
                padding: EdgeInsets.all(18),
                child: SizedBox(
                    height: 18,
                    width: 18,
                    child: CircularProgressIndicator(strokeWidth: 2)),
              )
            else
              _Rincian(harian: _harian ?? const []),
          ],
        ],
      ),
    );
  }
}

class _Rincian extends StatelessWidget {
  final List<BiayaHarian> harian;
  const _Rincian({required this.harian});

  @override
  Widget build(BuildContext context) {
    final muted = KaataTheme.mutedOf(context);
    if (harian.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(18),
        child: Text('Belum ada pesanan berbiaya pada periode ini.',
            style: TextStyle(fontSize: 12, color: muted)),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
      child: Column(
        children: [
          for (final h in harian)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(
                children: [
                  SizedBox(
                    width: 96,
                    child: Text(_tanggalPanjang.format(h.tanggal),
                        style: const TextStyle(fontSize: 12.5)),
                  ),
                  Expanded(
                    child: Text('${h.pesanan} pesanan',
                        style: TextStyle(fontSize: 12, color: muted)),
                  ),
                  Text(_rupiah.format(h.biaya),
                      style: const TextStyle(
                          fontSize: 12.5, fontWeight: FontWeight.w600)),
                ],
              ),
            ),
          // Hari tanpa pesanan sengaja tidak jadi baris nol: deretan
          // "Rp 0" sepanjang dua minggu membuat yang membacanya
          // menggulir melewati hari-hari yang justru berisi.
          const SizedBox(height: 4),
          Align(
            alignment: Alignment.centerLeft,
            child: Text('Hari tanpa pesanan tidak ditampilkan.',
                style: TextStyle(fontSize: 10.5, color: muted)),
          ),
        ],
      ),
    );
  }
}

String _tarifRingkas(TarifLayananAplikasi t) => switch (t.mode) {
      ModeBiayaLayanan.tetap => 'Rp ${t.tetap}/transaksi',
      ModeBiayaLayanan.persen => '${formatPercent(t.persen)}/transaksi',
      ModeBiayaLayanan.mati => 'Tarif belum disetel',
    };
