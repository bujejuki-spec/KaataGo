import 'dart:async';
import 'package:flutter/material.dart';
import 'absensi_report_screen.dart';
import 'payroll_screen.dart';
import 'package:provider/provider.dart';

import '../db/announcement_repository.dart';
import '../db/support_repository.dart';
import '../providers/auth_provider.dart';
import '../utils/akses_menu.dart';
import '../utils/menu_dimatikan.dart';
import 'billing_discount_screen.dart';
import 'billing_screen.dart';
import 'cash_deposit_screen.dart';
import 'cashier_shift_screen.dart';
import 'category_management_screen.dart';
import 'discount_screen.dart';
import 'bank_account_screen.dart';
import 'pembayaran_kaatago_screen.dart';
import 'periksa_pembukuan_screen.dart';
import 'saldo_perusahaan_screen.dart';
import 'super_admin_uam_paket_screen.dart';
import 'super_admin_uam_screen.dart';
import 'terima_pickup_screen.dart';
import 'rekonsiliasi_screen.dart';
import 'tutup_buku_screen.dart';
import 'employee_management_screen.dart';
import 'finance_balance_screen.dart';
import 'finance_gateway_settlement_screen.dart';
import 'finance_gl_mapping_screen.dart';
import 'finance_income_screen.dart';
import 'finance_journal_screen.dart';
import 'finance_report_screen.dart';
import 'inbox_screen.dart';
import 'katalog_siap.dart';
import 'level_management_screen.dart';
import 'market_report_screen.dart';
import 'merchant_report_screen.dart';
import 'pending_payment_screen.dart';
import 'pengeluaran_screen.dart';
import 'riwayat_pesanan_screen.dart';
import 'tautan_situs_screen.dart';
import 'total_saldo_screen.dart';
import 'transfer_saldo_cash_screen.dart';
import 'product_list_screen.dart';
import 'payment_info_screen.dart';
import 'promo_banner_screen.dart';
import 'publish_announcement_screen.dart';
import 'restaurant_info_screen.dart';
import 'restaurant_manage_list_screen.dart';
import 'settings_screen.dart';
import 'super_admin_billing_screen.dart';
import 'super_admin_pendapatan_screen.dart';
import 'super_admin_pks_screen.dart';
import 'super_admin_finance_screen.dart';
import 'support_admin_screen.dart';
import 'table_qr_generator_screen.dart';
import 'voucher_screen.dart';
import '../db/resto_platform.dart';
import '../utils/tab_terlihat.dart';

/// Satu tujuan di sidebar web.
class MenuWeb {
  final IconData ikon;

  /// KUNCI hak aksesnya, dan sekaligus label bawaannya.
  ///
  /// Tersimpan sebagai baris di `menu_access` untuk tiap merchant dan
  /// tiap peran. Menggantinya berarti setiap setelan UAM yang menunjuk
  /// nama lama jadi menunjuk menu yang tidak ada -- merchant kehilangan
  /// akses yang pernah diberikan, tanpa satu pun galat yang
  /// menjelaskan sebabnya.
  ///
  /// Jadi: untuk mengubah yang TERLIHAT, pakai [label]. Jangan sentuh
  /// yang ini.
  final String judul;

  /// Yang dibaca orang, kalau berbeda dari [judul].
  ///
  /// Ada karena satu nama bisa basi tanpa kuncinya ikut berganti.
  /// "Tagihan Langganan" sudah tidak benar sejak tagihan KaataGo
  /// dihitung per transaksi, bukan per bulan -- tapi kuncinya tidak
  /// bisa diganti tanpa mencabut akses orang.
  final String? label;

  final Widget Function() layar;

  /// Judul kelompok di atasnya. Null berarti menyambung kelompok
  /// sebelumnya.
  final String? kelompok;

  /// Berapa hal yang menunggu dibaca di balik menu ini.
  ///
  /// Angkanya ditempel di sidebar. Tanpa ini, tanda "1 belum dibaca"
  /// hanya terlihat sesudah menunya dibuka — padahal justru itu yang
  /// seharusnya membuat orang membukanya.
  ///
  /// Aliran, bukan sekali hitung. Angka yang diperbarui berkala selalu
  /// tertinggal sebanyak selang waktunya, dan yang menunggu jawaban
  /// membaca keterlambatan itu sebagai "harus muat ulang dulu".
  final Stream<int> Function(AuthProvider auth)? belumDibaca;

  const MenuWeb({
    required this.ikon,
    required this.judul,
    required this.layar,
    this.label,
    this.kelompok,
    this.belumDibaca,
  });

  /// Yang ditulis di layar.
  String get teks => label ?? judul;
}

