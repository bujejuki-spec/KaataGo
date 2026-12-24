import 'payment_qris_statis_screen.dart';
import '../widgets/tombol_menu_cangkang.dart';
import '../db/metode_bayar_repository.dart';
import 'customer_receipt_screen.dart';
import '../utils/akses_menu.dart';
import '../models/metode_bayar.dart';
import 'dart:async';

import 'package:flutter/material.dart';

import '../utils/tax_calculator.dart'
    show labelPungutan, TarifLayananAplikasi;
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../db/order_repository.dart';
import '../models/customer_order.dart';
import '../models/order_type.dart';
import '../providers/auth_provider.dart';
import '../theme.dart';
import '../utils/id_time.dart';
import '../widgets/app_toast.dart';
import '../widgets/cash_payment_dialog.dart';
import '../widgets/dialog_actions.dart';
import '../widgets/gambar_tersimpan.dart';
import '../widgets/responsive.dart';
import 'payment_qris_screen.dart';
import 'payment_transfer_screen.dart';
import '../utils/lebar_web.dart';
import '../utils/pesan_galat.dart';
import '../db/bukti_bayar_repository.dart';
import '../db/discount_repository.dart';
import '../db/restaurant_repository.dart';
import '../db/tarif_layanan_repository.dart';
import '../models/discount.dart';
import '../providers/product_provider.dart';
import '../utils/hitung_ulang_pesanan.dart';
import '../providers/cart_provider.dart';
import 'edit_pesanan_screen.dart';
import 'pos_home_screen.dart';

/// Hanya pesanan tunai yang boleh diubah atau dibatalkan kasir.
///
/// Pesanan non-tunai sudah menyerahkan nomor VA atau QRIS ke tangan
/// pelanggan, dan nomor itu terikat pada nominal yang sudah diterbitkan
/// di sisi penyedia pembayaran. Mengubah isinya membuat yang dibayar
/// berbeda dari yang ditagihkan; membatalkannya membuat pelanggan
/// membayar pesanan yang sudah tidak ada. Keduanya berakhir sebagai
/// pengembalian dana, bukan sekadar catatan yang keliru.
///
/// Pesanan lama yang metodenya belum tercatat dianggap tunai: itulah
/// satu-satunya metode yang ada sebelum kolomnya diisi.
///
/// Aturannya sendiri ada di [CustomerOrder.dibayarTunai], dipakai
/// bersama layar pelanggan. Dua salinan aturan yang sama akan berbeda
/// pada hari salah satunya diperbaiki.
bool bolehDiubahKasir(CustomerOrder order) => order.dibayarTunai;

const String _alasanNonTunai =
    'Pesanan non-tunai tidak bisa diubah atau dibatalkan dari sini — '
    'nomor bayarnya sudah terbit dengan nominal yang sekarang.';

/// Antrean pesanan yang dipesan sendiri dari HP pelanggan, dipilih bayar
/// tunai, dan menunggu dilunasi di meja kasir.
///
/// Pesanannya sudah utuh sejak awal — dapur boleh langsung memasaknya,
/// dan pelanggan sudah diberi tahu untuk membayar ke kasir. Yang belum
/// terjadi cuma satu: uangnya belum berpindah. Layar ini tempat kejadian
/// itu dicatat.
class PendingPaymentScreen extends StatefulWidget {
  const PendingPaymentScreen({super.key});

  @override
  State<PendingPaymentScreen> createState() => _PendingPaymentScreenState();
}

class _PendingPaymentScreenState extends State<PendingPaymentScreen> {
  final _repo = OrderRepository();
  final _currency =
      NumberFormat.currency(locale: 'id_ID', symbol: 'Rp ', decimalDigits: 0);

  /// Pesanan yang sedang dilunasi. Tombolnya dimatikan selama itu supaya
  /// satu pesanan tidak dilunasi dua kali oleh dua ketukan beruntun.
  String? _settling;

  /// Metode yang dinyalakan merchant, berikut QR statisnya.
  MetodeBayarMerchant _metode = const MetodeBayarMerchant();

  /// Tarif yang berlaku sekarang, untuk menghitung ulang saat checkout.
  double _ppn = 0;
  double _service = 0;
  int _pembulatan = 0;
  TarifLayananAplikasi _tarif = TarifLayananAplikasi.mati;
  List<Discount> _diskon = const [];
  bool _tarifSiap = false;

  /// Alirannya dipegang di sini, BUKAN dibuat ulang tiap build.
  ///
  /// Sebelumnya `stream:` memanggil watchPendingCashPayments() langsung
  /// di dalam build, jadi setiap setState — termasuk saat satu pesanan
  /// dilunasi — membongkar langganannya lalu memasang yang baru. Kanal
  /// yang terus dibongkar-pasang tidak pernah sempat menerima apa pun,
  /// dan yang terlihat kasir: daftar yang hanya berubah kalau layarnya
  /// ditinggalkan lalu dibuka lagi.
  Stream<List<CustomerOrder>>? _aliran;

  /// Detak penjaga, kalau alirannya tersendat.
  ///
  /// Realtime Supabase sudah beberapa kali terbukti tidak sampai di
  /// aplikasi ini — layar QRIS pelanggan dan layar tagihan kasir
  /// keduanya memasang penjaga yang sama. Di sini taruhannya lebih
  /// besar: pesanan yang tidak muncul adalah pelanggan yang berdiri di
  /// depan kasir sementara kasirnya tidak tahu ada yang harus ditagih.
  ///
  /// Yang ditanyakan cuma JUMLAHNYA, bukan seluruh daftarnya. Daftar
  /// penuhnya menarik sampai tiga ratus baris; menanyakannya tiap
  /// sepuluh detik sepanjang hari berarti membayar mahal untuk jawaban
  /// yang hampir selalu "tidak ada yang berubah".
  Timer? _detak;

