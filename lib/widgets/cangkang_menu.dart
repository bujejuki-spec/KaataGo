import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../screens/customer_inbox_screen.dart';
import '../screens/inbox_screen.dart';
import '../theme.dart';
import 'hak_cipta.dart';
import 'badged_hub_tile.dart';
import 'hub_group_tile.dart';
import 'hub_menu_tile.dart';
import 'inbox_tile.dart';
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

  /// Dipanggil saat Keluar di kaki sidebar diketuk, dengan context
  /// cangkang — yang hidup selama cangkangnya berdiri.
  final void Function(BuildContext konteks)? keluar;

  /// Isi layarnya — beranda, atau layar mana pun yang sedang dibuka.
  /// Hal-hal yang dulu tinggal di header beranda: pemindah merchant,
  /// tombol tema, penanda paket.
  ///
  /// Pindah ke kepala sidebar karena berandanya kini layar Kasir, dan
  /// layar Kasir tidak punya header hub. Yang paling penting di antara
  /// ketiganya pemindah merchant: owner dua cabang kehilangan satu-
  /// satunya cara berpindah kalau ia ikut hilang.
  ///
  /// Berjajar di bawah nama orangnya: pemindah merchant dan tombol
  /// tema.
  final List<Widget> aksiKepala;

  /// Lencana paket langganan, DI BAWAH barisnya — bukan menyamping.
  ///
  /// Disandingkan dengan pemindah merchant, keduanya berebut lebar yang
  /// sama: nama merchant yang panjang memepet lencananya sampai
  /// terpotong, dan lencana yang terpotong tidak menyebutkan apa pun.
  ///
  /// Di bawah, keduanya punya satu baris penuh masing-masing.
  final Widget? lencanaKepala;

  /// Pintu KaataGo Support, sebagai BARIS MENU di panel — bukan tombol
  /// mengambang.
  ///
  /// Tombol yang mengambang di atas isi menutupi sebagian yang sedang
  /// dikerjakan orangnya, dan di layar kasir yang penuh itu berarti
  /// menutupi menu yang hendak diketuk. Sebagai baris menu ia duduk
  /// bersama menu lain, tempat orang mencarinya.
  final Widget? menuSupport;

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
    this.aksiKepala = const [],
    this.lencanaKepala,
    this.menuSupport,
    required this.namaOrang,
    required this.labelPeran,
    this.keluar,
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

  /// Kartu menu yang didaftarkan beranda dari dalam.
  List<Widget> _kartuDidaftarkan = const [];

  /// ⚠ BATASNYA, dan ini disengaja
  ///
  /// Yang dicatat hanya menu yang dibuka LEWAT SIDEBAR. Cangkang tidak
  /// punya cara tahu judul layar yang didorong sebuah layar dari dalam
  /// dirinya sendiri.
  ///
  /// Menebaknya jauh lebih buruk daripada mengosongkannya: penanda yang
  /// menyala di menu yang SALAH membuat orang mencari-cari kenapa
  /// layarnya tidak cocok dengan yang disorot.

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

  List<Widget> get _kartu =>
      _kartuDidaftarkan.isEmpty ? widget.tiles : _kartuDidaftarkan;

  /// Area isi: navigator bersarang dengan berandanya sebagai akar.
  Widget _isi() => Navigator(
        key: _kunciNav,
        observers: [_pengamat],
        onGenerateRoute: (_) => MaterialPageRoute(
          // Diberi nama supaya pengamat bisa mengenalinya saat sebuah
          // layar ditutup dan berandanya muncul lagi.
          settings: const RouteSettings(name: _namaBeranda),
          builder: widget.beranda,
        ),
      );

  static const _namaBeranda = 'beranda';

  /// Memadamkan penanda saat berandanya muncul kembali.
  ///
  /// Kartu yang punya `destination` MENGGANTI isi, jadi berandanya
  /// dicabut dan penandanya dipadamkan [_keBeranda]. Kartu yang tidak
  /// punya — hanya `onTap` — masih menumpuk di atas beranda, dan
  /// penandanya harus padam saat tumpukan itu ditutup.
  ///
  /// Dikenali dari NAMA rutenya, bukan dari kedalaman tumpukan:
  /// sesudah penggantian, kedalamannya juga 1, dan penjaga yang
  /// menghitung kedalaman akan memadamkan penanda yang baru saja
  /// dinyalakan.
  late final _pengamat = _PengamatBeranda(() {
    if (mounted) setState(() => _aktif = null);
  });

  /// Membuka sebuah menu dari DALAM layar yang sedang terbuka.
  ///
  /// Dipakai layar yang perlu memindahkan orangnya ke menu lain, bukan
  /// sekadar menutup dirinya. Menutup tidak selalu bisa: cangkang
  /// MENGGANTI isinya, jadi layar yang terbuka lewat sidebar tidak
  /// punya rute di bawahnya, dan `maybePop` di sana tidak melakukan
  /// apa-apa sama sekali -- tombolnya ada, ditekan, dan tidak terjadi
  /// apa pun.
  ///
  /// Judulnya ikut ditandai supaya rel menyorot menu yang benar. Tanpa
  /// itu orangnya berpindah layar sementara sorotan tertinggal di menu
  /// sebelumnya.
  void bukaMenu(String judul, Widget Function() layar) {
    _tandai(judul);
    _dorongKeIsi(layar);
  }

  /// Mendorong layar ke navigator BERSARANG, bukan ke akar.
  ///
  /// Sidebar dan rel berdiri DI LUAR navigator bersarang, jadi
  /// `Navigator.of(context)` dari sana menemukan navigator AKAR — dan
  /// layarnya menimpa seluruh cangkang. Yang terlihat: menu yang dibuka
  /// dari sidebar membuat sidebarnya hilang, sementara menu yang dibuka
  /// dari kartu beranda tidak. Dua perilaku untuk satu ketukan.
  void _dorongKeIsi(Widget Function() layar) {
    // Panelnya ditutup dulu: ia menimpa isi, dan membiarkannya terbuka
    // di atas layar yang baru berarti orangnya harus menutup sesuatu
    // yang tidak dia buka.
    _kunciScaffold.currentState?.closeDrawer();
    // MENGGANTI isi, bukan menumpuk di atasnya.
    //
    // Sidebar sudah jadi jalan berpindah menu, jadi tombol kembali di
    // tiap layar cuma mubazir — dan ia muncul semata karena ada rute
    // lain di bawahnya. Tanpa rute di bawah, AppBar tiap layar tidak
    // menggambar panah kembali sama sekali, tanpa satu pun layar perlu
    // diubah.
    //
    // Sub-layar yang didorong layar itu sendiri tetap menumpuk di
    // atasnya, lengkap dengan panah kembalinya — itu memang perlu.
    _kunciNav.currentState?.pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => layar()),
      (_) => false,
    );
  }

  /// Kembali ke berandanya — layar Kasir.
  void _keBeranda() {
    _kunciScaffold.currentState?.closeDrawer();
    setState(() => _aktif = null);
    _kunciNav.currentState?.pushAndRemoveUntil(
      MaterialPageRoute(
        settings: const RouteSettings(name: _namaBeranda),
        builder: widget.beranda,
      ),
      (_) => false,
    );
  }

  /// Tombol kembali menutup layar di dalam cangkang lebih dulu.
  ///
  /// Tanpa ini, menekan kembali di layar fitur langsung keluar dari
  /// berandanya — atau dari aplikasinya — padahal yang terlihat orang
  /// cuma satu layar di dalam cangkang yang belum ditutup.
  bool _kembali() {
    final nav = _kunciNav.currentState;

    // Sub-layar di dalam menu ditutup dulu.
    if (nav != null && nav.canPop()) {
      nav.pop();
      return false;
    }

    // Lalu dari menu mana pun, kembali ke beranda — BUKAN keluar
    // aplikasi. Isi menu mengganti beranda, jadi tanpa baris ini
    // menekan kembali di menu pertama langsung menutup aplikasinya,
    // padahal yang terlihat orang cuma satu layar di dalam cangkang.
    if (_aktif != null) {
      _keBeranda();
      return false;
    }

    return true;
  }

  /// Kelompok yang sedang terbuka. Satu saja.
  ///
  /// Membiarkan semuanya terbuka sekaligus mengembalikan daftar panjang
  /// yang justru jadi alasan kelompoknya dibuat.
  String? _grupTerbuka;

  /// Membuka menunya.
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
        if (!_kembali()) return;

        // Sudah tidak ada yang bisa ditutup DI DALAM cangkang.
        //
        // `Navigator.pop` di sini salah: di beranda, cangkangnya satu-
        // satunya rute navigator akar — mencabutnya menyisakan
        // Navigator kosong, yang digambar HITAM. Yang terlihat orang:
        // menekan kembali di layar kasir membuat aplikasinya jadi
        // layar hitam yang tidak bisa diapa-apakan.
        //
        // Yang benar menyerahkannya ke sistem: Android menutup
        // aplikasinya, persis seperti sebelum cangkang ini ada.
        final nav = Navigator.of(context);
        if (nav.canPop()) {
          nav.pop();
        } else {
          SystemNavigator.pop();
        }
      },
      child: _badan(context, lebar: lebar),
    );
  }

  /// Cangkangnya tidak menggambar bilah atas sendiri.
  ///
  /// Tiap layar sudah punya AppBar-nya — nama orangnya, perannya, dan
  /// emailnya. Bilah kedua di atasnya cuma mengulang hal yang sama dua
  /// kali setinggi dua baris, pada layar yang isinya justru dibatasi
  /// tinggi.
  ///
  /// Pembukanya pun tidak digambar di sini: ia duduk di slot `leading`
  /// AppBar tiap layar, lewat [TombolMenuCangkang]. Tombol yang
  /// ditumpuk di atas AppBar akan menutupi judulnya; yang ditaruh DI
  /// DALAM-nya menggeser judul itu, persis seperti panah kembali yang
  /// dulu ada di sana.
  ///
  /// Drawer, bukan panel yang digambar sendiri: usapan dari tepi,
  /// tombol kembali yang menutupnya lebih dulu, dan jebakan fokus untuk
  /// pembaca layar sudah dibawa Scaffold. Menuliskannya sendiri berarti
  /// menulis ulang keempatnya, dan yang terlewat tidak terlihat sampai
  /// ada yang memakainya dengan cara itu.
  Widget _badan(BuildContext context, {required bool lebar}) {
    return Scaffold(
      key: _kunciScaffold,
      backgroundColor: KaataTheme.backgroundOf(context),
      drawer: Drawer(
        width: lebar ? 320 : 300,
        child: _panelMenu(context),
      ),
      body: _isi(),
    );
  }

  /// Isi panel menu: kelompok, Support, lalu Keluar.
  Widget _panelMenu(BuildContext context) {
    final depan = _barisDepan(context);
    final grup = _kelompok(context);

    return Material(
      color: KaataTheme.surfaceOf(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _kepalaMenu(context),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
              children: [
                // Menu yang berdiri sendiri lebih dulu, baru
                // kelompoknya. Urutannya sama dengan daftar kartu di
                // beranda — orang yang hafal letaknya di satu tempat
                // tidak perlu menghafalnya lagi di tempat lain.
                for (final e in depan)
                  _BarisMenu(entri: e, aktif: e.judul == _aktif),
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
                if (widget.menuSupport != null) ...[
                  const SizedBox(height: 4),
                  widget.menuSupport!,
                ],
                // Versi aplikasinya, kecil, di bawah pintu bantuan.
                //
                // Di sinilah ia dibutuhkan: pertanyaan pertama saat
                // melapor masalah selalu "versinya berapa", dan
                // menyuruh orang membuka Tentang KaataGo untuk
                // menjawabnya berarti menutup layar yang sedang
                // bermasalah.
                const _VersiKecil(),
                // Hak cipta, tepat di bawah versinya.
                //
                // Di layar awal ia hanya terbaca sebelum masuk. Laci
                // ini terbuka dari layar mana pun di dalam aplikasi,
                // jadi di sinilah ia terbaca tanpa harus menggali ke
                // Tentang KaataGo.
                // Rata kiri, sejajar nomor versi di atasnya: padding
                // kirinya 12, sama seperti _VersiKecil.
                const HakCipta(
                  padding: EdgeInsets.fromLTRB(12, 0, 12, 10),
                  rataTengah: false,
                ),
              ],
            ),
          ),
          if (widget.keluar != null) _kakiKeluar(context),
        ],
      ),
    );
  }

  /// Kepala sidebar: siapa yang sedang masuk, dan tombol-tombol yang
  /// dulu tinggal di header beranda hub.
  ///
  /// Tiganya ikut ke sini — pemindah merchant, lencana paket, tombol
  /// tema. Berandanya kini layar Kasir, yang tidak punya header itu;
  /// tanpa dipindahkan, owner dua cabang kehilangan satu-satunya cara
  /// berpindah merchant.
  Widget _kepalaMenu(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: KaataTheme.borderOf(context)),
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 10, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    radius: 20,
                    backgroundColor: KaataTheme.accent,
                    child: Text(
                      widget.namaOrang.isEmpty
                          ? '?'
                          : widget.namaOrang.characters.first.toUpperCase(),
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF3B2A06),
                      ),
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
                          style: const TextStyle(
                              fontSize: 14, fontWeight: FontWeight.bold),
                        ),
                        Text(
                          widget.namaResto == null
                              ? widget.labelPeran
                              : '${widget.namaOrang} · ${widget.labelPeran}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: 12, color: KaataTheme.mutedOf(context)),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (widget.aksiKepala.isNotEmpty) ...[
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: widget.aksiKepala,
                ),
              ],
              if (widget.lencanaKepala != null) ...[
                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.centerLeft,
                  child: widget.lencanaKepala,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _kakiKeluar(BuildContext context) {
    return Material(
      color: KaataTheme.surfaceOf(context),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Divider(height: 1, color: KaataTheme.borderOf(context)),
          InkWell(
            onTap: () {
              _kunciScaffold.currentState?.closeDrawer();
              widget.keluar!(context);
            },
            child: const Padding(
              padding: EdgeInsets.fromLTRB(16, 14, 16, 14),
              child: SafeArea(
                top: false,
                child: Row(
                  children: [
                    Icon(Icons.logout, size: 18, color: Color(0xFFEF4444)),
                    SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'Keluar',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFFEF4444),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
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
            onTap: () =>
                setState(() => _grupTerbuka = terbuka ? null : g.judul),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Row(
                children: [
                  Icon(terbuka ? Icons.expand_more : Icons.chevron_right,
                      size: 16, color: KaataTheme.mutedOf(context)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(g.judul,
                        style: const TextStyle(
                            fontSize: 13.5, fontWeight: FontWeight.w600)),
                  ),
                  Text('${g.isi.length}',
                      style: TextStyle(
                          fontSize: 12, color: KaataTheme.mutedOf(context))),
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

  /// Kelompok yang ada isinya untuk peran ini.
  ///
  /// Isinya sudah disaring hak akses lewat [tileTampak], jadi sebuah
  /// kelompok bisa tinggal nol untuk sebagian peran — Kasir melihat
  /// "Keuangan 0", kelompok yang dibuka hanya untuk menemukan kosong.
  /// Yang kosong tidak digambar sama sekali; angka 0 di sebelah nama
  /// bukan keterangan, cuma undangan ke jalan buntu.
  ///
  /// Judul KELOMPOK ikut hilang kalau semuanya kosong — penjaganya
  /// `grup.isNotEmpty` di build, yang kini melihat daftar tersaring.
  List<_Kelompok> _kelompok(BuildContext context) => [
        for (final w in tileTampak(context, _kartu))
          if (w is HubGroupTile)
            _Kelompok(
              judul: w.title,
              // Urut A–Z, sama dengan halaman kelompoknya. Dua urutan
              // berbeda untuk daftar yang sama membuat orang yang
              // hafal letaknya di satu tempat harus menghafalnya lagi
              // di tempat lain.
              isi: [
                for (final anak in urutNamaMenu(tileTampak(context, w.tiles())))
                  if (_entriDari(anak) case final e?) e,
              ],
            ),
      ].where((g) => g.isi.isNotEmpty).toList();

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
        label: w.label,
        ikon: w.icon,
        warna: w.color,
        buka: w.onTap,
        jumlah: w.badgeCount,
        tujuan: w.destination,
        tandai: _tandai,
        dorong: _dorongKeIsi,
        tutupDrawer: () => _kunciScaffold.currentState?.closeDrawer(),
      );
    }
    // Kartu yang bukan HubMenuTile, tapi MERENDER satu.
    //
    // Sidebar membaca TIPE widget di daftar, bukan apa yang dirender
    // widget itu. InboxTile adalah widget tersendiri yang membangun
    // HubMenuTile di dalam build-nya, jadi pemeriksaan tipe di atas
    // meleset dan kartunya hilang dari sidebar tanpa bunyi apa pun —
    // persis yang terjadi pada Kotak Masuk.
    if (w is InboxTile) {
      return _Entri(
        judul: 'Kotak Masuk',
        ikon: Icons.inbox_outlined,
        warna: const Color(0xFF0EA5E9),
        buka: () {},
        muatJumlah: () =>
            jumlahBelumDibaca(context, forCustomer: w.forCustomer),
        tujuan: () =>
            w.forCustomer ? const CustomerInboxScreen() : const InboxScreen(),
        tandai: _tandai,
        dorong: _dorongKeIsi,
        tutupDrawer: () => _kunciScaffold.currentState?.closeDrawer(),
      );
    }
    if (w is BadgedHubTile) {
      return _Entri(
        judul: w.title,
        label: w.label,
        ikon: w.icon,
        warna: w.color,
        muatJumlah: w.loadCount,
        buka: () {},
        tujuan: w.destination,
        tandai: _tandai,
        dorong: _dorongKeIsi,
        tutupDrawer: () => _kunciScaffold.currentState?.closeDrawer(),
      );
    }
    return null;
  }
}

class _Entri {
  /// Kunci aksesnya, dipakai menandai menu mana yang sedang terbuka.
  final String judul;

  /// Yang ditulis di sidebar. Lihat [HubMenuTile.label].
  final String? label;
  final IconData ikon;
  final Color warna;
  final VoidCallback buka;
  final int jumlah;
  final Future<int> Function()? muatJumlah;
  final Widget Function()? tujuan;

  /// Dipanggil tepat sebelum layarnya dibuka, supaya cangkang tahu menu
  /// mana yang sedang terbuka.
  final void Function(String judul)? tandai;

  /// Mendorong layar ke navigator bersarang milik cangkang.
  final void Function(Widget Function() layar)? dorong;

  /// Menutup drawer di ponsel sesudah menunya diketuk.
  final VoidCallback? tutupDrawer;

  String get teks => label ?? judul;

  const _Entri({
    required this.judul,
    this.label,
    required this.ikon,
    required this.warna,
    required this.buka,
    this.jumlah = 0,
    this.muatJumlah,
    this.tujuan,
    this.tandai,
    this.dorong,
    this.tutupDrawer,
  });

  void jalankan(BuildContext context) {
    tandai?.call(judul);
    final t = tujuan;
    if (t != null) {
      // Lewat pendorong cangkang, BUKAN Navigator.of(context): context
      // di sini milik sidebar, yang berdiri di luar navigator bersarang.
      dorong?.call(t);
      return;
    }
    tutupDrawer?.call();
    buka();
  }
}

/// Memberi tahu saat rute beranda muncul kembali di puncak tumpukan.
class _PengamatBeranda extends NavigatorObserver {
  final VoidCallback diBeranda;

  _PengamatBeranda(this.diBeranda);

  void _periksa(Route<dynamic>? sebelum) {
    if (sebelum?.settings.name == CangkangMenuState._namaBeranda) diBeranda();
  }

  @override
  void didPop(Route<dynamic> rute, Route<dynamic>? sebelum) =>
      _periksa(sebelum);

  @override
  void didRemove(Route<dynamic> rute, Route<dynamic>? sebelum) =>
      _periksa(sebelum);
}

class _Kelompok {
  final String judul;
  final List<_Entri> isi;

  const _Kelompok({required this.judul, required this.isi});
}

// ── Potongan tampilan ────────────────────────────────────────────────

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
                  decoration:
                      BoxDecoration(color: entri.warna, shape: BoxShape.circle),
                ),
                const SizedBox(width: 11),
              ],
              Expanded(
                child: Text(
                  // Yang dibaca orang, bukan kunci aksesnya. Keduanya
                  // sama kecuali untuk menu yang namanya sudah basi
                  // tapi kuncinya tidak bisa diganti -- lihat
                  // MenuWeb.label.
                  entri.teks,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: menjorok ? 13 : 13.5,
                    fontWeight: aktif
                        ? FontWeight.bold
                        : (menjorok ? FontWeight.normal : FontWeight.w600),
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

/// Mendaftarkan kartu beranda ke cangkang, lalu mengembalikannya apa
/// adanya.
///
/// Dipakai langsung di tempat daftarnya ditulis:
///
///     HubMenuLayout(tiles: daftarkanKartu(context, [ ... ]))
///
/// Dipisah jadi variabel lebih dulu juga bisa, tapi daftar menu sebuah
/// hub panjangnya ratusan baris — memindahkannya ke atas `return`
/// adalah perubahan besar yang mudah salah, demi satu pemanggilan.
///
/// Di luar cangkang ia tidak melakukan apa-apa, jadi hub yang sama
/// tetap bisa dibuka sendiri.
List<Widget> daftarkanKartu(BuildContext context, List<Widget> kartu) {
  CangkangMenu.of(context)?.pakaiKartu(kartu);
  return kartu;
}

/// Nomor versi aplikasi, sekecil mungkin.
class _VersiKecil extends StatefulWidget {
  const _VersiKecil();

  @override
  State<_VersiKecil> createState() => _VersiKecilState();
}

class _VersiKecilState extends State<_VersiKecil> {
  String? _versi;

  @override
  void initState() {
    super.initState();
    PackageInfo.fromPlatform().then((info) {
      if (!mounted) return;
      setState(() => _versi = 'v${info.version} (${info.buildNumber})');
    });
  }

  @override
  Widget build(BuildContext context) {
    // Sebelum terbaca ia tidak menyisakan ruang kosong: baris yang
    // muncul belakangan menggeser menu di atasnya, dan yang sedang
    // mengarahkan jari ke Keluar bisa menekan sesuatu yang lain.
    if (_versi == null) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 2),
      child: Text(
        _versi!,
        style: TextStyle(fontSize: 11, color: KaataTheme.mutedOf(context)),
      ),
    );
  }
}