/// Percakapan yang menunggu jawaban KaataGo Admin.
///
/// Dihitung dari aliran tiket yang sama dengan yang dipakai layar
/// Customer Service — bukan permintaan terpisah. Dua sumber untuk satu
/// angka akan berbeda cepat atau lambat, dan yang berbeda dengan isi
/// layarnya sendiri adalah yang lebih membingungkan.
Stream<int> _supportBelumDibaca(AuthProvider auth) => _penandaBerkala(
      'tiket:${auth.user?.email}',
      () => SupportRepository().hitungBelumDibaca(),
    );

/// Pengumuman yang belum dibaca di Kotak Masuk.
///
/// Ditanyakan berkala, bukan dialirkan. Kotak masuk tidak punya
/// langganan realtime seperti tiket support: bacaannya digabung dari
/// dua tabel — pengumumannya sendiri dan catatan siapa sudah membaca
/// yang mana — dan itu tidak bisa dijadikan satu stream Postgres.
///
/// Empat puluh detik dipilih karena pengumuman bukan percakapan.
/// Sesuatu yang terbit sekali sehari tidak butuh angka yang bergerak
/// dalam hitungan detik, dan menanyakannya lebih sering hanya menambah
/// permintaan yang jawabannya hampir selalu sama.
Stream<int> _inboxBelumDibaca(AuthProvider auth) {
  final email = auth.user?.email;
  if (email == null) return const Stream.empty();
  final repo = AnnouncementRepository();
  return _penandaBerkala(
    'inbox:$email:${auth.restoId}',
    () => repo.hitungBelumDibaca(email, restoId: auth.restoId),
  );
}

/// Bertanya berkala, dan berhenti saat tabnya tidak terlihat.
///
/// ── Kenapa berkala, bukan dialirkan ─────────────────────────────────
///
/// Yang dijanjikan penanda ini cuma "ada yang baru". Langganan realtime
/// demi itu berarti koneksi hidup sepanjang aplikasi terbuka, di layar
/// mana pun, dan untuk kotak masuk bahkan tidak mungkin: bacaannya
/// menggabung dua tabel.
///
/// ── Kenapa berhenti saat tersembunyi ────────────────────────────────
///
/// Di ponsel, bertanya berkala berhenti sendiri saat aplikasinya
/// ditutup. Di konsol web tidak: satu tab yang dibiarkan terbuka
/// semalaman bertanya sampai pagi kepada layar yang tidak ditatap
/// siapa pun. Dengan penghitungnya di server jawabannya memang sudah
/// belasan byte, tapi permintaan yang tidak perlu tetap tidak perlu.
///
/// ── Kenapa satu menit ───────────────────────────────────────────────
///
/// Dulu empat puluh detik, dipilih saat satu kali tanya berarti
/// mengunduh seluruh kotak masuk. Sekarang biayanya hampir nol, tapi
/// pengumuman dan pengaduan bukan percakapan — satu menit terlambat
/// mengetahuinya tidak merugikan siapa pun.
///
/// ── Kenapa dibagi, bukan satu per penanda ───────────────────────────
///
/// Angka yang sama dipasang di dua tempat: butir sidebar, dan kartunya
/// di Beranda. Sidebar konsol web tidak bisa disembunyikan, jadi
/// selama orangnya berada di Beranda — halaman tempat tab biasanya
/// ditinggal — keduanya hidup bersamaan, dan tanpa ini masing-masing
/// punya pendetaknya sendiri. Dua penanda jadi empat permintaan.
///
/// Yang dibagi satu perulangan per kunci. Kuncinya memuat email dan
/// resto, jadi orang yang berbeda tidak pernah melihat angka orang
/// lain lewat ingatan ini.
Stream<int> _penandaBerkala(String kunci, Future<int> Function() hitung) =>
    _PendetakPenanda.untuk(kunci, hitung).aliran;

/// Satu perulangan, banyak pendengar.
class _PendetakPenanda {
  _PendetakPenanda._(this._hitung) {
    _keran = StreamController<int>.broadcast(
      onListen: _mulai,
      onCancel: () {
        // Tidak ada lagi yang melihat. Perulangannya berhenti di
        // pemeriksaan berikutnya, dan angka terakhir tetap diingat
        // untuk pendengar berikutnya.
        _jalan = false;
      },
    );
  }

  static final _semua = <String, _PendetakPenanda>{};

  static _PendetakPenanda untuk(String kunci, Future<int> Function() hitung) =>
      _semua.putIfAbsent(kunci, () => _PendetakPenanda._(hitung));

  final Future<int> Function() _hitung;
  late final StreamController<int> _keran;
  bool _jalan = false;
  int? _terakhir;