  /// Jumlah yang sedang tampil, untuk dibandingkan dengan detaknya.
  int _jumlahTampil = -1;

  @override
  void initState() {
    super.initState();
    _muatMetodeBayar();
    _muatTarif();
    _detak = Timer.periodic(const Duration(seconds: 10), (_) => _periksa());
  }

  @override
  void dispose() {
    _detak?.cancel();
    super.dispose();
  }

  /// Menanyakan jumlahnya; memuat ulang hanya kalau berbeda.
  Future<void> _periksa() async {
    if (!mounted) return;
    final restoId = context.read<AuthProvider>().restoId;
    if (restoId == null) return;
    try {
      final jumlah = await _repo.pendingCashPaymentCount(restoId);
      if (!mounted || jumlah == _jumlahTampil) return;
      // Langganan baru membawa potret awalnya sendiri — cara yang sama
      // dengan yang selama ini dipakai orang tanpa sadar: meninggalkan
      // layarnya lalu kembali.
      setState(() {
        _jumlahTampil = jumlah;
        _aliran = _repo.watchPendingCashPayments(restoId);
      });
    } catch (_) {
      // Sedang luring. Detak berikutnya sepuluh detik lagi.
    }
  }

  Future<void> _muatMetodeBayar() async {
    final restoId = context.read<AuthProvider>().restoId;
    if (restoId == null) return;
    try {
      final m = await MetodeBayarRepository().baca(restoId);
      if (mounted) setState(() => _metode = m);
    } catch (_) {
      // Gagal membacanya bukan alasan menahan kasir menerima uang.
    }
  }

  /// Menerima pembayaran, dengan cara bayar yang boleh berubah.
  ///
  /// Pelanggan memilih tunai dari HP-nya, tapi yang menentukan
  /// akhirnya adalah apa yang benar-benar terjadi di meja kasir.
  /// Tarif dan promo yang berlaku sekarang.
  ///
  /// Gagalnya tidak menghentikan layar ini: pelunasan tetap bisa
  /// berjalan memakai total yang tersimpan. Yang hilang cuma hitung
  /// ulangnya — dan menolak menerima uang karena tarifnya gagal dimuat
  /// jauh lebih merugikan daripada satu nota yang memakai angka lama.
  Future<void> _muatTarif() async {
    try {
      final restoId = context.read<AuthProvider>().restoId;
      if (restoId == null) return;
      final resto = await RestaurantRepository().getOnce(restoId);
      final tarif = await TarifLayananRepository().muat(restoId);
      final diskon = await DiscountRepository().liveForResto(restoId);
      if (!mounted) return;
      setState(() {
        _ppn = resto?.ppnPercent ?? 0;
        _service = resto?.servicePercent ?? 0;
        _pembulatan = resto?.roundingStep ?? 0;
        _tarif = tarif;
        _diskon = diskon;
        _tarifSiap = true;
      });
    } catch (_) {
      // Dibiarkan: _tarifSiap tetap false, dan checkout memakai total
      // yang tersimpan.
    }
  }

