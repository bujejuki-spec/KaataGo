import '../widgets/app_toast.dart';
import '../db/tarif_layanan_repository.dart';
import '../db/metode_bayar_repository.dart';
import '../db/order_repository.dart';
import '../models/customer_order.dart';
import '../utils/hitung_ulang_pesanan.dart';
import '../utils/pesan_galat.dart';
import '../models/metode_bayar.dart';
import '../models/receipt_data.dart';
import '../db/customer_display_repository.dart';
import '../db/bank_account_repository.dart';
import '../models/bank_account.dart';
import 'dart:async';
import 'package:flutter/material.dart';

import '../theme.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../models/order_type.dart';
import '../models/transaction.dart';
import '../providers/auth_provider.dart';
import '../providers/cart_provider.dart';
import '../providers/product_provider.dart';
import 'payment_qris_screen.dart';
import 'payment_qris_statis_screen.dart';
import 'payment_transfer_screen.dart';
import 'receipt_screen.dart';
import 'customer_receipt_screen.dart';
import '../widgets/cash_payment_dialog.dart';
import '../db/discount_repository.dart';
import '../db/restaurant_repository.dart';
import '../models/restaurant.dart';
import '../widgets/charge_summary.dart';
import '../widgets/quantity_dialog.dart';
import '../widgets/cart_line_tile.dart';
import '../models/cart_item.dart';
import '../utils/field_rules.dart';
import '../models/discount.dart';

class CheckoutScreen extends StatefulWidget {
  /// Pesanan tertunda yang sedang diubah, kalau layar ini dicapai dari
  /// Pending Payment lewat tombol "Ubah".
  ///
  /// Saat terisi, tombol utamanya MENIMPA isi pesanan ini alih-alih
  /// membuat penjualan baru. Tanpa pembedaan itu, mengubah pesanan
  /// melahirkan penjualan kedua sementara pesanan lamanya tetap
  /// menunggu dibayar — pelanggan ditagih dua kali untuk makanan yang
  /// sama.
  final CustomerOrder? pesananDiubah;

  const CheckoutScreen({super.key, this.pesananDiubah});

