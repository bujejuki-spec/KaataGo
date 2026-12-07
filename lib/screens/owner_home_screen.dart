import 'rekonsiliasi_screen.dart';
import 'absensi_screen.dart';
import 'absensi_report_screen.dart';
import 'payroll_screen.dart';
import 'tutup_buku_screen.dart';
import 'customer_display_screen.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../db/cash_deposit_repository.dart';
import '../db/order_repository.dart';
import '../db/petty_cash_repository.dart';
import '../providers/auth_provider.dart';
import '../db/billing_repository.dart';
import '../widgets/badged_hub_tile.dart';
import '../widgets/cangkang_menu.dart';
import '../widgets/hub_group_tile.dart';
import '../widgets/hub_menu_tile.dart';
import 'billing_screen.dart';
import 'discount_screen.dart';
import '../widgets/inbox_tile.dart';
import 'cash_deposit_screen.dart';
import 'pembayaran_kaatago_screen.dart';
import 'periksa_pembukuan_screen.dart';
import 'saldo_perusahaan_screen.dart';
import 'terima_pickup_screen.dart';
import 'cashier_shift_screen.dart';
import 'chef_home_screen.dart';
import 'finance_balance_screen.dart';
import 'finance_gateway_settlement_screen.dart';
import 'finance_gl_mapping_screen.dart';
import 'finance_income_screen.dart';
import 'finance_journal_screen.dart';
import 'finance_report_screen.dart';
import 'pending_payment_screen.dart';
import 'pengeluaran_screen.dart';
import 'riwayat_pesanan_screen.dart';
import 'total_saldo_screen.dart';
import 'transfer_saldo_cash_screen.dart';
import 'pos_home_screen.dart';
import 'publish_announcement_screen.dart';
import 'employee_management_screen.dart';
import 'impor_menu_screen.dart';
import 'product_list_screen.dart';
import 'settings_menu_screen.dart';
import 'merchant_report_screen.dart';

/// Layar utama peran Owner: seluruh menu Kasir, Admin, Chef, dan Finance
/// dalam satu tempat.
///
/// Menunya dikelompokkan per bidang alih-alih ditumpuk jadi satu daftar
/// panjang. Dengan tiga belas entri, daftar rata tanpa pengelompokan
/// memaksa orang membaca semuanya untuk menemukan satu — sementara
/// pemilik biasanya sudah tahu dia sedang mengurus penjualan, dapur, atau
/// keuangan.
class OwnerHomeScreen extends StatelessWidget {
  const OwnerHomeScreen({super.key});

  void _open(BuildContext context, Widget screen) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final restoId = auth.restoId;

