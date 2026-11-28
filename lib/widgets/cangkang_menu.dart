import 'package:flutter/material.dart';

import '../theme.dart';
import 'badged_hub_tile.dart';
import 'hub_group_tile.dart';
import 'hub_menu_tile.dart';
import 'responsive.dart';
import 'tampak_menu.dart';

/// Cangkang menu: rel ikon di layar lebar, drawer di ponsel.
///
/// ── Kenapa ia membaca kartu, bukan daftarnya sendiri ─────────────────
///
/// Isi sidebar DAN isi beranda harus selalu sama. Menuliskan daftar
/// menu kedua di sini berarti dua tempat yang bisa berbeda — dan yang
/// berbeda tidak akan berbunyi: menu yang ditambahkan di beranda cuma
/// tidak muncul di sidebar, dan yang menambahkannya tidak punya alasan
/// memeriksa sidebar.
///
/// Jadi cangkang ini menerima daftar kartu yang SAMA dengan yang
/// dirender beranda, lalu membacanya: [HubMenuTile] dan [BadgedHubTile]
/// jadi satu baris, [HubGroupTile] jadi kelompok yang bisa dibuka.
/// Termasuk `onTap`-nya — jadi tidak ada satu pun tujuan layar yang
/// ditulis dua kali.
///
/// ── Kenapa penyaringan aksesnya dipinjam, bukan diulang ─────────────
///
/// [tileTampak] sudah menjawab "kartu mana yang boleh dilihat peran
/// ini", dan jawabannya sudah dipakai beranda. Menulis ulang
/// penyaringnya di sini berarti dua jawaban untuk satu pertanyaan, dan
/// yang kedua akan ketinggalan pada perubahan hak akses berikutnya.
class CangkangMenu extends StatefulWidget {
  /// Daftar kartu yang sama dengan yang dirender beranda.
  final List<Widget> tiles;

  /// Nama restonya, kalau memang sudah diketahui layar yang memanggil.
  ///
  /// Boleh null. Namanya dimuat [RestoSwitcher] sendiri dari server, dan
  /// menambah satu permintaan jaringan lagi hanya untuk judul sidebar
  /// berarti sidebar yang kosong beberapa detik tiap kali dibuka — demi
  /// satu baris yang sudah terbaca di header beranda.
  final String? namaResto;

  final String namaOrang;
  final String labelPeran;

  /// Isi layarnya — beranda, atau layar mana pun yang sedang dibuka.
  /// Berandanya, dibangun DI DALAM navigator bersarang.
  ///
  /// Builder, bukan widget jadi. Kartu menu beranda menangkap context
  /// tempat ia dibangun, dan `onTap`-nya memanggil `Navigator.of` atas
  /// context itu. Kalau berandanya dibangun DI LUAR cangkang, navigator
  /// yang ditemukan navigator akar — dan layar fiturnya menimpa seluruh
  /// cangkang, persis yang mau dihindari.
  final WidgetBuilder beranda;

  const CangkangMenu({
    super.key,
    this.tiles = const [],
    this.namaResto,
    required this.namaOrang,
    required this.labelPeran,
    required this.beranda,
  });

  /// Dipakai header untuk memunculkan tombol menu — dan hanya kalau
  /// cangkangnya memang ada di atasnya.
  static CangkangMenuState? of(BuildContext context) =>
      context.findAncestorStateOfType<CangkangMenuState>();

  @override
  State<CangkangMenu> createState() => CangkangMenuState();
}

class CangkangMenuState extends State<CangkangMenu> {
  final _kunciScaffold = GlobalKey<ScaffoldState>();

  /// Navigator yang hidup DI DALAM area isi.
  ///
  /// Layar fitur didorong ke sini, bukan ke navigator akar, jadi rel dan
  /// sidebar tetap di tempatnya saat layar berganti. `Navigator.of` di
  /// dalam layar-layar itu menemukan navigator INI — jadi `pop` mereka
  /// kembali ke beranda cangkang, bukan keluar dari aplikasi.
  final _kunciNav = GlobalKey<NavigatorState>();

  /// Judul menu yang sedang terbuka, atau null kalau sedang di beranda.
  ///
  /// Dengan navigator bersarang, isi layar berganti sementara rel tetap
  /// diam. Tanpa penanda ini, rel jadi deretan ikon yang tidak pernah
  /// berubah apa pun yang sedang dibuka — dan orangnya kehilangan
  /// satu-satunya petunjuk sedang di mana.
  String? _aktif;

