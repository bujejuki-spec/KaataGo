import '../widgets/cangkang_menu.dart';
import '../widgets/penilaian_tile.dart';
import 'customer_display_screen.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../db/cash_deposit_repository.dart';
import '../db/cashier_shift_repository.dart';
import '../db/order_repository.dart';
import '../db/petty_cash_repository.dart';
import '../providers/auth_provider.dart';
import '../theme.dart';
import '../utils/shift_berjalan.dart';
import '../widgets/badged_hub_tile.dart';
import '../widgets/hub_group_tile.dart';
import '../widgets/hub_menu_tile.dart';
import 'discount_screen.dart';
import '../widgets/inbox_tile.dart';
import '../widgets/responsive.dart';
import '../widgets/kaata_logo.dart';
import 'absensi_screen.dart';
import 'cash_deposit_screen.dart';
import 'cashier_shift_screen.dart';
import 'finance_balance_screen.dart';
import 'pending_payment_screen.dart';
import 'pos_home_screen.dart';
import 'chef_home_screen.dart';
import 'riwayat_pesanan_screen.dart';

/// Home screen for the 'kasir' role — styled the same as Admin/Finance/
/// Super Admin's hub (gradient header + colorful menu cards) instead of
/// putting Riwayat Transaksi/Logout as app-bar icons on the ordering
/// screen. "Kasir / Input Pesanan" is itself just a menu tile here —
/// that's where the product grid + checkout flow ([PosHomeScreen]) lives.
class KasirHomeScreen extends StatefulWidget {
  const KasirHomeScreen({super.key});

  @override
  State<KasirHomeScreen> createState() => _KasirHomeScreenState();
}

class _KasirHomeScreenState extends State<KasirHomeScreen> {
  /// Kasir ini sedang memegang shift atau belum.
  ///
  /// Selama belum, berandanya cuma menawarkan tiga hal: membuka shift,
  /// membaca kotak masuk, dan keluar. Sisanya menunggu.
  ///
  /// Bukan pengamanan — servernya sudah menolak hal-hal yang memang
  /// tidak boleh. Ini soal urutan kerja: mencatat penjualan sebelum
  /// laci punya titik awal berarti selisih tutup shift tidak bisa
  /// ditelusuri ke mana pun, dan kasir yang terlanjur melayani sepuluh
  /// pesanan tidak bisa mundur lagi.
  ///
  /// Null berarti belum diketahui. Selama itu yang ditampilkan tetap
  /// yang sempit: menu yang sempat muncul lalu hilang sendiri lebih
  /// membingungkan daripada menu yang datang belakangan.
  bool? _shiftSaya;

  @override
  void initState() {
    super.initState();
    // Ikut penanda mengambang, bukan cuma memeriksa sendiri saat
    // kembali dari layar Shift Kasir. Layar itu bisa dibuka dari
    // pilnya — dan waktu itu layar ini tidak ikut dilewati saat
    // kembali, jadi menunya tetap terbuka padahal shiftnya sudah
    // ditutup.
    ShiftBerjalan.instance.addListener(_ikutPenanda);
    WidgetsBinding.instance.addPostFrameCallback((_) => _periksaShift());
  }

  @override
  void dispose() {
    ShiftBerjalan.instance.removeListener(_ikutPenanda);
    super.dispose();
  }

  void _ikutPenanda() {
    final shift = ShiftBerjalan.instance;
    if (!shift.diketahui || !mounted) return;
    setState(() => _shiftSaya = shift.aktif);
  }