  /// Angka terakhir yang diketahui langsung diberikan ke pendengar
  /// baru. Tanpa itu, berpindah halaman membuat penandanya berkedip
  /// kosong sebentar — dan yang melihatnya membacanya sebagai "pesan
  /// barunya sudah hilang".
  Stream<int> get aliran async* {
    final awal = _terakhir;
    if (awal != null) yield awal;
    yield* _keran.stream;
  }

  Future<void> _mulai() async {
    if (_jalan) return;
    _jalan = true;
    while (_jalan) {
      try {
        final n = await _hitung();
        _terakhir = n;
        if (!_keran.isClosed) _keran.add(n);
      } catch (_) {
        // Jaringan sedang tidak bisa dihubungi. Angka yang terakhir
        // diketahui lebih berguna daripada penanda yang hilang.
      }
      await TabTerlihat.instance.jedaLalu(const Duration(minutes: 1));
    }
  }
}

/// Pembukuan KaataGo sendiri, bukan pembukuan merchant — ketiganya
/// selalu menunjuk baris platform di tabel `restaurants`.
///
/// Idnya dicari dulu, bukan ditulis di sini; lihat [RestoPlatform].
/// Karena itu ketiganya tidak lagi `const`.
Widget _saldoKaataGo() => PemuatRestoPlatform(
      judul: 'Saldo & Pengeluaran',
      bangun: (id) => FinanceBalanceScreen(restoId: id),
    );
Widget _mappingKaataGo() => PemuatRestoPlatform(
      judul: 'Mapping GL Account',
      bangun: (id) => FinanceGlMappingScreen(restoId: id),
    );
Widget _jurnalKaataGo() => PemuatRestoPlatform(
      judul: 'Jurnal GL KaataGo',
      bangun: (id) => FinanceJournalScreen(restoId: id),
    );

/// Tagihan langganan butuh tahu cabang mana yang sedang dibuka.
Widget _tagihan() => Builder(builder: (context) {
      final restoId = context.watch<AuthProvider>().restoId;
      if (restoId == null) {
        return const Scaffold(
          body: Center(child: Text('Pilih merchant dulu.')),
        );
      }
      return BillingScreen(restoId: restoId);
    });

/// Kategori dan Level berdiri sendiri di sidebar, tanpa induk Kelola
/// Produk yang biasanya memuatkan datanya lebih dulu.
Widget _kategori() => const KatalogSiap(
      judul: 'Kategori',
      child: CategoryManagementScreen(),
    );
Widget _level() => const KatalogSiap(
      judul: 'Level',
      child: LevelManagementScreen(),
    );

/// Menu sidebar untuk tiap peran yang punya versi web.
///
/// Ditulis sebagai daftar datar, bukan disalin dari beranda ponselnya.
/// Beranda ponsel menumpuk menunya di balik kelompok karena layarnya
/// sempit — di layar lebar tumpukan itu justru menyembunyikan hal yang
/// muat ditampilkan seluruhnya.
///
/// Kasir dan Chef sengaja tidak ada. Keduanya bekerja sambil berdiri, di
/// depan antrean, dengan satu tangan memegang perangkat — dan tidak ada
/// satu pun bagian pekerjaannya yang lebih mudah dengan tetikus.
List<MenuWeb> menuWebUntuk(AuthProvider auth) {
  // Pembukuan KaataGo tidak ikut disaring: namanya kebetulan sama
  // ("Saldo & Pengeluaran") tapi uangnya milik platform, bukan
  // merchant.
  if (auth.isSuperAdmin) return _superAdmin;

  List<MenuWeb> merchant(List<MenuWeb> daftar) => [
        for (final m in daftar)
          if (menuMerchantAktif(m.judul)) m
      ];

  if (auth.isOwner) return merchant(_owner);
  if (auth.isAdmin) return merchant(_admin);
  if (auth.isFinance) return merchant(_finance);
  if (auth.isHr) return merchant(_hr);
  return const [];
}

/// Rekening KaataGo sendiri — tujuan transfer tagihan langganan.
///
/// Layar yang sama dengan rekening merchant, cuma restonya yang disebut.
/// Rekening platform tidak menempel ke merchant mana pun, jadi tanpa
/// menu ini tidak ada satu layar pun yang bisa membuatnya — dan merchant
/// yang ditagih lewat transfer melihat kolom rekening kosong.
Widget _rekeningKaataGo() => PemuatRestoPlatform(
      judul: 'Rekening KaataGo',
      bangun: (id) => BankAccountScreen(
        restoId: id,
        judul: 'Rekening KaataGo',
      ),
    );

