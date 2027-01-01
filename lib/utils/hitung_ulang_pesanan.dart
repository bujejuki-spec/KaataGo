import '../models/customer_order.dart';
import '../models/discount.dart';
import '../models/order_type.dart';
import '../models/product.dart';
import 'tax_calculator.dart';

/// Hasil hitung ulang sebuah pesanan: seluruh rinciannya, bukan cuma
/// totalnya.
///
/// Rinciannya ikut karena pesanan menyimpan tiap bagiannya sendiri —
/// `base_amount`, `service_amount`, `ppn_amount`, dan seterusnya. Yang
/// menyimpan total baru tapi membiarkan rinciannya lama menghasilkan
/// struk yang angka-angkanya tidak berjumlah ke totalnya, dan yang
/// menemukannya pelanggan yang menjumlahkannya sendiri.
class HitunganPesanan {
  final TaxBreakdown pajak;

  /// Potongan yang terpilih, atau null kalau tidak ada yang berlaku.
  final AppliedDiscount? diskon;

  /// Pembulatan — nol atau NEGATIF.
  final int pembulatan;

  /// Voucher yang dibawa pesanan ini, diteruskan apa adanya.
  final int voucher;

  /// Promo yang TIDAK bisa dihitung ulang dari pesanan tersimpan.
  ///
  /// Promo yang menyasar topping atau level tertentu hanya bisa
  /// dinilai dari keranjang, yang tahu pilihan apa yang dicentang.
  ///
  /// Pesanan yang dibuat sejak 3.29.1 menyimpan pilihannya sebagai data
  /// (`selectedLevels`/`selectedToppings`), jadi pesanan seperti itu
  /// dibuka lagi di kasir dan promonya ikut terhitung di sana. Yang
  /// lebih lama cuma menyimpan ringkasannya sebagai kalimat untuk
  /// dibaca dapur, dan dari kalimat itu pilihannya tidak bisa
  /// dipulihkan.
  ///
  /// Dilewati, bukan ditebak: menebaknya berarti memberi atau menahan
  /// potongan atas dasar yang tidak pernah diperiksa. Daftarnya
  /// dipulangkan supaya layarnya bisa mengatakannya, bukan diam.
  final List<String> promoTakTerhitung;

  const HitunganPesanan({
    required this.pajak,
    required this.diskon,
    required this.pembulatan,
    required this.voucher,
    this.promoTakTerhitung = const [],
  });

  /// Yang benar-benar harus dibayar.
  ///
  /// Dijumlahkan dari KOMPONENNYA, bukan dari `pajak.total` — dan itu
  /// bukan gaya penulisan, melainkan satu-satunya cara yang benar untuk
  /// kedua pemanggilnya.
  ///
  /// `calculateCharges` bisa dipanggil dengan pembulatan atau tanpa.
  /// [hitungUlangPesanan] memanggilnya DENGAN, jadi `pajak.total` sudah
  /// bulat dan `pajak.rounding` terisi. Layar checkout kasir
  /// memanggilnya TANPA — pembulatan harus terjadi sesudah potongan,
  /// jadi `CartProvider` menghitungnya terpisah — dan di sana
  /// `pajak.total` BELUM bulat sementara `pajak.rounding` nol.
  ///
  /// Satu tipe, dua arti untuk `pajak.total`. Menjumlahkan komponennya
  /// tidak peduli yang mana: base, service, PPN, dan biaya layanan
  /// tidak pernah memuat pembulatan di jalur mana pun, jadi [pembulatan]
  /// ditambahkan tepat sekali.
  int get total =>
      pajak.base -
      pajak.discount +
      pajak.service +
      pajak.ppn +
      pajak.appFee +
      pembulatan -
      voucher;
}

