import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../db/paket_menu_access_repository.dart';
import '../models/menu_access.dart';
import '../models/paket_langganan.dart';
import '../providers/auth_provider.dart';
import '../theme.dart';
import '../utils/katalog_menu.dart';
import '../utils/pesan_galat.dart';
import '../widgets/app_toast.dart';
import '../widgets/kotak_cari.dart';
import '../widgets/responsive.dart';
import '../widgets/tombol_menu_cangkang.dart';

/// Menu apa saja yang DIBELI tiap paket langganan.
///
/// ── Bedanya dengan Akses Menu (UAM) ──────────────────────────────────
///
/// UAM menjawab "siapa boleh apa di merchant ini" — keputusan tentang
/// orang, berbeda tiap merchant. Layar ini menjawab "paket ini dapat
/// apa" — keputusan tentang produk, sama untuk setiap merchant yang
/// membelinya.
///
/// Keduanya digabung saat orangnya masuk, dan yang berlaku yang paling
/// membatasi. Paket Basic yang tidak membeli Jurnal GL berarti tidak
/// ada seorang pun di merchant itu yang melihatnya, setinggi apa pun
/// perannya.
class SuperAdminUamPaketScreen extends StatefulWidget {
  const SuperAdminUamPaketScreen({super.key});

  @override
  State<SuperAdminUamPaketScreen> createState() =>
      _SuperAdminUamPaketScreenState();
}

class _SuperAdminUamPaketScreenState extends State<SuperAdminUamPaketScreen> {
  final _repo = PaketMenuAccessRepository();
  final _cariCtrl = TextEditingController();

  /// paket → (menu → tingkat). Yang tidak ada berarti penuh.
  Map<String, Map<String, TingkatAkses>> _peta = const {};

  bool _memuat = true;
  String? _galat;
  String _cari = '';

  /// Seluruh menu yang bisa diatur, tanpa diulang per peran.
  ///
  /// Katalognya disusun per peran karena UAM memang per peran. Paket
  /// tidak punya peran — yang dibeli sebuah merchant berlaku untuk
  /// semua orang di dalamnya — jadi daftarnya digabung dan diurutkan.
  static final List<String> _semuaMenu = () {
    final set = <String>{};
    for (final daftar in katalogMenu.values) {
      set.addAll(daftar);
    }
    final hasil = set.toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return hasil;
  }();

  @override
  void initState() {
    super.initState();
    _muat();
  }

  @override
  void dispose() {
    _cariCtrl.dispose();
    super.dispose();
  }

  Future<void> _muat() async {
    setState(() {
      _memuat = true;
      _galat = null;
    });
    try {
      final peta = await _repo.semua();
      if (!mounted) return;
      setState(() {
        _peta = peta;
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

  TingkatAkses _tingkat(Paket p, String menu) =>
      _peta[p.kode]?[menu] ?? TingkatAkses.ubah;

  Future<void> _ubah(Paket p, String menu, TingkatAkses baru) async {
    final sebelum = _tingkat(p, menu);
    if (sebelum == baru) return;

    // Dipasang di layar lebih dulu, baru disimpan.
    //
    // Menunggu server membuat tombolnya terasa lengket pada koneksi
    // yang lambat, dan yang menekannya menekan lagi. Kalau gagal,
    // nilainya dikembalikan dan kegagalannya dikatakan.
    setState(() {
      _peta = {
        ..._peta,
        p.kode: {...?_peta[p.kode], menu: baru},
      };
    });

    try {
      await _repo.simpan(
        p.kode,
        menu,
        baru,
        oleh: context.read<AuthProvider>().user?.email,
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _peta = {
          ..._peta,
          p.kode: {...?_peta[p.kode], menu: sebelum},
        };
      });
      showAppToast(context, pesanGalat(e), isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    const paket = Paket.values;

    return DefaultTabController(
      length: paket.length,
      child: Scaffold(
        backgroundColor: KaataTheme.backgroundOf(context),
        appBar: AppBar(
          leading: const TombolMenuCangkang(),
          title: const Text('Akses Menu per Paket'),
          bottom: TabBar(
            tabs: [for (final p in paket) Tab(text: p.label)],
          ),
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
                : Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                        child: Text(
                          'Yang ditutup di sini tertutup untuk SEMUA orang di '
                          'merchant yang memakai paket itu — termasuk Owner. '
                          'Pembatasan per peran diatur terpisah di Akses Menu '
                          '(UAM).',
                          style: TextStyle(
                              fontSize: 12.5,
                              height: 1.45,
                              color: KaataTheme.mutedOf(context)),
                        ),
                      ),
                      KotakCari(
                        controller: _cariCtrl,
                        petunjuk: 'Cari menu',
                        onUbah: (v) =>
                            setState(() => _cari = v.trim().toLowerCase()),
                      ),
                      Expanded(
                        child: TabBarView(
                          children: [for (final p in paket) _daftar(p)],
                        ),
                      ),
                    ],
                  ),
      ),
    );
  }

  Widget _daftar(Paket p) {
    final menu = [
      for (final m in _semuaMenu)
        if (_cari.isEmpty || m.toLowerCase().contains(_cari)) m,
    ];
    final ditutup =
        _semuaMenu.where((m) => _tingkat(p, m) != TingkatAkses.ubah).length;

    return ResponsiveCenter(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(14, 6, 14, 28),
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(
              ditutup == 0
                  ? 'Paket ${p.label} mendapat semua menu.'
                  : '$ditutup menu tidak termasuk paket ${p.label}.',
              style:
                  TextStyle(fontSize: 12.5, color: KaataTheme.mutedOf(context)),
            ),
          ),
          if (menu.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Center(
                child: Text('Tidak ada menu yang cocok.',
                    style: TextStyle(color: KaataTheme.mutedOf(context))),
              ),
            )
          else
            for (final m in menu)
              _BarisPaket(
                judul: m,
                tingkat: _tingkat(p, m),
                onUbah: (t) => _ubah(p, m, t),
              ),
        ],
      ),
    );
  }
}

class _BarisPaket extends StatelessWidget {
  final String judul;
  final TingkatAkses tingkat;
  final ValueChanged<TingkatAkses> onUbah;

  const _BarisPaket({
    required this.judul,
    required this.tingkat,
    required this.onUbah,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(judul,
                style: const TextStyle(
                    fontSize: 13.5, fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            SegmentedButton<TingkatAkses>(
              showSelectedIcon: false,
              style: const ButtonStyle(
                visualDensity: VisualDensity.compact,
                textStyle: WidgetStatePropertyAll(TextStyle(fontSize: 12)),
              ),
              segments: [
                for (final t in TingkatAkses.values)
                  ButtonSegment(value: t, label: Text(t.label)),
              ],
              selected: {tingkat},
              onSelectionChanged: (pilihan) => onUbah(pilihan.first),
            ),
          ],
        ),
      ),
    );
  }
}
