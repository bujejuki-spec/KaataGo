import '../utils/tax_calculator.dart' show labelPungutan;

/// One printed line on a receipt.
class ReceiptLine {
  final String name;
  final int quantity;
  final int unitPrice;
  final int subtotal;

  /// Level selections and free-text note, already combined for display.
  final String? note;

  const ReceiptLine({
    required this.name,
    required this.quantity,
    required this.unitPrice,
    required this.subtotal,
    this.note,
  });
}

/// Everything a receipt shows, independent of where the sale came from —
/// a Kasir/Admin sale ([PosTransaction]) and a customer self-order
/// ([CustomerOrder]) use different models but print the same paper.
///
/// Shared by the on-screen receipt ([ReceiptView]) and the PNG saved to
/// the gallery, so the two can't drift apart.
class ReceiptData {
  final String restoName;
  final String? restoAddress;

  /// Contact number, printed under the address when the resto has one.
  final String? restoPhone;

  /// Base64 store logo, uploaded via Info Resto. Falls back to a generic
  /// storefront mark when the resto hasn't set one.
  final String? restoLogoBase64;

  /// Order/transaction number, already shortened for print.
  final String reference;
  final DateTime dateTime;

  /// Label/value pairs printed above the items — cashier, order type,
  /// table, and so on.
  final List<(String, String)> headerRows;

  final List<ReceiptLine> lines;
  final int total;

  /// Label/value pairs printed under the total — payment method and when
  /// it went through.
  final List<(String, String)> footerRows;

  /// Service charge and PPN already contained in [total]. Printed as
  /// their own lines so the customer can see what they're paying for.
  final int? serviceAmount;
  final int? ppnAmount;

  /// Biaya Layanan Aplikasi — bagian KaataGo, ditampung merchant dan
  /// ditagihkan kembali tiap bulan.
  final int? appFeeAmount;

  /// Pembulatan — nol atau NEGATIF. Dibulatkan ke bawah, jadi ia
  /// mengurangi yang dibayar.
  final int? roundingAmount;

  /// Potongan diskon, dan namanya. POSITIF — ia dikurangkan dari
  /// [total], bukan ditambahkan.
  ///
  /// Namanya dicetak di sebelah angkanya kalau ada ("Diskon Jumat
  /// Berkah"), karena potongan tanpa sebab terbaca sebagai salah
  /// hitung, persis seperti potongan yang tidak dicetak sama sekali.
  final int? discountAmount;
  final String? discountName;

  /// Explains that the listed prices already include these charges.
  final String? inclusiveNote;

  /// Cash handed over, for a cash sale. When set, the receipt prints
  /// "Uang Bayar" and "Kembalian" beneath the total — the two figures a
  /// customer actually checks at the counter.
  final int? cashReceived;

  /// Drives the "Pembayaran berhasil" stamp at the foot of the receipt.
  final bool paid;

  const ReceiptData({
    required this.restoName,
    this.restoAddress,
    this.restoPhone,
    this.restoLogoBase64,
    required this.reference,
    required this.dateTime,
    this.headerRows = const [],
    required this.lines,
    required this.total,
    this.footerRows = const [],
    this.serviceAmount,
    this.ppnAmount,
    this.appFeeAmount,
    this.roundingAmount,
    this.discountAmount,
    this.discountName,
    this.inclusiveNote,
    this.cashReceived,
    this.paid = true,
  });