  /// Membuka layar penyuntingan pesanan.
  /// Membuka pesanan ini lagi di layar kasir, dengan isinya sudah
  /// berada di keranjang.
  ///
  /// Dipakai layar kasir, bukan layar sunting tersendiri, supaya
  /// menambah menu di pesanan yang sudah masuk memakai cara yang sama
  /// persis dengan menerima pesanan baru — termasuk pilihan level dan
  /// toppingnya.
  ///
  /// ── Kenapa ini bisa menolak ────────────────────────────────────────
  ///
  /// Harga satu baris dihitung dari produk + level + topping. Pesanan
  /// lama hanya menyimpan ringkasan pilihannya sebagai kalimat untuk
  /// dibaca dapur, dan dari kalimat itu pilihannya tidak bisa
  /// dipulihkan. Memuatnya apa adanya akan membuang harga toppingnya:
  /// keranjangnya terlihat benar, totalnya lebih kecil, dan kasir
  /// menagih kurang dari yang pelanggan setujui.
  ///
  /// Pesanan seperti itu diubah lewat layar lama, yang hanya mengubah
  /// jumlah dan tidak pernah menghitung ulang harga satuannya.
  Future<void> _ubahPesanan(CustomerOrder order) async {
    // Dijaga DI SINI juga, bukan cuma di tombolnya. Tombol yang mati
    // adalah tampilan; yang memanggil fungsi ini belum tentu tombol
    // itu, dan penjagaan yang hanya ada di layar bukan penjagaan.
    if (!bolehDiubahKasir(order)) {
      showAppToast(context, _alasanNonTunai, isError: true);
      return;
    }
    final produk = {
      for (final p in context.read<ProductProvider>().products) p.id: p,
    };
    final cart = context.read<CartProvider>();
    final gagal = cart.muatDariPesanan(order, produk);

    if (gagal.isNotEmpty) {
      if (!mounted) return;
      showAppToast(
        context,
        'Pesanan ini dibuat sebelum pilihan topping ikut disimpan, jadi '
        'harganya tidak bisa dihitung ulang di kasir. Dibuka dengan '
        'layar ubah biasa.',
      );
      final berubah = await Navigator.of(context).push<bool>(
        MaterialPageRoute(
          builder: (_) => EditPesananScreen(order: order, metode: _metode),
        ),
      );
      if (berubah == true && mounted) await _periksa();
      return;
    }

    if (!mounted) return;
    final berubah = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => PosHomeScreen(pesananDiubah: order),
      ),
    );

    // Keranjangnya dikosongkan apa pun hasilnya. Kasir yang mundur dari
    // layar kasir tanpa menyimpan tidak boleh meninggalkan isi pesanan
    // orang lain di keranjang, menunggu ikut terjual ke pelanggan
    // berikutnya.
    cart.clear();
    if (berubah == true && mounted) await _periksa();
  }

  /// Menghitung ulang tagihan pesanan ini dari isinya, lalu menyimpannya
  /// kalau berbeda.
  ///
  /// ── Kenapa dihitung lagi di sini ───────────────────────────────────
  ///
  /// Pesanan ini boleh disunting, jadi totalnya berhenti bisa dipercaya
  /// begitu saja. Dan tarif pajak, service, atau pembulatannya bisa
  /// berubah antara saat pesanannya masuk dan saat uangnya diterima —
  /// yang berlaku adalah tarif saat uangnya berpindah tangan.
  ///
  /// Isinya TIDAK diubah, cuma rinciannya. Jadi selisih stoknya kosong
  /// dan tidak ada satu pun barang yang bergerak karena pemanggilan ini.
  ///
  /// Memulangkan total yang harus ditagih. Gagal menyimpan tidak
  /// menghentikan pembayaran: yang dipakai total tersimpan, dan itu
  /// tetap angka yang pernah dilihat pelanggan.
  Future<int> _hitungUlang(CustomerOrder order) async {
    if (!_tarifSiap) return order.total;

    final produk = {
      for (final p in context.read<ProductProvider>().products) p.id: p,
    };
    if (produk.isEmpty) return order.total;

    final h = hitungUlangPesanan(
      items: order.items,
      produk: produk,
      orderType: order.orderType,
      ppnPercent: _ppn,
      servicePercent: _service,
      tarifLayanan: _tarif,
      pembulatan: _pembulatan,
      diskon: _diskon,
      voucherAmount: order.voucherAmount,
    );
    if (h.total == order.total) return order.total;

    try {
      await OrderRepository().ubahPesananTertunda(
        order.id,
        items: order.items,
        hitungan: h,
        paymentMethod: order.paymentMethod ?? 'cash',
      );
      return h.total;
    } catch (_) {
      return order.total;
    }
  }

  Future<void> _settle(CustomerOrder order) async {
    // QRIS Statis tidak ditanya lagi cara bayarnya.
    //
    // Pelanggan sudah memilihnya di HP-nya, memindai QR merchant, dan
    // mengunggah buktinya. Menanyakan ulang di sini berarti menyuruh
    // kasir memilih hal yang sudah diputuskan — dan tiap pilihan yang
    // bisa diubah adalah pilihan yang bisa salah diubah, menjadikan
    // pembayaran QRIS tercatat sebagai tunai yang tidak pernah ada di
    // laci.
    //
    // Yang tetap diminta: melihat buktinya. Itu satu-satunya yang
    // memang belum terjadi.
    // Dihitung ulang SEBELUM apa pun ditanyakan.
    //
    // Angka inilah yang muncul di dialog uang tunai dan di layar QRIS,
    // jadi ia harus sudah benar sebelum kasir melihatnya. Dihitung
    // sesudahnya, yang dibayar pelanggan adalah angka lama sementara
    // yang tersimpan angka baru.
    setState(() => _settling = order.id);
    final int tagihan;
    try {
      tagihan = await _hitungUlang(order);
    } finally {
      if (mounted) setState(() => _settling = null);
    }
    if (!mounted) return;

    if (order.paymentMethod == 'qris_static') {
      final yakin = await showDialog<bool>(
        context: context,
        // Dialognya dibuka di navigator yang SAMA dengan yang
        // menutupnya. Lihat catatan di dialog_di_navigator_test.dart.
        useRootNavigator: false,
        builder: (_) => _DialogBuktiQris(order: order, currency: _currency),
      );
      if (yakin != true || !mounted) return;
      await _simpanPembayaran(order, method: 'qris_static', tagihan: tagihan);
      return;
    }

    final method = await showModalBottomSheet<String>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) =>
          _MethodSheet(order: order, currency: _currency, metode: _metode),
    );
    if (method == null || !mounted) return;

    int? received;
    if (method == 'cash') {
      received = await showDialog<int>(
        context: context,
        // Dialognya dibuka di navigator yang SAMA dengan yang
        // menutupnya. Lihat catatan di dialog_di_navigator_test.dart.
        useRootNavigator: false,
        builder: (_) => CashPaymentDialog(total: tagihan),
      );
      if (received == null || !mounted) return;
    } else {
      // QRIS dan transfer punya layarnya sendiri, dan layar itulah yang
      // menyatakan uangnya sudah masuk — bukan ketukan di sini.
      final adaQr = _metode.adaQrStatis;
      if (method == 'qris_static' && !adaQr) {
        showAppToast(context, 'QR statisnya belum dipasang di Info Pembayaran.',
            isError: true);
        return;
      }
      final confirmed = await Navigator.of(context).push<bool>(
        MaterialPageRoute(
          builder: (_) => switch (method) {
            'qris' => PaymentQrisScreen(amount: tagihan),
            'qris_static' => PaymentQrisStatisScreen(amount: tagihan, qr: (
                base64: _metode.qrisStatisBase64,
                jalurLama: _metode.qrisStatisUrl
              )),
            _ => PaymentTransferScreen(amount: tagihan),
          },
        ),
      );
      if (confirmed != true || !mounted) return;
    }

    await _simpanPembayaran(order,
        method: method, received: received, tagihan: tagihan);
  }

  /// Menyimpan pelunasannya, apa pun jalan yang dipakai untuk sampai ke
  /// sini.
  ///
  /// Berdiri sendiri karena ada dua jalan masuk: yang menanyakan cara
  /// bayarnya, dan yang tidak perlu menanyakannya. Menyalin potongan ini
  /// ke keduanya berarti dua tempat yang harus ikut berubah setiap kali
  /// pencatatannya berubah — dan yang terlewat tidak akan berbunyi.
  Future<void> _simpanPembayaran(
    CustomerOrder order, {
    required String method,
    int? received,

    /// Total yang benar-benar ditagih, hasil hitung ulang. Kembaliannya
    /// dihitung dari sini, bukan dari total yang tersimpan di pesanan —
    /// keduanya bisa berbeda, dan yang salah menghasilkan kembalian yang
    /// salah di laci.
    int? tagihan,
  }) async {
    setState(() => _settling = order.id);
    try {
      await _repo.settlePayment(
        order.id,
        method: method,
        cashReceived: received,
        settledBy: context.read<AuthProvider>().user?.email,
      );
      if (!mounted) return;
      final change = (received ?? 0) - (tagihan ?? order.total);
      showAppToast(
        context,
        method != 'cash'
            ? 'Pesanan #${refOf(order.id)} lunas lewat '
                '${MetodeBayar.labelDari(method)}.'
            : change > 0
                ? 'Pesanan #${refOf(order.id)} lunas. Kembalian ${_currency.format(change)}.'
                : 'Pesanan #${refOf(order.id)} lunas — uang pas.',
      );
      await _bukaStruk(order.id);
    } catch (e) {
      if (!mounted) return;
      showAppToast(context, 'Gagal menyimpan pembayaran: ${pesanGalat(e)}',
          isError: true);
    } finally {
      if (mounted) setState(() => _settling = null);
    }
  }

  /// Membuka struk pesanan yang baru saja lunas.
  ///
  /// Diambil ulang dari server, bukan memakai pesanan yang dipegang
  /// layar ini: yang itu masih versi sebelum pembayarannya diterima —
  /// belum lunas, dan cara bayarnya belum yang baru saja dipilih
  /// kasir. Mencetaknya akan mencetak keadaan sebelum uangnya
  /// berpindah tangan.
  ///
  /// Gagal mengambilnya tidak dianggap gagal membayar: uangnya sudah
  /// tercatat lunas, dan struknya masih bisa dibuka dari Riwayat
  /// Pesanan. Yang muncul cuma pemberitahuan, bukan galat merah.
  Future<void> _bukaStruk(String orderId) async {
    try {
      final segar = await _repo.satu(orderId);
      if (!mounted || segar == null) return;
      await Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => CustomerReceiptScreen(order: segar)),
      );
    } catch (_) {
      if (!mounted) return;
      showAppToast(context,
          'Pembayarannya tersimpan. Struknya bisa dibuka dari Riwayat Pesanan.');
    }
  }

  /// Membatalkan pesanan yang tenggang bayarnya sudah lewat.
  ///
  /// Dikonfirmasi berikut nama dan nominalnya. Yang berdiri di kasir
  /// menekan tombol di layar yang berisi beberapa pesanan sekaligus,
  /// dan pesanan yang salah dibatalkan tidak bisa dikembalikan — yang
  /// memesannya harus memesan ulang dari awal.
  Future<void> _batalkan(CustomerOrder order) async {
    if (!bolehDiubahKasir(order)) {
      showAppToast(context, _alasanNonTunai, isError: true);
      return;
    }
    final yakin = await showDialog<bool>(
      context: context,
      useRootNavigator: false,
      builder: (ctx) => AlertDialog(
        title: const Text('Batalkan pesanan?'),
        content: Text(
          '${order.customerName ?? order.customerLabel} — '
          '${_currency.format(order.total)}\n\n'
          'Tenggang bayarnya sudah lewat. Pesanannya hilang dari layar '
          'ini dan dari dapur, dan stoknya kembali.\n\n'
          'Tidak bisa dibatalkan ulang: yang memesannya harus memesan '
          'dari awal.',
        ),
        actionsAlignment: MainAxisAlignment.center,
        actions: [
          DialogActions(
            confirmLabel: 'Batalkan pesanan',
            destructive: true,
            onConfirm: () => Navigator.pop(ctx, true),
            cancelLabel: 'Jangan',
          ),
        ],
      ),
    );
    if (yakin != true || !mounted) return;

    setState(() => _settling = order.id);
    try {
      await OrderRepository().batalkanLewatTenggang(order.id);
      if (!mounted) return;
      showAppToast(context, 'Pesanan dibatalkan');
      await _periksa();
    } catch (e) {
      if (!mounted) return;
      // Kalimatnya datang dari SQL dan sudah ditulis untuk dibaca
      // orangnya — "Pesanan ini sudah paid", misalnya, saat kasir lain
      // menerima pembayarannya sedetik lebih dulu.
      showAppToast(context, pesanAturan(e) ?? pesanGalat(e), isError: true);
    } finally {
      if (mounted) setState(() => _settling = null);
    }
  }

  Future<void> _showDetail(CustomerOrder order) async {
    await showDialog<void>(
      context: context,
      // Dialognya dibuka di navigator yang SAMA dengan yang
      // menutupnya. Lihat catatan di dialog_di_navigator_test.dart.
      useRootNavigator: false,
      builder: (_) => _OrderDetailDialog(order: order, currency: _currency),
    );
  }

  @override
  Widget build(BuildContext context) {
    final restoId = context.watch<AuthProvider>().restoId;

    if (restoId == null) {
      return berdasarkanAkses(
          context,
          'Pending Payment',
          Scaffold(
            appBar: AppBar(
              leading: const TombolMenuCangkang(),
              title: const Text('Pending Payment'),
            ),
            body:
                const Center(child: Text('Akun ini belum punya Merchant ID.')),
          ));
    }

    return Scaffold(
      backgroundColor: KaataTheme.backgroundOf(context),
      appBar: AppBar(
        leading: const TombolMenuCangkang(),
        title: const Text('Pending Payment'),
      ),
      body: StreamBuilder<List<CustomerOrder>>(
        stream: _aliran ??= _repo.watchPendingCashPayments(restoId),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text('Gagal memuat: ${pesanGalat(snapshot.error)}',
                    textAlign: TextAlign.center),
              ),
            );
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final orders = snapshot.data!;
          // Dicatat supaya detaknya tahu kapan ada yang berubah.
          // Pasca-bingkai: ini dibaca saat menggambar, dan menulis
          // keadaan di tengah gambar adalah cara paling mudah membuat
          // bingkai berikutnya salah.
          if (orders.length != _jumlahTampil) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) _jumlahTampil = orders.length;
            });
          }
          if (orders.isEmpty) return const _EmptyState();

          return ResponsiveCenter(
            child: ListView.builder(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
              itemCount: orders.length + 1,
              itemBuilder: (context, index) {
                if (index == 0) {
                  return _TotalHeader(
                    count: orders.length,
                    total: orders.fold<int>(0, (sum, o) => sum + o.total),
                    currency: _currency,
                  );
                }
                final order = orders[index - 1];
                return _PendingCard(
                  order: order,
                  currency: _currency,
                  busy: _settling == order.id,
                  onDetail: () => _showDetail(order),
                  onSettle: _settling == null ? () => _settle(order) : null,
                  onBatal:
                      _settling == null ? () => _batalkan(order) : null,
                  onUbah:
                      _settling == null ? () => _ubahPesanan(order) : null,
                );
              },
            ),
          );
        },
      ),
    );
  }
}

