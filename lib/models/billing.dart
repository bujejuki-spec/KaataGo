import '../utils/tax_calculator.dart';

/// Keadaan tagihan sebuah tagihan langganan.
enum InvoiceStatus {
  /// Belum dibayar.
  unpaid,

  /// Bukti bayar sudah diunggah, menunggu diperiksa KaataGo.
  review,

  /// Diterima.
  paid,

  /// Dibebaskan — masa percobaan, atau kompensasi gangguan.
  waived,

  /// Dibatalkan karena jadwal tagihnya berubah sebelum jatuh tempo.
  ///
  /// Dibatalkan, bukan dihapus: nomornya sudah terlanjur ada di luar
  /// sana — di layar merchant, dan di penyedia pembayaran. Baris yang
  /// lenyap meninggalkan nomor yang statusnya menggantung terbuka di
  /// sana selamanya, tanpa satu pun catatan di sisi kita yang
  /// menjelaskan ke mana perginya.
  cancelled,
}

const _statusDb = {
  InvoiceStatus.unpaid: 'unpaid',
  InvoiceStatus.review: 'review',
  InvoiceStatus.paid: 'paid',
  InvoiceStatus.waived: 'waived',
  InvoiceStatus.cancelled: 'cancelled',
};

/// Bank yang menyediakan Virtual Account. Daftarnya sama persis dengan
/// batasan di database — kode yang tidak ada di sana ditolak Xendit, dan
/// yang melihat penolakannya adalah resto yang sedang mencoba membayar.
const kBankVA = ['BCA', 'BNI', 'BRI', 'MANDIRI', 'PERMATA', 'BSI', 'CIMB'];

const kInvoiceStatusLabels = {
  InvoiceStatus.unpaid: 'Belum Dibayar',
  InvoiceStatus.review: 'Menunggu Verifikasi',
  InvoiceStatus.paid: 'Lunas',
  InvoiceStatus.waived: 'Dibebaskan',
  InvoiceStatus.cancelled: 'Dibatalkan',
};

InvoiceStatus _statusOf(Object? v) => _statusDb.entries
    .firstWhere((e) => e.value == v, orElse: () => _statusDb.entries.first)
    .key;

/// Urutan tagihan untuk ditampilkan: periode terbaru di atas.
///
/// Diurutkan di aplikasi, bukan dititipkan ke query, dan bukan karena
/// query-nya salah. `order by due_date` memang benar sampai dua tagihan
/// punya jatuh tempo yang sama -- lalu urutan di antara keduanya
/// ditentukan Postgres, yang tidak menjanjikan apa pun. Yang terlihat
/// merchant: tagihan yang baru saja dia bayar muncul di tengah riwayat,
/// dan daftar yang urutannya berubah-ubah berhenti bisa dibaca sebagai
/// daftar.
///
/// Periodenya lebih dulu, bukan jatuh temponya: itu yang ditanyakan
/// orang saat membuka riwayat -- "tagihan bulan apa".
///
/// Nomor tagihan jadi penentu terakhir. Tanpa pemutus yang pasti, dua
/// baris yang semua tanggalnya kembar kembali ke urutan yang tidak
/// menentu, dan persoalannya cuma berpindah lebih dalam.
int urutanTagihanTerbaru(BillingInvoice a, BillingInvoice b) {
  final periode = b.periodStart.compareTo(a.periodStart);
  if (periode != 0) return periode;
  final tempo = b.dueDate.compareTo(a.dueDate);
  if (tempo != 0) return tempo;
  return b.id.compareTo(a.id);
}

/// Setelan langganan sebuah resto — harga dan tanggal tagihnya.
class RestoBilling {
  final String restoId;

  /// Rupiah per bulan. Nol berarti gratis, dan resto bernilai nol tidak
  /// pernah terkunci.
  final int monthlyPrice;

  /// Tanggal jatuh tempo tiap bulan, 1–28.
  ///
  /// Dibatasi 28 supaya artinya sama di bulan mana pun. "Tanggal 31"
  /// tidak ada di Februari, dan menggesernya diam-diam ke 28 membuat
  /// tagihan datang di hari yang tidak dijanjikan.
  final int billingDay;

  /// Tenggang sesudah jatuh tempo sebelum restonya terkunci.
  final int graceDays;

  final bool active;
  final String? note;

  /// 'va' — Virtual Account dari penyedia pembayaran.
  /// 'transfer' — transfer manual ke rekening KaataGo.
  ///
  /// Bawaannya 'va': itu yang berlaku untuk merchant yang sudah ada, dan
  /// mengubah cara menagih orang secara diam-diam saat aplikasinya
  /// diperbarui bukan hal yang boleh terjadi.
  final String paymentMethod;

  /// Cara bayar biaya aplikasi yang ditampilkan ke merchant.
  ///
  /// Boleh lebih dari satu, dan minimal satu. Daftar kosong berarti
  /// merchant punya tagihan tanpa satu pun cara membayarnya — jatuh
  /// temponya tetap berjalan sementara tidak ada tombol apa pun di
  /// layarnya. Database menolaknya lewat CHECK, bukan hanya layar.
  ///
  /// Menggantikan [paymentMethod] yang cuma bisa satu nilai. Kolom lama
  /// belum dibuang: masih dibaca kode yang belum berpindah, dan kolom
  /// yang dibuang selagi masih dibaca memunculkan galat di layar
  /// merchant, bukan di tempat yang mengubahnya.
  final Set<String> caraTagih;