/// Menyaring daftar menu menurut akses, tanpa kehilangan judul
/// kelompoknya.
///
/// Judul kelompok menempel pada menu PERTAMA kelompok itu. Kalau yang
/// pertama yang dicabut, judulnya ikut hilang dan sisa isinya menyatu ke
/// kelompok di atasnya — jadi labelnya diteruskan ke menu berikutnya
/// yang selamat. Kelompok yang seluruh isinya dicabut hilang seluruhnya,
/// judul dan semuanya.
List<MenuWeb> saringMenuWeb(BuildContext context, List<MenuWeb> semua) {
  final hasil = <MenuWeb>[];
  String? tertunda;
  for (final m in semua) {
    if (m.kelompok != null) tertunda = m.kelompok;
    if (!bolehLihatMenu(context, m.judul)) continue;
    hasil.add(tertunda == null
        ? m
        : MenuWeb(
            ikon: m.ikon,
            judul: m.judul,
            // Ikut dibawa. Tertinggal di sini, labelnya hilang hanya
            // untuk menu yang kebetulan membuka kelompok baru -- satu
            // menu bernama lama di tengah daftar yang sudah berganti
            // nama.
            label: m.label,
            layar: m.layar,
            kelompok: tertunda,
            belumDibaca: m.belumDibaca,
          ));
    tertunda = null;
  }
  return hasil;
}

/// Pintasan ke seluruh menu, sebagai halaman pertama.
///
/// Sidebar sudah memuat semuanya, jadi ini bukan satu-satunya jalan ke
/// mana pun — dan memang bukan itu gunanya. Yang baru masuk menghadapi
/// dua puluh baris teks sempit di kiri layar dan ruang kosong yang
/// jauh lebih luas di sebelahnya; halaman ini memakai ruang itu untuk
/// menunjukkan apa saja yang ada, dengan ukuran yang bisa dibaca
/// sekilas.
///
/// Layarnya dirakit kerangka web, bukan di sini: menekan kartunya harus
/// memindahkan pilihan di sidebar, dan yang memegang pilihan itu
/// kerangkanya.
const menuBerandaWeb = MenuWeb(
  ikon: Icons.home_outlined,
  judul: 'Beranda',
  layar: _berandaKosong,
);

Widget _berandaKosong() => const SizedBox.shrink();

/// Peran ini punya versi webnya sendiri.
bool punyaVersiWeb(AuthProvider auth) => menuWebUntuk(auth).isNotEmpty;