  @override
  State<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends State<CheckoutScreen> {
  final _tableCtrl = TextEditingController();
  final _customerNameCtrl = TextEditingController();
  OrderType _orderType = OrderType.dineIn;

  @override
  void initState() {
    super.initState();
    _prefillDariPesanan();
    _loadResto();
    _loadDiscounts();
    _muatMetodeBayar();
  }

  /// Metode yang dinyalakan merchant ini.
  MetodeBayarMerchant _metode = const MetodeBayarMerchant();

  final _layarDepan = CustomerDisplayRepository();

  /// Menyalakan layar pelanggan dengan rincian dan cara bayarnya.
  ///
  /// Rekeningnya disalin ke barisnya, bukan dibaca perangkat layar
  /// depan: perangkat itu tidak perlu hak baca atas rekening perusahaan
  /// hanya untuk menampilkan satu baris yang memang sedang ditunjukkan
  /// ke pelanggan.
  Future<void> _nyalakanLayarDepan(
    String restoId,
    CartProvider cart,
    PaymentMethod method,
    int amount,
  ) async {
    try {
      final baris = [
        for (final i in cart.items)
          BarisTampilan(
            nama: i.product.name,
            qty: i.quantity,
            // Harga dasar, sama seperti yang dilihat pelanggan di
            // menu dan di keranjangnya.
            total: i.subtotal,
          ),
      ];

      // Service dan potongan tidak menempel di baris mana pun — yang
      // satu ditambahkan per tagihan, yang lain dikurangkan dari
      // totalnya. Tanpa disebut, pelanggan yang menjumlahkan sendiri
      // barisnya mendapat angka lain daripada yang tertulis besar di
      // bawahnya.
      final biaya = cart.chargesFor(_orderType);
      final potongan = cart.discountFor(_orderType);
      final rincian = RincianBiaya(
        // Harga barang saja, belum ber-PPN — PPN-nya dikirim di
        // barisnya sendiri di bawah, persis seperti di struk.
        subtotal: cart.baseTotal,
        service: biaya.service,
        ppn: biaya.ppn,
        appFee: biaya.appFee,
        discount: potongan?.amount ?? 0,
        discountName: potongan?.discount.name,
        servicePercent: cart.servicePercent,
      );

      BankAccount? rekening;
      if (method == PaymentMethod.transfer) {
        rekening = await BankAccountRepository().utama(restoId);
      }

      await _layarDepan.tampilkan(
        restoId,
        amount: amount,
        items: baris,
        paymentMethod: switch (method) {
          PaymentMethod.cash => 'cash',
          PaymentMethod.qris => 'qris',
          PaymentMethod.qrisStatic => 'qris_static',
          _ => 'transfer',
        },
        qrImageUrl:
            method == PaymentMethod.qrisStatic ? _metode.qrisStatisUrl : null,
        bankName: rekening?.bankName,
        accountNumber: rekening?.accountNumber,
        accountHolder: rekening?.accountHolder,
        rincian: rincian.kosong ? null : rincian,
      );
    } catch (_) {}
  }

  Future<void> _muatMetodeBayar() async {
    final restoId = context.read<AuthProvider>().restoId;
    if (restoId == null) return;
    try {
      final m = await MetodeBayarRepository().baca(restoId);
      if (mounted) setState(() => _metode = m);
    } catch (_) {
      // Gagal membacanya bukan alasan menahan kasir menerima uang. Tanpa
      // jawaban, yang ditawarkan tetap bawaannya.
    }
  }

  @override
  void dispose() {
    _tableCtrl.dispose();
    _customerNameCtrl.dispose();
    super.dispose();
  }

  final _restoRepo = RestaurantRepository();
  Restaurant? _resto;

  /// Produk di keranjang yang ternyata sudah habis. Dapur bisa
  /// menandainya di sela kasir menyusun pesanan.
  Set<String> _soldOut = {};

  /// Rates come from the resto record, so the same order rung up on any
  /// device splits identically.
  double get _ppnPercent => _resto?.ppnPercent ?? 0;
  double get _servicePercent => _resto?.servicePercent ?? 0;

  /// Diskon yang berlaku hari ini, dimuat sekali saat layar dibuka.
  Future<void> _loadDiscounts() async {
    final restoId = context.read<AuthProvider>().restoId;
    if (restoId == null) return;
    try {
      final live = await DiscountRepository().liveForResto(restoId);
      if (!mounted) return;
      context.read<CartProvider>().setDiscounts(live);
    } catch (_) {
      // Luring, atau tabelnya belum dimigrasi. Tanpa diskon, harganya
      // kembali ke harga daftar — bukan transaksi yang gagal.
    }
  }

  Future<void> _loadResto() async {
    final restoId = context.read<AuthProvider>().restoId;
    if (restoId == null) return;
    try {
      final resto = await _restoRepo.getOnce(restoId);
      if (!mounted) return;
      setState(() {
        _resto = resto;
        // Kalau resto ini tidak melayani cara makan yang sedang
        // terpilih, pindahkan sekarang — bukan menunggu kasir menekan
        // tombol bayar lalu ditolak.
        if (resto != null && !resto.orderTypes.contains(_orderType)) {
          _orderType = resto.orderTypes.first;
        }
      });
      context.read<CartProvider>().setRates(
            ppn: resto?.ppnPercent ?? 0,
            service: resto?.servicePercent ?? 0,
            pembulatan: resto?.roundingStep ?? 0,
          );
      await _muatTarifLayanan();
    } catch (_) {
      // Offline — fall back to no charges rather than guessing a rate.
    }
  }

  /// Tarif Biaya Layanan Aplikasi, dari server atau dari salinan di
  /// perangkat.
  ///
  /// Dipisah dari pemuatan resto supaya kegagalan membaca tarif tidak
  /// ikut menggagalkan pemuatan setelan pungutan — dan sebaliknya.
  Future<void> _muatTarifLayanan() async {
    final restoId = context.read<AuthProvider>().restoId;
    if (restoId == null) return;
    final tarif = await TarifLayananRepository().muat(restoId);
    if (!mounted) return;
    context.read<CartProvider>().setTarifLayanan(tarif);
  }

  bool get _isDineIn => _orderType == OrderType.dineIn;

  /// Cara makan yang dilayani resto ini. Sebelum datanya termuat,
  /// keduanya dianggap dilayani — itu keadaan sebelum ini dan berlaku
  /// untuk hampir semua resto.
  List<OrderType> get _orderTypes =>
      _resto?.orderTypes ?? const [OrderType.dineIn, OrderType.takeAway];

  /// Nomor meja dan nama pelanggan pada pesanan yang sedang diubah.
  ///
  /// Keduanya DIKUNCI kalau pesanannya sudah membawanya: yang mengisi
  /// adalah pelanggan yang memesan dari mejanya sendiri, dan kasir
  /// yang mengubah isinya memindahkan pesanan orang ke meja lain tanpa
  /// ada yang memintanya. Yang kosong tetap bisa diisi kasir — pesanan
  /// lama memang ada yang tidak membawa keduanya.
  void _prefillDariPesanan() {
    final pesanan = widget.pesananDiubah;
    if (pesanan == null) return;

    _orderType = pesanan.orderType;

    final meja = pesanan.tableNumber?.trim() ?? '';
    if (meja.isNotEmpty) _tableCtrl.text = meja;

    final nama = pesanan.customerName?.trim() ?? '';
    if (nama.isNotEmpty) _customerNameCtrl.text = nama;
  }

  /// Benar kalau medan ini datang dari pesanannya, bukan dari kasir.
  bool get _mejaTerkunci =>
      widget.pesananDiubah?.tableNumber?.trim().isNotEmpty == true;

  bool get _namaTerkunci =>
      widget.pesananDiubah?.customerName?.trim().isNotEmpty == true;

  /// Free-form label, not a number — "A01" and "VIP-2" are valid tables.
  String? get _tableNumber {
    final raw = _tableCtrl.text.trim();
    return raw.isEmpty ? null : raw;
  }

  String get _customerName => _customerNameCtrl.text.trim();

  /// Dine In needs a table number; Take Away needs a customer name
  /// instead (there's no table to deliver it to).
  /// Metode di model bersama, jadi enum transaksi kasir.
  ///
  /// Dua daftar untuk hal yang sama memang tidak ideal, tapi enum
  /// transaksi sudah tersimpan bertahun-tahun di basis data lokal tiap
  /// kasir — menggantinya berarti menulis ulang riwayat di ratusan HP.
  PaymentMethod _enumDari(MetodeBayar m) => switch (m) {
        MetodeBayar.tunai => PaymentMethod.cash,
        MetodeBayar.qrisDinamis => PaymentMethod.qris,
        MetodeBayar.qrisStatis => PaymentMethod.qrisStatic,
        MetodeBayar.transfer => PaymentMethod.transfer,
      };

  bool get _canPay =>
      _isDineIn ? _tableNumber != null : _customerName.isNotEmpty;

  /// Reopens the options popup on an existing line, so a wrong spice
  /// level or a mistaken add can be fixed without clearing the cart.
  Future<void> _editLine(
      BuildContext context, CartProvider cart, CartItem item) async {
    final result = await showDialog<QuantityDialogResult>(
      context: context,
      // Dialognya dibuka di navigator yang SAMA dengan yang
      // menutupnya. Lihat catatan di dialog_di_navigator_test.dart.
      useRootNavigator: false,
      builder: (_) => QuantityDialog(
        showStock: true,
        product: item.product,
        initialQuantity: item.quantity,
        initialLevels: item.selectedLevels,
        initialToppings: item.selectedToppings,
        initialNotes: item.notes,
        editing: true,
      ),
    );
    if (result == null) return;
    cart.updateLine(
      item.lineId,
      quantity: result.quantity,
      selectedLevels: result.selectedLevels,
      selectedToppings: result.selectedToppings,
      notes: result.notes,
    );
  }

  @override
  Widget build(BuildContext context) {
    final currency = NumberFormat.currency(
      locale: 'id_ID',
      symbol: 'Rp ',
      decimalDigits: 0,
    );

    return Scaffold(
      appBar: AppBar(title: const Text('Kasir')),
      body: Consumer<CartProvider>(
        builder: (context, cart, _) {
          if (cart.items.isEmpty) {
            return const Center(
                child: Text('Keranjang kosong. Pilih produk dulu.'));
          }
          // Satu gulungan untuk daftar item dan rinciannya sekaligus,
          // bukan dua bagian yang berebut tinggi lewat Expanded.
          //
          // Dengan Expanded, blok rincian di bawah lebih tinggi daripada
          // layar tablet yang pendek: daftar itemnya diperas jadi nol
          // dan tombol bayarnya terpotong di tepi bawah, tanpa ada yang
          // bisa digulir untuk menemukannya.
          return ListView(
            children: [
              for (final item in cart.items)
                // Harga barang TANPA PPN, karena PPN-nya kini berdiri
                // sebagai barisnya sendiri di rincian di bawah.
                //
                // Dibiarkan berisi harga ber-PPN, kolom angkanya tidak
                // bisa dijumlahkan ke bawah: baris 22.200, Subtotal
                // 20.000, dan tidak ada yang menjelaskan selisihnya.
                // Dengan harga dasar, layar ini terbaca persis sama
                // dengan struk yang akan dia pegang sesudahnya.
                CartLineTile(
                  item: item,
                  unitPrice: item.effectiveUnitPrice,
                  lineTotal: item.subtotal,
                  currency: currency,
                  onIncrement: () => cart.incrementLine(item.lineId),
                  onDecrement: () => cart.decrementLine(item.lineId),
                  onDelete: () => cart.removeLine(item.lineId),
                  onEdit: () => _editLine(context, cart, item),
                  soldOut: _soldOut.contains(item.product.id),
                ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    // Hanya cara makan yang benar-benar dilayani resto
                    // ini. Tombol yang selalu ada berarti pesanan yang
                    // tidak bisa dilayani tetap masuk, dan yang menolak
                    // belakangan adalah orang — di depan pelanggan yang
                    // sudah membayar.
                    if (_orderTypes.length > 1)
                      SegmentedButton<OrderType>(
                        segments: const [
                          ButtonSegment(
                            value: OrderType.dineIn,
                            label: Text('Dine In'),
                            icon: Icon(Icons.restaurant_outlined),
                          ),
                          ButtonSegment(
                            value: OrderType.takeAway,
                            label: Text('Take Away'),
                            icon: Icon(Icons.shopping_bag_outlined),
                          ),
                        ],
                        selected: {_orderType},
                        onSelectionChanged: (v) =>
                            setState(() => _orderType = v.first),
                      )
                    else
                      // Satu-satunya pilihan tetap ditulis, bukan
                      // dihilangkan begitu saja: struk dan layar dapur
                      // menyebut Dine In atau Take Away, dan kasir harus
                      // tahu yang mana tanpa harus menebak.
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Chip(
                          avatar: Icon(
                            _isDineIn
                                ? Icons.restaurant_outlined
                                : Icons.shopping_bag_outlined,
                            size: 17,
                          ),
                          label: Text(_isDineIn ? 'Dine In' : 'Take Away'),
                        ),
                      ),
                    const SizedBox(height: 12),
                    if (_isDineIn) ...[
                      TextField(
                        inputFormatters: batasPanjang(kTableNoMaxLength),
                        controller: _tableCtrl,
                        readOnly: _mejaTerkunci,
                        textCapitalization: TextCapitalization.characters,
                        decoration: InputDecoration(
                          labelText: 'Nomor Meja',
                          hintText: 'Contoh: 7, A01, VIP-2',
                          prefixIcon: const Icon(Icons.table_bar_outlined),
                          border: const OutlineInputBorder(),
                          suffixIcon: _mejaTerkunci
                              ? const Icon(Icons.lock_outline, size: 18)
                              : null,
                          helperText: _mejaTerkunci
                              ? 'Dari pesanan pelanggan — tidak bisa diubah'
                              : null,
                        ),
                        onChanged: (_) => setState(() {}),
                      ),
                      const SizedBox(height: 12),
                      // Namanya opsional di Dine In, dan sengaja begitu.
                      //
                      // Yang mengantarkan makanannya sudah tahu ke meja
                      // mana — nomor mejanya di atas sudah cukup. Nama di
                      // sini gunanya untuk yang datang sesudahnya:
                      // struk yang dicari, pesanan yang ditanyakan
                      // ulang, atau meja yang isinya dua rombongan.
                      // Mewajibkannya cuma menambah satu ketikan di
                      // tiap transaksi untuk sesuatu yang tidak selalu
                      // ditanyakan kasirnya.
                      TextField(
                        controller: _customerNameCtrl,
                        inputFormatters: nameFormatters,
                        readOnly: _namaTerkunci,
                        textCapitalization: TextCapitalization.words,
                        maxLength: kNameMaxLength,
                        decoration: InputDecoration(
                          labelText: 'Nama Customer (opsional)',
                          prefixIcon: const Icon(Icons.person_outline),
                          border: const OutlineInputBorder(),
                          suffixIcon: _namaTerkunci
                              ? const Icon(Icons.lock_outline, size: 18)
                              : null,
                          helperText: _namaTerkunci
                              ? 'Dari pesanan pelanggan — tidak bisa diubah'
                              : 'Muncul di struk dan layar dapur',
                          counterText: '',
                        ),
                        onChanged: (_) => setState(() {}),
                      ),
                    ] else
                      TextField(
                        controller: _customerNameCtrl,
                        inputFormatters: nameFormatters,
                        readOnly: _namaTerkunci,
                        textCapitalization: TextCapitalization.words,
                        maxLength: kNameMaxLength,
                        decoration: InputDecoration(
                          labelText: 'Nama Customer',
                          prefixIcon: const Icon(Icons.person_outline),
                          border: const OutlineInputBorder(),
                          suffixIcon: _namaTerkunci
                              ? const Icon(Icons.lock_outline, size: 18)
                              : null,
                          helperText: _namaTerkunci
                              ? 'Dari pesanan pelanggan — tidak bisa diubah'
                              : 'Wajib diisi — dipanggil saat pesanan siap diambil',
                          counterText: '',
                        ),
                        onChanged: (_) => setState(() {}),
                      ),
                    const SizedBox(height: 16),
                    // Pembulatannya ikut ke kotak potongan kalau ada
                    // potongan: di sana ia dihitung SESUDAH potongan,
                    // dan angka yang benar-benar dibayar ada di situ
                    // juga.
                    ChargeSummary(
                      charges: cart.chargesFor(_orderType),
                      ppnPercent: _ppnPercent,
                      servicePercent: _servicePercent,
                      serviceApplies: _isDineIn,
                      currency: currency,
                      pembulatan: cart.discountFor(_orderType) == null
                          ? cart.pembulatanFor(_orderType)
                          : 0,
                      totalTampil: cart.discountFor(_orderType) == null
                          ? cart.payableFor(_orderType)
                          : null,
                    ),
                    if (cart.discountFor(_orderType) case final applied?) ...[
                      const SizedBox(height: 8),
                      _DiscountLine(
                        name: applied.discount.name,
                        amount: applied.amount,
                        pembulatan: cart.pembulatanFor(_orderType),
                        payable: cart.payableFor(_orderType),
                        currency: currency,
                        // Promo lain yang juga berlaku. Dipakai tetap
                        // satu — menumpuk dua memberi potongan yang
                        // tidak pernah direncanakan siapa pun — tapi
                        // yang terbesar belum tentu yang dijanjikan ke
                        // pelanggan yang sedang berdiri di depan kasir.
                        pilihan: cart.diskonTersedia(_orderType),
                        terpilih: applied.discount.id,
                        onPilih: (id) => cart.pilihDiskon(id),
                      ),
                    ],
                    const SizedBox(height: 16),
                    // Tombolnya mengikuti yang dinyalakan merchant di
                    // Info Pembayaran. Menawarkan metode yang tidak
                    // dilayani resto berarti kasir menjanjikan cara bayar
                    // yang tidak ada di depan pelanggan yang sudah
                    // mengeluarkan HP-nya.
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final m in _metode.yangAktif)
                          SizedBox(
                            width: _metode.yangAktif.length > 2 ? 150 : null,
                            child: OutlinedButton(
                              onPressed: !_canPay
                                  ? null
                                  : () => _handlePayment(
                                      context, cart, _enumDari(m)),
                              child: Text(m.label),
                            ),
                          ),
                      ],
                    ),
                    if (!_canPay) ...[
                      const SizedBox(height: 8),
                      Text(
                        _isDineIn
                            ? 'Isi nomor meja dulu sebelum bisa checkout.'
                            : 'Isi nama customer dulu sebelum bisa checkout.',
                        style: const TextStyle(color: Colors.red, fontSize: 12),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  /// Memeriksa ulang ketersediaan sebelum uang diterima.
  ///
  /// Sumbernya daftar produk yang sudah disinkronkan layar kasir, bukan
  /// panggilan jaringan baru: kasir sering bekerja dengan koneksi
  /// seadanya, dan menahan pembayaran sambil menunggu jawaban server
  /// adalah antrean yang berhenti.
  Future<bool> _pastikanMasihAda(
      BuildContext context, CartProvider cart) async {
    final terbaru = context.read<ProductProvider>().products;
    if (terbaru.isEmpty) return true;

    final habis = <String>{
      for (final p in terbaru)
        if (p.outOfStock) p.id,
    };
    final kena = <String>{
      for (final item in cart.items)
        if (habis.contains(item.product.id)) item.product.id,
    };

    setState(() => _soldOut = kena);
    if (kena.isEmpty) return true;

    final nama = <String>{
      for (final item in cart.items)
        if (kena.contains(item.product.id)) item.product.name,
    };

    await showDialog<void>(
      context: context,
      // Dialognya dibuka di navigator yang SAMA dengan yang
      // menutupnya. Lihat catatan di dialog_di_navigator_test.dart.
      useRootNavigator: false,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        icon: const Icon(Icons.remove_shopping_cart_outlined,
            size: 38, color: Colors.red),
        title: const Text('Ada menu yang sudah habis'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final n in nama)
              Text('• $n', style: const TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 10),
            Text(
              'Hapus dulu dari keranjang sebelum menerima pembayaran.',
              textAlign: TextAlign.center,
              style:
                  TextStyle(fontSize: 12.5, color: KaataTheme.mutedOf(context)),
            ),
          ],
        ),
        actionsAlignment: MainAxisAlignment.center,
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Kembali ke Keranjang'),
          ),
        ],
      ),
    );
    return false;
  }

  /// Menimpa isi pesanan tertunda dengan isi keranjang.
  ///
  /// Angkanya diambil dari keranjang, bukan dihitung ulang dari pesanan
  /// tersimpan. Keranjang tahu level dan topping apa yang dicentang,
  /// jadi promo yang menyasar topping pun ikut terhitung — dan yang
  /// tersimpan sama persis dengan yang barusan dilihat kasir di layar.
  ///
  /// Tidak ada uang yang berpindah di sini. Pembayarannya tetap
  /// dilakukan dari Pending Payment, satu tempat, supaya tidak ada dua
  /// jalur berbeda yang sama-sama bisa menyatakan pesanan lunas.
  Future<bool> _simpanPerubahan(
    BuildContext context,
    CartProvider cart,
    PaymentMethod method,
    CustomerOrder pesanan,
  ) async {
    final items = [
      for (final i in cart.items)
        CustomerOrderItem(
          productId: i.product.id,
          productName: i.product.name,
          price: i.effectiveUnitPrice,
          quantity: i.quantity,
          notes: i.noteSummary,
          selectedLevels: i.selectedLevels,
          selectedToppings: i.selectedToppings,
        ),
    ];

    final hitungan = HitunganPesanan(
      pajak: cart.chargesFor(_orderType),
      diskon: cart.discountFor(_orderType),
      pembulatan: cart.pembulatanFor(_orderType),
      voucher: 0,
      promoTakTerhitung: const [],
    );

    try {
      await OrderRepository().ubahPesananTertunda(
        pesanan.id,
        items: items,
        hitungan: hitungan,
        paymentMethod: CartProvider.kunciMetodeGl(method),
      );
      return true;
    } catch (e) {
      if (!context.mounted) return false;
      // Kalimat dari SQL kita sendiri diloloskan: "Pesanan ini sudah
      // cancelled" memberi tahu kasir apa yang harus dilakukan,
      // sementara "Terjadi gangguan sesaat" menyuruhnya mengulang
      // sesuatu yang akan ditolak persis sama, selamanya.
      final sebab = pesanAturan(e) ?? pesanGalat(e);
      showAppToast(context, 'Gagal menyimpan perubahan: $sebab',
          isError: true);
      return false;
    }
  }

  /// Menyimpan perubahan, lalu menerima pembayarannya sekaligus.
  ///
  /// ── Kenapa dua hal ini jadi satu ────────────────────────────────────
  ///
  /// Dulu layar ini berhenti setelah menyimpan: kasir kembali ke
  /// Pending Payment, mencari pesanan yang BARU SAJA diubahnya,
  /// menekan "Terima Pembayaran", lalu memilih cara bayar untuk kedua
  /// kalinya. Padahal ia sudah memilihnya di sini, dan orangnya sudah
  /// mengulurkan uang.
  ///
  /// Yang TIDAK berubah: tidak ada penjualan baru yang dibuat.
  /// `cart.checkout` sengaja tidak dipanggil — pesanannya sudah ada di
  /// `orders`, dan membuat yang kedua berarti satu makanan tercatat
  /// terjual dua kali, stoknya terpotong dua kali, dan laporannya
  /// menyebut omzet yang tidak pernah masuk laci.
  ///
  /// Urutannya: simpan dulu, baru minta uangnya. Terbalik, kasir
  /// menghitung kembalian dari angka yang ternyata gagal tersimpan.
  Future<void> _simpanLaluBayar(
    BuildContext context,
    CartProvider cart,
    PaymentMethod method,
    CustomerOrder pesanan,
  ) async {
    if (!await _simpanPerubahan(context, cart, method, pesanan)) return;
    if (!context.mounted) return;

    final amount = cart.payableFor(_orderType);

    int? cashReceived;
    if (method == PaymentMethod.cash) {
      cashReceived = await showDialog<int>(
        context: context,
        // Dialognya dibuka di navigator yang SAMA dengan yang
        // menutupnya. Lihat catatan di dialog_di_navigator_test.dart.
        useRootNavigator: false,
        builder: (_) => CashPaymentDialog(total: amount),
      );
      // Dibatalkan di dialog uang: perubahannya SUDAH tersimpan, dan
      // itu memang yang diminta kasir saat menekan simpan. Yang belum
      // terjadi cuma uangnya, dan pesanannya tetap menunggu di Pending
      // Payment — dikatakan terus terang, bukan dibiarkan ditebak.
      if (cashReceived == null) {
        if (!context.mounted) return;
        showAppToast(context,
            'Perubahan tersimpan. Pembayarannya belum diterima.');
        return;
      }
    } else {
      final adaQr = _metode.adaQrStatis;
      if (method == PaymentMethod.qrisStatic && !adaQr) {
        showAppToast(context, 'QR statisnya belum dipasang di Info Pembayaran.',
            isError: true);
        return;
      }
      final confirmed = await Navigator.of(context).push<bool>(
        MaterialPageRoute(
          builder: (_) => switch (method) {
            PaymentMethod.qris => PaymentQrisScreen(amount: amount),
            PaymentMethod.qrisStatic => PaymentQrisStatisScreen(
                  amount: amount,
                  qr: (
                    base64: _metode.qrisStatisBase64,
                    jalurLama: _metode.qrisStatisUrl
                  )),
            _ => PaymentTransferScreen(amount: amount),
          },
        ),
      );
      if (confirmed != true) {
        if (!context.mounted) return;
        showAppToast(context,
            'Perubahan tersimpan. Pembayarannya belum diterima.');
        return;
      }
    }

    if (!context.mounted) return;
    final auth = context.read<AuthProvider>();
    try {
      await OrderRepository().settlePayment(
        pesanan.id,
        method: CartProvider.kunciMetodeGl(method),
        cashReceived: cashReceived,
        settledBy: auth.user?.email,
      );
    } catch (e) {
      if (!context.mounted) return;
      final sebab = pesanAturan(e) ?? pesanGalat(e);
      showAppToast(context, 'Gagal menyimpan pembayaran: $sebab',
          isError: true);
      return;
    }

    cart.clear();
    if (!context.mounted) return;
    await context.read<ProductProvider>().load();
    if (!context.mounted) return;

    final kembali = (cashReceived ?? 0) - amount;
    showAppToast(
      context,
      method != PaymentMethod.cash
          ? 'Pesanan lunas.'
          : kembali > 0
              ? 'Pesanan lunas. Kembalian '
                  '${NumberFormat.currency(locale: 'id_ID', symbol: 'Rp ', decimalDigits: 0).format(kembali)}.'
              : 'Pesanan lunas — uang pas.',
    );

    // Struknya dibuka dari pesanan yang SUDAH tersimpan, bukan dari
    // keranjang: yang dicetak harus yang tercatat.
    try {
      final segar = await OrderRepository().satu(pesanan.id);
      if (context.mounted && segar != null) {
        await Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => CustomerReceiptScreen(order: segar),
          ),
        );
      }
    } catch (_) {
      // Struk gagal dibuka bukan alasan menahan kasir: uangnya sudah
      // tercatat, dan struknya tetap bisa dibuka dari Riwayat Pesanan.
    }