  /// Sudah diperiksa KaataGo Admin.
  ///
  /// Tanpa ini merchant berhenti di layar "Menunggu Verifikasi" dan
  /// tidak ada yang bisa dilakukannya sendiri untuk keluar dari sana.
  /// Bawaannya false: yang baru mendaftar belum diperiksa siapa pun.
  final bool diverifikasi;

  /// Benar kalau transfer manual ditampilkan ke merchant ini.
  bool get tagihLewatTransfer => caraTagih.contains('transfer');

  /// Benar kalau merchant ini boleh meminta Virtual Account.
  ///
  /// Nominal minimumnya diperiksa terpisah lewat
  /// [BillingInvoice.bolehVa]: yang di sini soal IZIN, yang di sana soal
  /// nominal, dan keduanya harus terpenuhi.
  bool get tagihLewatVa => caraTagih.contains('va');

  /// Penyedia yang menerbitkan Virtual Account tagihan merchant ini.
  ///
  /// 'midtrans' — yang sudah berjalan dan terbukti.
  /// 'gdc' — GDCPay, standar SNAP Bank Indonesia.
  ///
  /// SATU nilai, bukan dua saklar boleh-nyala. "Dua-duanya aktif" bukan
  /// keadaan yang dilarang di sini, melainkan keadaan yang tidak bisa
  /// diungkapkan — tidak ada nilai yang menyatakannya, jadi tidak ada
  /// layar maupun kode yang perlu mencegahnya.
  ///
  /// Yang MENENTUKAN tetap kolom di database, bukan nilai ini. Penyedia
  /// pembayaran menentukan ke rekening siapa uang tagihan mendarat, jadi
  /// create-billing-va membacanya sendiri dari resto_billing dan tidak
  /// pernah menerimanya dari aplikasi.
  final String penyediaTagihan;

  bool get tagihLewatGdc => penyediaTagihan == 'gdc';

  /// Tarif Biaya Layanan Aplikasi merchant ini.
  ///
  /// Inilah dasar tagihan sekarang. [monthlyPrice] ditinggalkan: billing
  /// tidak lagi berupa langganan bulanan, tapi jumlah biaya layanan dari
  /// pesanan-pesanan yang LUNAS selama satu periode. Merchant yang
  /// sebulan tidak berjualan tidak ditagih apa pun.
  final TarifLayananAplikasi tarifLayanan;

  /// Berapa hari sesudah tagihan DITERBITKAN sampai jatuh temponya.
  ///
  /// [billingDay] sekarang berarti tanggal tagihan diterbitkan, bukan
  /// tanggal jatuh tempo. Harus begitu: periode yang ditagih sudah
  /// tutup saat jumlahnya dihitung, sementara cara lama menerbitkan
  /// tagihan untuk periode yang masih berjalan seminggu lagi — dan
  /// tagihannya akan selalu kurang dari pemakaian sebenarnya.
  final int termDays;

  /// Tanggal terbit tagihan BERIKUTNYA, disetel KaataGo Admin.
  ///
  /// Sekali pakai: terhapus sendiri sesudah tagihannya terbit, lalu
  /// siklusnya kembali mengikuti [billingDay]. Null berarti ikut
  /// [billingDay] seperti biasa.
  ///
  /// Bukan tanggal tetap kedua. Dua sumber kebenaran untuk satu hal
  /// berarti yang kedua tidak terlihat oleh siapa pun yang membaca
  /// yang pertama -- dan merchant yang tagihannya terbit di tanggal
  /// yang tidak tertulis di mana pun tidak punya cara menebak kenapa.
  final DateTime? tanggalTerbitBerikutnya;

  const RestoBilling({
    required this.restoId,
    this.monthlyPrice = 0,
    this.billingDay = 1,
    this.graceDays = 1,
    this.active = true,
    this.note,
    this.paymentMethod = 'va',
    this.caraTagih = const {'va'},
    this.diverifikasi = false,
    this.penyediaTagihan = 'midtrans',
    this.tarifLayanan = TarifLayananAplikasi.mati,
    this.termDays = 7,
    this.tanggalTerbitBerikutnya,
  });

  /// Tidak ada yang ditagihkan ke merchant ini.
  ///
  /// Dulu diukur dari harga bulanan nol. Sekarang dari tarifnya:
  /// harga bulanan memang nol untuk SEMUA orang, dan mengukurnya dari
  /// situ berarti setiap merchant terbaca gratis — termasuk yang
  /// tagihannya berjalan.
  bool get gratis => !tarifLayanan.memungut;

  Map<String, dynamic> toMap() => {
        'resto_id': restoId,
        'monthly_price': monthlyPrice,
        'billing_day': billingDay,
        'grace_days': graceDays,
        'active': active,
        'note': note,
        'payment_method': paymentMethod,
        'cara_tagih': caraTagih.toList(),
        'diverifikasi': diverifikasi,
        'penyedia_tagihan': penyediaTagihan,
        'app_fee_mode': switch (tarifLayanan.mode) {
          ModeBiayaLayanan.tetap => 'flat',
          ModeBiayaLayanan.persen => 'percent',
          ModeBiayaLayanan.mati => 'off',
        },
        'app_fee_flat': tarifLayanan.tetap,
        'app_fee_percent': tarifLayanan.persen,
        'app_fee_bearer': tarifLayanan.kodePenanggung,
        'app_fee_customer_percent': tarifLayanan.bagianPelangganPersen,
        'term_days': termDays,
        'next_due_override':
            tanggalTerbitBerikutnya?.toIso8601String().split('T').first,
      };

