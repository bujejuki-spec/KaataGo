import 'order_type.dart';

class TransactionItem {
  final String productId;
  final String productName;
  final int price;
  final int quantity;

  /// Selected level(s) (e.g. "Level Pedas: Pedas") plus any free-text
  /// note, combined into one display string — see [CartItem.noteSummary].
  final String? notes;

  TransactionItem({
    required this.productId,
    required this.productName,
    required this.price,
    required this.quantity,
    this.notes,
  });

  int get subtotal => price * quantity;

  Map<String, dynamic> toMap(String transactionId) {
    return {
      'transactionId': transactionId,
      'productId': productId,
      'productName': productName,
      'price': price,
      'quantity': quantity,
      'notes': notes,
    };
  }

  factory TransactionItem.fromMap(Map<String, dynamic> map) {
    return TransactionItem(
      productId: map['productId'] as String,
      productName: map['productName'] as String,
      price: map['price'] as int,
      quantity: map['quantity'] as int,
      notes: map['notes'] as String?,
    );
  }
}

/// Cara bayar sebuah transaksi kasir.
///
/// `qris` adalah QRIS lewat penyedia pembayaran — namanya di layar
/// "QRIS Dinamis" sejak QRIS Statis ada. Nilainya tidak diganti: ia
/// tersimpan di ribuan baris transaksi, dan mengganti nilai lama berarti
/// menulis ulang sejarah.
enum PaymentMethod { cash, qris, qrisStatic, transfer }

class PosTransaction {
  final String id;

  /// Nomor antrean harian restonya, sama dengan yang dilihat pelanggan.
  ///
  /// Struk yang menyebut nomor berbeda dari yang diteriakkan kasir
  /// adalah struk yang tidak bisa dipakai mencocokkan apa pun.
  final int? orderNo;
  final DateTime createdAt;
  final List<TransactionItem> items;
  final PaymentMethod paymentMethod;
  final int total;
  final OrderType orderType;

  /// Who to call out when the order's ready — mandatory for
  /// [OrderType.takeAway] (there's no table to deliver it to), unused
  /// for dine-in.
  final String? customerName;

  /// Name of the Kasir/Admin who rang this sale up — shown on the
  /// receipt and in Riwayat Transaksi so a day's takings can be traced
  /// back to whoever was on shift.
  final String? cashierName;

  /// How much cash the customer handed over. Only set for
  /// [PaymentMethod.cash] — QRIS and transfer are always exact, so there
  /// is nothing to give back.
  final int? cashReceived;

  /// Nomor meja, kalau penjualannya dine in dan kasir mengisinya.
  ///
  /// Disimpan di baris ini, bukan cuma di cermin pesanannya: struk
  /// yang dicetak langsung sesudah pembayaran dibangun dari baris
  /// lokal ini. Tanpa mejanya, ia menyebut "Dine In" sementara cetak
  /// ulangnya -- yang membaca cermin di server -- menyebut "Dine In -
  /// Meja 103". Dua lembar dari satu penjualan yang tidak menyebut
  /// tempat yang sama.
  final String? tableNumber;

  /// How [total] splits into revenue, service charge and PPN. Stored
  /// rather than recomputed so a receipt reprinted later still shows the
  /// figures that were actually charged, even if the resto has changed
  /// its rates since.
  final int? baseAmount;
  final int? serviceAmount;
  final int? ppnAmount;

  /// Biaya Layanan Aplikasi yang dipungut di penjualan ini.
  final int? appFeeAmount;

  /// Pembulatan — nol atau negatif, karena dibulatkan ke bawah.
  ///
  /// Disimpan, bukan dihitung ulang dari totalnya: kelipatannya bisa
  /// berubah atau dimatikan merchant kapan saja, dan struk yang dicetak
  /// ulang bulan depan harus memperlihatkan angka yang BENAR-BENAR
  /// dibayar — bukan hasil hitung ulang dengan setelan yang baru.
  final int? roundingAmount;

  /// Potongan diskon yang dipakai di penjualan ini, dan namanya.
  ///
  /// [total] sudah DIKURANGI angka ini. Tanpa menyimpannya, struknya
  /// merinci barang yang berjumlah lebih besar daripada totalnya,
  /// tanpa satu baris pun yang menjelaskan selisihnya — yang memegang
  /// struk itu membaca totalnya sebagai salah hitung.
  ///
  /// Alasannya sama persis dengan roundingAmount di atas, dan dengan
  /// kalimat yang sudah tertulis di migrasi 20: struk yang kehilangan
  /// salah satu barisnya tidak lagi berjumlah sama dengan uang yang
  /// diterima kasir. Diskonnya terlewat waktu itu.
  ///
  /// Namanya ikut disimpan karena diskonnya bisa diganti atau dihapus
  /// merchant kapan saja, sementara struk yang dicetak ulang bulan
  /// depan harus menyebut potongan yang BENAR-BENAR dipakai hari itu.
  final int? discountAmount;
  final String? discountName;

