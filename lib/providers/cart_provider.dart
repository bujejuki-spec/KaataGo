import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../db/firestore_product_repository.dart';
import '../db/order_repository.dart';
import '../db/product_repository.dart';
import '../db/transaction_repository.dart';
import '../models/cart_item.dart';
import '../models/discount.dart';
import '../models/customer_order.dart';
import '../models/order_type.dart';
import '../models/product.dart';
import '../models/transaction.dart';
import '../utils/tax_calculator.dart';

class CartProvider extends ChangeNotifier {
  // `late` supaya repositorinya baru lahir saat benar-benar dipakai.
  //
  // Dibuat di konstruktor, menyentuh Supabase — dan keranjang yang
  // tidak bisa dibuat tanpa Supabase berarti perhitungannya tidak bisa
  // diuji sama sekali. Kembarannya di CustomerCartProvider sudah
  // begini sejak awal; inilah yang membuat sisi pelanggan punya tes
  // perilaku sementara sisi kasir cuma punya tes teks kode.
  late final _productRepo = ProductRepository();
  late final _firestoreProductRepo = FirestoreProductRepository();
  late final _txRepo = TransactionRepository();
  late final _orderRepo = OrderRepository();
  final _uuid = const Uuid();

  final List<CartItem> _items = [];
  List<CartItem> get items => List.unmodifiable(_items);

  /// Sum of the menu prices shown to the customer (original + PPN).
  /// Service isn't in here — it lands at checkout, and only for Dine In.
  int get total => _items.fold(0, (sum, item) => sum + menuSubtotalOf(item));

  /// Sum of the original, pre-charge prices.
  int get baseTotal => _items.fold(0, (sum, item) => sum + item.subtotal);

  /// Resto-wide charge rates, pushed in by whichever ordering screen is
  /// open. Menu prices carry PPN only; service is a per-bill Dine In
  /// charge worked out at checkout, so it never changes a line's price.
  double ppnPercent = 0;
  double servicePercent = 0;

  /// Kelipatan pembulatan total, rupiah. 0 atau 1 berarti mati.
  int pembulatan = 0;

  void setRates(
      {required double ppn, required double service, int pembulatan = 0}) {
    if (ppnPercent == ppn &&
        servicePercent == service &&
        this.pembulatan == pembulatan) {
      return;
    }
    ppnPercent = ppn;
    servicePercent = service;
    this.pembulatan = pembulatan;
    notifyListeners();
  }

  /// What a line costs on the menu — original price plus PPN.
  int menuSubtotalOf(CartItem item) =>
      menuPrice(item.effectiveUnitPrice,
          ppnPercent: ppnPercent, ppnExempt: item.product.ppnExempt) *
      item.quantity;

  /// Splits the bill for [orderType], building up from original prices.
  TaxBreakdown chargesFor(OrderType orderType) => calculateCharges(
        lines: _items
            .map((i) => TaxableLine(
                  baseTotal: i.subtotal,
                  ppnExempt: i.product.ppnExempt,
                  serviceExempt: i.product.serviceExempt,
                ))
            .toList(),
        ppnPercent: ppnPercent,
        servicePercent: servicePercent,
        serviceApplies: orderType == OrderType.dineIn,
        tarifLayanan: tarifLayanan,
        // Potongan masuk ke dalam perhitungan, bukan dikurangkan
        // sesudahnya: ia memotong subtotal lebih dulu, lalu service
        // dan PPN dihitung dari sisanya.
        potongan: discountFor(orderType)?.amount ?? 0,
        // Pembulatannya TIDAK di sini — lihat [pembulatanFor].
      );

  /// Tarif Biaya Layanan Aplikasi merchant ini.
  ///
  /// Dimuat dari server lewat `tarif_layanan_aplikasi()`, bukan disetel
  /// aplikasi: yang menagihkannya KaataGo, dan angkanya tidak boleh
  /// bergantung pada apa yang mau dikirim perangkat merchant.
  TarifLayananAplikasi tarifLayanan = TarifLayananAplikasi.mati;

  void setTarifLayanan(TarifLayananAplikasi value) {
    if (tarifLayanan.mode == value.mode &&
        tarifLayanan.tetap == value.tetap &&
        tarifLayanan.persen == value.persen) {
      return;
    }
    tarifLayanan = value;
    notifyListeners();
  }

  /// Diskon yang berlaku hari ini di resto ini, dimuat layar kasir.
  List<Discount> discounts = const [];