  factory RestoBilling.fromMap(Map<String, dynamic> map) => RestoBilling(
        restoId: map['resto_id'] as String,
        monthlyPrice: (map['monthly_price'] as num?)?.toInt() ?? 0,
        billingDay: (map['billing_day'] as num?)?.toInt() ?? 1,
        graceDays: (map['grace_days'] as num?)?.toInt() ?? 1,
        active: map['active'] != false,
        note: map['note'] as String?,
        paymentMethod: map['payment_method'] as String? ?? 'va',
        // Baris lama yang belum punya kolomnya dibaca dari
        // payment_method, bukan dari bawaan: merchant yang selama ini
        // disetel transfer tidak boleh tiba-tiba ditawari VA hanya
        // karena aplikasinya diperbarui lebih dulu daripada SQL-nya.
        diverifikasi: map['diverifikasi'] as bool? ?? false,
        caraTagih: map['cara_tagih'] == null
            ? {(map['payment_method'] as String? ?? 'va')}
            : (map['cara_tagih'] as List).map((e) => e as String).toSet(),
        // Bawaannya midtrans, sama dengan kolomnya. Baris lama yang
        // belum punya kolom ini terbaca sebagai midtrans — bukan
        // sebagai kosong yang nanti tersimpan balik dan melanggar
        // CHECK-nya.
        penyediaTagihan: map['penyedia_tagihan'] as String? ?? 'midtrans',
        tarifLayanan: TarifLayananAplikasi.fromMap({
          'mode': map['app_fee_mode'],
          'flat': map['app_fee_flat'],
          'persen': map['app_fee_percent'],
          'penanggung': map['app_fee_bearer'],
          'bagian_pelanggan': map['app_fee_customer_percent'],
        }),
        termDays: (map['term_days'] as num?)?.toInt() ?? 7,
        tanggalTerbitBerikutnya: map['next_due_override'] == null
            ? null
            : DateTime.parse(map['next_due_override'].toString()),
      );

  RestoBilling copyWith({
    int? monthlyPrice,
    int? billingDay,
    int? graceDays,
    bool? active,
    String? note,
    String? paymentMethod,
    Set<String>? caraTagih,
    bool? diverifikasi,
    String? penyediaTagihan,
    TarifLayananAplikasi? tarifLayanan,
    int? termDays,
    // Nullable yang memang perlu bisa DIKOSONGKAN, jadi ia tidak bisa
    // memakai pola `?? this.x` -- pola itu tidak punya cara
    // membedakan "tidak disebut" dari "dikosongkan".
    bool hapusTanggalTerbitBerikutnya = false,
    DateTime? tanggalTerbitBerikutnya,
  }) =>
      RestoBilling(
        restoId: restoId,
        tanggalTerbitBerikutnya: hapusTanggalTerbitBerikutnya
            ? null
            : (tanggalTerbitBerikutnya ?? this.tanggalTerbitBerikutnya),
        paymentMethod: paymentMethod ?? this.paymentMethod,
        caraTagih: caraTagih ?? this.caraTagih,
        diverifikasi: diverifikasi ?? this.diverifikasi,
        penyediaTagihan: penyediaTagihan ?? this.penyediaTagihan,
        tarifLayanan: tarifLayanan ?? this.tarifLayanan,
        termDays: termDays ?? this.termDays,
        monthlyPrice: monthlyPrice ?? this.monthlyPrice,
        billingDay: billingDay ?? this.billingDay,
        graceDays: graceDays ?? this.graceDays,
        active: active ?? this.active,
        note: note ?? this.note,
      );
}

/// Kemunculan tanggal tagih berikutnya SESUDAH [hariIni].
///
/// Aturannya sama dengan `_billing_due_on` di server, dan sengaja
/// dihitung ulang di aplikasi: layar KaataGo Admin harus menunjukkan
/// akibat dari tanggal tagih yang baru dipilih, sebelum apa pun
/// disimpan. Angka yang baru muncul sesudah disimpan membuat orang
/// menyimpan dulu untuk melihat akibatnya, lalu menyimpan lagi untuk
/// membatalkannya.
///
/// Dua hal yang menentukan hasilnya:
///
/// - Tanggal tagih yang jatuh **tepat hari ini** sudah lewat untuk
///   periode ini. Hari ini 9 Desember dengan tanggal tagih 9 berarti
///   terbit berikutnya 9 Januari, bukan hari ini -- tagihan hari ini
///   sudah terbit, atau sedang terbit.
/// - Tanggal yang melebihi umur bulannya jatuh di **hari terakhir**
///   bulan itu. Tanggal 31 tidak ada di setiap bulan, dan menyebut
///   angkanya saja membuat orang menunggu tanggal yang tidak datang.
DateTime tanggalTerbitBerikutnya(int tanggalTagih, DateTime hariIni) {
  final ini = DateTime(hariIni.year, hariIni.month, hariIni.day);
  for (var maju = 0; maju <= 12; maju++) {
    final bulan = DateTime(ini.year, ini.month + maju, 1);
    final umur = DateTime(bulan.year, bulan.month + 1, 0).day;
    final calon = DateTime(
        bulan.year, bulan.month, tanggalTagih > umur ? umur : tanggalTagih);
    if (calon.isAfter(ini)) return calon;
  }
  return ini;
}