    if (!context.mounted) return;
    // Dua layar ditutup sekaligus: checkout dan layar kasirnya, kembali
    // ke Pending Payment yang membukanya.
    Navigator.of(context)
      ..pop()
      ..pop(true);
  }

  Future<void> _handlePayment(
      BuildContext context, CartProvider cart, PaymentMethod method) async {
    if (!_canPay) return;

    // Sedang mengubah pesanan pelanggan yang sudah ada.
    //
    // Tidak ada PENJUALAN BARU yang dibuat — pesanannya sudah ada, dan
    // membuat yang kedua berarti satu makanan tercatat terjual dua
    // kali. Tapi uangnya memang berpindah di sini: kasir yang sudah
    // memilih cara bayar berdiri di depan orang yang mengulurkan uang,
    // dan menyuruhnya kembali ke antrean Pending Payment untuk menekan
    // "Terima Pembayaran" adalah satu langkah yang seluruhnya terbuang.
    final diubah = widget.pesananDiubah;
    if (diubah != null) {
      await _simpanLaluBayar(context, cart, method, diubah);
      return;
    }
    if (!await _pastikanMasihAda(context, cart)) return;
    if (!context.mounted) return;
    final tableNumber = _isDineIn ? _tableNumber : null;

    // Yang ditagih adalah total tagihannya, bukan subtotal menunya.
    //
    // `cart.total` berhenti di harga menu (dasar + PPN) dan tidak
    // memuat biaya service. Pada Take Away keduanya kebetulan sama
    // persis — dan justru itu yang membuat selisihnya lolos begitu
    // lama: hanya Dine In yang salah, dan salahnya selalu kurang.
    // QR yang menagih kurang berarti lacinya kurang tiap hari, dan
    // baru ketahuan saat tutup buku.
    // Sesudah potongan: inilah yang ditagihkan, dicetak di QR, dan
    // dihitung kembaliannya.
    final amount = cart.payableFor(_orderType);

    // Layar depan dinyalakan sebelum cara bayarnya dijalankan, dan
    // untuk SEMUA cara bayar — bukan cuma QRIS dinamis seperti dulu.
    //
    // Pelanggan yang membayar tunai tidak pernah melihat apa yang
    // ditagihkan; yang memindai QRIS statis tidak punya apa pun untuk
    // dipindai di layar depan; yang mentransfer mendengar nomor
    // rekening dibacakan di tengah keramaian. Ketiganya diselesaikan
    // dengan menyebut rinciannya di sini.
    //
    // Kegagalannya diabaikan dengan sengaja: layar depan pelengkap, dan
    // kasir yang tidak bisa menyelesaikan pembayaran karena perangkat
    // kedua sedang mati adalah kerugian yang jauh lebih besar.
    final restoUntukLayar = context.read<AuthProvider>().restoId;
    if (restoUntukLayar != null) {
      unawaited(_nyalakanLayarDepan(restoUntukLayar, cart, method, amount));
    }

    // Cash: the cashier keys in what the customer handed over so the
    // change is worked out here instead of in their head — and so the
    // receipt can print both figures.
    int? cashReceived;
    if (method == PaymentMethod.cash) {
      cashReceived = await showDialog<int>(
        context: context,
        // Dialognya dibuka di navigator yang SAMA dengan yang
        // menutupnya. Lihat catatan di dialog_di_navigator_test.dart.
        useRootNavigator: false,
        builder: (_) => CashPaymentDialog(total: amount),
      );
      if (cashReceived == null || !context.mounted) {
        if (restoUntukLayar != null) {
          unawaited(_layarDepan.kosongkan(restoUntukLayar).catchError((_) {}));
        }
        return;
      }
    }

    // QRIS/Transfer show a dummy "simulate payment" screen first, and
    // only proceed if the cashier confirms it went through.
    if (method != PaymentMethod.cash) {
      // QRIS Statis punya layarnya sendiri: QR-nya milik merchant, tidak
      // membawa nominal, dan tidak ada webhook yang menyatakan lunas —
      // yang bersaksi kasirnya, setelah melihat bukti transfer.
      final adaQr = _metode.adaQrStatis;
      if (method == PaymentMethod.qrisStatic && !adaQr) {
        showAppToast(context, 'QR statisnya belum dipasang di Info Pembayaran.',
            isError: true);
        return;
      }
      final confirmed = await Navigator.of(context).push<bool>(
        MaterialPageRoute(
          builder: (_) => switch (method) {
            PaymentMethod.qris => PaymentQrisScreen(amount: amount),
            PaymentMethod.qrisStatic => PaymentQrisStatisScreen(
                  amount: amount,
                  qr: (
                    base64: _metode.qrisStatisBase64,
                    jalurLama: _metode.qrisStatisUrl
                  )),
            _ => PaymentTransferScreen(amount: amount),
          },
        ),
      );
      if (confirmed != true) {
        if (restoUntukLayar != null) {
          unawaited(_layarDepan.kosongkan(restoUntukLayar).catchError((_) {}));
        }
        return;
      }
    }

    if (!context.mounted) return;

    final auth = context.read<AuthProvider>();
    final tx = await cart.checkout(
      method,
      cashierLabel: auth.user?.email,
      cashierName: auth.employeeName?.isNotEmpty == true
          ? auth.employeeName
          : (auth.roleLabel ?? 'Kasir'),
      tableNumber: tableNumber,
      restoId: auth.restoId!,
      orderType: _orderType,
      customerName: _customerName.isEmpty ? null : _customerName,
      cashReceived: cashReceived,
    );

    // Refresh product list so updated stock is reflected everywhere
    // (grid on the home screen, product management list, etc.)
    if (context.mounted) {
      await context.read<ProductProvider>().load();
    }

    // Layar depan dinyatakan lunas di sini, bukan dibiarkan sampai
    // kasir menutup layarnya.
    //
    // Selama tidak dinyatakan, yang terpampang di depan pelanggan tetap
    // QR yang sudah dibayar — dan QR yang masih bisa dipindai sesudah
    // pembayarannya diakui kasir adalah ajakan membayar dua kali.
    if (restoUntukLayar != null) {
      unawaited(_layarDepan
          .lunas(restoUntukLayar, amount: amount)
          .catchError((_) {}));
    }

    if (!context.mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => ReceiptScreen(transaction: tx)),
    );

    // Struknya sudah ditutup: pelanggan berikutnya yang berdiri di depan
    // layar itu tidak perlu melihat tagihan orang sebelumnya.
    if (restoUntukLayar != null) {
      unawaited(_layarDepan.kosongkan(restoUntukLayar).catchError((_) {}));
    }
  }
}