  void setDiscounts(List<Discount> value) {
    discounts = value;
    notifyListeners();
  }

  /// Diskon terbaik untuk isi keranjang sekarang, atau null.
  ///
  /// ── Diukur dari SUBTOTAL, bukan dari total tagihan ───────────────
  ///
  /// Dulu ambangnya dibandingkan dengan total sesudah service dan PPN,
  /// dengan alasan "itulah angka yang dilihat pelanggan". Tapi itu
  /// membuat syarat "belanja 200 ribu" bisa terpenuhi oleh belanja
  /// 170 ribu yang digenapkan pungutan — yang menentukan promonya
  /// keluar jadi tarif service merchant, bukan seberapa banyak
  /// orangnya belanja.
  ///
  /// Subtotal juga satu-satunya angka yang MASIH BISA dipakai:
  /// potongannya sekarang memotong subtotal sebelum service dan PPN
  /// dihitung, jadi memakai total sebagai ambang berarti ambangnya
  /// bergantung pada potongan yang belum ditentukan.
  AppliedDiscount? discountFor(OrderType orderType) {
    final tersedia = diskonTersedia(orderType);
    if (tersedia.isEmpty) return null;

    // Pilihan kasir dipakai hanya selama promonya MASIH memenuhi
    // syarat. Keranjang yang berubah sesudah dipilih bisa membuatnya
    // tidak berlaku lagi — dan diam-diam memotong dengan promo yang
    // syaratnya sudah tidak terpenuhi adalah uang resto yang hilang
    // tanpa ada yang memutuskannya.
    if (_diskonDipilih != null) {
      for (final a in tersedia) {
        if (a.discount.id == _diskonDipilih) return a;
      }
    }
    return tersedia.first;
  }

  /// Diskon yang DIPILIH kasir, kalau ia memilih.
  ///
  /// Null berarti biarkan aplikasi yang memilih — yang terbesar. Yang
  /// disimpan id-nya, bukan objeknya: daftar promo bisa dimuat ulang
  /// dari server di tengah transaksi, dan objek lama yang masih
  /// dipegang akan diam-diam memakai nilai yang sudah berubah.
  String? _diskonDipilih;

  String? get diskonDipilih => _diskonDipilih;

  /// Semua potongan yang memenuhi syarat untuk keranjang ini.
  List<AppliedDiscount> diskonTersedia(OrderType orderType) => semuaDiskonUntuk(
        discounts: discounts,
        total: subtotalMenu,
        subtotalOf: _dasarDiskon,
        qtyOf: _jumlahDiskon,
      );

  /// Kasir memilih promo mana yang dipakai. Null mengembalikannya ke
  /// pilihan aplikasi.
  void pilihDiskon(String? discountId) {
    if (_diskonDipilih == discountId) return;
    _diskonDipilih = discountId;
    notifyListeners();
  }

  /// Subtotal harga menu — sebelum potongan, sebelum pungutan apa pun.
  int get subtotalMenu => _items.fold<int>(0, (sum, i) => sum + i.subtotal);

  /// Nilai yang boleh dipotong untuk sebuah sasaran diskon.
  ///
  /// Sasaran yang menyempit ke sebuah level atau topping hanya memotong
  /// TAMBAHAN harganya, bukan harga menunya. Itulah yang membuat "gratis
  /// ukuran besar" bisa dinyatakan: menunya tetap dibayar penuh, yang
  /// hilang cuma selisih ukurannya.
  /// Baris keranjang yang disasar sebuah aturan diskon.
  ///
  /// Aturan berkategori mencocokkan KATEGORI menunya, bukan id-nya —
  /// itulah yang membuat "diskon untuk kategori Kopi" ikut menutupi menu
  /// yang baru ditambahkan ke kategori itu.
  List<CartItem> _barisDiskon(DiscountItem item) => item.perKategori
      ? _items.where((i) => i.product.category == item.category).toList()
      : linesOf(item.productId);

  /// Jumlah unit yang disasar sebuah aturan, di seluruh keranjang.
  int _jumlahBaris(DiscountItem item) => item.perKategori
      ? _items
          .where((i) => i.product.category == item.category)
          .fold<int>(0, (s, i) => s + i.quantity)
      : quantityOf(item.productId);