/// Satu tagihan bulanan.
class BillingInvoice {
  final String id;
  final String restoId;
  final DateTime periodStart;
  final DateTime periodEnd;
  final DateTime dueDate;
  final int amount;
  final InvoiceStatus status;

  final String? proofBase64;
  final String? paidNote;
  final DateTime? submittedAt;
  final String? confirmedBy;
  final DateTime? confirmedAt;
  final String? rejectReason;

  /// Virtual Account untuk membayar tagihan ini.
  final String? vaBank;
  final String? vaNumber;

  /// Penanda penyedia untuk VA ini — `order_id` milik Midtrans.
  ///
  /// Dibaca aplikasi hanya untuk satu hal: awalan `SB:` berarti nomor
  /// ini terbit dari sandbox dan TIDAK bisa dibayar lewat bank mana
  /// pun. Tanpa penanda yang ikut tersimpan, layar yang dimuat ulang
  /// kehilangan satu-satunya cara membedakannya — dan nomor sandbox
  /// bentuknya sama persis dengan yang sungguhan.
  final String? vaId;

  bool get vaSandbox => vaId?.startsWith('SB:') ?? false;
  final DateTime? vaExpiresAt;

  /// Tautan pembayaran Midtrans untuk tagihan ini.
  ///
  /// Terisi hanya pada akun yang Core API-nya belum dibuka: di sana
  /// Midtrans menolak setiap kanal VA, dan yang bisa diterbitkan cuma
  /// sebuah alamat. Masa berlakunya memakai kolom yang sama dengan VA
  /// ([vaExpiresAt]) karena keduanya tidak pernah hidup bersamaan.
  final String? paymentUrl;

  /// Harga sebelum diskon. Null pada tagihan lama yang terbit sebelum
  /// diskon langganan ada.
  final int? grossAmount;
  final String? discountId;
  final String? discountName;
  final int discountAmount;

  /// Bagaimana tagihannya akhirnya lunas — `midtrans_va`, `manual`, atau
  /// `waived`. Dibedakan karena tingkat kepercayaannya berbeda: yang
  /// pertama terkonfirmasi mesin, yang kedua keputusan orang.
  final String? paidVia;

  /// Nama resto — hanya terisi di layar Super Admin, yang membaca
  /// tagihan lintas resto.
  final String? restoName;

  const BillingInvoice({
    required this.id,
    required this.restoId,
    required this.periodStart,
    required this.periodEnd,
    required this.dueDate,
    required this.amount,
    this.status = InvoiceStatus.unpaid,
    this.proofBase64,
    this.punyaBuktiMenurutServer,
    this.paidNote,
    this.submittedAt,
    this.confirmedBy,
    this.confirmedAt,
    this.rejectReason,
    this.grossAmount,
    this.discountId,
    this.discountName,
    this.discountAmount = 0,
    this.vaBank,
    this.vaNumber,
    this.paymentUrl,
    this.vaId,
    this.vaExpiresAt,
    this.paidVia,
    this.restoName,
  });

  bool get open =>
      status == InvoiceStatus.unpaid || status == InvoiceStatus.review;

  /// Punya bukti menurut SERVER, meski buktinya belum diambil.
  ///
  /// Daftar tagihan sengaja tidak mengambil `proof_base64`: rata-rata
  /// 83 kB per baris, dan daftarnya mengambil sampai 500 baris
  /// sekaligus. Kolom bentukan `has_proof` memberi jawabannya tanpa
  /// isinya.
  ///
  /// Null berarti barisnya datang dari kueri yang tidak menanyakannya.
  final bool? punyaBuktiMenurutServer;

  bool get hasProof =>
      (proofBase64 != null && proofBase64!.isNotEmpty) ||
      (punyaBuktiMenurutServer ?? false);

  /// Buktinya sudah di tangan, bukan sekadar diketahui ada.
  bool get buktiSudahDimuat => proofBase64 != null && proofBase64!.isNotEmpty;

  /// Nominal terkecil yang boleh ditagih lewat Virtual Account.
  ///
  /// Di bawah ini VA tidak ditawarkan sama sekali. Biaya kliring yang
  /// dipungut penyedia pembayaran nyaris tidak bergerak mengikuti
  /// nominalnya: menagih Rp 4.000 lewat VA berarti sebagian besar
  /// uangnya habis di ongkos memindahkannya.
  ///
  /// Angkanya disebut DUA kali: di sini, dan di `create-billing-va`
  /// yang benar-benar menolaknya. Yang di sini cuma menyembunyikan
  /// tombolnya -- aplikasi tidak pernah jadi penjaga, karena yang
  /// memanggil fungsinya belum tentu aplikasi. Keduanya dijaga tetap
  /// sama oleh batas_va_test.dart.
  static const int minimalVa = 20000;

  /// Boleh ditagih lewat Virtual Account.
  bool get bolehVa => amount >= minimalVa;