class _TotalHeader extends StatelessWidget {
  final int count;
  final int total;
  final NumberFormat currency;

  const _TotalHeader(
      {required this.count, required this.total, required this.currency});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFF59E0B), Color(0xFFB45309)],
        ),
      ),
      child: Row(
        children: [
          const Icon(Icons.pending_actions_outlined,
              color: Colors.white, size: 30),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('$count pesanan menunggu dibayar',
                    style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 15)),
                const SizedBox(height: 2),
                Text('Total ${currency.format(total)}',
                    style: TextStyle(
                        color: Colors.white.withOpacity(0.9), fontSize: 13)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PendingCard extends StatelessWidget {
  final CustomerOrder order;
  final NumberFormat currency;
  final bool busy;
  final VoidCallback onDetail;
  final VoidCallback? onSettle;
  final VoidCallback? onBatal;
  final VoidCallback? onUbah;

  const _PendingCard({
    required this.order,
    required this.currency,
    required this.busy,
    required this.onDetail,
    required this.onSettle,
    required this.onBatal,
    required this.onUbah,
  });

  @override
  Widget build(BuildContext context) {
    final itemCount = order.items.fold<int>(0, (sum, i) => sum + i.quantity);
    final where = order.orderType == OrderType.takeAway
        ? 'Take Away'
        : 'Meja ${order.tableNumber ?? '-'}';

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onDetail,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: KaataTheme.brand.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text('#${refOf(order.id)}',
                        style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.bold,
                            color: KaataTheme.brandDark)),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '$where · $itemCount item',
                      style: const TextStyle(
                          fontWeight: FontWeight.bold, fontSize: 14.5),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Text(currency.format(order.total),
                      style: const TextStyle(
                          fontWeight: FontWeight.bold, fontSize: 16)),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                '${DateFormat('dd MMM · HH:mm').format(order.createdAt.toWib())}'
                '${order.customerName?.trim().isNotEmpty == true ? ' · ${order.customerName!.trim()}' : ''}'
                ' · ${order.customerLabel}',
                style:
                    TextStyle(fontSize: 12, color: KaataTheme.mutedOf(context)),
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 6),
              // Sisa waktu ikut terlihat di sisi kasir, bukan hanya di HP
              // pelanggannya. Pesanan yang tinggal dua menit lagi adalah
              // pesanan yang harus dipanggil sekarang, dan kasir tidak
              // punya cara lain mengetahuinya.
              _Countdown(deadline: order.paymentDeadline),
              const SizedBox(height: 10),
              // Tombol batal baru muncul setelah hitung mundurnya habis.
              //
              // Sebelum itu pesanannya masih sah menunggu dibayar, dan
              // tombol batal yang selalu terlihat mengundang ketukan
              // yang menghapus pesanan orang yang sedang berjalan ke
              // kasir.
              if (order.paymentRemaining.isNegative) ...[
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: busy ||
                            !bolehUbahDiSini(context) ||
                            !bolehDiubahKasir(order)
                        ? null
                        : onBatal,
                    icon: const Icon(Icons.cancel_outlined, size: 16),
                    label: const Text('Batalkan pesanan'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFFEF4444),
                      side: const BorderSide(color: Color(0xFFEF4444)),
                      minimumSize: const Size.fromHeight(38),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
              ],
              // Tombol mati tanpa keterangan terbaca sebagai aplikasi
              // yang rusak. Alasannya disebut, sekali, di tempat yang
              // orangnya sedang menatap.
              if (!bolehDiubahKasir(order)) ...[
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.info_outline,
                        size: 14, color: KaataTheme.mutedOf(context)),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'Non-tunai: nomor bayarnya sudah terbit, jadi '
                        'pesanan ini tidak bisa diubah atau dibatalkan.',
                        style: TextStyle(
                            fontSize: 11,
                            color: KaataTheme.mutedOf(context)),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
              ],
              // Tiga tombol tidak muat satu baris di layar HP.
              //
              // Dengan jatah 1:1:2 di layar 360px, "Detail" dapat 8px —
              // delapan — dan tingginya membengkak jadi 120px karena
              // teksnya pecah satu huruf per baris: "De / tai / l".
              // Tidak ada galat untuk itu; Row mengecilkan yang bisa
              // dikecilkan, dan teks selalu bisa dikecilkan.
              //
              // Tombol utamanya turun ke barisnya sendiri, di lebar
              // berapa pun. Ambang "cukup lebar" sempat dicoba: di
              // 600px pun "Detail" masih pecah dua baris, jadi
              // ambangnya bukan disetel — ia dibuang.
              Builder(
                builder: (context) {
                  final detail = OutlinedButton.icon(
                    onPressed: onDetail,
                    icon: const Icon(Icons.receipt_long_outlined, size: 16),
                    label: const Text('Detail'),
                    style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(38)),
                  );
                  final ubah = OutlinedButton.icon(
                    onPressed: busy ||
                            !bolehUbahDiSini(context) ||
                            !bolehDiubahKasir(order)
                        ? null
                        : onUbah,
                    icon: const Icon(Icons.edit_outlined, size: 16),
                    label: const Text('Ubah'),
                    style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(38)),
                  );
                  final terima = FilledButton.icon(
                    onPressed:
                        busy || !bolehUbahDiSini(context) ? null : onSettle,
                    icon: busy
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(
                                strokeWidth: 2, color: Colors.white))
                        : const Icon(Icons.payments_outlined, size: 16),
                    label: const Text('Terima Pembayaran'),
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF10B981),
                      minimumSize: const Size.fromHeight(38),
                    ),
                  );

                  return Column(
                    children: [
                      Row(
                        children: [
                          Expanded(child: detail),
                          const SizedBox(width: 8),
                          Expanded(child: ubah),
                        ],
                      ),
                      const SizedBox(height: 8),
                      SizedBox(width: double.infinity, child: terima),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Pilihan cara bayar saat pesanan dilunasi di kasir.
///
/// Tunai ditaruh paling atas dan ditandai — itu yang dipilih
/// pelanggannya dari HP, dan hampir selalu itu pula yang terjadi.
/// Dua lainnya ada supaya kasir tidak pernah buntu: pelanggan yang
/// uangnya kurang tidak perlu pesanannya dibatalkan lalu diketik ulang.
class _MethodSheet extends StatelessWidget {
  final CustomerOrder order;
  final NumberFormat currency;
  final MetodeBayarMerchant metode;

  const _MethodSheet({
    required this.order,
    required this.currency,
    required this.metode,
  });

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Pesanan #${refOf(order.id)}',
                    style: TextStyle(
                        fontSize: 12.5, color: KaataTheme.mutedOf(context))),
                const SizedBox(height: 2),
                Text(
                  'Terima ${currency.format(order.total)} lewat',
                  style: const TextStyle(
                      fontWeight: FontWeight.bold, fontSize: 16),
                ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          // Tunai selalu ada, apa pun saklarnya. Pelanggan sudah berdiri
          // di depan kasir dengan uang di tangan; menolak menerimanya
          // karena sebuah saklar adalah kehilangan penjualan yang tidak
          // ada gunanya.
          _tile(context,
              method: 'cash',
              icon: Icons.payments_outlined,
              label: 'Tunai',
              note: 'Dipilih pelanggan saat memesan'),
          if (metode.aktif(MetodeBayar.qrisDinamis))
            _tile(context,
                method: 'qris',
                icon: Icons.qr_code_2,
                label: 'QRIS Dinamis',
                note: 'Tampilkan QR, lunas sendiri setelah dibayar'),
          if (metode.aktif(MetodeBayar.qrisStatis))
            _tile(context,
                method: 'qris_static',
                icon: Icons.qr_code_scanner,
                label: 'QRIS Statis',
                note: 'QR cetak merchant — cocokkan nominalnya dulu'),
          if (metode.transfer)
            _tile(context,
                method: 'transfer',
                icon: Icons.account_balance_outlined,
                label: 'Transfer',
                note: 'Rekening merchant, dikonfirmasi kasir'),
          const SizedBox(height: 8),
        ],
      ),
    );
  }

  Widget _tile(
    BuildContext context, {
    required String method,
    required IconData icon,
    required String label,
    required String note,
  }) {
    return ListTile(
      leading: Icon(icon, color: KaataTheme.brandDark),
      title: Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: Text(note, style: const TextStyle(fontSize: 11.5)),
      trailing: const Icon(Icons.chevron_right, size: 20),
      onTap: () => Navigator.pop(context, method),
    );
  }
}

