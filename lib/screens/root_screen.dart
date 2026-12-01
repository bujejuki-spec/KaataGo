import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/auth_provider.dart';
import '../providers/table_session_provider.dart';
import '../utils/logout_confirm.dart';
import '../utils/tautan_meja.dart';
import '../widgets/resto_switcher.dart';
import '../widgets/lencana_paket_aktif.dart';
import '../widgets/language_theme_toggle.dart';
import '../widgets/support_fab.dart';
import '../widgets/cangkang_menu.dart';
import 'admin_home_screen.dart';
import 'chef_home_screen.dart';
import 'customer_home_screen.dart';
import 'finance_home_screen.dart';
import 'hr_home_screen.dart';
import 'kasir_home_screen.dart';
import 'owner_home_screen.dart';
import '../widgets/billing_gate.dart';
import 'role_choice_screen.dart';
import 'super_admin_home_screen.dart';
import 'web_menu.dart';
import 'web_shell_screen.dart';

/// Decides which experience to show:
/// - Admin/Kasir/Chef still signed in (Firebase Auth persists across app
///   restarts) → straight to their role's screen, bypassing the choice
///   screen entirely.
/// - Customer with a still-active table session on this device → straight
///   back into [CustomerHomeScreen] (no re-choosing needed).
/// - Otherwise (logged out employee, or an ended/no session) →
///   [RoleChoiceScreen] to pick Customer or Karyawan.
class RootScreen extends StatefulWidget {
  const RootScreen({super.key});

  @override
  State<RootScreen> createState() => _RootScreenState();
}