  /// Punya VA yang masih bisa dipakai.
  ///
  /// Tagihan yang sudah lunas tidak punya, apa pun isi kolomnya.
  /// Nomor VA yang masih terpampang di bawah tulisan "Lunas" adalah
  /// undangan untuk mentransfer dua kali — dan uang kedua itu tidak
  /// punya tagihan untuk dilunasi.
  /// Punya tautan pembayaran yang masih bisa dibuka.
  ///
  /// Syaratnya sama dengan [vaHidup], dan karena alasan yang sama:
  /// tautan yang masih terpampang di bawah tulisan "Lunas" adalah
  /// undangan untuk membayar dua kali.
  bool get tautanHidup =>
      open &&
      paymentUrl != null &&
      paymentUrl!.isNotEmpty &&
      (vaExpiresAt == null || vaExpiresAt!.isAfter(DateTime.now()));

  /// Ada sesuatu yang bisa ditanyakan ke Midtrans soal tagihan ini.
  ///
  /// Dulu syaratnya `vaNumber != null`, dan di jalur Payment Link nomor
  /// VA memang TIDAK PERNAH ADA -- yang kita simpan tautannya. Dua
  /// gerbang memakai syarat itu: pemeriksaan otomatis saat layar
  /// dibuka, dan tombol periksa status. Keduanya tertutup sekaligus,
  /// jadi tagihan berjalur tautan tidak punya satu pun cara menarik
  /// statusnya -- satu-satunya harapannya webhook, dan merchant yang
  /// webhook-nya hilang tidak punya tombol apa pun juga.
  ///
  /// Yang menentukan bukan bentuk pembayarannya, melainkan apakah ada
  /// nomor pesanan untuk ditanyakan. Server menurunkannya dari `va_id`,
  /// yang terisi di kedua jalur.
  bool get bisaDiperiksa =>
      open &&
      ((vaNumber != null && vaNumber!.isNotEmpty) ||
          (paymentUrl != null && paymentUrl!.isNotEmpty));

  bool get vaHidup =>
      open &&
      vaNumber != null &&
      vaNumber!.isNotEmpty &&
      (vaExpiresAt == null || vaExpiresAt!.isAfter(DateTime.now()));

  factory BillingInvoice.fromMap(Map<String, dynamic> map) => BillingInvoice(
        id: map['id'] as String,
        restoId: map['resto_id'] as String,
        periodStart: DateTime.parse(map['period_start'].toString()),
        periodEnd: DateTime.parse(map['period_end'].toString()),
        dueDate: DateTime.parse(map['due_date'].toString()),
        amount: (map['amount'] as num?)?.toInt() ?? 0,
        status: _statusOf(map['status']),
        proofBase64: map['proof_base64'] as String?,
        punyaBuktiMenurutServer: map['has_proof'] as bool?,
        paidNote: map['paid_note'] as String?,
        submittedAt: _waktu(map['submitted_at']),
        confirmedBy: map['confirmed_by'] as String?,
        confirmedAt: _waktu(map['confirmed_at']),
        rejectReason: map['reject_reason'] as String?,
        grossAmount: (map['gross_amount'] as num?)?.toInt(),
        discountId: map['discount_id'] as String?,
        discountName: map['discount_name'] as String?,
        discountAmount: (map['discount_amount'] as num?)?.toInt() ?? 0,
        vaBank: map['va_bank'] as String?,
        vaNumber: map['va_number'] as String?,
        paymentUrl: map['payment_url'] as String?,
        vaId: map['va_id'] as String?,
        vaExpiresAt: _waktu(map['va_expires_at']),
        paidVia: map['paid_via'] as String?,
        restoName: map['restaurants'] is Map
            ? (map['restaurants'] as Map)['name'] as String?
            : map['resto_name'] as String?,
      );

  static DateTime? _waktu(Object? v) =>
      v == null ? null : DateTime.parse(v.toString()).toLocal();
}

/// Ringkasan keadaan langganan sebuah resto, dihitung di server.
///
/// Dihitung di satu tempat dan dibaca dari sana, bukan disusun ulang di
/// aplikasi: perhitungan yang sama di dua tempat akan berpisah, dan
/// yang terlihat adalah layar yang mengaku aman sementara database
/// menolak menyimpan apa pun.
/// Seberapa keras pita tagihan berbicara.
///
/// Dipisahkan dari warnanya dengan sengaja: yang memutuskan nada adalah
/// keadaan tagihannya, yang memutuskan warna dan kata-katanya adalah
/// lapisan tampilan. Dulu keduanya satu — sebuah `mendesak` boolean di
/// dalam widget pitanya — dan akibatnya tidak ada tes yang bisa
/// menanyakan "tagihan tujuh hari lagi itu mendesak atau bukan?" tanpa
/// membangun widget.
/// Satu baris rincian tagihan: sejumlah transaksi yang dibebani biaya
/// yang sama.
///
/// Biasanya sebuah tagihan punya SATU baris — tarifnya tetap sepanjang
/// periode, jadi "Rp 1.000 × 120". Lebih dari satu baris berarti
/// tarifnya berubah di tengah periode, atau tarifnya persen sehingga
/// tiap pesanan berbeda nominalnya.
///
/// Di kasus itu [biaya] TIDAK boleh dikalikan dengan jumlah seluruh
/// transaksi: hasilnya bukan total tagihannya. Pakai [RincianTagihan]
/// yang menjumlahkan barisnya.
class BarisRincian {
  /// Biaya layanan yang dibebankan per transaksi, dalam rupiah.
  final int biaya;

