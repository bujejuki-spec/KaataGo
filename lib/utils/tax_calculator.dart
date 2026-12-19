/// Bagaimana satu tagihan terbagi: pendapatan, Biaya Service, PPN, dan
/// Biaya Layanan Aplikasi. Keempatnya selalu berjumlah [total].
///
/// ── Dulu tiga, sekarang empat ────────────────────────────────────────
///
/// Sampai billing KaataGo berbasis langganan bulanan, invarian di sini
/// adalah `base + service + ppn = total`. Sejak biayanya dipungut per
/// transaksi, [appFee] ikut masuk ke dalam total — dan tiap tempat yang
/// MENURUNKAN subtotal dengan mengurangi total harus ikut mengurangi
/// biaya itu. Yang lupa menampilkan subtotal yang kelebihan sebesar
/// biaya layanan: tidak ada galat, cuma angka yang salah di struk orang.
class TaxBreakdown {
  /// Revenue actually earned — the sum of the products' original prices.
  final int base;
  final int service;
  final int ppn;

  /// Biaya Layanan Aplikasi — bagian KaataGo, ditampung merchant.
  ///
  /// Bukan pendapatan merchant sejak hari ia diterima: ia ditagihkan
  /// kembali tiap bulan. Dibukukan sebagai pemasukan, laba merchant
  /// naik palsu lalu jatuh sekali saat tagihannya dibayar.
  final int appFee;

  /// Pembulatan — selalu nol atau NEGATIF.
  ///
  /// Dibulatkan ke bawah, jadi ia mengurangi yang dibayar pelanggan.
  /// Disimpan sebagai angka minus, bukan besarannya, supaya invarian
  /// penjumlahannya tetap satu arah: yang membaca `base + service + ppn
  /// + appFee + rounding = total` tidak perlu tahu tanda mana yang
  /// dipakai, dan tidak ada tempat yang bisa salah menambahkan.
  final int rounding;

  /// Potongan diskon — selalu nol atau POSITIF, dan sudah dikurangkan
  /// dari [total].
  ///
  /// [base] tetap subtotal menu SEBELUM potongan, supaya baris
  /// "Subtotal" di struk tetap menyebut harga menunya. Invariannya:
  ///
  ///     base - discount + service + ppn + appFee + rounding = total
  final int discount;

  /// What the customer pays.
  final int total;

  const TaxBreakdown({
    required this.base,
    required this.service,
    required this.ppn,
    this.appFee = 0,
    this.discount = 0,
    this.rounding = 0,
    required this.total,
  });

  /// Yang benar-benar dipungut service dan PPN: subtotal sesudah
  /// potongan.
  int get dasarPungutan => base - discount;

  static const zero = TaxBreakdown(
      base: 0,
      service: 0,
      ppn: 0,
      appFee: 0,
      discount: 0,
      rounding: 0,
      total: 0);

  bool get hasService => service > 0;
  bool get hasPpn => ppn > 0;
  bool get hasAppFee => appFee > 0;
  bool get hasRounding => rounding != 0;
  bool get hasDiscount => discount > 0;
  bool get hasAny => hasService || hasPpn || hasAppFee || hasRounding;
}

/// Bagaimana Biaya Layanan Aplikasi dihitung untuk satu merchant.
enum ModeBiayaLayanan {
  /// Tidak memungut apa pun. Ini bawaannya, dan itu disengaja: merchant
  /// yang tarifnya belum disepakati tidak boleh diam-diam mulai
  /// memungut dari pelanggannya.
  mati,

  /// Rupiah tetap per pesanan.
  tetap,

  /// Persen dari subtotal.
  persen,
}

/// Siapa yang menanggung Biaya Layanan Aplikasi.
enum PenanggungBiaya {
  /// Pelanggan. Biayanya muncul di checkout, tercetak di struk, dan
  /// menambah total yang dibayar. Merchant cuma meneruskannya.
  pelanggan,

  /// Merchant. Pelanggan tidak pernah melihatnya dan totalnya tidak
  /// bertambah — biayanya langsung masuk tagihan bulanan merchant.
  merchant,

  /// Dibagi. Pelanggan membayar sebagian di kasir, merchant menyerap
  /// sisanya lewat tagihan.
  ///
  /// Yang DITAGIHKAN tetap utuh — tarif penuh dikali jumlah transaksi,
  /// sama seperti dua pilihan di atas. Yang berubah cuma berapa dari
  /// jumlah itu yang sudah lebih dulu dipungut dari pelanggan di kasir.
  /// Jadi tagihan Rp 1.000 dengan split 50% berarti pelanggan melihat
  /// Rp 500 di struk, dan Rp 500 sisanya ditanggung merchant sendiri.
  split,
}