/// Sisa waktu pelunasan, berdetak sendiri.
///
/// Berdetak tiap sepuluh detik, bukan tiap detik: yang perlu diketahui
/// kasir adalah "tinggal sebentar lagi", dan menggambar ulang seluruh
/// daftar enam kali lebih sering tidak menambah apa pun selain kerja.
class _Countdown extends StatefulWidget {
  final DateTime deadline;

  const _Countdown({required this.deadline});

  @override
  State<_Countdown> createState() => _CountdownState();
}

class _CountdownState extends State<_Countdown> {
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(const Duration(seconds: 10), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final left = widget.deadline.difference(DateTime.now());
    if (left.isNegative) {
      return _Chip(
        icon: Icons.timer_off_outlined,
        text: 'Waktu habis — pesanan akan dibatalkan',
        color: KaataTheme.onTintOf(context, Colors.red),
        background: KaataTheme.tintOf(context, Colors.red),
      );
    }

    // Tiga menit terakhir diberi warna.
    //
    // Dulu sepuluh, saat tenggangnya masih setengah jam. Dengan
    // tenggang sepuluh menit, ambang itu berarti hampir setiap pesanan
    // berwarna merah sejak awal — dan mewarnai semuanya sama saja
    // dengan tidak mewarnai apa pun.
    final urgent = left.inMinutes < 3;
    final menit = left.inMinutes;
    return _Chip(
      icon: Icons.timer_outlined,
      text: menit < 1
          ? 'Kurang dari 1 menit lagi'
          : 'Sisa waktu bayar $menit menit',
      color: urgent
          ? KaataTheme.onTintOf(context, Colors.amber)
          : KaataTheme.mutedOf(context),
      background: urgent
          ? KaataTheme.tintOf(context, Colors.amber)
          : KaataTheme.softFillOf(context),
    );
  }
}