  /// Berapa transaksi yang dibebani [biaya] ini.
  final int jumlah;

  const BarisRincian({required this.biaya, required this.jumlah});

  int get subtotal => biaya * jumlah;

  factory BarisRincian.fromMap(Map<String, dynamic> map) => BarisRincian(
        biaya: (map['biaya'] as num?)?.toInt() ?? 0,
        jumlah: (map['jumlah'] as num?)?.toInt() ?? 0,
      );
}

/// Rincian lengkap sebuah tagihan biaya layanan aplikasi.
class RincianTagihan {
  final List<BarisRincian> baris;

  const RincianTagihan(this.baris);

  static const kosong = RincianTagihan(<BarisRincian>[]);

  /// Berapa kali transaksi sepanjang periode itu.
  int get transaksi => baris.fold(0, (jumlah, b) => jumlah + b.jumlah);

  /// Jumlah seluruh biayanya.
  int get total => baris.fold(0, (jumlah, b) => jumlah + b.subtotal);

  bool get adaIsinya => baris.isNotEmpty;

  /// Rinciannya berjumlah sama dengan yang ditagihkan.
  ///
  /// Hanya saat ini rinciannya boleh ditampilkan, dan syarat itu bukan
  /// kehati-hatian berlebihan.
  ///
  /// Tagihan sebelum peralihan ke biaya per transaksi berisi harga
  /// langganan bulanan — Rp 99.000 tetap, tidak ada hubungannya dengan
  /// berapa kali transaksi. Rinciannya untuk tagihan seperti itu
  /// berjumlah nol, atau beberapa ribu rupiah dari pesanan yang
  /// kebetulan ada di periode yang sama. Dicetak apa adanya, dokumennya
  /// akan berbunyi "4 transaksi × Rp 1.000, Total Rp 99.000" — sebuah
  /// tagihan yang membantah dirinya sendiri, dan merchant yang
  /// membacanya benar untuk menolak membayarnya.
  ///
  /// Selisih juga muncul pada tagihan yang sudah terbit lalu pesanannya
  /// dibatalkan, atau dilunasi terlambat sehingga baru masuk hitungan
  /// sesudahnya. Di kasus itu pun rinciannya tidak boleh disajikan
  /// sebagai penjelasan totalnya.
  bool cocokDengan(int tertagih) => adaIsinya && total == tertagih;

  /// Tarifnya sama untuk setiap transaksi sepanjang periode.
  ///
  /// Hanya saat ini "Biaya × QTY = Total" benar sebagai satu baris.
  bool get seragam => baris.length == 1;

  /// Biaya per transaksi, kalau seragam. Null kalau tidak.
  ///
  /// Sengaja null alih-alih rata-rata. Rata-rata yang ditulis sebagai
  /// "Biaya" di sebuah dokumen tagihan adalah angka yang tidak pernah
  /// dibebankan kepada satu transaksi pun, dan merchant yang
  /// mengalikannya dengan QTY akan mendapat angka yang bukan totalnya.
  int? get biayaSeragam => seragam ? baris.first.biaya : null;
}

enum NadaTagihan {
  /// Baru terbit, tenggatnya masih lebih dari tiga hari. Dikabarkan,
  /// tidak dialarmkan.
  kabar,

  /// Tiga hari atau kurang. Mulai mendesak karena transfer antarbank
  /// yang dikirim Jumat sore baru terlihat Senin.
  dekat,

  /// Sudah lewat jatuh tempo. Restonya akan terkunci.
  mendesak,

  /// Bukti bayarnya sudah masuk dan sedang diperiksa KaataGo. Bukan
  /// peringatan: tidak ada lagi yang perlu merchant lakukan.
  diperiksa,
}

class BillingState {
  final bool locked;
  final DateTime? dueDate;

  /// Sisa hari menuju jatuh tempo. Negatif berarti sudah lewat.
  final int? daysLeft;

  final int? amount;
  final String? invoiceId;
  final InvoiceStatus? invoiceStatus;
  final int monthlyPrice;
  final int billingDay;
  final bool active;

  /// Kapan tagihan berikutnya jatuh tempo.
  ///
  /// Dihitung server, bukan di sini. Aturan pemotongan tanggal akhir
  /// bulan ada di satu tempat; menyalinnya ke Dart berarti dua
  /// perhitungan yang suatu saat berpisah, dan yang terlihat adalah
  /// layar yang menjanjikan tanggal berbeda dari yang benar-benar
  /// ditagih.
  final DateTime? nextDueDate;

  /// Tarif Biaya Layanan Aplikasi yang berlaku sekarang.
  final TarifLayananAplikasi tarifLayanan;

  /// Biaya layanan yang sudah terkumpul dalam periode yang BERJALAN.
  ///
  /// Inilah yang menjawab "bulan ini saya kena berapa" sebelum
  /// tagihannya terbit. Tanpa angka ini, tagihan yang datang adalah
  /// kejutan sebulan penuh — dan tagihan yang mengejutkan adalah
  /// tagihan yang dibantah.
  final int berjalan;