  /// Mengosongkan [_aktif] begitu navigator bersarang kembali ke akar.
  ///
  /// ⚠ BATASNYA, dan ini disengaja
  ///
  /// Yang dicatat hanya menu yang dibuka LEWAT SIDEBAR. Menu yang
  /// dibuka dari kartu di berandanya tetap muncul tanpa penanda, karena
  /// cangkang tidak punya cara tahu judul layar yang didorong kartu —
  /// `onTap` kartu mendorong rutenya sendiri, tanpa nama.
  ///
  /// Menebaknya jauh lebih buruk daripada mengosongkannya: penanda yang
  /// menyala di menu yang salah membuat orang mencari-cari kenapa
  /// layarnya tidak cocok dengan yang disorot.
  late final _pengamat = _PengamatAkar(() {
    if (mounted) setState(() => _aktif = null);
  });

  /// Kartu menu yang didaftarkan beranda dari dalam.
  List<Widget> _kartuDidaftarkan = const [];

  /// Dipanggil beranda sesudah ia membangun kartunya.
  ///
  /// Lewat pendaftaran, bukan lewat parameter: kartunya harus dibangun
  /// dengan context DI DALAM navigator bersarang supaya `onTap`-nya
  /// menemukan navigator yang benar — dan context itu baru ada sesudah
  /// cangkangnya berdiri.
  void pakaiKartu(List<Widget> kartu) {
    // Daftarnya SELALU diperbarui, gambar ulangnya tidak.
    //
    // Beranda membangun daftar baru tiap kali ia dibangun, jadi
    // membandingkan identitasnya selalu berkata "berbeda": setState →
    // beranda dibangun ulang → daftar baru lagi → setState lagi.
    // Lingkarannya tidak pernah berhenti, dan yang terlihat cuma layar
    // yang membeku.
    //
    // Yang dibandingkan BENTUKNYA — judul dan urutannya. Isinya sendiri
    // tetap ditimpa tiap kali supaya `onTap` yang tersimpan selalu
    // menangkap context terbaru, bukan context yang sudah mati.
    _kartuDidaftarkan = kartu;

    final tanda = _tanda(kartu);
    if (tanda == _tandaKartu) return;
    _tandaKartu = tanda;

    // Pasca-bingkai: setState saat sedang membangun itu terlarang, dan
    // pemanggilnya memang sedang membangun berandanya.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() {});
    });
  }

  String? _tandaKartu;

  static String _tanda(List<Widget> kartu) => [
        for (final w in kartu)
          if (w is HubMenuTile)
            'm:${w.title}'
          else if (w is BadgedHubTile)
            'b:${w.title}'
          else if (w is HubGroupTile)
            'g:${w.title}'
          else
            'x',
      ].join('|');

  List<Widget> get _kartu => _kartuDidaftarkan.isEmpty ? widget.tiles : _kartuDidaftarkan;

  /// Area isi: navigator bersarang dengan berandanya sebagai akar.
  Widget _isi() => Navigator(
        key: _kunciNav,
        observers: [_pengamat],
        onGenerateRoute: (setelan) => MaterialPageRoute(
          settings: setelan,
          builder: widget.beranda,
        ),
      );

  /// Tombol kembali menutup layar di dalam cangkang lebih dulu.
  ///
  /// Tanpa ini, menekan kembali di layar fitur langsung keluar dari
  /// berandanya — atau dari aplikasinya — padahal yang terlihat orang
  /// cuma satu layar di dalam cangkang yang belum ditutup.
  bool _kembali() {
    final nav = _kunciNav.currentState;
    if (nav != null && nav.canPop()) {
      nav.pop();
      return false;
    }
    return true;
  }

  /// Rel yang melebar jadi sidebar penuh. Hanya di layar lebar.
  bool _melebar = false;

  /// Kelompok yang sedang terbuka. Satu saja.
  ///
  /// Membiarkan semuanya terbuka sekaligus mengembalikan daftar panjang
  /// yang justru jadi alasan kelompoknya dibuat.
  String? _grupTerbuka;

  void buka() => _kunciScaffold.currentState?.openDrawer();

  @override
  Widget build(BuildContext context) {
    final lebar = Breakpoints.isWide(context);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (sudah, _) {
        if (sudah) return;
        // Sengaja TIDAK async: menunggu apa pun di sini menyisipkan
        // celah, dan sesudah celah itu `context` boleh jadi sudah mati.
        if (_kembali()) Navigator.of(context).pop();
      },
      child: _badan(context, lebar: lebar),
    );
  }

  Widget _badan(BuildContext context, {required bool lebar}) {
    if (lebar) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _melebar ? _sidebar(context, lebar: 284) : _rel(context),
          Expanded(child: _isi()),
        ],
      );
    }

    // Di ponsel drawer MENIMPA isi, bukan mendorongnya.
    //
    // Rel 76px di layar 390px menyisakan 314px untuk isi: grid dua
    // kolom jatuh jadi satu kolom, dan kasir kehilangan separuh menu
    // yang terlihat sekaligus.
    return Scaffold(
      key: _kunciScaffold,
      drawer: Drawer(
        width: 310,
        child: _sidebar(context, lebar: 310, dalamDrawer: true),
      ),
      body: _isi(),
    );
  }

  // ── Rel ikon ───────────────────────────────────────────────────────

  Widget _rel(BuildContext context) {
    final depan = _barisDepan(context);

    return Container(
      width: 76,
      decoration: BoxDecoration(
        color: KaataTheme.surfaceOf(context),
        border: Border(
          right: BorderSide(color: KaataTheme.borderOf(context)),
        ),
      ),
      child: SafeArea(
        right: false,
        child: Column(
          children: [
            const SizedBox(height: 12),
            Material(
              color: KaataTheme.softFillOf(context),
              borderRadius: BorderRadius.circular(12),
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => setState(() => _melebar = true),
                child: Tooltip(
                  message: 'Buka menu',
                  child: SizedBox(
                    width: 44,
                    height: 44,
                    child: Icon(Icons.menu, size: 20, color: KaataTheme.brandOf(context)),
                  ),
                ),
              ),
            ),
            Divider(
              height: 20,
              indent: 18,
              endIndent: 18,
              color: KaataTheme.borderOf(context),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(vertical: 4),
                children: [
                  for (final e in depan)
                    _IkonRel(
                      entri: e,
                      aktif: e.judul == _aktif,
                      key: ValueKey(e.judul),
                    ),
                ],
              ),
            ),
            // Siapa yang sedang memakai, di kaki rel.
            //
            // Bukan tombol: belum ada layar profil karyawan untuk
            // dituju, dan tombol yang tidak melakukan apa pun lebih
            // buruk daripada tidak ada tombol.
            Padding(
              padding: const EdgeInsets.only(bottom: 12, top: 4),
              child: Tooltip(
                message: '${widget.namaOrang} · ${widget.labelPeran}',
                child: CircleAvatar(
                  radius: 20,
                  backgroundColor: KaataTheme.accent,
                  child: Text(
                    widget.namaOrang.isEmpty
                        ? '?'
                        : widget.namaOrang.characters.first.toUpperCase(),
                    style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF3B2A06)),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Sidebar penuh ──────────────────────────────────────────────────

  Widget _sidebar(BuildContext context, {required double lebar, bool dalamDrawer = false}) {
    final depan = _barisDepan(context);
    final grup = _kelompok(context);

    return Container(
      width: lebar,
      decoration: BoxDecoration(
        color: KaataTheme.surfaceOf(context),
        border: dalamDrawer ? null : Border(right: BorderSide(color: KaataTheme.borderOf(context))),
      ),
      child: SafeArea(
        right: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _kepala(context, dalamDrawer: dalamDrawer),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
                children: [
                  for (final e in depan) _BarisMenu(entri: e, aktif: e.judul == _aktif),
                  if (grup.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(10, 0, 10, 6),
                      child: Text(
                        'KELOMPOK',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 0.9,
                          color: KaataTheme.mutedOf(context),
                        ),
                      ),
                    ),
                    for (final g in grup) _kartuGrup(context, g),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _kepala(BuildContext context, {required bool dalamDrawer}) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 14, 10, 12),
      child: Row(
        children: [
          if (!dalamDrawer)
            IconButton(
              tooltip: 'Tutup menu',
              icon: const Icon(Icons.chevron_left),
              onPressed: () => setState(() => _melebar = false),
            )
          else
            CircleAvatar(
              radius: 20,
              backgroundColor: KaataTheme.accent,
              child: Text(
                widget.namaOrang.isEmpty ? '?' : widget.namaOrang.characters.first.toUpperCase(),
                style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF3B2A06)),
              ),
            ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  widget.namaResto ?? widget.namaOrang,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
                ),
                Text(
                  widget.namaResto == null
                      ? widget.labelPeran
                      : '${widget.namaOrang} · ${widget.labelPeran}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, color: KaataTheme.mutedOf(context)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _kartuGrup(BuildContext context, _Kelompok g) {
    final terbuka = _grupTerbuka == g.judul;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Material(
          color: terbuka ? KaataTheme.softFillOf(context) : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () => setState(() => _grupTerbuka = terbuka ? null : g.judul),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Row(
                children: [
                  Icon(terbuka ? Icons.expand_more : Icons.chevron_right,
                      size: 16, color: KaataTheme.mutedOf(context)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(g.judul,
                        style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
                  ),
                  Text('${g.isi.length}',
                      style: TextStyle(fontSize: 12, color: KaataTheme.mutedOf(context))),
                ],
              ),
            ),
          ),
        ),
        if (terbuka)
          for (final e in g.isi)
            _BarisMenu(
              entri: e,
              menjorok: true,
              aktif: e.judul == _aktif,
            ),
      ],
    );
  }

  // ── Membaca kartu jadi entri ───────────────────────────────────────

  List<_Entri> _barisDepan(BuildContext context) => [
        for (final w in tileTampak(context, _kartu))
          if (_entriDari(w) case final e?) e,
      ];

  List<_Kelompok> _kelompok(BuildContext context) => [
        for (final w in tileTampak(context, _kartu))
          if (w is HubGroupTile)
            _Kelompok(
              judul: w.title,
              isi: [
                for (final anak in tileTampak(context, w.tiles()))
                  if (_entriDari(anak) case final e?) e,
              ],
            ),
      ];

  void _tandai(String judul) {
    // Pasca-bingkai: ini dipanggil dari dalam penangan ketukan, dan
    // layarnya didorong pada bingkai yang sama.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() => _aktif = judul);
    });
  }

  /// Satu kartu jadi satu entri, atau null kalau ia bukan kartu menu.
  _Entri? _entriDari(Widget w) {
    if (w is HubMenuTile) {
      return _Entri(
        judul: w.title,
        ikon: w.icon,
        warna: w.color,
        buka: w.onTap,
        jumlah: w.badgeCount,
        tandai: _tandai,
      );
    }
    if (w is BadgedHubTile) {
      return _Entri(
        judul: w.title,
        ikon: w.icon,
        warna: w.color,
        muatJumlah: w.loadCount,
        buka: () {},
        tujuan: w.destination,
        tandai: _tandai,
      );
    }
    return null;
  }
}

class _Entri {
  final String judul;
  final IconData ikon;
  final Color warna;
  final VoidCallback buka;
  final int jumlah;
  final Future<int> Function()? muatJumlah;
  final Widget Function()? tujuan;

  /// Dipanggil tepat sebelum layarnya dibuka, supaya cangkang tahu menu
  /// mana yang sedang terbuka.
  final void Function(String judul)? tandai;

  const _Entri({
    required this.judul,
    required this.ikon,
    required this.warna,
    required this.buka,
    this.jumlah = 0,
    this.muatJumlah,
    this.tujuan,
    this.tandai,
  });

  void jalankan(BuildContext context) {
    tandai?.call(judul);
    final t = tujuan;
    if (t != null) {
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => t()));
      return;
    }
    buka();
  }
}