const _superAdmin = <MenuWeb>[
  MenuWeb(
    kelompok: 'Merchant',
    ikon: Icons.storefront_outlined,
    judul: 'List Merchant',
    layar: RestaurantManageListScreen.new,
  ),
  MenuWeb(
    ikon: Icons.description_outlined,
    judul: 'Nomor PKS',
    layar: SuperAdminPksScreen.new,
  ),
  MenuWeb(
    ikon: Icons.badge_outlined,
    judul: 'Kelola Karyawan',
    layar: EmployeeManagementScreen.new,
  ),
  MenuWeb(
    ikon: Icons.account_balance_outlined,
    judul: 'Rekening Perusahaan',
    layar: BankAccountScreen.new,
  ),
  MenuWeb(
    ikon: Icons.workspace_premium_outlined,
    judul: 'Akses Menu per Paket',
    layar: SuperAdminUamPaketScreen.new,
  ),
  MenuWeb(
    ikon: Icons.admin_panel_settings_outlined,
    judul: 'Akses Menu (UAM)',
    layar: SuperAdminUamScreen.new,
  ),
  MenuWeb(
    kelompok: 'Keuangan',
    ikon: Icons.account_balance_wallet_outlined,
    judul: 'Rekening KaataGo',
    layar: _rekeningKaataGo,
  ),
  MenuWeb(
    ikon: Icons.receipt_long_outlined,
    judul: 'Billing Merchant',
    layar: SuperAdminBillingScreen.new,
  ),
  MenuWeb(
    ikon: Icons.trending_up,
    judul: 'Pendapatan Biaya Layanan',
    layar: SuperAdminPendapatanScreen.new,
  ),
  // Isi hub Finance KaataGo dibongkar ke sidebar.
  //
  // Hub bertingkat masuk akal di ponsel: layarnya sempit, jadi tujuh
  // tujuan disembunyikan di balik satu kartu. Di sidebar yang memang
  // memuat semuanya, kartu itu berubah jadi ketukan tambahan menuju
  // daftar yang seharusnya sudah terlihat sejak awal — dan tujuh
  // tujuan itu jadi satu-satunya bagian aplikasi yang tidak bisa
  // dicapai langsung dari kiri layar.
  MenuWeb(
    ikon: Icons.history,
    judul: 'Riwayat Langganan',
    label: 'Riwayat Biaya Layanan',
    layar: BillingHistoryScreen.new,
  ),
  MenuWeb(
    ikon: Icons.local_offer_outlined,
    judul: 'Diskon Langganan',
    label: 'Diskon Biaya Layanan',
    layar: BillingDiscountScreen.new,
  ),
  MenuWeb(
    ikon: Icons.card_giftcard,
    judul: 'Voucher Pelanggan',
    layar: VoucherScreen.new,
  ),
  MenuWeb(
    kelompok: 'Pembukuan KaataGo',
    ikon: Icons.account_balance_wallet_outlined,
    judul: 'Saldo & Pengeluaran',
    layar: _saldoKaataGo,
  ),
  MenuWeb(
    ikon: Icons.numbers,
    judul: 'Mapping GL Account',
    layar: _mappingKaataGo,
  ),
  MenuWeb(
    ikon: Icons.menu_book_outlined,
    judul: 'Jurnal GL KaataGo',
    layar: _jurnalKaataGo,
  ),
  MenuWeb(
    ikon: Icons.travel_explore,
    judul: 'Jurnal GL Semua Merchant',
    layar: AllRestoJournalScreen.new,
  ),
  MenuWeb(
    kelompok: 'Pelanggan',
    ikon: Icons.support_agent,
    judul: 'Customer Service',
    layar: SupportAdminScreen.new,
    belumDibaca: _supportBelumDibaca,
  ),
  MenuWeb(
    ikon: Icons.insights_outlined,
    judul: 'Analisa Pasar',
    layar: MarketReportScreen.new,
  ),
  // Tautan situs dan nomor WhatsApp KaataGo — ada di aplikasi sejak
  // awal, tapi tidak pernah di konsol web. KaataGo Admin yang bekerja
  // dari laptop tidak punya cara mengubahnya sama sekali.
  MenuWeb(
    ikon: Icons.link_outlined,
    judul: 'Tautan & Kontak KaataGo',
    layar: TautanSitusScreen.new,
  ),
  MenuWeb(
    ikon: Icons.campaign_outlined,
    judul: 'Kirim Pengumuman',
    layar: PublishAnnouncementScreen.new,
  ),
  MenuWeb(
    ikon: Icons.inbox_outlined,
    judul: 'Kotak Masuk',
    layar: InboxScreen.new,
    belumDibaca: _inboxBelumDibaca,
  ),
];