  int _dasarDiskon(DiscountItem item) {
    final baris = _barisDiskon(item);
    if (baris.isEmpty) return 0;
    final produk = baris.first.product;

    // Tanpa sasaran berarti seluruh harga menunya — berikut tambahan
    // apa pun yang dipilih pemesan.
    //
    // Harga DASAR, sebelum PPN. Diskon memotong subtotal lebih dulu,
    // lalu PPN dihitung dari sisanya; memakai harga yang sudah ber-PPN
    // membuat potongannya ikut memotong pajak yang belum ada. Diskon
    // 10% atas barang 100.000 keluar 11.000, bukan 10.000.
    if (item.targets.isEmpty) {
      if (item.maxQty <= 0) {
        return baris.fold<int>(0, (s, l) => s + l.subtotal);
      }
      // Hanya sejumlah jatahnya yang dipotong, sisanya harga penuh.
      //
      // Dihitung per unit, bukan per baris: satu baris bisa berisi
      // lebih banyak unit daripada jatah yang tersisa, dan membulatkan
      // ke seluruh baris membuat "diskon untuk 1" memotong dua.
      var sisa = item.maxQty;
      var total = 0;
      for (final l in baris) {
        if (sisa <= 0) break;
        final ambil = l.quantity <= sisa ? l.quantity : sisa;
        total += (l.subtotal ~/ l.quantity) * ambil;
        sisa -= ambil;
      }
      return total;
    }

    // Beberapa sasaran dijumlahkan, bukan dipilih salah satu. Promo
    // "topping gratis" yang menyebut tiga topping memang berarti
    // ketiganya — yang memilih dua di antaranya mendapat potongan untuk
    // dua-duanya sekaligus.
    var total = 0;
    var sisa = item.maxQty > 0 ? item.maxQty : null;
    for (final l in baris) {
      if (sisa != null && sisa <= 0) break;
      final cocok =
          item.targets.where((t) => t.cocok(l.selectedLevels, l.selectedToppings));
      if (cocok.isEmpty) continue;

      // Jatahnya dihitung dalam unit menu, bukan dalam jumlah sasaran:
      // satu gelas dengan tiga topping gratis tetap satu gelas.
      final ambil =
          sisa == null || l.quantity <= sisa ? l.quantity : sisa;
      for (final t in cocok) {
        total += t.tambahanHarga(produk) * ambil;
      }
      if (sisa != null) sisa -= ambil;
    }
    return total;
  }

  /// Jumlah yang cocok dengan sasarannya.
  int _jumlahDiskon(DiscountItem item) {
    if (item.targets.isEmpty) return _jumlahBaris(item);
    // Baris yang membawa salah satu sasarannya sudah dihitung — bukan
    // yang membawa semuanya. Menuntut semuanya berarti promo tiga
    // topping cuma berlaku bagi yang memesan ketiganya sekaligus.
    return _barisDiskon(item)
        .where((l) => item.targets
            .any((t) => t.cocok(l.selectedLevels, l.selectedToppings)))
        .fold<int>(0, (s, l) => s + l.quantity);
  }

  /// Pembulatan untuk tagihan ini — nol atau NEGATIF.
  ///
  /// ── Kenapa dihitung di sini, bukan di [chargesFor] ───────────────
  ///
  /// Potongan kini dihitung DI DALAM chargesFor, jadi `total`-nya
  /// sudah bersih — dikurangi lagi di sini, potongannya terpakai dua
  /// kali, tanpa galat apa pun, cuma tagihan yang terlalu murah.
  ///
  /// Pembulatan tetap di sini. Dibulatkan di dalam chargesFor,
  /// urutannya jadi: bulatkan, lalu kurangi potongan — dan hasilnya
  /// bukan kelipatan apa pun lagi. Potongan 15% atas Rp 68.700
  /// meninggalkan Rp 58.395, dan kasir tetap harus mencari uang Rp 5.
  ///
  /// Pembulatan harus yang TERAKHIR terjadi, sesudah semua yang
  /// menambah dan semua yang mengurangi.
  int pembulatanFor(OrderType orderType) =>
      bulatkanKeBawah(chargesFor(orderType).total, pembulatan);

  /// Yang benar-benar harus dibayar: setelah potongan, dan setelah
  /// pembulatan.
  int payableFor(OrderType orderType) {
    final sebelum = chargesFor(orderType).total;
    return sebelum + bulatkanKeBawah(sebelum, pembulatan);
  }

  int get itemCount => _items.fold(0, (sum, item) => sum + item.quantity);