/// Memberi tahu saat navigator bersarang kembali ke rute akarnya.
///
/// Menghitung sendiri, bukan membaca `navigator.canPop()`: saat
/// `didPop` dipanggil, rutenya belum tentu sudah terlepas dari
/// tumpukan, jadi `canPop()` di sana masih bisa berkata true untuk rute
/// yang justru sedang ditutup.
class _PengamatAkar extends NavigatorObserver {
  final VoidCallback diAkar;
  int _dalam = 0;

  _PengamatAkar(this.diAkar);

  void _ubah(int selisih) {
    _dalam += selisih;
    if (_dalam <= 1) diAkar();
  }

  @override
  void didPush(Route<dynamic> rute, Route<dynamic>? sebelum) => _dalam += 1;

  @override
  void didPop(Route<dynamic> rute, Route<dynamic>? sebelum) => _ubah(-1);

  @override
  void didRemove(Route<dynamic> rute, Route<dynamic>? sebelum) => _ubah(-1);
}

class _Kelompok {
  final String judul;
  final List<_Entri> isi;

  const _Kelompok({required this.judul, required this.isi});
}

// ── Potongan tampilan ────────────────────────────────────────────────

class _IkonRel extends StatelessWidget {
  final _Entri entri;
  final bool aktif;

  const _IkonRel({required this.entri, required this.aktif, super.key});