/// Tarif Biaya Layanan Aplikasi sebuah merchant, disetel KaataGo Admin.
///
/// Angka yang dipakai MENAGIH dihitung server — pemicu di
/// `biaya_layanan_aplikasi.sql` menimpa apa pun yang dikirim aplikasi,
/// karena ini pendapatan KaataGo dan tidak boleh bergantung pada apa
/// yang mau dikirim perangkat merchant. Yang di sini hanya untuk
/// DITAMPILKAN, dan rumusnya harus sama persis dengan rumus di sana.
class TarifLayananAplikasi {
  final ModeBiayaLayanan mode;

  /// Rupiah per pesanan, saat [mode] adalah [ModeBiayaLayanan.tetap].
  final int tetap;

  /// Persen dari subtotal, saat [mode] adalah [ModeBiayaLayanan.persen].
  final double persen;

  /// Siapa yang menanggungnya.
  final PenanggungBiaya penanggung;

  /// Berapa persen dari biayanya yang dibayar pelanggan, saat
  /// [penanggung] adalah [PenanggungBiaya.split].
  ///
  /// Diabaikan untuk dua penanggung lainnya: di sana angkanya sudah
  /// pasti 100 atau 0, dan menyimpannya dua kali berarti dua sumber
  /// kebenaran yang bisa berselisih.
  final double bagianPelangganPersen;

  const TarifLayananAplikasi({
    this.mode = ModeBiayaLayanan.mati,
    this.tetap = 0,
    this.persen = 0,
    this.penanggung = PenanggungBiaya.pelanggan,
    this.bagianPelangganPersen = 50,
  });

  static const mati = TarifLayananAplikasi();

  /// Apakah ada yang ditagihkan ke merchant tiap bulan.
  ///
  /// Dihitung dari [akrual], BUKAN dari [untuk]. Keduanya berbeda persis
  /// pada merchant yang menanggung biayanya sendiri: [untuk] nol di
  /// sana, dan dipakai di sini ia akan membuat merchant itu terbaca
  /// gratis — padahal justru dialah yang ditagih seluruhnya.
  ///
  /// Yang membaca ini antara lain `RestoBilling.gratis`, dan dari situ
  /// layar yang memutuskan perlu-tidaknya mengingatkan merchant soal
  /// tagihan. Merchant "gratis" tidak diingatkan apa pun.
  bool get memungut => akrual(1000000) > 0;

  /// Yang DITAGIHKAN ke merchant untuk satu pesanan ber-[subtotal] ini.
  ///
  /// Tidak peduli siapa penanggungnya: tarifnya sama, dan tagihan
  /// bulanannya sama. Yang berbeda cuma apakah pelanggan ikut
  /// membayarnya di kasir.
  ///
  /// Rupiah tetap dikenakan PER PESANAN, bukan per baris: satu pesanan
  /// berisi sepuluh menu tetap Rp 1.000, bukan Rp 10.000. Per baris,
  /// pelanggan yang memesan banyak dihukum karena memesan banyak — dan
  /// kasir yang memecah satu pesanan jadi beberapa akan ditagih lebih
  /// mahal tanpa sebab yang bisa dijelaskan.
  int akrual(int subtotal) {
    if (subtotal <= 0) return 0;
    switch (mode) {
      case ModeBiayaLayanan.mati:
        return 0;
      case ModeBiayaLayanan.tetap:
        return tetap < 0 ? 0 : tetap;
      case ModeBiayaLayanan.persen:
        return (subtotal * persen / 100).round();
    }
  }

  /// Yang DIBAYAR PELANGGAN untuk satu pesanan ber-[subtotal] ini.
  ///
  /// Nol kalau merchant yang menanggung, sebagian kalau split. Inilah
  /// yang dipakai checkout,
  /// struk, dan perhitungan total — jadi memindahkan beban ke merchant
  /// cukup satu setelan, tanpa satu pun layar perlu tahu soal
  /// penanggung.
  ///
  /// Server menegakkan hal yang sama dari sisinya: `tarif_layanan_
  /// aplikasi()` menjawab 'off' untuk yang ditanggung merchant, supaya
  /// APK versi lama yang belum tahu soal penanggung ikut benar tanpa
  /// dipasangi apa pun.
  int untuk(int subtotal) => switch (penanggung) {
        PenanggungBiaya.merchant => 0,
        PenanggungBiaya.pelanggan => akrual(subtotal),
        PenanggungBiaya.split => tarifBagianPelanggan.akrual(subtotal),
      };