  /// Semua baris untuk satu produk — bisa lebih dari satu kalau menu
  /// yang sama dipesan dengan opsi berbeda.
  List<CartItem> linesOf(String productId) =>
      _items.where((i) => i.product.id == productId).toList();

  /// How many of [productId] are in the cart across every variant —
  /// used by the grid badge, where "2" should mean two plates of nasi
  /// goreng regardless of how many lines they're split over.
  int quantityOf(String productId) => _items
      .where((i) => i.product.id == productId)
      .fold(0, (sum, i) => sum + i.quantity);

  /// Adds a configured line. Merges into an existing line only when the
  /// options and note match exactly — otherwise the same dish ordered
  /// two different ways stays as two separate lines.
  void addLine(
    Product product, {
    int quantity = 1,
    Map<String, String>? selectedLevels,
    List<String>? selectedToppings,
    String? notes,
  }) {
    if (quantity <= 0) return;
    final candidate = CartItem(
      lineId: _uuid.v4(),
      product: product,
      quantity: quantity,
      selectedLevels: selectedLevels,
      selectedToppings: selectedToppings,
      notes: notes,
    );
    final existing = _items.where((i) => i.variantKey == candidate.variantKey);
    if (existing.isNotEmpty) {
      existing.first.quantity += quantity;
    } else {
      _items.add(candidate);
    }
    notifyListeners();
  }

  /// Edits one line in place. A quantity of 0 or less deletes it.
  void updateLine(
    String lineId, {
    required int quantity,
    Map<String, String>? selectedLevels,
    List<String>? selectedToppings,
    String? notes,
  }) {
    final index = _items.indexWhere((i) => i.lineId == lineId);
    if (index == -1) return;
    if (quantity <= 0) {
      _items.removeAt(index);
      notifyListeners();
      return;
    }
    final item = _items[index];
    item.quantity = quantity;
    if (selectedLevels != null) item.selectedLevels = selectedLevels;
    // Toppingnya ikut, bukan cuma levelnya.
    //
    // Dulu medan ini diterima lalu diabaikan diam-diam: kasir yang
    // menambah Extra Shot lewat popup melihat toppingnya tercatat di
    // layar, sementara harganya tidak pernah berubah — dan yang
    // ditagihkan kurang dari yang disajikan. Tidak ada galat untuk itu.
    if (selectedToppings != null) item.selectedToppings = selectedToppings;
    item.notes = notes;

    // Editing a line's options can turn it into a duplicate of another
    // line — fold them together rather than leaving two identical rows.
    final twin = _items
        .where((i) => i.lineId != lineId && i.variantKey == item.variantKey);
    if (twin.isNotEmpty) {
      twin.first.quantity += item.quantity;
      _items.removeAt(index);
    }
    notifyListeners();
  }

  void incrementLine(String lineId) {
    final item = _items.where((i) => i.lineId == lineId);
    if (item.isEmpty) return;
    item.first.quantity++;
    notifyListeners();
  }

  /// Steps a line down, deleting it when it would hit zero.
  void decrementLine(String lineId) {
    final index = _items.indexWhere((i) => i.lineId == lineId);
    if (index == -1) return;
    if (_items[index].quantity > 1) {
      _items[index].quantity--;
    } else {
      _items.removeAt(index);
    }
    notifyListeners();
  }

  void removeLine(String lineId) {
    _items.removeWhere((i) => i.lineId == lineId);
    notifyListeners();
  }