class _Chip extends StatelessWidget {
  final IconData icon;
  final String text;
  final Color color;
  final Color background;

  const _Chip({
    required this.icon,
    required this.text,
    required this.color,
    required this.background,
  });

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 13, color: color),
            const SizedBox(width: 5),
            Text(text,
                style: TextStyle(
                    fontSize: 11.5, fontWeight: FontWeight.w600, color: color)),
          ],
        ),
      ),
    );
  }
}

/// Rincian pesanan sebelum uangnya diterima.
///
/// Kasir menagih sejumlah uang tanpa pernah melihat barangnya diserahkan
/// — daftar ini satu-satunya cara memastikan yang ditagih memang yang
/// dipesan saat pelanggan bertanya "kok segini?".
class _OrderDetailDialog extends StatelessWidget {
  final CustomerOrder order;
  final NumberFormat currency;

  const _OrderDetailDialog({required this.order, required this.currency});

  @override
  Widget build(BuildContext context) {
    final where = order.orderType == OrderType.takeAway
        ? 'Take Away'
        : 'Meja ${order.tableNumber ?? '-'}';

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      insetPadding: insetDialogWeb(context, vertikal: 40),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Pesanan #${refOf(order.id)}',
                style:
                    const TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
            const SizedBox(height: 2),
            Text(
              '$where · ${DateFormat('dd MMM yyyy · HH:mm').format(order.createdAt.toWib())}',
              style:
                  TextStyle(fontSize: 12, color: KaataTheme.mutedOf(context)),
            ),
            if (order.customerName?.trim().isNotEmpty == true)
              Text('a.n. ${order.customerName!.trim()}',
                  style: TextStyle(
                      fontSize: 12, color: KaataTheme.mutedOf(context))),
            const Divider(height: 20),
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final item in order.items) ...[
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(item.productName,
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w600)),
                                Text(
                                  '${item.quantity} x ${currency.format(item.price)}'
                                  '${item.notes?.isNotEmpty == true ? ' · ${item.notes}' : ''}',
                                  style: TextStyle(
                                      fontSize: 12,
                                      color: KaataTheme.mutedOf(context)),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 10),
                          Text(currency.format(item.subtotal),
                              style:
                                  const TextStyle(fontWeight: FontWeight.w600)),
                        ],
                      ),
                      const SizedBox(height: 10),
                    ],
                  ],
                ),
              ),
            ),
            const Divider(height: 20),
            // Rincian yang sama dengan struk dan layar checkout, baris
            // demi baris — dan dari angka yang SAMA.
            if (_adaRincian) ...[
              _row(context, 'Subtotal', currency.format(_dasar), soft: true),
              if (order.discountAmount > 0)
                _row(
                    context,
                    order.discountName?.trim().isNotEmpty == true
                        ? 'Diskon — ${order.discountName!.trim()}'
                        : 'Diskon',
                    '-${currency.format(order.discountAmount)}',
                    soft: true),
              if ((order.serviceAmount ?? 0) > 0)
                _row(
                    context,
                    labelPungutan(
                        'Biaya Service', order.serviceAmount, _dasarPungutan),
                    currency.format(order.serviceAmount!),
                    soft: true),
              if ((order.ppnAmount ?? 0) > 0)
                _row(
                    context,
                    labelPungutan('PPN', order.ppnAmount,
                        _dasarPungutan + (order.serviceAmount ?? 0)),
                    currency.format(order.ppnAmount!),
                    soft: true),
              if ((order.appFeeAmount ?? 0) > 0)
                _row(context, 'Biaya Layanan Aplikasi',
                    currency.format(order.appFeeAmount!),
                    soft: true),
              if ((order.roundingAmount ?? 0) != 0)
                _row(context, 'Pembulatan',
                    currency.format(order.roundingAmount!),
                    soft: true),
              if (order.voucherAmount > 0)
                _row(context, 'Voucher',
                    '-${currency.format(order.voucherAmount)}',
                    soft: true),
            ],
            const SizedBox(height: 4),
            _row(context, 'TOTAL', currency.format(order.total), bold: true),
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Tutup'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Harga barang — DIBACA dari pesanannya, bukan dikira-kira dari
  /// totalnya.
  ///
  /// Dulu baris ini menghitung `total - service - ppn`, dan itu salah
  /// pada setiap pesanan yang punya diskon, pembulatan, biaya layanan,
  /// atau voucher: keempatnya ikut menempel di total, jadi selisihnya
  /// bocor ke "Subtotal". Yang terlihat adalah angka yang tidak pernah
  /// ada — Rp 33.082 untuk barang seharga Rp 33.000 — dan kasir yang
  /// mencocokkannya dengan layar kasir menemukan dua angka berbeda
  /// untuk pesanan yang sama.
  ///
  /// Nilainya sudah tersimpan sejak pesanannya dibuat. Pesanan lama
  /// yang belum membawanya jatuh ke perhitungan yang dulu — tidak
  /// sempurna, tapi tidak ada angka lain yang bisa dipakai.
  int get _dasar =>
      order.baseAmount ??
      (order.total - (order.serviceAmount ?? 0) - (order.ppnAmount ?? 0));

  /// Angka yang pungutannya benar-benar dihitung dari: harga barang
  /// SESUDAH potongan.
  ///
  /// Diskon memotong lebih dulu, baru service dan PPN dihitung dari
  /// sisanya. Memakai subtotal di sini membuat persen yang tertulis
  /// lebih kecil daripada yang dipakai: service 5% atas potongan 20%
  /// tercetak sebagai 4%.
  int get _dasarPungutan => _dasar - order.discountAmount;

  bool get _adaRincian =>
      (order.serviceAmount ?? 0) > 0 ||
      (order.ppnAmount ?? 0) > 0 ||
      (order.appFeeAmount ?? 0) > 0 ||
      (order.roundingAmount ?? 0) != 0 ||
      order.discountAmount > 0 ||
      order.voucherAmount > 0;

  Widget _row(BuildContext context, String label, String value,
      {bool bold = false, bool soft = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label,
              style: TextStyle(
                fontWeight: bold ? FontWeight.bold : FontWeight.normal,
                fontSize: bold ? 15 : 13,
                color: soft ? KaataTheme.mutedOf(context) : null,
              )),
          Text(value,
              style: TextStyle(
                fontWeight: bold ? FontWeight.bold : FontWeight.w600,
                fontSize: bold ? 17 : 13,
                color: soft ? KaataTheme.mutedOf(context) : null,
              )),
        ],
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.check_circle_outline,
                size: 64, color: KaataTheme.borderOf(context)),
            const SizedBox(height: 14),
            Text('Tidak ada pesanan yang menunggu dibayar',
                textAlign: TextAlign.center,
                style: TextStyle(
                    color: KaataTheme.mutedOf(context), fontSize: 14)),
            const SizedBox(height: 6),
            Text(
              'Pesanan dari HP pelanggan yang memilih bayar tunai akan muncul di sini.',
              textAlign: TextAlign.center,
              style:
                  TextStyle(color: KaataTheme.mutedOf(context), fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }
}