  /// Tarif yang berisi HANYA bagian pelanggan.
  ///
  /// Yang diskalakan tarifnya, bukan hasil hitungnya: `akrual` lalu
  /// dibagi dua akan membulatkan dua kali, dan dua pembulatan yang
  /// bertumpuk membuat angka di struk berselisih serupiah dari angka
  /// yang dihitung server — selisih yang kemudian ditutup server dengan
  /// menggeser total, jadi kasir menerima uang yang tidak sama dengan
  /// yang tertera di layarnya.
  ///
  /// Server menghitung bagian pelanggan dengan rumus yang sama persis,
  /// dan `tarif_layanan_aplikasi()` bahkan mengirimkan tarif yang SUDAH
  /// diskalakan ini — supaya APK versi lama, yang tidak tahu split ada,
  /// ikut menampilkan angka yang benar tanpa dipasangi apa pun.
  TarifLayananAplikasi get tarifBagianPelanggan {
    final p = bagianPelangganPersen.clamp(0, 100);
    return TarifLayananAplikasi(
      mode: mode,
      tetap: (tetap * p / 100).round(),
      persen: persen * p / 100,
    );
  }

  /// Label barisnya di layar dan di struk.
  ///
  /// Satu kalimat, dipakai bersama supaya tidak ada dua sebutan untuk
  /// satu biaya. Merchant yang ditanya pelanggan "ini biaya apa"
  /// butuh jawaban yang sama dengan yang tertulis di strukm.
  static const label = 'Biaya Layanan Aplikasi';

  factory TarifLayananAplikasi.fromMap(Map<String, dynamic> map) =>
      TarifLayananAplikasi(
        mode: switch (map['mode'] as String?) {
          'flat' => ModeBiayaLayanan.tetap,
          'percent' => ModeBiayaLayanan.persen,
          _ => ModeBiayaLayanan.mati,
        },
        tetap: (map['flat'] as num?)?.toInt() ?? 0,
        persen: (map['persen'] as num?)?.toDouble() ?? 0,
        // Bawaannya pelanggan: itu keadaan yang sudah berjalan, dan
        // satu-satunya yang pernah ada sebelum setelan ini.
        penanggung: switch (map['penanggung']) {
          'merchant' => PenanggungBiaya.merchant,
          'split' => PenanggungBiaya.split,
          _ => PenanggungBiaya.pelanggan,
        },
        bagianPelangganPersen:
            (map['bagian_pelanggan'] as num?)?.toDouble() ?? 50,
      );

  /// Kode penanggung seperti yang disimpan server.
  String get kodePenanggung => switch (penanggung) {
        PenanggungBiaya.merchant => 'merchant',
        PenanggungBiaya.split => 'split',
        PenanggungBiaya.pelanggan => 'customer',
      };
}

/// One line to be charged, priced at its **original** (pre-tax) amount.
class TaxableLine {
  /// Original unit price × quantity, before any charge.
  final int baseTotal;
  final bool ppnExempt;
  final bool serviceExempt;

  const TaxableLine({
    required this.baseTotal,
    this.ppnExempt = false,
    this.serviceExempt = false,
  });
}