/// Menghitung ulang seluruh rincian sebuah pesanan dari isinya.
///
/// ── Kenapa dihitung ulang, bukan dipercaya ───────────────────────────
///
/// Pesanan yang boleh disunting kasir berhenti bisa dipercaya totalnya.
/// Menambah satu menu lalu memakai total lama berarti menerima uang
/// yang kurang; mengurangi satu menu berarti menagih yang tidak dipesan.
/// Dan keduanya tidak menimbulkan galat — angkanya cuma salah.
///
/// Tarif pajak, service, dan pembulatannya diambil dari pengaturan yang
/// BERLAKU SEKARANG, bukan yang berlaku saat pesanannya dibuat. Itu
/// pilihan sadar: yang dibayar di kasir adalah tagihan hari ini.
HitunganPesanan hitungUlangPesanan({
  required List<CustomerOrderItem> items,
  required Map<String, Product> produk,
  required OrderType orderType,
  required double ppnPercent,
  required double servicePercent,
  TarifLayananAplikasi tarifLayanan = TarifLayananAplikasi.mati,
  int pembulatan = 0,
  List<Discount> diskon = const [],
  int voucherAmount = 0,
  DateTime? now,
}) {
  // Baris yang menunya sudah tidak ada tetap dihitung, tanpa pembebasan.
  //
  // Menghapusnya dari hitungan membuat tagihan menyusut sendiri hanya
  // karena menunya dihapus dari daftar — padahal barangnya sudah
  // telanjur dibuat dan disajikan.
  List<TaxableLine> barisPajak() => [
        for (final i in items)
          TaxableLine(
            baseTotal: i.subtotal,
            ppnExempt: produk[i.productId]?.ppnExempt ?? false,
            serviceExempt: produk[i.productId]?.serviceExempt ?? false,
          ),
      ];

  /// Berapa unit yang disasar sebuah aturan, di seluruh pesanan.
  int jumlahUntuk(DiscountItem aturan) {
    if (aturan.perKategori) {
      return items
          .where((i) => produk[i.productId]?.category == aturan.category)
          .fold<int>(0, (s, i) => s + i.quantity);
    }
    return items
        .where((i) => i.productId == aturan.productId)
        .fold<int>(0, (s, i) => s + i.quantity);
  }

  /// Nilai yang boleh dipotong sebuah aturan, sesudah batas per notanya.
  int dasarUntuk(DiscountItem aturan) {
    final baris = aturan.perKategori
        ? items
            .where((i) => produk[i.productId]?.category == aturan.category)
            .toList()
        : items.where((i) => i.productId == aturan.productId).toList();
    if (baris.isEmpty) return 0;

    if (aturan.maxQty <= 0) {
      return baris.fold<int>(0, (s, i) => s + i.subtotal);
    }
    // Dihitung per unit, sama seperti di keranjang: satu baris bisa
    // berisi lebih banyak unit daripada jatahnya.
    var sisa = aturan.maxQty;
    var total = 0;
    for (final i in baris) {
      if (sisa <= 0) break;
      final ambil = i.quantity <= sisa ? i.quantity : sisa;
      total += i.price * ambil;
      sisa -= ambil;
    }
    return total;
  }

  // Promo bersasaran topping/level disisihkan lebih dulu, berikut
  // namanya, supaya bisa dikatakan.
  final takTerhitung = <String>[];
  final bisaDihitung = <Discount>[];
  for (final d in diskon) {
    if (d.items.any((i) => i.targetsAddOn)) {
      takTerhitung.add(d.name);
    } else {
      bisaDihitung.add(d);
    }
  }

  final dasarTanpaPotongan = items.fold<int>(0, (s, i) => s + i.subtotal);

  final terpilih = bestDiscountFor(
    discounts: bisaDihitung,
    total: dasarTanpaPotongan,
    subtotalOf: dasarUntuk,
    qtyOf: jumlahUntuk,
    now: now,
  );

  final pajak = calculateCharges(
    lines: barisPajak(),
    ppnPercent: ppnPercent,
    servicePercent: servicePercent,
    serviceApplies: orderType == OrderType.dineIn,
    tarifLayanan: tarifLayanan,
    potongan: terpilih?.amount ?? 0,
    pembulatan: pembulatan,
  );

  return HitunganPesanan(
    pajak: pajak,
    diskon: terpilih,
    // Pembulatannya diambil dari hitungan pajak, BUKAN dihitung lagi.
    //
    // `calculateCharges` sudah membulatkan dan sudah memasukkannya ke
    // `pajak.total`. Membulatkan `pajak.total` sekali lagi selalu
    // memulangkan nol — angka yang sudah bulat memang habis dibagi —
    // jadi barisnya hilang dari layar Ubah Pesanan dan nol itu ikut
    // tersimpan sebagai `rounding_amount` pesanannya. Totalnya tetap
    // benar, tapi struk pelanggan sesudah diubah kehilangan baris
    // Pembulatan, dan subtotal yang dihitung mundur dari total jadi
    // berselisih sebesar pembulatan yang tidak tercatat itu.
    pembulatan: pajak.rounding,
    voucher: voucherAmount,
    promoTakTerhitung: takTerhitung,
  );
}
