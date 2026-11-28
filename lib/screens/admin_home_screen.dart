import 'customer_display_screen.dart';
import '../widgets/cangkang_menu.dart';
import 'absensi_screen.dart';
import 'absensi_report_screen.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../db/cash_deposit_repository.dart';
import '../db/order_repository.dart';
import '../db/petty_cash_repository.dart';
import '../providers/auth_provider.dart';
import '../theme.dart';
import '../widgets/badged_hub_tile.dart';
import '../widgets/hub_group_tile.dart';
import '../widgets/hub_menu_tile.dart';
import 'discount_screen.dart';
import '../widgets/inbox_tile.dart';
import '../widgets/responsive.dart';
import '../widgets/resto_switcher.dart';
import '../widgets/kaata_logo.dart';
import 'pending_payment_screen.dart';
import 'pos_home_screen.dart';
import 'publish_announcement_screen.dart';
import 'employee_management_screen.dart';
import 'product_list_screen.dart';
import 'settings_menu_screen.dart';
import 'merchant_report_screen.dart';
import 'riwayat_pesanan_screen.dart';
import 'cash_deposit_screen.dart';
import 'tutup_buku_screen.dart';
import 'cashier_shift_screen.dart';
import 'finance_balance_screen.dart';

/// Home screen for the 'admin' role — styled the same as Finance/Super
/// Admin's hub (gradient header + colorful menu cards) instead of
/// stacking every action as an app bar icon on the ordering screen.
/// "Kasir / Input Pesanan" is itself just a menu tile here — that's
/// where the product grid + checkout flow ([PosHomeScreen]) lives now.
class AdminHomeScreen extends StatelessWidget {
  const AdminHomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final name =
        auth.employeeName?.isNotEmpty == true ? auth.employeeName! : 'Admin';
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
            subtitle: email == null ? 'Admin' : 'Admin • $email',
            colorA: KaataTheme.brand,
            colorB: KaataTheme.brandDark,
            tampilkanTema: true,
            tampilkanPaket: true,
            trailing: const RestoSwitcher(),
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
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                        builder: (_) => const CashierShiftScreen()),
                  ),
                  destination: () => const CashierShiftScreen(),
                ),
                HubGroupTile(
                  icon: Icons.point_of_sale_outlined,
                  title: 'Penjualan',
                  subtitle:
                      'Input pesanan, pesanan masuk, pending payment, riwayat',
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
                          : OrderRepository().pendingCashPaymentCount(restoId),
                      destination: () => const PendingPaymentScreen(),
                    ),
                    // Satu menu, bukan "Pesanan Masuk" + "Riwayat
                    // Kasir". Keduanya menjawab pertanyaan yang sama
                    // dengan separuh jawaban masing-masing.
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
                  subtitle: 'Saldo hari ini, petty cash, setoran, tutup buku',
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
                    // Menutup hari adalah pekerjaan operasional:
                    // memastikan shiftnya sudah ditutup dan angkanya
                    // sudah berhenti bergerak. Rekonsiliasi mutasi bank
                    // sengaja tidak ikut — itu pemeriksaan, dan
                    // pemeriksaan tidak dipegang orang yang sehari-hari
                    // memegang lacinya.
                  ],
                ),
                HubGroupTile(
                  icon: Icons.summarize_outlined,
                  title: 'Report',
                  subtitle: 'Laporan Penjualan, Tutup Buku',
                  color: const Color(0xFF8B5CF6),
                  tiles: () => [
                    HubMenuTile(
                      icon: Icons.insights_outlined,
                      title: 'Laporan Penjualan',
                      subtitle: 'Menu terlaris, menu tidak laku, dan jam ramai',
                      color: const Color(0xFF8B5CF6),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(
                            builder: (_) => const MerchantReportScreen()),
                      ),
                      destination: () => const MerchantReportScreen(),
                    ),
                    HubMenuTile(
                      icon: Icons.event_available_outlined,
                      title: 'Tutup Buku',
                      subtitle: 'Kunci angka sebuah hari, per metode bayar',
                      color: const Color(0xFF0EA5E9),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(
                            builder: (_) => const TutupBukuScreen()),
                      ),
                      destination: () => const TutupBukuScreen(),
                    ),
                  ],
                ),
                HubGroupTile(
                  icon: Icons.tune,
                  title: 'Pengelolaan',
                  subtitle: 'Produk, karyawan, diskon, dan pengumuman',
                  color: const Color(0xFF8B5CF6),
                  tiles: () => [
                    HubMenuTile(
                      icon: Icons.inventory_2_outlined,
                      title: 'Kelola Produk',
                      subtitle: 'Produk, kategori, level/varian, dan topping',
                      color: const Color(0xFF6366F1),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(
                            builder: (_) => const ProductListScreen()),
                      ),
                      destination: () => const ProductListScreen(),
                    ),
                    HubMenuTile(
                      icon: Icons.badge_outlined,
                      title: 'Kelola Karyawan',
                      subtitle: 'Tambah, ubah, dan nonaktifkan akun karyawan',
                      color: const Color(0xFF0EA5E9),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(
                            builder: (_) => const EmployeeManagementScreen()),
                      ),
                      destination: () => const EmployeeManagementScreen(),
                    ),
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
                    HubMenuTile(
                      icon: Icons.campaign_outlined,
                      title: 'Kirim Pengumuman',
                      subtitle:
                          'Blast info & promo ke kotak masuk merchant ini',
                      color: const Color(0xFF8B5CF6),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(
                            builder: (_) => const PublishAnnouncementScreen()),
                      ),
                      destination: () => const PublishAnnouncementScreen(),
                    ),
                  ],
                ),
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
                HubMenuTile(
                  icon: Icons.badge_outlined,
                  title: 'Absensi Karyawan',
                  subtitle:
                      'Rekap kehadiran per periode gaji, cetak PDF & XLSX',
                  color: const Color(0xFF0EA5E9),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                        builder: (_) => const AbsensiReportScreen()),
                  ),
                  destination: () => const AbsensiReportScreen(),
                ),
                const InboxTile(),
                HubMenuTile(
                  icon: Icons.settings_outlined,
                  title: 'Pengaturan',
                  subtitle: 'Info merchant, QR meja, rekening, metode bayar',
                  color: const Color(0xFFEC4899),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                        builder: (_) => const SettingsMenuScreen()),
                  ),
                  destination: () => const SettingsMenuScreen(),
                ),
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