  /// Paket yang berjalan — null kalau belum pernah disetel KaataGo.
  final String? paket;

  /// Sampai kapan masa percobaannya, kalau sedang diberi.
  final DateTime? trialSampai;

  /// Sudah diperiksa KaataGo Admin dan dicentang.
  ///
  /// Kolomnya sendiri, tanpa kaitan dengan paket.
  final bool diverifikasi;

  /// Merchant yang baru mendaftar dan belum disentuh KaataGo Admin.
  ///
  /// Bukan "paketnya habis" dan bukan "tagihannya menunggak" — dua
  /// keadaan itu punya jalan keluarnya sendiri, sementara yang ini cuma
  /// bisa diselesaikan orang lain.
  ///
  /// Dulu dihitung `paket == null && trialSampai == null`. Paket sudah
  /// dibuang, jadi KaataGo Admin tidak pernah mengisi kolom itu lagi —
  /// dan SETIAP merchant, termasuk yang sudah disetel lengkap, berhenti
  /// di layar verifikasi selamanya tanpa satu pun centang yang bisa
  /// membebaskannya.
  ///
  /// Tidak ada kolom lama yang bisa menggantikannya. `active` bawaannya
  /// true dan barisnya dibuat otomatis saat merchant mendaftar, jadi
  /// keduanya sama-sama tidak membedakan "sudah diperiksa" dari "baru
  /// mendaftar sendiri".
  bool get belumDiverifikasi => !diverifikasi;

  const BillingState({
    this.locked = false,
    this.dueDate,
    this.daysLeft,
    this.amount,
    this.invoiceId,
    this.invoiceStatus,
    this.monthlyPrice = 0,
    this.billingDay = 1,
    this.active = false,
    this.nextDueDate,
    this.tarifLayanan = TarifLayananAplikasi.mati,
    this.paket,
    this.trialSampai,
    this.berjalan = 0,
    this.diverifikasi = false,
  });

  /// Tidak ada yang perlu dikabarkan: gratis, dimatikan, atau tidak ada
  /// tagihan terbuka.
  static const tenang = BillingState();

  /// Syarat `monthlyPrice > 0` pernah ada di sini dan sudah dibuang.
  /// Dengan billing per transaksi harga bulanannya nol untuk semua
  /// orang, dan syarat itu membuat pengingat tidak pernah muncul untuk
  /// siapa pun: tagihan jatuh tempo tanpa satu pun peringatan, lalu
  /// restonya terkunci.
  ///
  /// Ada tagihan terbuka: terbit, belum lunas, belum dihapuskan.
  ///
  /// Batas H-3 DIBUANG dari syarat ini, dan itu perbaikan sebuah bisu.
  /// Tagihan diterbitkan dengan tenggat tujuh hari, jadi `daysLeft <= 3`
  /// membuat empat hari pertamanya tidak berbunyi sama sekali: tagihannya
  /// sudah ada, sudah bisa dibayar, dan tidak ada satu pun tanda di layar
  /// bahwa ia ada. Yang pertama kali merchant lihat adalah pita merah di
  /// hari keempat — atau, kalau lewat juga, layar terkunci.
  ///
  /// Alasan lama untuk angka tiga — jarak terpendek yang masih memuat
  /// satu akhir pekan, karena transfer antarbank Jumat sore baru terlihat
  /// Senin — tetap benar, tapi ia alasan untuk kapan nadanya MENDESAK,
  /// bukan untuk kapan tagihannya disebutkan. Nadanya dipilih
  /// [nadaTagihan].
  bool get adaTagihanTerbuka =>
      active &&
      invoiceId != null &&
      invoiceStatus != InvoiceStatus.paid &&
      invoiceStatus != InvoiceStatus.waived;

  /// Sama dengan [adaTagihanTerbuka]. Nama lamanya dipertahankan karena
  /// gerbang aplikasi dan beberapa tes memanggilnya.
  bool get perluDiingatkan => adaTagihanTerbuka;

  /// Seberapa keras pitanya berbicara.
  ///
  /// Tiga nada, dan jaraknya disengaja: tagihan yang baru terbit tidak
  /// boleh terlihat sama dengan tagihan yang hampir mengunci restonya.
  /// Semua merah sejak hari pertama mengajari orang mengabaikan merah,
  /// dan yang berikutnya diabaikan adalah yang sungguhan.
  NadaTagihan get nadaTagihan {
    if (menungguVerifikasi) return NadaTagihan.diperiksa;
    final sisa = daysLeft ?? 99;
    if (sisa < 0) return NadaTagihan.mendesak;
    if (sisa <= 3) return NadaTagihan.dekat;
    return NadaTagihan.kabar;
  }

  bool get lewatTempo => (daysLeft ?? 99) < 0;

  bool get menungguVerifikasi => invoiceStatus == InvoiceStatus.review;

