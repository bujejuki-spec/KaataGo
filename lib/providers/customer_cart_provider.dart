import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../db/firestore_product_repository.dart';
import '../db/order_repository.dart';
import '../db/session_repository.dart';
import '../models/cart_item.dart';
import '../models/discount.dart';
import '../models/customer_order.dart';
import '../models/order_type.dart';
import '../models/product.dart';
import '../utils/tax_calculator.dart';

/// Cart for the customer self-order flow. Separate from [CartProvider]
/// (used by the cashier) because checkout here creates a Firestore order
/// instead of a local SQLite transaction, and only ever pays via QRIS.
class CustomerCartProvider extends ChangeNotifier {
  // `late final`, bukan `final`: ketiganya menyentuh Supabase.instance
  // saat dibuat, jadi dengan `final` cukup MEMBUAT keranjang ini sudah
  // menuntut Supabase sudah siap. Itu yang membuat aturan keranjang —
  // penggabungan baris kembar, harga topping, pembulatan — tidak bisa
  // diuji sama sekali tanpa menyalakan separuh aplikasi, dan aturan
  // yang tidak bisa diuji adalah aturan yang salahnya baru ketahuan
  // dari layar pelanggan.
  late final _orderRepo = OrderRepository();
  late final _firestoreProductRepo = FirestoreProductRepository();
  late final _sessionRepo = SessionRepository();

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

  int get itemCount => _items.fold(0, (sum, item) => sum + item.quantity);

  /// Semua baris untuk satu produk — bisa lebih dari satu kalau menu
  /// yang sama dipesan dengan opsi berbeda.
  /// Diskon yang berlaku hari ini di resto ini, dimuat layar keranjang.
  ///
  /// Promo yang cuma berlaku kalau kasir yang mengetikkan pesanannya
  /// bukan promo — ia janji yang gagal ditepati tepat di depan orang
  /// yang membacanya di layar menu.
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

  /// Total sesudah potongan dan sesudah pembulatan, belum dikurangi
  /// voucher.
  /// [tax] sudah bersih dari potongan — [applied] cuma ikut supaya
  /// pemanggilnya terbaca, tidak dikurangkan lagi di sini.
  int _totalDibayar(TaxBreakdown tax, AppliedDiscount? applied) {
    final sebelum = tax.total;
    return sebelum + bulatkanKeBawah(sebelum, pembulatan);
  }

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

  /// Yang benar-benar harus dibayar setelah potongan.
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
    // Topping, yang dulu hilang di sini.
    //
    // Parameternya diterima, dipakai memanggil, lalu tidak pernah
    // dipasang ke itemnya — satu baris yang tidak ada. Dialognya
    // menutup seperti biasa, tidak ada galat, dan topping yang barusan
    // dicentang tidak masuk ke keranjang maupun ke harganya.
    //
    // Harus SEBELUM variantKey dibaca di bawah: kunci itu ikut
    // menghitung topping, dan kalau dipasang sesudahnya, penggabungan
    // baris kembar akan memakai kunci yang sudah basi.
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

  void clear() {
    _items.clear();
    // Pilihan promonya ikut dilupakan. Kalau tidak, pesanan berikutnya
    // mewarisi promo yang dipilih untuk pelanggan sebelumnya — diam,
    // dan baru ketahuan saat tutup buku.
    _diskonDipilih = null;
    notifyListeners();
  }