  /// Mengisi keranjang dari pesanan tertunda, supaya kasir bisa
  /// mengubahnya dengan layar yang sama seperti saat menerima pesanan
  /// baru.
  ///
  /// ── Kenapa ini bisa menolak ────────────────────────────────────────
  ///
  /// Harga satu baris dihitung dari produk + level + topping, bukan
  /// disimpan apa adanya. Pesanan lama hanya menyimpan [notes] — satu
  /// kalimat untuk dibaca dapur — dan dari kalimat itu pilihan aslinya
  /// tidak bisa dipulihkan.
  ///
  /// Memuatnya apa adanya akan membuang harga toppingnya: keranjangnya
  /// terlihat benar, totalnya lebih kecil, dan kasir menagih kurang
  /// dari yang pelanggan setujui. Tidak ada galat untuk itu, dan
  /// selisihnya baru muncul saat tutup buku.
  ///
  /// Maka pesanan yang tidak bisa dipulihkan utuh DITOLAK di sini,
  /// bukan dimuat sebagian.
  ///
  /// Memulangkan nama menu yang gagal dimuat; kosong berarti berhasil.
  List<String> muatDariPesanan(
    CustomerOrder order,
    Map<String, Product> produk,
  ) {
    final gagal = <String>[];
    for (final i in order.items) {
      if (produk[i.productId] == null) {
        // Menunya sudah dibuang dari katalog. Harganya tidak bisa
        // dihitung ulang, jadi barisnya tidak bisa dimuat.
        gagal.add(i.productName);
      } else if (!i.bisaDimuatUlang) {
        gagal.add(i.productName);
      }
    }
    if (gagal.isNotEmpty) return gagal;

    _items.clear();
    _diskonDipilih = null;
    for (final i in order.items) {
      addLine(
        produk[i.productId]!,
        quantity: i.quantity,
        selectedLevels:
            i.selectedLevels.isEmpty ? null : Map.of(i.selectedLevels),
        selectedToppings:
            i.selectedToppings.isEmpty ? null : [...i.selectedToppings],
      );
    }
    notifyListeners();
    return const [];
  }

  void clear() {
    _items.clear();
    // Pilihan promonya ikut dilupakan. Kalau tidak, pesanan berikutnya
    // mewarisi promo yang dipilih untuk pelanggan sebelumnya — diam,
    // dan baru ketahuan saat tutup buku.
    _diskonDipilih = null;
    notifyListeners();
  }

  /// Lowercase keys, not display labels — matches `gl_accounts.payment_
  /// method` and what customer self-orders write for their own payment_
  /// method, so the shared `orders` table relates to `gl_accounts`
  /// directly without needing a translation step. The local SQLite
  /// [PosTransaction] (receipt/riwayat transaksi) keeps using the
  /// [PaymentMethod] enum's own display labels — unaffected, unrelated
  /// to gl_accounts.
  /// Kunci yang ditulis ke `orders.payment_method`.
  static String kunciMetodeGl(PaymentMethod m) => _glPaymentKeys[m] ?? 'cash';

  static const _glPaymentKeys = {
    PaymentMethod.cash: 'cash',
    PaymentMethod.qris: 'qris',
    PaymentMethod.qrisStatic: 'qris_static',
    PaymentMethod.transfer: 'transfer',
  };