/// Bukti bayar QRIS Statis, ditunjukkan sebelum kasir menyatakan lunas.
///
/// Buktinya ditampilkan, bukan sekadar ditautkan. Kasir yang harus
/// membuka tautan satu per satu akan berhenti membukanya setelah pesanan
/// kelima — dan yang tidak dibuka akan dilunaskan tanpa dilihat.
class _DialogBuktiQris extends StatelessWidget {
  final CustomerOrder order;
  final NumberFormat currency;

  const _DialogBuktiQris({required this.order, required this.currency});

  @override
  Widget build(BuildContext context) {
    final muted = KaataTheme.mutedOf(context);
    final adaBukti = order.adaBuktiBayar;

    return AlertDialog(
      title: Text('Pesanan #${refOf(order.id)}',
          style: const TextStyle(fontSize: 16)),
      content: SizedBox(
        width: 340,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Tagihan', style: TextStyle(fontSize: 12, color: muted)),
            Text(currency.format(order.total),
                style:
                    const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
            const SizedBox(height: 14),
            if (adaBukti)
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: SizedBox(
                  height: 260,
                  width: double.infinity,
                  // Gambarnya diambil di sini, saat dialognya dibuka
                  // — yaitu saat seseorang memang mau melihatnya.
                  // Dulu ia ikut di tiap baris pesanan, tersiar ke
                  // semua layar tiap kali statusnya berubah.
                  child: FutureBuilder<String?>(
                    future: order.buktiBayarBase64?.isNotEmpty == true
                        ? Future.value(order.buktiBayarBase64)
                        : BuktiBayarRepository().gambar(order.id),
                    builder: (context, snap) {
                      if (snap.connectionState == ConnectionState.waiting) {
                        return const Center(child: CircularProgressIndicator());
                      }
                      return GambarTersimpan(
                        base64: snap.data,
                        jalurLama: order.buktiBayarUrl,
                        ember: 'bukti-bayar',
                        fit: BoxFit.contain,
                      );
                    },
                  ),
                ),
              )
            else
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: KaataTheme.tintOf(context, Colors.amber),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  'Pelanggan belum mengunggah bukti. Pastikan uangnya '
                  'benar-benar masuk sebelum melunaskan — tidak ada kabar '
                  'dari penyedia pembayaran untuk QR statis.',
                  style: TextStyle(fontSize: 12.5, height: 1.45, color: muted),
                ),
              ),
            const SizedBox(height: 12),
            Text(
              'QR statis tidak membawa nominal, jadi yang paling mungkin '
              'keliru bukan QR-nya melainkan jumlah yang diketik '
              'pelanggan. Cocokkan dengan tagihan di atas.',
              style: TextStyle(fontSize: 11.5, height: 1.45, color: muted),
            ),
          ],
        ),
      ),
      actions: [
        DialogActions(
          confirmLabel: 'Uangnya Masuk, Lunaskan',
          onConfirm: () => Navigator.pop(context, true),
        ),
      ],
    );
  }
}