  @override
  Widget build(BuildContext context) {
    // Yang sedang terbuka jadi pil bergradasi berikon putih.
    //
    // Warna saja tidak cukup membedakannya: ikon tiap menu sudah
    // berwarna-warni, jadi "yang berwarna" bukan penanda apa pun. Yang
    // membedakan BENTUKNYA — satu-satunya ikon yang berlatar pekat.
    final hiasan = aktif
        ? BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [KaataTheme.brandOf(context), KaataTheme.brandDark],
            ),
            borderRadius: BorderRadius.circular(14),
          )
        : const BoxDecoration();

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 14),
      child: _Penanda(
        entri: entri,
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => entri.jalankan(context),
            child: Tooltip(
              message: entri.judul,
              child: Container(
                width: 48,
                height: 48,
                decoration: hiasan,
                alignment: Alignment.center,
                child: Icon(
                  entri.ikon,
                  size: 22,
                  color: aktif ? Colors.white : entri.warna,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _BarisMenu extends StatelessWidget {
  final _Entri entri;
  final bool menjorok;
  final bool aktif;

  const _BarisMenu({
    required this.entri,
    this.menjorok = false,
    this.aktif = false,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: aktif ? KaataTheme.softFillOf(context) : Colors.transparent,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => entri.jalankan(context),
        child: Padding(
          padding: EdgeInsets.fromLTRB(menjorok ? 36 : 12, 11, 12, 11),
          child: Row(
            children: [
              if (!menjorok) ...[
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(color: entri.warna, shape: BoxShape.circle),
                ),
                const SizedBox(width: 11),
              ],
              Expanded(
                child: Text(
                  entri.judul,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: menjorok ? 13 : 13.5,
                    fontWeight:
                        aktif ? FontWeight.bold : (menjorok ? FontWeight.normal : FontWeight.w600),
                    color: aktif ? KaataTheme.brandOf(context) : null,
                  ),
                ),
              ),
              _Penanda(entri: entri, child: const SizedBox.shrink()),
            ],
          ),
        ),
      ),
    );
  }
}

/// Bulatan merah berangka, kalau memang ada yang menunggu.
///
/// Angkanya dimuat sekali saat dibangun — sama seperti [BadgedHubTile],
/// dan dengan alasan yang sama: memantaunya terus-menerus berarti satu
/// koneksi realtime lagi per baris, mahal untuk sebuah bulatan.
///
/// Gagal memuat sengaja tidak dilaporkan. Menu yang menyambut orang
/// dengan pesan galat karena penandanya gagal dihitung jauh lebih buruk
/// daripada penanda yang tidak muncul.
class _Penanda extends StatefulWidget {
  final _Entri entri;
  final Widget child;

  const _Penanda({required this.entri, required this.child});

  @override
  State<_Penanda> createState() => _PenandaState();
}

class _PenandaState extends State<_Penanda> {
  int _jumlah = 0;

  @override
  void initState() {
    super.initState();
    _jumlah = widget.entri.jumlah;
    _muat();
  }

  Future<void> _muat() async {
    final f = widget.entri.muatJumlah;
    if (f == null) return;
    try {
      final n = await f();
      if (mounted) setState(() => _jumlah = n);
    } catch (_) {
      // Diam, disengaja.
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_jumlah <= 0) return widget.child;

    final lencana = Container(
      constraints: const BoxConstraints(minWidth: 18),
      height: 18,
      padding: const EdgeInsets.symmetric(horizontal: 4),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: const Color(0xFFDC2626),
        borderRadius: BorderRadius.circular(9),
      ),
      child: Text(
        '$_jumlah',
        style: const TextStyle(
          color: Colors.white,
          fontSize: 11,
          fontWeight: FontWeight.bold,
        ),
      ),
    );

    // Di baris menu lencananya berdiri sendiri; di rel ikon ia menempel
    // di pojok ikonnya.
    if (widget.child is SizedBox) return lencana;

    return Stack(
      clipBehavior: Clip.none,
      alignment: Alignment.center,
      children: [
        widget.child,
        Positioned(top: 4, right: 4, child: lencana),
      ],
    );
  }
}