  Future<void> _periksaShift() async {
    final auth = context.read<AuthProvider>();
    final restoId = auth.restoId;
    final emailSaya = auth.user?.email;
    if (restoId == null) {
      if (mounted) setState(() => _shiftSaya = false);
      return;
    }
    try {
      final ringkas = await CashierShiftRepository().ringkasTerbuka(restoId);
      // Penandanya ikut disetel dari sini: kalau tidak, pil "buka shift
      // dulu" baru muncul setelah layar Shift Kasir sempat dibuka —
      // yaitu tepat saat ia sudah tidak diperlukan.
      if (ringkas.milikSaya) {
        await ShiftBerjalan.instance.segarkan(restoId, emailSaya);
      } else {
        ShiftBerjalan.instance.tandaiTutup();
      }
      if (mounted) setState(() => _shiftSaya = ringkas.milikSaya);
    } catch (_) {
      // Gagal bertanya bukan alasan mengunci: kasir yang jaringannya
      // sedang buruk tetap harus bisa bekerja.
      if (mounted) setState(() => _shiftSaya = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final name =
        auth.employeeName?.isNotEmpty == true ? auth.employeeName! : 'Kasir';
    final email = auth.user?.email;
    final restoId = auth.restoId;

    return Scaffold(
      backgroundColor: KaataTheme.backgroundOf(context),
      // Mengambang di beranda, bukan jadi satu tombol lagi di daftar.
      //
      // Yang mencarinya sedang kesulitan — dan orang yang sedang
      // kesulitan tidak menggulir daftar menu mencari jalan mengadu.
      // Fixed header + scrolling menu, rather than a SliverAppBar: with
      // enough entries to scroll, a collapsing app bar took the logo,
      // name and email away with it. Only the menu should move.
      body: Column(
        children: [
          HubHeader(
            logo: const KaataLogo(size: 64),
            title: name,
            subtitle: email == null ? 'Kasir' : 'Kasir • $email',
            colorA: KaataTheme.brand,
            colorB: KaataTheme.brandDark,
            tampilkanTema: true,
            tampilkanPaket: true,
          ),
          Expanded(
            child: HubMenuLayout(
              tiles: daftarkanKartu(context, [
                // Dibuka dua kali sehari pada dua saat tersibuk: awal shift
                // ketika antrean mulai, dan akhir shift ketika sudah ingin
                // pulang. Menu yang harus dicari di dalam grup pada dua saat
                // itu adalah menu yang dilewati — dan shift yang tidak pernah
                // ditutup membuat seluruh gunanya hilang.
                HubMenuTile(
                  icon: Icons.point_of_sale,
                  title: 'Shift Kasir',
                  subtitle: 'Buka shift, tutup shift, dan hitung uang laci',
                  color: const Color(0xFFF59E0B),
                  onTap: () async {
                    await Navigator.of(context).push(
                      MaterialPageRoute(
                          builder: (_) => const CashierShiftScreen()),
                    );
                    // Kembali dari sana, keadaannya mungkin sudah
                    // berubah — shift baru dibuka, atau baru ditutup.
                    _periksaShift();
                  },
                  destination: () => const CashierShiftScreen(),
                ),
                // Di luar gerbang shift, dan itu disengaja: absen masuk
                // terjadi SEBELUM shift dibuka. Menaruhnya di dalam
                // gerbang berarti menyuruh orang membuka shift dulu
                // untuk bisa menyatakan dirinya sudah datang.
                HubMenuTile(
                  icon: Icons.fingerprint,
                  title: 'Absensi',
                  subtitle: 'Absen masuk dan pulang, ajukan izin, slip gaji',
                  color: const Color(0xFF8B5CF6),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const AbsensiScreen()),
                  ),
                  destination: () => const AbsensiScreen(),
                ),
                // Keterangannya tidak lagi di sini melainkan di pil
                // mengambang: keterangan yang ikut tergulir hilang
                // bersama daftarnya, padahal ia yang menjelaskan kenapa
                // daftarnya pendek.
                if (_shiftSaya == true) ...[
                  HubGroupTile(
                    icon: Icons.point_of_sale_outlined,
                    title: 'Penjualan',
                    subtitle: 'Input pesanan, pending payment, riwayat',
                    color: const Color(0xFF10B981),
                    loadCount: () => restoId == null
                        ? Future.value(0)
                        : OrderRepository().pendingCashPaymentCount(restoId),
                    tiles: () => [
                      HubMenuTile(
                        icon: Icons.point_of_sale_outlined,
                        title: 'Kasir / Input Pesanan',
                        subtitle: 'Pilih produk, checkout, terima pembayaran',
                        color: const Color(0xFF10B981),
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(
                              builder: (_) => const PosHomeScreen()),
                        ),
                        destination: () => const PosHomeScreen(),
                      ),
                      HubMenuTile(
                        icon: Icons.tv_outlined,
                        title: 'Layar Pelanggan',
                        subtitle:
                            'Buka di perangkat kedua yang menghadap pelanggan',
                        color: const Color(0xFF14B8A6),
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(
                              builder: (_) => const CustomerDisplayScreen()),
                        ),
                        destination: () => const CustomerDisplayScreen(),
                      ),
                      BadgedHubTile(
                        icon: Icons.pending_actions_outlined,
                        title: 'Pending Payment',
                        subtitle:
                            'Pesanan dari HP customer yang bayar tunai di kasir',
                        color: const Color(0xFFF59E0B),
                        loadCount: () => restoId == null
                            ? Future.value(0)
                            : OrderRepository()
                                .pendingCashPaymentCount(restoId),
                        destination: () => const PendingPaymentScreen(),
                      ),
                      // Kasir ikut melihat Status Pesanan.
                      //
                      // Dialah yang menyatakan sebuah pesanan mulai
                      // disiapkan, jadi dia juga yang paling sering
                      // ditanya pelanggan sudah sampai mana. Menyuruhnya
                      // bertanya ke orang lain untuk menjawab itu cuma
                      // menambah satu orang di antara pertanyaan dan
                      // jawabannya.
                      // Berpenanda, sama seperti di beranda owner.
                      //
                      // Pesanan yang sedang disiapkan tidak bersuara lagi
                      // setelah notifikasinya lewat. Yang menunggunya
                      // duduk di meja, bukan di layar.
                      BadgedHubTile(
                        icon: Icons.room_service_outlined,
                        title: 'Status Pesanan',
                        subtitle:
                            'Yang sedang disiapkan dan yang sudah selesai',
                        color: const Color(0xFF8B5CF6),
                        // `restoId` sudah dipastikan tidak null di atas,
                        // tapi promosinya tidak ikut masuk ke dalam
                        // closure ini — jadi disebut lagi di sini.
                        loadCount: () => restoId == null
                            ? Future.value(0)
                            : OrderRepository().countSedangDisiapkan(restoId),
                        destination: () => const ChefHomeScreen(),
                      ),
                      HubMenuTile(
                        icon: Icons.receipt_long_outlined,
                        title: 'Riwayat Pesanan',
                        subtitle: 'Semua pesanan per tanggal — isi, meja, '
                            'pelanggan, cetak ulang struk',
                        color: const Color(0xFF0EA5E9),
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(
                              builder: (_) => const RiwayatPesananScreen()),
                        ),
                        destination: () => const RiwayatPesananScreen(),
                      ),
                    ],
                  ),
                  HubGroupTile(
                    icon: Icons.account_balance_wallet_outlined,
                    title: 'Keuangan',
                    subtitle:
                        'Saldo hari ini, petty cash, setor & pickup tunai',
                    color: const Color(0xFF6366F1),
                    loadCount: () => _penandaKeuangan(restoId),
                    tiles: () => [
                      BadgedHubTile(
                        icon: Icons.account_balance_wallet_outlined,
                        title: 'Saldo & Pengeluaran',
                        subtitle:
                            'Penghasilan hari ini, tunai di laci, petty cash',
                        color: const Color(0xFF6366F1),
                        loadCount: () => restoId == null
                            ? Future.value(0)
                            : PettyCashRepository().pendingCount(restoId),
                        destination: () => const FinanceBalanceScreen(),
                      ),
                      BadgedHubTile(
                        icon: Icons.account_balance_outlined,
                        title: 'Setor Saldo Cash',
                        subtitle:
                            'Setor ke rekening, atau serahkan ke petugas pickup',
                        color: const Color(0xFF0EA5E9),
                        loadCount: () => restoId == null
                            ? Future.value(0)
                            : CashDepositRepository().pendingCount(restoId),
                        destination: () => const CashDepositScreen(),
                      ),
                    ],
                  ),
                  HubGroupTile(
                    icon: Icons.tune,
                    title: 'Pengelolaan',
                    subtitle: 'Diskon dan promo yang berjalan di merchant ini',
                    color: const Color(0xFF8B5CF6),
                    tiles: () => [
                      HubMenuTile(
                        icon: Icons.local_offer_outlined,
                        title: 'Diskon',
                        subtitle:
                            'Promo per menu, bundling, atau minimum belanja',
                        color: const Color(0xFF10B981),
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(
                              builder: (_) => const DiscountScreen()),
                        ),
                        destination: () => const DiscountScreen(),
                      ),
                    ],
                  ),
                  const PenilaianTile(),
                ],
                const InboxTile(),
              ]),
            ),
          ),
        ],
      ),
    );
  }
}

/// Jumlah pengajuan yang menunggu keputusan di kelompok Keuangan.
///
/// Dijumlahkan supaya penandanya ikut naik ke halaman awal. Menyembunyikan
/// menu di balik pintu juga menyembunyikan titik merahnya — dan titik
/// merah itu satu-satunya cara orang tahu ada yang menunggu tanpa membuka
/// apa pun.
Future<int> _penandaKeuangan(String? restoId) async {
  if (restoId == null) return 0;
  final hasil = await Future.wait([
    PettyCashRepository().pendingCount(restoId),
    CashDepositRepository().pendingCount(restoId),
  ]);
  return hasil.fold<int>(0, (a, b) => a + b);
}