const _owner = <MenuWeb>[
  MenuWeb(
    kelompok: 'Penjualan',
    ikon: Icons.point_of_sale,
    judul: 'Shift Kasir',
    layar: CashierShiftScreen.new,
  ),
  MenuWeb(
    ikon: Icons.hourglass_bottom,
    judul: 'Pending Payment',
    layar: PendingPaymentScreen.new,
  ),
  // Satu menu, sama dengan di aplikasi. "Pesanan Masuk" dan "Riwayat
  // Kasir" menjawab pertanyaan yang sama dengan separuh jawaban
  // masing-masing — dan konsol web yang menyimpan dua menu lama
  // membuat orang yang sama melihat dua susunan berbeda di dua
  // perangkat.
  MenuWeb(
    ikon: Icons.receipt_long_outlined,
    judul: 'Riwayat Pesanan',
    layar: RiwayatPesananScreen.new,
  ),
  MenuWeb(
    ikon: Icons.insights_outlined,
    judul: 'Laporan Penjualan',
    layar: MerchantReportScreen.new,
  ),
  MenuWeb(
    kelompok: 'Keuangan',
    ikon: Icons.trending_up,
    judul: 'Pemasukan',
    layar: FinanceIncomeScreen.new,
  ),
  MenuWeb(
    ikon: Icons.payments_outlined,
    judul: 'Payroll',
    layar: PayrollScreen.new,
  ),
  MenuWeb(
    ikon: Icons.account_balance_wallet_outlined,
    judul: 'Saldo & Pengeluaran',
    layar: FinanceBalanceScreen.new,
  ),
  // Dua menu yang lahir di aplikasi. Ditinggalkan di sana saja,
  // konsol web akan jadi aplikasi yang lebih miskin untuk orang yang
  // sama — dan yang memakainya di laptop tidak punya cara tahu menu
  // itu ada.
  MenuWeb(
    ikon: Icons.account_balance_wallet_outlined,
    judul: 'Total Saldo',
    layar: TotalSaldoScreen.new,
  ),
  MenuWeb(
    ikon: Icons.swap_horiz,
    judul: 'Transfer Saldo Cash',
    layar: TransferSaldoCashScreen.new,
  ),
  MenuWeb(
    ikon: Icons.remove_circle_outline,
    judul: 'Pengeluaran',
    layar: PengeluaranScreen.new,
  ),
  MenuWeb(
    ikon: Icons.account_balance_outlined,
    judul: 'Setor Saldo Cash',
    layar: CashDepositScreen.new,
  ),
  MenuWeb(
    ikon: Icons.numbers,
    judul: 'Mapping GL Account',
    layar: FinanceGlMappingScreen.new,
  ),
  MenuWeb(
    ikon: Icons.menu_book_outlined,
    judul: 'Jurnal GL',
    layar: FinanceJournalScreen.new,
  ),
  MenuWeb(
    ikon: Icons.picture_as_pdf_outlined,
    judul: 'Laporan Transaksi',
    layar: FinanceReportScreen.new,
  ),
  MenuWeb(
    ikon: Icons.sync_alt,
    judul: 'Pencairan Gateway',
    layar: FinanceGatewaySettlementScreen.new,
  ),
  MenuWeb(
    ikon: Icons.receipt_long_outlined,
    judul: 'Tagihan Langganan',
    label: 'Biaya Layanan Aplikasi',
    layar: _tagihan,
  ),
  MenuWeb(
    kelompok: 'Pengelolaan',
    ikon: Icons.inventory_2_outlined,
    judul: 'Kelola Produk',
    layar: ProductListScreen.new,
  ),
  MenuWeb(
    ikon: Icons.badge_outlined,
    judul: 'Absensi Karyawan',
    layar: AbsensiReportScreen.new,
  ),
  MenuWeb(
    ikon: Icons.category_outlined,
    judul: 'Kategori',
    layar: _kategori,
  ),
  MenuWeb(
    ikon: Icons.tune,
    judul: 'Level',
    layar: _level,
  ),
  MenuWeb(
    ikon: Icons.local_offer_outlined,
    judul: 'Diskon',
    layar: DiscountScreen.new,
  ),
  MenuWeb(
    ikon: Icons.image_outlined,
    judul: 'Banner Promo',
    layar: PromoBannerScreen.new,
  ),
  MenuWeb(
    kelompok: 'Pengaturan',
    ikon: Icons.storefront_outlined,
    judul: 'Info Merchant',
    layar: RestaurantInfoScreen.new,
  ),
  MenuWeb(
    ikon: Icons.badge_outlined,
    judul: 'Kelola Karyawan',
    layar: EmployeeManagementScreen.new,
  ),
  MenuWeb(
    ikon: Icons.account_balance_outlined,
    judul: 'Rekening Perusahaan',
    layar: BankAccountScreen.new,
  ),
  MenuWeb(
    ikon: Icons.event_available_outlined,
    judul: 'Tutup Buku',
    layar: TutupBukuScreen.new,
  ),
  MenuWeb(
    ikon: Icons.rule_folder_outlined,
    judul: 'Periksa Pembukuan',
    layar: PeriksaPembukuanScreen.new,
  ),
  MenuWeb(
    ikon: Icons.compare_arrows,
    judul: 'Rekonsiliasi Bank',
    layar: RekonsiliasiScreen.new,
  ),
  MenuWeb(
    ikon: Icons.local_shipping_outlined,
    judul: 'Terima Cash Pickup',
    layar: TerimaPickupScreen.new,
  ),
  MenuWeb(
    ikon: Icons.account_balance_wallet_outlined,
    judul: 'Saldo Perusahaan',
    layar: SaldoPerusahaanScreen.new,
  ),
  MenuWeb(
    ikon: Icons.confirmation_number_outlined,
    judul: 'Pembayaran dari KaataGo',
    layar: PembayaranKaataGoScreen.new,
  ),
  MenuWeb(
    ikon: Icons.qr_code_2,
    judul: 'QR Meja',
    layar: TableQrGeneratorScreen.new,
  ),
  // Owner memegang rekeningnya sendiri, jadi ia boleh mengubahnya.
  MenuWeb(
    ikon: Icons.payments_outlined,
    judul: 'Info Pembayaran',
    layar: SettingsScreen.new,
  ),
  MenuWeb(
    ikon: Icons.campaign_outlined,
    judul: 'Kirim Pengumuman',
    layar: PublishAnnouncementScreen.new,
  ),
  MenuWeb(
    ikon: Icons.inbox_outlined,
    judul: 'Kotak Masuk',
    layar: InboxScreen.new,
    belumDibaca: _inboxBelumDibaca,
  ),
];