/// Asks how much cash the customer handed over and shows the change back
/// live as it's typed.
///
/// Quick-pick chips cover what a cashier reaches for most — exact money,
/// then the next round notes up from the total — because typing the full
/// amount on every sale is the slowest part of taking cash.

/// Baris potongan di bawah rincian tagihan.
///
/// Ditampilkan sebagai baris tersendiri berikut nama promonya, bukan
/// dengan diam-diam mengecilkan totalnya. Kasir harus bisa menjawab
/// "kenapa jadi segini" tanpa membuka menu lain — dan pelanggan yang
/// bertanya sedang berdiri di depannya.
class _DiscountLine extends StatelessWidget {
  final String name;
  final int amount;
  final int pembulatan;
  final int payable;
  final NumberFormat currency;

  /// Seluruh promo yang memenuhi syarat, terbesar lebih dulu.
  final List<AppliedDiscount> pilihan;

  /// Id promo yang sedang dipakai.
  final String terpilih;
  final void Function(String id) onPilih;

  const _DiscountLine({
    required this.name,
    required this.amount,
    required this.pembulatan,
    required this.payable,
    required this.currency,
    required this.pilihan,
    required this.terpilih,
    required this.onPilih,
  });

  /// Daftar promo yang berlaku, untuk dipilih salah satu.
  ///
  /// Hanya muncul kalau memang ada lebih dari satu. Tombol "ganti" yang
  /// membuka daftar berisi satu baris cuma menambah satu ketukan untuk
  /// menemukan bahwa tidak ada yang bisa diganti.
  Future<void> _buka(BuildContext context) async {
    final dipilih = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
              child: Text('Pakai promo yang mana?',
                  style: Theme.of(sheet).textTheme.titleMedium),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              child: Text('Hanya satu yang bisa dipakai.',
                  style: TextStyle(
                      fontSize: 12.5, color: KaataTheme.mutedOf(sheet))),
            ),
            for (final p in pilihan)
              RadioListTile<String>(
                value: p.discount.id,
                groupValue: terpilih,
                onChanged: (v) => Navigator.of(sheet).pop(v),
                title: Text(p.discount.name),
                secondary: Text('− ${currency.format(p.amount)}',
                    style: const TextStyle(
                        fontWeight: FontWeight.bold, color: Color(0xFF15803D))),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (dipilih != null) onPilih(dipilih);
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: Colors.green.withOpacity(0.08),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          Row(
            children: [
              const Icon(Icons.local_offer_outlined,
                  size: 16, color: Color(0xFF15803D)),
              const SizedBox(width: 8),
              Expanded(
                child: Row(
                  children: [
                    Flexible(
                      child: Text(name,
                          style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF15803D)),
                          overflow: TextOverflow.ellipsis),
                    ),
                    if (pilihan.length > 1)
                      TextButton(
                        onPressed: () => _buka(context),
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          minimumSize: const Size(0, 28),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        child: Text('Ganti (${pilihan.length})',
                            style: const TextStyle(fontSize: 12)),
                      ),
                  ],
                ),
              ),
              Text('− ${currency.format(amount)}',
                  style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF15803D))),
            ],
          ),
          if (pembulatan != 0) ...[
            const SizedBox(height: 6),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(ReceiptData.labelPembulatan,
                    style: TextStyle(
                        fontSize: 12.5, color: KaataTheme.mutedOf(context))),
                Text(currency.format(pembulatan),
                    style: TextStyle(
                        fontSize: 12.5, color: KaataTheme.mutedOf(context))),
              ],
            ),
          ],
          const Divider(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('DIBAYAR',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
              Text(currency.format(payable),
                  style: const TextStyle(
                      fontWeight: FontWeight.bold, fontSize: 17)),
            ],
          ),
        ],
      ),
    );
  }
}