  factory BillingState.fromMap(Map<String, dynamic> map) => BillingState(
        locked: map['locked'] == true,
        dueDate: map['due_date'] == null
            ? null
            : DateTime.parse(map['due_date'].toString()),
        daysLeft: (map['days_left'] as num?)?.toInt(),
        amount: (map['amount'] as num?)?.toInt(),
        invoiceId: map['invoice_id'] as String?,
        invoiceStatus: map['invoice_status'] == null
            ? null
            : _statusOf(map['invoice_status']),
        monthlyPrice: (map['monthly_price'] as num?)?.toInt() ?? 0,
        billingDay: (map['billing_day'] as num?)?.toInt() ?? 1,
        active: map['active'] == true,
        nextDueDate: map['next_due_date'] == null
            ? null
            : DateTime.parse(map['next_due_date'].toString()),
        tarifLayanan: TarifLayananAplikasi.fromMap({
          'mode': map['app_fee_mode'],
          'flat': map['app_fee_flat'],
          'persen': map['app_fee_percent'],
          'penanggung': map['app_fee_bearer'],
          'bagian_pelanggan': map['app_fee_customer_percent'],
        }),
        berjalan: (map['berjalan'] as num?)?.toInt() ?? 0,
        // Bawaannya false, dan itu disengaja: merchant tanpa baris
        // resto_billing sama sekali belum pernah diperiksa siapa pun.
        diverifikasi: map['diverifikasi'] as bool? ?? false,
        paket: (map['paket'] as String?)?.trim().isEmpty == true
            ? null
            : map['paket'] as String?,
        trialSampai: map['trial_until'] == null
            ? null
            : DateTime.tryParse(map['trial_until'].toString()),
      );
}

/// Potongan harga langganan untuk resto tertentu.
///
/// Dipilih per resto, bukan berlaku untuk semuanya: yang sering terjadi
/// justru satu-dua resto yang perlu diperlakukan berbeda — masa
/// percobaan, promo pembukaan, kompensasi gangguan.
class BillingDiscount {
  final String id;
  final String name;
  final DiscountKindBilling kind;
  final int value;
  final List<String> restoIds;
  final DateTime? startsOn;
  final DateTime? endsOn;
  final bool active;
  final String? createdBy;
  final DateTime createdAt;

  const BillingDiscount({
    required this.id,
    required this.name,
    this.kind = DiscountKindBilling.percent,
    required this.value,
    this.restoIds = const [],
    this.startsOn,
    this.endsOn,
    this.active = true,
    this.createdBy,
    required this.createdAt,
  });

  String get valueLabel =>
      kind == DiscountKindBilling.percent ? '$value%' : 'Rp $value';

  /// Potongan untuk sebuah harga langganan.
  ///
  /// Tidak pernah melebihi harganya sendiri — potongan yang lebih besar
  /// daripada tagihannya menghasilkan tagihan negatif, yaitu kami yang
  /// berutang kepada resto yang belum membayar apa pun.
  int amountFor(int price) {
    if (price <= 0) return 0;
    final raw =
        kind == DiscountKindBilling.percent ? price * value ~/ 100 : value;
    return raw.clamp(0, price);
  }

  bool isLive([DateTime? now]) {
    if (!active) return false;
    final hari = now ?? DateTime.now();
    final tgl = DateTime(hari.year, hari.month, hari.day);
    if (startsOn != null && tgl.isBefore(startsOn!)) return false;
    if (endsOn != null && tgl.isAfter(endsOn!)) return false;
    return true;
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'name': name,
        'kind': kind == DiscountKindBilling.percent ? 'percent' : 'amount',
        'value': value,
        'resto_ids': restoIds,
        'starts_on': startsOn?.toIso8601String().split('T').first,
        'ends_on': endsOn?.toIso8601String().split('T').first,
        'active': active,
        if (createdBy != null) 'created_by': createdBy,
      };

  factory BillingDiscount.fromMap(Map<String, dynamic> map) => BillingDiscount(
        id: map['id'] as String,
        name: map['name'] as String? ?? 'Diskon',
        kind: map['kind'] == 'amount'
            ? DiscountKindBilling.amount
            : DiscountKindBilling.percent,
        value: (map['value'] as num?)?.toInt() ?? 0,
        restoIds: [
          for (final r in (map['resto_ids'] as List<dynamic>? ?? const []))
            r.toString(),
        ],
        startsOn: map['starts_on'] == null
            ? null
            : DateTime.parse(map['starts_on'].toString()),
        endsOn: map['ends_on'] == null
            ? null
            : DateTime.parse(map['ends_on'].toString()),
        active: map['active'] != false,
        createdBy: map['created_by'] as String?,
        createdAt: DateTime.parse(map['created_at'].toString()),
      );

  BillingDiscount copyWith({
    String? name,
    DiscountKindBilling? kind,
    int? value,
    List<String>? restoIds,
    Object? startsOn = _unset,
    Object? endsOn = _unset,
    bool? active,
  }) =>
      BillingDiscount(
        id: id,
        name: name ?? this.name,
        kind: kind ?? this.kind,
        value: value ?? this.value,
        restoIds: restoIds ?? this.restoIds,
        startsOn:
            identical(startsOn, _unset) ? this.startsOn : startsOn as DateTime?,
        endsOn: identical(endsOn, _unset) ? this.endsOn : endsOn as DateTime?,
        active: active ?? this.active,
        createdBy: createdBy,
        createdAt: createdAt,
      );

  static const _unset = Object();
}

/// Bentuk potongan langganan. Dinamai terpisah dari DiscountKind milik
/// promo menu — keduanya kebetulan sama bentuknya, tapi hidup di dunia
/// yang berbeda, dan menyatukannya berarti perubahan di salah satunya
/// ikut menyeret yang lain.
enum DiscountKindBilling { percent, amount }