const _admin = <MenuWeb>[
  MenuWeb(
    kelompok: 'Penjualan',
    ikon: Icons.point_of_sale,
    judul: 'Shift Kasir',
    layar: CashierShiftScreen.new,
  ),
  MenuWeb(
    ikon: Icons.hourglass_bottom,
    judul: 'Pending Payment',
    layar: PendingPaymentScreen.new,
  ),
  // Satu menu, sama dengan di aplikasi. "Pesanan Masuk" dan "Riwayat
  // Kasir" menjawab pertanyaan yang sama dengan separuh jawaban
  // masing-masing — dan konsol web yang menyimpan dua menu lama
  // membuat orang yang sama melihat dua susunan berbeda di dua
  // perangkat.
  MenuWeb(
    ikon: Icons.receipt_long_outlined,
    judul: 'Riwayat Pesanan',
    layar: RiwayatPesananScreen.new,
  ),
  MenuWeb(
    ikon: Icons.insights_outlined,
    judul: 'Laporan Penjualan',
    layar: MerchantReportScreen.new,
  ),
  MenuWeb(
    kelompok: 'Keuangan',
    ikon: Icons.account_balance_wallet_outlined,
    judul: 'Saldo & Pengeluaran',
    layar: FinanceBalanceScreen.new,
  ),
  MenuWeb(
    kelompok: 'Keuangan',
    ikon: Icons.trending_up,
    judul: 'Pemasukan',
    layar: FinanceIncomeScreen.new,
  ),
  MenuWeb(
    ikon: Icons.account_balance_wallet_outlined,
    judul: 'Total Saldo',
    layar: TotalSaldoScreen.new,
  ),
  MenuWeb(
    ikon: Icons.remove_circle_outline,
    judul: 'Pengeluaran',
    layar: PengeluaranScreen.new,
  ),
  MenuWeb(
    ikon: Icons.account_balance_outlined,
    judul: 'Setor Saldo Cash',
    layar: CashDepositScreen.new,
  ),
  MenuWeb(
    ikon: Icons.event_available_outlined,
    judul: 'Tutup Buku',
    layar: TutupBukuScreen.new,
  ),
  MenuWeb(
    kelompok: 'Pengelolaan',
    ikon: Icons.inventory_2_outlined,
    judul: 'Kelola Produk',
    layar: ProductListScreen.new,
  ),
  MenuWeb(
    ikon: Icons.badge_outlined,
    judul: 'Absensi Karyawan',
    layar: AbsensiReportScreen.new,
  ),
  MenuWeb(
    ikon: Icons.category_outlined,
    judul: 'Kategori',
    layar: _kategori,
  ),
  MenuWeb(
    ikon: Icons.tune,
    judul: 'Level',
    layar: _level,
  ),
  MenuWeb(
    ikon: Icons.local_offer_outlined,
    judul: 'Diskon',
    layar: DiscountScreen.new,
  ),
  MenuWeb(
    ikon: Icons.image_outlined,
    judul: 'Banner Promo',
    layar: PromoBannerScreen.new,
  ),
  MenuWeb(
    kelompok: 'Pengaturan',
    ikon: Icons.storefront_outlined,
    judul: 'Info Merchant',
    layar: RestaurantInfoScreen.new,
  ),
  MenuWeb(
    ikon: Icons.badge_outlined,
    judul: 'Kelola Karyawan',
    layar: EmployeeManagementScreen.new,
  ),
  MenuWeb(
    ikon: Icons.account_balance_outlined,
    judul: 'Rekening Perusahaan',
    layar: BankAccountScreen.new,
  ),
  MenuWeb(
    ikon: Icons.qr_code_2,
    judul: 'QR Meja',
    layar: TableQrGeneratorScreen.new,
  ),
  // Baca-saja, sama seperti di HP. Rekening tujuan dan ID merchant
  // menentukan ke mana uang merchant mengalir; yang boleh mengubahnya
  // adalah yang menanggung akibatnya kalau salah.
  MenuWeb(
    ikon: Icons.payments_outlined,
    judul: 'Info Pembayaran',
    layar: PaymentInfoScreen.new,
  ),
  MenuWeb(
    ikon: Icons.campaign_outlined,
    judul: 'Kirim Pengumuman',
    layar: PublishAnnouncementScreen.new,
  ),
  MenuWeb(
    ikon: Icons.inbox_outlined,
    judul: 'Kotak Masuk',
    layar: InboxScreen.new,
    belumDibaca: _inboxBelumDibaca,
  ),
];