  PosTransaction({
    required this.id,
    this.orderNo,
    required this.createdAt,
    required this.items,
    required this.paymentMethod,
    required this.total,
    this.orderType = OrderType.dineIn,
    this.customerName,
    this.cashierName,
    this.cashReceived,
    this.tableNumber,
    this.baseAmount,
    this.serviceAmount,
    this.ppnAmount,
    this.appFeeAmount,
    this.roundingAmount,
    this.discountAmount,
    this.discountName,
  });

  /// Change owed back. Null unless this was a cash sale.
  int? get changeDue => cashReceived == null ? null : cashReceived! - total;

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'createdAt': createdAt.toIso8601String(),
      'paymentMethod': paymentMethod.name,
      'total': total,
      'orderType': orderType.dbValue,
      'customerName': customerName,
      'cashierName': cashierName,
      'cashReceived': cashReceived,
      'tableNumber': tableNumber,
      'baseAmount': baseAmount,
      'serviceAmount': serviceAmount,
      'ppnAmount': ppnAmount,
      'appFeeAmount': appFeeAmount,
      'roundingAmount': roundingAmount,
      'discountAmount': discountAmount,
      'discountName': discountName,
      'orderNo': orderNo,
    };
  }

  /// Nomor yang siap ditampilkan, mis. "#014".
  String get nomorTampil =>
      orderNo == null ? '' : '#${orderNo.toString().padLeft(3, '0')}';

  bool get punyaNomor => orderNo != null;

  /// Salinan dengan nomor antreannya terisi.
  ///
  /// Nomornya baru diketahui sesudah pesanannya tersimpan di server,
  /// sementara struknya sudah terbentuk sebelum itu.
  PosTransaction denganNomor(int nomor) => PosTransaction(
        id: id,
        orderNo: nomor,
        createdAt: createdAt,
        items: items,
        paymentMethod: paymentMethod,
        total: total,
        orderType: orderType,
        customerName: customerName,
        cashierName: cashierName,
        cashReceived: cashReceived,
        tableNumber: tableNumber,
        baseAmount: baseAmount,
        serviceAmount: serviceAmount,
        ppnAmount: ppnAmount,
        appFeeAmount: appFeeAmount,
        roundingAmount: roundingAmount,
        discountAmount: discountAmount,
        discountName: discountName,
      );

  factory PosTransaction.fromMap(
    Map<String, dynamic> map,
    List<TransactionItem> items,
  ) {
    return PosTransaction(
      id: map['id'] as String,
      // Dua sumber, dua nama kolom: baris sqflite memakai `orderNo`,
      // baris Supabase memakai `order_no`. Keduanya dibaca di sini
      // supaya struk lama maupun baru sama-sama menemukan nomornya.
      orderNo: (map['orderNo'] as num?)?.toInt() ??
          (map['order_no'] as num?)?.toInt(),
      createdAt: DateTime.parse(map['createdAt'] as String),
      items: items,
      paymentMethod: PaymentMethod.values.firstWhere(
        (e) => e.name == map['paymentMethod'],
      ),
      total: map['total'] as int,
      orderType: OrderTypeDb.fromDb(map['orderType'] as String?),
      customerName: map['customerName'] as String?,
      cashierName: map['cashierName'] as String?,
      cashReceived: map['cashReceived'] as int?,
      // Dua sumber, dua nama kolom — seperti `orderNo` di atas.
      tableNumber: (map['tableNumber'] ?? map['table_number'])?.toString(),
      baseAmount: map['baseAmount'] as int?,
      serviceAmount: map['serviceAmount'] as int?,
      ppnAmount: map['ppnAmount'] as int?,
      // Dua sumber, dua nama kolom — sama seperti `orderNo` di atas.
      appFeeAmount: (map['appFeeAmount'] as num?)?.toInt() ??
          (map['app_fee_amount'] as num?)?.toInt(),
      roundingAmount: (map['roundingAmount'] as num?)?.toInt() ??
          (map['rounding_amount'] as num?)?.toInt(),
      // Dua sumber, dua nama kolom — sama seperti `orderNo` di atas.
      discountAmount: (map['discountAmount'] as num?)?.toInt() ??
          (map['discount_amount'] as num?)?.toInt(),
      discountName:
          map['discountName'] as String? ?? map['discount_name'] as String?,
    );
  }
}