/// Builds the bill up from original prices.
///
///     dasar   = base − potongan
///     service = dasar × service%
///     ppn     = (dasar + service) × ppn%
///     total   = dasar + service + ppn + appFee + rounding
///
/// ── Urutannya: potongan dulu, pungutan belakangan ────────────────────
///
/// Diskon memotong SUBTOTAL, bukan total akhir. Jadi service dan PPN
/// ikut mengecil bersamanya — yang dipungut dihitung dari yang
/// benar-benar dibayar atas menunya, bukan dari harga sebelum potongan
/// yang tidak pernah ditagihkan ke siapa pun.
///
/// ── Service ikut kena PPN ────────────────────────────────────────────
///
/// `ppn = (dasar + service) × ppn%`. Itu arti notasi "++" yang lazim
/// tertulis di menu rumah makan di Indonesia: harga, lalu service, lalu
/// pajak atas keduanya.
///
/// Pernah diubah jadi `dasar × ppn%` — service tidak kena PPN — dan
/// hasilnya lebih kecil daripada hitungan pajak restoran yang lazim.
/// Dikembalikan atas permintaan merchant. Yang hendak mengubahnya lagi
/// perlu tahu bahwa ini mengubah uang yang ditagih ke pelanggan di
/// SETIAP transaksi, dan bahwa label persennya ikut terpengaruh: baris
/// PPN di struk menghitung persennya dari `dasar + service`, jadi
/// kedua tempat itu harus selalu memakai dasar yang sama. Berbeda
/// sedikit saja, struk mencetak tarif yang tidak pernah disetel siapa
/// pun.
///
/// [serviceApplies] is false for Take Away: a service charge pays for
/// table service, so there is nothing to charge for.
///
/// [tarifLayanan] dihitung dari `base` — subtotal harga menu saja, tanpa
/// service dan tanpa PPN. Dihitung dari total akhir, KaataGo ikut
/// menarik biaya atas PPN yang disetor merchant ke negara, dan angkanya
/// berubah hanya karena pesanannya Dine In atau Take Away.
TaxBreakdown calculateCharges({
  required List<TaxableLine> lines,
  required double ppnPercent,
  required double servicePercent,
  required bool serviceApplies,
  TarifLayananAplikasi tarifLayanan = TarifLayananAplikasi.mati,
  int potongan = 0,
  int pembulatan = 0,
}) {
  final base = lines.fold<int>(0, (sum, l) => sum + l.baseTotal);

  // Potongan tidak boleh melebihi subtotalnya sendiri. Tanpa batas ini,
  // diskon rupiah tetap yang lebih besar daripada keranjangnya membuat
  // dasar pungutan jadi negatif — dan PPN minus adalah angka yang tidak
  // ada artinya di mana pun ia muncul.
  final diskon = potongan.clamp(0, base);

  // Potongan dibagi ke tiap baris sebanding besarnya, bukan dipotong
  // dari satu baris.
  //
  // Tiap baris punya pembebasannya sendiri — ada yang bebas PPN, ada
  // yang bebas service. Memotong dari satu baris saja memindahkan
  // potongannya ke baris yang kebetulan pertama, dan pungutan baris
  // lain dihitung dari harga yang tidak jadi dibayar.
  final bagian = <int>[];
  var terbagi = 0;
  for (final line in lines) {
    final n = base == 0 ? 0 : (diskon * line.baseTotal / base).floor();
    bagian.add(n);
    terbagi += n;
  }
  // Sisa pembagian ditaruh di baris TERBESAR, supaya selisih satu-dua
  // rupiah tidak pernah membuat sebuah baris terpotong melebihi
  // harganya sendiri.
  if (bagian.isNotEmpty && terbagi < diskon) {
    var iTerbesar = 0;
    for (var i = 1; i < lines.length; i++) {
      if (lines[i].baseTotal > lines[iTerbesar].baseTotal) iTerbesar = i;
    }
    bagian[iTerbesar] += diskon - terbagi;
  }

  // Dijumlahkan dulu, dibulatkan sekali — bukan dibulatkan per baris
  // lalu dijumlahkan.
  //
  // Faktur pajak menyatakan PPN sebagai tarif dikali TOTAL DPP, sekali
  // saja. Dibulatkan per baris, hasilnya menyimpang dari angka itu
  // begitu tarifnya berdesimal: 10,48% atas dua baris memberi 11.885,
  // sedangkan 113.400 × 10,48% = 11.884. Selisih serupiah yang tidak
  // akan pernah cocok dengan hitungan siapa pun yang mengalikan DPP di
  // nota — dan itulah angka yang dicocokkan saat diperiksa.
  //
  // Pembebasan per baris tetap dihormati: yang dijumlahkan hanya baris
  // yang memang kena. Itu sebabnya penjumlahannya tidak bisa diganti
  // "kalikan saja totalnya".
  var dasarService = 0.0; // baris yang kena service
  var dasarPpn = 0.0; // baris yang kena PPN, beserta service-nya

  for (var i = 0; i < lines.length; i++) {
    final line = lines[i];
    final dasar = (line.baseTotal - bagian[i]).clamp(0, line.baseTotal);

    final kenaService = !line.serviceExempt && serviceApplies;
    // Service-nya dipakai mentah di sini, belum dibulatkan: membulatkan
    // dulu lalu memajakinya adalah pembulatan bertumpuk yang persis
    // hendak dihindari.
    final serviceBaris = kenaService ? dasar * servicePercent / 100 : 0.0;

    if (kenaService) dasarService += dasar;
    // Service IKUT kena PPN — notasi "++". Lihat catatan di atas.
    if (!line.ppnExempt) dasarPpn += dasar + serviceBaris;
  }

  final service = (dasarService * servicePercent / 100).round();
  final ppn = (dasarPpn * ppnPercent / 100).round();

  // Biaya Layanan Aplikasi tetap dihitung dari subtotal SEBELUM
  // potongan: yang menagihkannya KaataGo, dan diskon adalah janji
  // merchant ke pelanggannya, bukan potongan yang ikut ditanggung
  // KaataGo. Diubah hanya kalau kesepakatannya memang begitu.
  final appFee = tarifLayanan.untuk(base);

  // Pembulatan dihitung TERAKHIR, dari total yang sudah lengkap.
  //
  // Dibulatkan per komponen, tiap pembulatan kecil menumpuk dan
  // jumlahnya tidak lagi sama dengan totalnya — dan yang menemukan
  // selisihnya adalah yang mencocokkan setoran kasir di akhir hari.
  final kotor = base - diskon + service + ppn + appFee;
  final rounding = bulatkanKeBawah(kotor, pembulatan);

  return TaxBreakdown(
    base: base,
    service: service,
    ppn: ppn,
    appFee: appFee,
    discount: diskon,
    rounding: rounding,
    total: kotor + rounding,
  );
}