  /// What the items came to before service, PPN dan Biaya Layanan
  /// Aplikasi were unwound out of them. Falls back to the total for
  /// orders taken before tax existed.
  ///
  /// `appFeeAmount` WAJIB ikut dikurangi di sini. Dilewatkan, subtotal
  /// setiap struk kelebihan sebesar biaya layanan — dan karena
  /// persentase service dan PPN di struk dihitung TERHADAP subtotal ini
  /// (lihat [serviceLabel]), persen yang tercetak ikut salah. Satu
  /// kelalaian, tiga angka keliru, dan tidak ada satu pun galat.
  /// `roundingAmount` ikut dikeluarkan, dan karena ia NEGATIF ia
  /// dikurangi — bukan ditambah. Angka minus yang ditambahkan akan
  /// mengecilkan subtotal dua kali lipat besar pembulatannya, dan
  /// hasilnya struk yang baris-barisnya tidak berjumlah totalnya.
  int get subtotal =>
      total -
      (serviceAmount ?? 0) -
      (ppnAmount ?? 0) -
      (appFeeAmount ?? 0) -
      (roundingAmount ?? 0) +
      // DITAMBAH, bukan dikurangi. `total` sudah dipotong diskon, jadi
      // untuk kembali ke harga barang sebelum potongan ia harus
      // dikembalikan.
      //
      // Inilah akibat yang paling mahal dari diskon yang tidak tercatat,
      // dan bentuknya sama persis dengan yang sudah diperingatkan untuk
      // appFeeAmount di atas: subtotalnya kurang sebesar potongan, dan
      // karena persen service dan PPN dihitung TERHADAP subtotal ini,
      // persen yang tercetak ikut salah. Satu suku yang hilang, tiga
      // angka keliru, dan tidak ada satu pun galat.
      (discountAmount ?? 0);

  bool get hasCharges =>
      (serviceAmount ?? 0) > 0 ||
      (ppnAmount ?? 0) > 0 ||
      (appFeeAmount ?? 0) > 0 ||
      (roundingAmount ?? 0) != 0 ||
      (discountAmount ?? 0) > 0;

  /// Label baris service, dengan persentasenya — "Biaya Service 5%".
  ///
  /// Persentasenya DIHITUNG dari angka yang tercetak di struk ini,
  /// bukan diambil dari setelan resto. Setelan bisa berubah besok;
  /// struk ini memotret satu transaksi yang sudah lewat, dan persen
  /// yang tidak cocok dengan angka di sebelahnya lebih buruk daripada
  /// tidak ada persen sama sekali.
  String get serviceLabel =>
      labelPungutan('Biaya Service', serviceAmount, dasarPungutan);

  /// Angka yang pungutannya benar-benar dihitung dari: harga barang
  /// SESUDAH potongan.
  ///
  /// Diskon memotong lebih dulu, baru service dan PPN dihitung dari
  /// sisanya. Memakai [subtotal] di sini — yang sengaja dikembalikan ke
  /// harga sebelum potongan supaya cocok dengan rincian barangnya —
  /// membuat persen yang tercetak lebih kecil daripada yang dipakai:
  /// service 5% atas potongan 20% tercetak sebagai 4%.
  ///
  /// Dua angka yang sama-sama benar untuk pertanyaan yang berbeda.
  /// Yang satu menjawab "barangnya berapa", yang satu "pungutannya
  /// dihitung dari berapa".
  int get dasarPungutan => subtotal - (discountAmount ?? 0);

  /// Label baris PPN. Dasarnya subtotal sesudah potongan DITAMBAH
  /// service, karena itulah yang dikenai PPN — lihat "Service ikut kena
  /// PPN" di tax_calculator.dart.
  ///
  /// Dasar di sini harus selalu sama dengan dasar yang dipakai
  /// menghitungnya. Saat keduanya berselisih, angkanya tetap benar tapi
  /// persennya bohong: PPN 11% pernah tercetak sebagai "10.48%" karena
  /// dihitung terhadap dasar yang lebih besar, dan yang membacanya
  /// menghitung ulang struknya dengan tarif yang tidak pernah ada.
  String get ppnLabel =>
      labelPungutan('PPN', ppnAmount, dasarPungutan + (serviceAmount ?? 0));

  /// Label baris pembulatan — sama dengan yang dipakai POS lain di
  /// Indonesia, supaya kasir yang pindah dari aplikasi sebelumnya tidak
  /// perlu menerka maksudnya.
  static const labelPembulatan = 'Pembulatan';

  /// Label baris diskon, dengan namanya kalau ada.
  String get discountLabel =>
      (discountName != null && discountName!.trim().isNotEmpty)
          ? 'Diskon — ${discountName!.trim()}'
          : 'Diskon';

  int? get changeDue => cashReceived == null ? null : cashReceived! - total;

  int get itemCount => lines.fold(0, (sum, l) => sum + l.quantity);
}