/// HR (Human Resource): orang dan kehadirannya, di layar lebar.
///
/// Absensi miliknya sendiri sengaja tidak ada. Absen butuh kamera depan
/// dan titik GPS orang yang berdiri di tempatnya — komputer kantor
/// punya keduanya di tempat yang salah. Gaji juga tidak ada, sama
/// seperti di ponselnya.
const _hr = <MenuWeb>[
  MenuWeb(
    kelompok: 'Karyawan',
    ikon: Icons.badge_outlined,
    judul: 'Absensi Karyawan',
    layar: AbsensiReportScreen.new,
  ),
  MenuWeb(
    ikon: Icons.badge_outlined,
    judul: 'Kelola Karyawan',
    layar: EmployeeManagementScreen.new,
  ),
];

const _finance = <MenuWeb>[
  MenuWeb(
    kelompok: 'Pemasukan & Saldo',
    ikon: Icons.trending_up,
    judul: 'Pemasukan',
    layar: FinanceIncomeScreen.new,
  ),
  MenuWeb(
    ikon: Icons.account_balance_wallet_outlined,
    judul: 'Saldo & Pengeluaran',
    layar: FinanceBalanceScreen.new,
  ),
  MenuWeb(
    ikon: Icons.account_balance_wallet_outlined,
    judul: 'Total Saldo',
    layar: TotalSaldoScreen.new,
  ),
  MenuWeb(
    ikon: Icons.remove_circle_outline,
    judul: 'Pengeluaran',
    layar: PengeluaranScreen.new,
  ),
  MenuWeb(
    ikon: Icons.account_balance_outlined,
    judul: 'Setor Saldo Cash',
    layar: CashDepositScreen.new,
  ),
  MenuWeb(
    ikon: Icons.point_of_sale,
    judul: 'Shift Kasir',
    layar: CashierShiftScreen.new,
  ),
  MenuWeb(
    kelompok: 'Pembukuan',
    ikon: Icons.numbers,
    judul: 'Mapping GL Account',
    layar: FinanceGlMappingScreen.new,
  ),
  MenuWeb(
    ikon: Icons.badge_outlined,
    judul: 'Absensi Karyawan',
    layar: AbsensiReportScreen.new,
  ),
  MenuWeb(
    ikon: Icons.payments_outlined,
    judul: 'Payroll',
    layar: PayrollScreen.new,
  ),
  MenuWeb(
    ikon: Icons.menu_book_outlined,
    judul: 'Jurnal GL',
    layar: FinanceJournalScreen.new,
  ),
  MenuWeb(
    ikon: Icons.picture_as_pdf_outlined,
    judul: 'Laporan Transaksi',
    layar: FinanceReportScreen.new,
  ),
  MenuWeb(
    ikon: Icons.sync_alt,
    judul: 'Pencairan Gateway',
    layar: FinanceGatewaySettlementScreen.new,
  ),
  MenuWeb(
    kelompok: 'Biaya Layanan & Pengaturan',
    ikon: Icons.receipt_long_outlined,
    judul: 'Tagihan Langganan',
    label: 'Biaya Layanan Aplikasi',
    layar: _tagihan,
  ),
  MenuWeb(
    ikon: Icons.payments_outlined,
    judul: 'Pengaturan Pembayaran',
    layar: SettingsScreen.new,
  ),
  MenuWeb(
    ikon: Icons.inbox_outlined,
    judul: 'Kotak Masuk',
    layar: InboxScreen.new,
    belumDibaca: _inboxBelumDibaca,
  ),
  MenuWeb(
    ikon: Icons.account_balance_outlined,
    judul: 'Rekening Perusahaan',
    layar: BankAccountScreen.new,
  ),
  MenuWeb(
    ikon: Icons.event_available_outlined,
    judul: 'Tutup Buku',
    layar: TutupBukuScreen.new,
  ),
  MenuWeb(
    ikon: Icons.rule_folder_outlined,
    judul: 'Periksa Pembukuan',
    layar: PeriksaPembukuanScreen.new,
  ),
  MenuWeb(
    ikon: Icons.compare_arrows,
    judul: 'Rekonsiliasi Bank',
    layar: RekonsiliasiScreen.new,
  ),
  MenuWeb(
    ikon: Icons.local_shipping_outlined,
    judul: 'Terima Cash Pickup',
    layar: TerimaPickupScreen.new,
  ),
  MenuWeb(
    ikon: Icons.account_balance_wallet_outlined,
    judul: 'Saldo Perusahaan',
    layar: SaldoPerusahaanScreen.new,
  ),
  MenuWeb(
    ikon: Icons.confirmation_number_outlined,
    judul: 'Pembayaran dari KaataGo',
    layar: PembayaranKaataGoScreen.new,
  ),
];