    // Daftar kartu diangkat jadi satu variabel.
    //
    // Beranda dan sidebar harus selalu menampilkan menu yang sama.
    // Dua daftar yang ditulis terpisah akan berbeda suatu saat, dan
    // bedanya tidak berbunyi: menu yang ditambahkan di satu tempat
    // cuma tidak muncul di tempat lain.
    final kartu = <Widget>[
      // Dibuka dua kali sehari pada dua saat tersibuk: awal shift
      // ketika antrean mulai, dan akhir shift ketika sudah ingin
      // pulang. Menu yang harus dicari di dalam grup pada dua saat
      // itu adalah menu yang dilewati — dan shift yang tidak pernah
      // ditutup membuat seluruh gunanya hilang.
      // Empat menu ini di depan, di luar grup mana pun.
      //
      // Yang membuka beranda mitra sepanjang hari membuka
      // empat hal yang sama: menerima pesanan, melunasi yang
      // menunggu bayar, memantau antrean yang sedang
      // disiapkan, dan membuka/menutup shift. Menu yang
      // harus dicari di dalam grup pada saat tersibuk adalah
      // menu yang dilewati.
      HubMenuTile(
        icon: Icons.point_of_sale,
        title: 'Kasir / Input Pesanan',
        subtitle: 'Pilih produk, checkout, terima pembayaran',
        color: const Color(0xFF10B981),
        onTap: () => _open(context, const PosHomeScreen()),
        destination: () => const PosHomeScreen(),
      ),
      BadgedHubTile(
        icon: Icons.pending_actions_outlined,
        title: 'Pending Payment',
        subtitle: 'Pesanan dari HP customer yang bayar tunai di kasir',
        color: const Color(0xFFF59E0B),
        loadCount: () => restoId == null
            ? Future.value(0)
            : OrderRepository().pendingCashPaymentCount(restoId),
        destination: () => const PendingPaymentScreen(),
      ),
      // Berpenanda, supaya antrean yang tertinggal terlihat
      // dari beranda.
      //
      // Pesanan yang sedang disiapkan tidak bersuara lagi
      // setelah notifikasinya lewat. Tanpa penanda di sini,
      // satu pesanan yang tidak pernah ditandai selesai
      // menggantung sampai ada yang kebetulan membuka
      // layarnya — dan yang menunggunya duduk di meja,
      // bukan di layar.
      BadgedHubTile(
        icon: Icons.soup_kitchen_outlined,
        title: 'Status Pesanan',
        subtitle: 'Antrean masak, cek menu sebelum selesai',
        color: const Color(0xFFEF4444),
        loadCount: () => restoId == null
            ? Future.value(0)
            : OrderRepository().countSedangDisiapkan(restoId),
        destination: () => const ChefHomeScreen(),
      ),
      HubMenuTile(
        icon: Icons.point_of_sale,
        title: 'Shift Kasir',
        subtitle: 'Buka shift, tutup shift, dan hitung uang laci',
        color: const Color(0xFFF59E0B),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const CashierShiftScreen()),
        ),
        destination: () => const CashierShiftScreen(),
      ),
      HubGroupTile(
        icon: Icons.point_of_sale_outlined,
        title: 'Penjualan',
        subtitle: 'Layar pelanggan, pesanan masuk, riwayat kasir',
        color: const Color(0xFF10B981),
        // Tanpa penanda hitungan lagi.
        //
        // Penandanya dulu hitungan Pending Payment, dan
        // menu itu sekarang di depan dengan penandanya
        // sendiri. Dibiarkan di sini, ia jadi angka merah
        // yang menyuruh membuka grup yang isinya tidak ada
        // apa-apa untuk dikerjakan.
        tiles: () => [
          HubMenuTile(
            icon: Icons.tv_outlined,
            title: 'Layar Pelanggan',
            subtitle: 'Buka di perangkat kedua yang menghadap pelanggan',
            color: const Color(0xFF14B8A6),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const CustomerDisplayScreen()),
            ),
            destination: () => const CustomerDisplayScreen(),
          ),
          // Dulu dua kartu: "Pesanan Masuk" (yang masih berjalan) dan
          // "Riwayat Kasir" (yang uangnya lewat laci). Keduanya
          // menjawab pertanyaan yang sama — "pesanan nomor sekian itu
          // apa isinya?" — tapi masing-masing cuma menyimpan separuh
          // jawabannya, dan yang bertanya harus menebak lebih dulu di
          // menu mana ia mencari.
          HubMenuTile(
            icon: Icons.receipt_long_outlined,
            title: 'Riwayat Pesanan',
            subtitle: 'Semua pesanan per tanggal — isi, meja, pelanggan, '
                'cetak ulang struk',
            color: const Color(0xFF4F46E5),
            onTap: () => _open(context, const RiwayatPesananScreen()),
            destination: () => const RiwayatPesananScreen(),
          ),
        ],
      ),
      HubGroupTile(
        icon: Icons.account_balance_wallet_outlined,
        title: 'Keuangan',
        subtitle: 'Saldo perusahaan, tutup buku, rekonsiliasi, GL, laporan',
        color: const Color(0xFF6366F1),
        loadCount: () => _penandaKeuangan(restoId),
        tiles: () => [
          HubMenuTile(
            icon: Icons.trending_up,
            title: 'Pemasukan',
            subtitle: 'Rekap harian, breakdown Tunai/QRIS/Transfer',
            color: const Color(0xFF10B981),
            onTap: () => _open(context, const FinanceIncomeScreen()),
            destination: () => const FinanceIncomeScreen(),
          ),
          BadgedHubTile(
            icon: Icons.account_balance_wallet_outlined,
            title: 'Saldo & Pengeluaran',
            subtitle: 'Penghasilan hari ini, petty cash, dan pengeluarannya',
            color: const Color(0xFF6366F1),
            loadCount: () => restoId == null
                ? Future.value(0)
                : PettyCashRepository().pendingCount(restoId),
            destination: () => const FinanceBalanceScreen(),
          ),
          BadgedHubTile(
            icon: Icons.account_balance_outlined,
            title: 'Setor Saldo Cash',
            subtitle: 'Riwayat setoran & cash pickup berikut buktinya',
            color: const Color(0xFF0EA5E9),
            loadCount: () => restoId == null
                ? Future.value(0)
                : CashDepositRepository().pendingCount(restoId),
            destination: () => const CashDepositScreen(),
          ),
          // Penandanya menghitung uang yang sedang di jalan:
          // sudah keluar laci dan belum diakui diterima siapa
          // pun. Itu angka yang layak mengganggu orang.
          BadgedHubTile(
            icon: Icons.local_shipping_outlined,
            title: 'Terima Cash Pickup',
            subtitle: 'Serah terima uang yang dijemput petugas',
            color: const Color(0xFFF59E0B),
            loadCount: () => restoId == null
                ? Future.value(0)
                : CashDepositRepository().pickupBelumDiterima(restoId),
            destination: () => const TerimaPickupScreen(),
          ),
          // Uang perusahaan, dan di mana ia berada. Berbeda
          // dari Saldo & Pengeluaran, yang menjawab
          // pertanyaan hari ini.
          // Voucher KaataGo yang ditebus di sini dibayar
          // KaataGo ke akun pembayaran merchant. Uangnya sudah
          // lama berjalan sendiri; yang belum ada cuma
          // halaman untuk memeriksanya.
          HubMenuTile(
            icon: Icons.confirmation_number_outlined,
            title: 'Pembayaran dari KaataGo',
            subtitle: 'Voucher yang ditebus di sini dan penggantiannya',
            color: const Color(0xFF8B5CF6),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(
                  builder: (_) => const PembayaranKaataGoScreen()),
            ),
            destination: () => const PembayaranKaataGoScreen(),
          ),
          HubMenuTile(
            icon: Icons.account_balance_wallet_outlined,
            title: 'Saldo Perusahaan',
            subtitle: 'Uang perusahaan: tunai, bank, modal, pengeluaran',
            color: const Color(0xFF14B8A6),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const SaldoPerusahaanScreen()),
            ),
            destination: () => const SaldoPerusahaanScreen(),
          ),
          HubMenuTile(
            icon: Icons.rule_folder_outlined,
            title: 'Periksa Pembukuan',
            subtitle: 'Cari angka yang tidak bisa dijelaskan',
            color: const Color(0xFF14B8A6),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const PeriksaPembukuanScreen()),
            ),
            destination: () => const PeriksaPembukuanScreen(),
          ),
          HubMenuTile(
            icon: Icons.numbers,
            title: 'Mapping GL Account',
            subtitle: 'Nomor akun untuk pemasukan & pengeluaran',
            color: const Color(0xFF8B5CF6),
            onTap: () => _open(context, const FinanceGlMappingScreen()),
            destination: () => const FinanceGlMappingScreen(),
          ),
          HubMenuTile(
            icon: Icons.account_balance_wallet_outlined,
            title: 'Total Saldo',
            subtitle: 'Saldo cash & non-cash, transaksi harian, dan '
                'pengeluarannya',
            color: const Color(0xFF14B8A6),
            onTap: () => _open(context, const TotalSaldoScreen()),
            destination: () => const TotalSaldoScreen(),
          ),
          HubMenuTile(
            icon: Icons.swap_horiz,
            title: 'Transfer Saldo Cash',
            subtitle: 'Pindahkan uang tunai ke rekening — totalnya tetap',
            color: const Color(0xFF0EA5E9),
            onTap: () => _open(context, const TransferSaldoCashScreen()),
            destination: () => const TransferSaldoCashScreen(),
          ),
          HubMenuTile(
            icon: Icons.remove_circle_outline,
            title: 'Pengeluaran',
            subtitle: 'Belanja uang perusahaan — cash atau non-cash, '
                'langsung tanpa persetujuan',
            color: const Color(0xFFEF4444),
            onTap: () => _open(context, const PengeluaranScreen()),
            destination: () => const PengeluaranScreen(),
          ),
          HubMenuTile(
            icon: Icons.credit_card_outlined,
            title: 'Pencairan Gateway',
            subtitle: 'Catat dana QRIS yang masuk rekening & potongannya',
            color: const Color(0xFFEC4899),
            onTap: () => _open(context, const FinanceGatewaySettlementScreen()),
            destination: () => const FinanceGatewaySettlementScreen(),
          ),
          HubMenuTile(
            icon: Icons.menu_book_outlined,
            title: 'Jurnal GL',
            subtitle: 'Pergerakan uang per akun GL, pilih periodenya',
            color: const Color(0xFF14B8A6),
            onTap: () => _open(context, const FinanceJournalScreen()),
            destination: () => const FinanceJournalScreen(),
          ),
        ],
      ),
      HubGroupTile(
        icon: Icons.summarize_outlined,
        title: 'Report',
        subtitle:
            'Laporan Penjualan, Laporan Transaksi, Tutup Buku, Rekonsiliasi Bank',
        color: const Color(0xFF8B5CF6),
        tiles: () => [
          HubMenuTile(
            icon: Icons.insights_outlined,
            title: 'Laporan Penjualan',
            subtitle: 'Menu terlaris, menu tidak laku, dan jam ramai',
            color: const Color(0xFF8B5CF6),
            onTap: () => _open(context, const MerchantReportScreen()),
            destination: () => const MerchantReportScreen(),
          ),
          HubMenuTile(
            icon: Icons.description_outlined,
            title: 'Laporan Transaksi',
            subtitle: 'Cetak laporan per periode, seperti rekening koran',
            color: const Color(0xFF0EA5E9),
            onTap: () => _open(context, const FinanceReportScreen()),
            destination: () => const FinanceReportScreen(),
          ),
          HubMenuTile(
            icon: Icons.event_available_outlined,
            title: 'Tutup Buku',
            subtitle: 'Kunci angka sebuah hari, per metode bayar',
            color: const Color(0xFF0EA5E9),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const TutupBukuScreen()),
            ),
            destination: () => const TutupBukuScreen(),
          ),
          HubMenuTile(
            icon: Icons.compare_arrows,
            title: 'Rekonsiliasi Bank',
            subtitle: 'Cocokkan mutasi rekening dengan catatannya',
            color: const Color(0xFF8B5CF6),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const RekonsiliasiScreen()),
            ),
            destination: () => const RekonsiliasiScreen(),
          ),
        ],
      ),
      HubGroupTile(
        icon: Icons.tune,
        title: 'Pengelolaan',
        subtitle: 'Produk, karyawan, diskon, pengumuman, langganan',
        color: const Color(0xFF8B5CF6),
        tiles: () => [
          HubMenuTile(
            icon: Icons.inventory_2_outlined,
            title: 'Kelola Produk',
            subtitle: 'Produk, kategori, level/varian, dan topping',
            color: const Color(0xFF8B5CF6),
            onTap: () => _open(context, const ProductListScreen()),
            destination: () => const ProductListScreen(),
          ),
          HubMenuTile(
            icon: Icons.upload_file_outlined,
            title: 'Impor Menu',
            subtitle: 'Borongan dari Excel, berikut foto menunya',
            color: const Color(0xFF14B8A6),
            onTap: () => _open(context, const ImporMenuScreen()),
            destination: () => const ImporMenuScreen(),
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
            subtitle: 'Promo per menu, bundling, atau minimum belanja',
            color: const Color(0xFF10B981),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const DiscountScreen()),
            ),
            destination: () => const DiscountScreen(),
          ),
          HubMenuTile(
            icon: Icons.campaign_outlined,
            title: 'Kirim Pengumuman',
            subtitle: 'Blast info & promo ke kotak masuk merchant ini',
            color: const Color(0xFF8B5CF6),
            onTap: () => _open(context, const PublishAnnouncementScreen()),
            destination: () => const PublishAnnouncementScreen(),
          ),
          // Tagihan langganan KaataGo — bukan keuangan resto.
          // Ditaruh di kelompok pengelolaan, bukan di KEUANGAN,
          // supaya tidak tertukar dengan pembukuan restonya
          // sendiri: yang satu uang yang masuk ke resto, yang
          // satu uang yang keluar dari resto ke kami.
          // Berpenanda, karena pita pengingat saja tidak cukup.
          //
          // Pita itu duduk di atas beranda dan ikut tergulung begitu
          // orangnya menggeser layarnya ke bawah. Penanda di kartunya
          // tinggal di tempat yang memang dituju orang yang hendak
          // membayar, dan ia masih di situ sesudah pitanya lewat.
          //
          // restoId ditangkap SAAT kartunya dibangun, bukan dibaca saat
          // diketuk.
          //
          // Closure ini dipanggil dari sidebar, dan sidebar memanggil
          // closure milik daftar kartu yang beranda-nya mungkin sudah
          // tercabut. `context.read` di sana membaca context mati —
          // lalu `?? ''` menelannya jadi BillingScreen tanpa resto, yang
          // terbuka sebagai layar putih kosong tanpa satu pun pesan
          // galat.
          //
          // Tanpa resto, kartunya TIDAK ditampilkan sama sekali.
          //
          // Dua jalan lain sudah dicoba dan keduanya salah.
          // `BillingScreen(restoId: '')` membuka layar putih tanpa satu
          // pun pesan galat. Kartu berdiri dengan onTap yang
          // mengembalikan diri lebih buruk lagi: ia tidak punya
          // destination, jadi membukanya dari sidebar menimpa
          // cangkangnya -- itu yang ditangkap penjaga di
          // test/kartu_punya_tujuan_test.dart.
          //
          // Keadaan ini sesaat saja, dan kartu yang tidak melakukan apa
          // pun saat diketuk tidak menolong siapa pun.
          if (restoId != null)
            BadgedHubTile(
              icon: Icons.receipt_long_outlined,
              title: 'Tagihan Langganan',
              label: 'Biaya Layanan Aplikasi',
              subtitle: 'Biaya per transaksi, bayar VA atau transfer',
              color: const Color(0xFF6366F1),
              loadCount: () =>
                  BillingRepository().tagihanTerbukaCount(restoId),
              destination: () => BillingScreen(restoId: restoId),
            ),
        ],
      ),
      HubMenuTile(
        icon: Icons.settings_outlined,
        title: 'Pengaturan',
        subtitle: 'Info merchant, QR meja, rekening, metode bayar',
        color: const Color(0xFF64748B),
        onTap: () => _open(context, const SettingsMenuScreen()),
        destination: () => const SettingsMenuScreen(),
      ),
      HubMenuTile(
        icon: Icons.fingerprint,
        title: 'Absensi',
        subtitle: 'Absen masuk dan pulang, ajukan izin, slip gaji',
        color: const Color(0xFF8B5CF6),
        onTap: () => _open(context, const AbsensiScreen()),
        destination: () => const AbsensiScreen(),
      ),
      HubMenuTile(
        icon: Icons.badge_outlined,
        title: 'Absensi Karyawan',
        subtitle: 'Rekap kehadiran per periode gaji, cetak PDF & XLSX',
        color: const Color(0xFF0EA5E9),
        onTap: () => _open(context, const AbsensiReportScreen()),
        destination: () => const AbsensiReportScreen(),
      ),
      HubMenuTile(
        icon: Icons.payments_outlined,
        title: 'Payroll',
        subtitle: 'Gaji karyawan, tanggal gajian, potongan & BPJS',
        color: const Color(0xFF10B981),
        onTap: () => _open(context, const PayrollScreen()),
        destination: () => const PayrollScreen(),
      ),
      const InboxTile(),
      const SizedBox(height: 8),
    ];

    // Kartunya didaftarkan ke cangkang, bukan dioper lewat parameter.
    //
    // Daftar ini dibangun DI DALAM navigator bersarang milik cangkang,
    // jadi `onTap` tiap kartu menemukan navigator itu — dan layar yang
    // dibukanya muncul DI DALAM cangkang, bukan menimpanya.
    CangkangMenu.of(context)?.pakaiKartu(kartu);

    // Beranda owner = layar kasir, bukan daftar menu.
    //
    // Menunya sudah ada di sidebar, jadi satu halaman penuh kartu yang
    // mengulang sidebar cuma satu ketukan tambahan sebelum pekerjaan
    // sebenarnya. Kartunya tetap dibangun di atas — cangkang
    // membacanya dari situ — hanya tidak dirender di sini.
    return const PosHomeScreen();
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