  /// Places the order in Firestore with status "pending" — it shows up
  /// immediately in the employee app's "Pesanan Masuk" list — and returns
  /// the order id so the QR screen can mark it paid once confirmed.
  ///
  /// [sessionId] and [restoId] come from [TableSessionProvider] —
  /// required so the order can be tied to the right restaurant and so
  /// the customer can track its status afterward without an account.
  /// [tableNumber] is null for a [OrderType.takeAway] order (no table
  /// involved); required for [OrderType.dineIn]. [customerName] is
  /// mandatory (validated by the checkout screen, not here) for
  /// take-away — who to call out when it's ready.
  Future<String> placeOrder(
    String customerLabel, {
    String? tableNumber,
    required String sessionId,
    required String restoId,
    OrderType orderType = OrderType.dineIn,
    String? customerName,
    String paymentMethod = 'qris',
    String? voucherClaimId,
    String? voucherCode,
    int voucherAmount = 0,
  }) async {
    final tax = chargesFor(orderType);
    final applied = discountFor(orderType);

    final order = CustomerOrder(
      id: '', // assigned by Firestore
      createdAt: DateTime.now(),
      items: _items
          .map((i) => CustomerOrderItem(
                productId: i.product.id,
                productName: i.product.name,
                price: i.effectiveUnitPrice,
                quantity: i.quantity,
                notes: i.noteSummary,
                // Pilihannya disimpan utuh, bukan cuma kalimatnya.
                // Tanpa ini pesanan tidak bisa dibuka lagi di kasir
                // tanpa kehilangan harga toppingnya.
                selectedLevels: i.selectedLevels,
                selectedToppings: i.selectedToppings,
              ))
          .toList(),
      // Yang tersimpan adalah yang benar-benar ditagihkan. Menyimpan
      // harga sebelum potongan berarti kasir menagih angka yang tidak
      // pernah dilihat pelanggannya.
      // Voucher ikut mengurangi yang dibayar. Potongannya ditanggung
      // KaataGo, tapi yang dilihat pelanggan tetap satu angka — dan
      // angka itulah yang harus tersimpan sebagai total pesanannya.
      // Pembulatan dihitung SEBELUM voucher dikurangkan, sama dengan
      // [payableFor] yang dipakai layar keranjang. Dihitung sesudahnya,
      // angka di layar dan angka yang tersimpan bisa berbeda pada
      // pesanan yang memakai voucher — dan yang menemukannya pelanggan
      // yang membandingkan keduanya.
      total: _totalDibayar(tax, applied) - voucherAmount,
      voucherClaimId: voucherClaimId,
      voucherCode: voucherCode,
      voucherAmount: voucherAmount,
      paymentStatus: OrderPaymentStatus.pending,
      customerLabel: customerLabel,
      // Selalu diisi, tidak pernah dibiarkan kosong, supaya kolomnya
      // berhubungan langsung dengan gl_accounts persis seperti penjualan
      // lewat kasir. 'cash' berarti pelanggan memilih membayar di meja
      // kasir: pesanannya tetap masuk sekarang, uangnya menyusul.
      paymentMethod: paymentMethod,
      tableNumber: tableNumber,
      sessionId: sessionId,
      restoId: restoId,
      orderType: orderType,
      customerName: customerName,
      baseAmount: tax.base,
      serviceAmount: tax.service,
      ppnAmount: tax.ppn,
      appFeeAmount: tax.appFee,
      roundingAmount: bulatkanKeBawah(tax.total, pembulatan),
      discountAmount: applied?.amount ?? 0,
      discountId: applied?.discount.id,
      discountName: applied?.discount.name,
    );
    // Stoknya diambil SEBELUM pesanannya dibuat, dan pengambilannya boleh
    // gagal.
    //
    // Urutannya yang menentukan. Dulu pesanannya dibuat lebih dulu lalu
    // stoknya dikurangi menyusul, jadi tiga orang yang memesan barang
    // terakhir bersamaan ketiganya berhasil — pemeriksaannya terjadi
    // setelah keputusannya diambil. Sekarang yang tercepat menang, dan
    // yang kalah tidak pernah punya pesanan.
    //
    // Galatnya sengaja dibiarkan naik: layar checkout yang menampilkan
    // kalimatnya, dan kalimat itu datang dari server berisi nama
    // barangnya.
    await _firestoreProductRepo.ambilStok(restoId, order.items);

    final String id;
    try {
      id = await _orderRepo.create(order);
    } catch (e) {
      // Stoknya sudah diambil tapi pesanannya gagal disimpan. Tanpa
      // dikembalikan, barang yang ada di rak berhenti bisa dijual karena
      // pesanan yang tidak pernah ada.
      await _firestoreProductRepo
          .kembalikanStok(restoId, order.items)
          .catchError((_) {});
      rethrow;
    }

    // Reset the backend's "5 minutes idle" clock for this session so the
    // Cloud Function doesn't end it while a fresh order is still cooking.
    _sessionRepo.touchLastOrder(sessionId).catchError((_) {});

    clear();
    return id;
  }
}