/// Berapa yang harus DIKURANGKAN dari [nilai] supaya ia habis dibagi
/// [kelipatan]. Selalu nol atau negatif.
///
/// ── Kenapa ke bawah, bukan ke terdekat ──────────────────────────────
///
/// Pembulatan ke terdekat kadang MENAIKKAN yang dibayar pelanggan —
/// Rp 68.765 jadi Rp 68.800. Angka itu tidak pernah disetujui siapa
/// pun: pelanggan membayar Rp 35 lebih dari harga menu yang dia lihat,
/// dan kasir tidak punya penjelasan selain "sistemnya begitu".
///
/// Ke bawah selalu menguntungkan pelanggan, jadi ia tidak perlu
/// dijelaskan. Yang ditanggung merchant paling banyak Rp 99 per
/// transaksi, dan itu memang harga dari tidak perlu menyediakan uang
/// receh.
///
/// [kelipatan] 0 atau 1 berarti mati — tidak ada pembulatan.
int bulatkanKeBawah(int nilai, int kelipatan) {
  if (kelipatan <= 1) return 0;
  // Total negatif tidak pernah ada, tapi sisa bagi angka negatif di
  // Dart bertanda sama dengan yang dibagi — dibiarkan, ia akan
  // MENAMBAH totalnya.
  if (nilai <= 0) return 0;
  return -(nilai % kelipatan);
}

/// The price shown on the menu: the original price plus PPN only.
///
/// Service is deliberately left out — it's a per-bill charge that only
/// applies to Dine In, and baking it into the menu would mean the same
/// dish showing two different prices depending on how it's ordered.
int menuPrice(int basePrice,
    {required double ppnPercent, bool ppnExempt = false}) {
  if (ppnExempt || ppnPercent <= 0) return basePrice;
  return (basePrice * (1 + ppnPercent / 100)).round();
}

/// Note shown next to menu prices, or null when there's nothing to say.
String? menuPriceNote(double ppnPercent) => ppnPercent > 0
    ? 'Harga sudah termasuk PPN ${formatPercent(ppnPercent)}'
    : null;

/// Drops a trailing ".0" so 11 prints as "11%" rather than "11.0%".
String formatPercent(double value) {
  final trimmed = value.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '');
  return '$trimmed%';
}

/// Label pungutan beserta persentasenya — "Biaya Service 5%".
///
/// Persentasenya DIHITUNG dari [jumlah] terhadap [dasar], bukan diambil
/// dari setelan resto. Dipakai di tempat yang menampilkan transaksi yang
/// sudah lewat — struk, detail pembayaran tertunda — di mana setelan
/// restonya bisa sudah berubah sejak tagihan itu dibuat. Persen yang
/// tidak cocok dengan angka di sebelahnya lebih buruk daripada tidak ada
/// persen sama sekali.
///
/// Mengembalikan [nama] saja kalau persentasenya tidak bisa dihitung.
String labelPungutan(String nama, int? jumlah, int dasar) {
  if (jumlah == null || jumlah == 0 || dasar <= 0) return nama;
  final persen = jumlah / dasar * 100;
  return '$nama ${formatPercent(persen)}';
}