class _RootScreenState extends State<RootScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final session = context.read<TableSessionProvider>();
      if (!session.loaded) await session.load();
      if (!mounted) return;
      await _bukaMejaDariAlamat(session);
    });
  }

  /// Meja yang datang dari alamat halaman, bukan dari kamera.
  ///
  /// Inilah pintu masuk pelanggan di web: QR di meja berisi tautan, dan
  /// yang memindainya dengan kamera bawaan HP mendarat di sini dengan
  /// resto dan nomor mejanya menempel di alamat. Tidak ada kamera yang
  /// perlu dibuka aplikasi ini, karena kameranyalah yang mengantar
  /// orangnya ke sini.
  Future<void> _bukaMejaDariAlamat(TableSessionProvider session) async {
    if (!kIsWeb) return;
    final meja = bacaTautanMeja(Uri.base.toString());
    if (meja == null) return;

    // Stiker lama menyimpan slug, bukan uuid. Diterjemahkan dulu —
    // kalau tidak, mejanya dibuka untuk merchant yang id-nya sudah
    // tidak ada, dan yang terlihat cuma menu kosong tanpa penjelasan.
    final restoId = await PetaRestoLama.terjemahkan(meja.restoId);
    if (restoId == null) return;
    // Memindai QR meja yang sama berulang kali — atau sekadar memuat
    // ulang halamannya — tidak boleh memulai sesi baru. Sesi baru
    // berarti pesanan yang sedang berjalan ditinggalkan di sesi lama,
    // dan yang menunggu makanannya kehilangan jejak pesanannya sendiri.
    if (session.hasActiveResto &&
        session.restoId == restoId &&
        session.tableNumber == meja.meja) {
      return;
    }
    await session.setTable(restoId, meja.meja);
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    // Only gate on the one-time app-launch bootstrap check. Deliberately
    // NOT gating on auth.isCheckingRole here — that also flips true for
    // every later role re-check (e.g. a customer optionally logging in
    // from RoleChoiceScreen), and swapping this screen out mid-flow would
    // tear down whatever screen/dialog was mid-await, discarding it.
    // Screens that specifically want a spinner during a role check show
    // one themselves (e.g. the Google sign-in flow in RoleChoiceScreen).
    if (auth.isInitializing) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    // Di web, empat peran meja kerja memakai kerangka sidebar.
    //
    // Kasir dan Chef tidak: keduanya bekerja sambil berdiri, di depan
    // antrean, dengan satu tangan memegang perangkat — dan tidak ada
    // satu pun bagian pekerjaannya yang lebih mudah dengan tetikus.
    // Pelanggan juga tidak: memesan dari meja butuh kamera untuk
    // memindai QR-nya.
    if (kIsWeb && punyaVersiWeb(auth)) {
      final shell = KeyedSubtree(
        key: ValueKey(auth.restoId),
        child: const WebShellScreen(),
      );
      // Gerbang langganannya tetap berlaku, sama seperti di ponsel —
      // kecuali untuk KaataGo Admin, yang justru membuka kuncinya.
      return auth.isSuperAdmin ? shell : BillingGate(child: shell);
    }

    if (auth.isSuperAdmin) return const SuperAdminHomeScreen();

    // Layar peran dibangun ulang sepenuhnya saat resto berganti.
    // Sebagian besar layar membaca restoId sekali di initState dan
    // menyimpan hasilnya; tanpa dipaksa mulai dari awal, berpindah resto
    // akan meninggalkan data cabang lama di layar — persis percampuran
    // yang harus dihindari.
    final home = _homeForRole(auth);
    if (home != null) {
      return KeyedSubtree(key: ValueKey(auth.restoId), child: home);
    }

    // Signed in but not on the employee list — a customer. Their hub is
    // home the same way each role's screen is, so a restart lands there
    // instead of asking "Customer or Resto?" again. CustomerHomeScreen
    // decides for itself whether to show the hub, the chooser, or the
    // menu, based on whether a resto session is active.
    if (auth.isLoggedIn) return const CustomerHomeScreen();

    final session = context.watch<TableSessionProvider>();
    if (!session.loaded) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (session.hasActiveResto) return const CustomerHomeScreen();
    return const RoleChoiceScreen();
  }

  /// Keluar dari akun, dipanggil cangkang dengan context-nya sendiri.
  Future<void> _keluarAkun(BuildContext context) async {
    if (!await confirmLogout(context)) return;
    if (!context.mounted) return;
    await context.read<AuthProvider>().signOut();
    // Tidak ada popUntil di sini: RootScreen membangun ulang dirinya
    // begitu AuthProvider berubah, dan cangkangnya ikut tercabut.
  }

  /// Cangkang untuk peran selain Owner.
  CangkangMenu _cangkang(
    AuthProvider auth,
    String peran,
    WidgetBuilder beranda,
  ) =>
      CangkangMenu(
        namaOrang:
            auth.employeeName?.isNotEmpty == true ? auth.employeeName! : peran,
        labelPeran: peran,
        // Ketiganya pindah ke sidebar bersama hilangnya header hub.
        //
        // Beranda Admin dan Kasir kini layar Kasir, yang tidak punya
        // header itu. Tanpa dipindahkan ke sini, admin dua cabang
        // kehilangan satu-satunya cara berpindah merchant — dan tidak
        // ada satu pun tempat lain untuk mengganti tema.
        aksiKepala: const [
          RestoSwitcher(diAtasGradien: false),
          ThemeToggle(),
        ],
        lencanaKepala: const LencanaPaketAktif(),
        menuSupport: const SupportFab(sebagaiBaris: true),
        keluar: _keluarAkun,
        beranda: beranda,
      );

  Widget? _homeForRole(AuthProvider auth) {
    // Keenam peran resto dibungkus satu gerbang langganan. Dipasang di
    // sini, bukan di dalam tiap layar: lima pemasangan berarti lima
    // tempat yang bisa terlewat, dan yang terlewat tidak akan terlihat
    // sampai ada resto menunggak yang kebetulan memakai peran itu.
    //
    // Super Admin sengaja di luar — dialah yang membuka kuncinya.
    final home = switch (auth) {
      // Owner dibungkus cangkang menu: rel ikon di layar lebar,
      // drawer di ponsel, dan navigator bersarang supaya layar fitur
      // muncul DI DALAM cangkang alih-alih menimpanya.
      //
      // Dipasang di sini, bukan di dalam OwnerHomeScreen: berandanya
      // harus dibangun DI DALAM navigator bersarang itu, dan berandanya
      // tidak bisa membungkus dirinya sendiri dari dalam.
      _ when auth.isOwner => CangkangMenu(
          namaOrang: auth.employeeName?.isNotEmpty == true
              ? auth.employeeName!
              : 'Owner',
          labelPeran: 'Owner',
          // Tiga hal yang dulu tinggal di header beranda hub.
          //
          // Berandanya kini layar Kasir, yang tidak punya header itu.
          // Tanpa dipindahkan ke sini, owner dua cabang kehilangan
          // satu-satunya cara berpindah merchant.
          aksiKepala: const [
            // Pemindah merchant diberi tahu ia TIDAK di atas gradasi:
            // putih-di-atas-putih di tema terang berarti tidak terlihat
            // sama sekali.
            RestoSwitcher(diAtasGradien: false),
            ThemeToggle(),
          ],
          // Lencana paket di bawah barisnya, bukan menyamping —
          // disandingkan, nama merchant yang panjang memepetnya sampai
          // terpotong.
          lencanaKepala: const LencanaPaketAktif(),
          menuSupport: const SupportFab(sebagaiBaris: true),
          // Keluar dipegang cangkang, bukan kartu beranda — kartunya
          // menangkap context beranda, yang mati begitu satu menu
          // dibuka.
          keluar: _keluarAkun,
          beranda: (_) => const OwnerHomeScreen(),
        ),
      // Admin dan Kasir dibungkus cangkang yang sama.
      //
      // Berandanya tetap hub masing-masing, bukan diganti layar kasir:
      // yang mereka buka pertama kali memang daftar menunya, dan
      // menggantinya akan memindahkan tempat kerja orang tanpa diminta.
      //
      // aksiKepala kosong: header hub mereka sudah membawa pemindah
      // merchant, lencana paket, dan tombol tema. Menaruhnya lagi di
      // sidebar berarti dua tempat untuk satu setelan.
      _ when auth.isAdmin =>
        _cangkang(auth, 'Admin', (_) => const AdminHomeScreen()),
      _ when auth.isKasir =>
        _cangkang(auth, 'Kasir', (_) => const KasirHomeScreen()),
      // Dapur tidak: layarnya satu antrean penuh yang dibaca dari
      // seberang ruangan, dan tidak ada menu kedua untuk dituju.
      _ when auth.isChef => const ChefHomeScreen(),
      // Finance dan HR tetap bentuk lama: daftar kartu polos, tanpa
      // sidebar. Keduanya membuka sedikit menu dan jarang berpindah di
      // tengah pekerjaan — cangkang menambah satu lapisan untuk
      // perpindahan yang memang tidak terjadi.
      _ when auth.isFinance => const FinanceHomeScreen(),
      _ when auth.isHr => const HrHomeScreen(),
      _ => null,
    };
    return home == null ? null : BillingGate(child: home);
  }
}