  /// Finalizes the sale: saves the transaction, deducts stock, clears cart.
  /// This is the single "checkout" entry point — every payment method
  /// (cash, QRIS, transfer) flows through here so the reconciliation
  /// ledger stays consistent regardless of how the customer paid.
  ///
  /// [cashierLabel] (the logged-in Kasir/Admin's email) identifies the
  /// account; [cashierName] is their display name, recorded on the sale
  /// itself so a receipt or a day's Riwayat Transaksi can say who was on
  /// shift without anyone having to decode an email. [tableNumber]
  /// and [restoId] (required at checkout) are used to mirror this sale
  /// into the shared Firestore "orders" feed so the Chef sees it
  /// alongside customer self-orders, with a table to deliver it to and
  /// scoped to the right restaurant. [tableNumber] is null for a
  /// [OrderType.takeAway] sale — no table involved.
  /// [customerName] is mandatory (validated by the checkout screen, not
  /// here) for [OrderType.takeAway] — the Kasir types in who to call out
  /// when it's ready, since there's no table to deliver it to.
  Future<PosTransaction> checkout(
    PaymentMethod method, {
    String? cashierLabel,
    String? cashierName,
    String? tableNumber,
    required String restoId,
    OrderType orderType = OrderType.dineIn,
    String? customerName,
    int? cashReceived,
  }) async {
    final tax = chargesFor(orderType);
    final applied = discountFor(orderType);
    // tax.total SUDAH bersih dari potongan — potongannya dihitung di
    // dalam chargesFor. Dikurangi sekali lagi di sini, pelanggan
    // mendapat diskonnya dua kali.
    final sebelumBulat = tax.total;
    final bulat = bulatkanKeBawah(sebelumBulat, pembulatan);
    final payable = sebelumBulat + bulat;

    var tx = PosTransaction(
      id: _uuid.v4(),
      createdAt: DateTime.now(),
      paymentMethod: method,
      // Yang tersimpan adalah yang benar-benar dibayar. Menyimpan harga
      // sebelum potongan berarti Riwayat Kasir menjumlahkan uang yang
      // tidak pernah masuk laci.
      total: payable,
      orderType: orderType,
      customerName: customerName,
      cashierName: cashierName,
      cashReceived: cashReceived,
      // Mejanya ikut ke baris transaksi, bukan cuma ke cerminnya.
      tableNumber: tableNumber,
      baseAmount: tax.base,
      serviceAmount: tax.service,
      ppnAmount: tax.ppn,
      appFeeAmount: tax.appFee,
      roundingAmount: bulat,
      // Potongannya ikut tersimpan, bukan cuma terpakai. `total` di
      // atas sudah dikurangi angka ini; tanpa menyimpannya, struknya
      // kehilangan satu-satunya baris yang menjelaskan selisih antara
      // rincian barang dan totalnya.
      discountAmount: applied?.amount ?? 0,
      discountName: applied?.discount.name,
      items: _items
          .map((i) => TransactionItem(
                productId: i.product.id,
                productName: i.product.name,
                price: i.effectiveUnitPrice,
                quantity: i.quantity,
                notes: i.noteSummary,
              ))
          .toList(),
    );

    await _txRepo.insert(tx);
    final stockDeltas = <String, int>{};
    for (final item in _items) {
      await _productRepo.adjustStock(item.product.id, -item.quantity);
      // Accumulated, not assigned: the same product can now occupy
      // several lines (pedas and tidak pedas), and overwriting would
      // deduct only the last line's quantity from stock.
      stockDeltas.update(item.product.id, (q) => q + item.quantity,
          ifAbsent: () => item.quantity);
    }
    // Best-effort mirror so the customer-facing catalog reflects the same
    // stock. Skipped silently if offline.
    _firestoreProductRepo
        .decrementStockForOrder(stockDeltas)
        .catchError((_) {});

    // Mirror into the shared order feed so the Chef sees walk-in sales too.
    //
    // Ditunggu sebentar, bukan dilepas begitu saja: nomor antreannya
    // diberikan pemicu di basis data, dan struk yang dicetak sedetik
    // kemudian harus menyebut nomor yang sama dengan yang diteriakkan
    // ke ruangan.
    //
    // Batas waktunya pendek dan kegagalannya diabaikan. Kasir yang
    // menunggu jaringan untuk mencetak struk adalah antrean yang
    // berhenti; struk tanpa nomor jauh lebih murah daripada itu.
    final nomor = await _orderRepo
        .createReturningNo(CustomerOrder(
          // Id yang SAMA dengan barisnya di `transactions`.
          //
          // Keduanya cermin dari satu penjualan, dan "No." di struk
          // adalah delapan huruf pertama id ini. Dibiarkan kosong,
          // basis data membuatkan id lain, dan penjualan yang sama
          // mencetak nomor berbeda tergantung layar mana yang
          // membacanya.
          id: tx.id,
          createdAt: tx.createdAt,
          items: tx.items
              .map((i) => CustomerOrderItem(
                    productId: i.productId,
                    productName: i.productName,
                    price: i.price,
                    quantity: i.quantity,
                    notes: i.notes,
                  ))
              .toList(),
          total: tx.total,
          paymentStatus: OrderPaymentStatus.paid,
          customerLabel: cashierLabel ?? 'Kasir',
          source: OrderSource.kasir,
          paymentMethod: _glPaymentKeys[method],
          tableNumber: tableNumber,
          restoId: restoId,
          orderType: orderType,
          customerName: customerName,
          cashierName: cashierName,
          // Uang yang dibayarkan dan kembaliannya ikut ke cermin.
          //
          // Keduanya cuma ada di baris transaksi, jadi struk yang
          // dicetak ulang -- yang membaca cermin ini -- kehilangan dua
          // baris terakhirnya. Kasir yang mencocokkan laci dengan
          // struk cetak ulang tidak menemukan angka yang dicarinya.
          cashReceived: cashReceived,
          baseAmount: tax.base,
          serviceAmount: tax.service,
          ppnAmount: tax.ppn,
          appFeeAmount: tax.appFee,
          roundingAmount: bulat,
          discountAmount: applied?.amount ?? 0,
          discountId: applied?.discount.id,
          discountName: applied?.discount.name,
        ))
        .timeout(const Duration(seconds: 4))
        .catchError((_) => null);

    if (nomor != null) {
      tx = tx.denganNomor(nomor);
      await _txRepo.updateNomor(tx.id, nomor);
    }

    clear();
    return tx;
  }
}
