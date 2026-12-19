/// Bank dan dompet digital yang bisa dipilih merchant.
///
/// Dipilih dari daftar, bukan diketik. Alasannya bukan kerapian:
/// keunikan rekening di basis data ditentukan pasangan
/// `lower(bank_name)` dan nomor rekeningnya. Selama nama banknya
/// diketik tangan, "BCA", "Bank BCA", dan "bca " adalah tiga bank yang
/// berbeda bagi Postgres — dan rekening yang sama berakhir sebagai tiga
/// baris, masing-masing dengan mutasi yang tertaut sebagian.
///
/// Kekeliruan seperti itu tidak pernah muncul sebagai galat. Yang muncul
/// cuma rekonsiliasi yang tidak pernah cocok, dan tidak ada yang tahu
/// kenapa.
library;

/// Nama resmi singkat, ditulis seperti yang dikenal orang di lapangan.
///
/// Bukan nama hukumnya — "PT Bank Central Asia Tbk" tidak membantu kasir
/// yang sedang mencari BCA di daftar.
const kDaftarBank = <String>[
  // Urut A–Z, dan hanya BANK.
  //
  // Dulu bank besar ditaruh di atas supaya yang mencari BCA tidak
  // menggulir melewati belasan bank daerah. Kotak cari membuat susunan
  // itu tidak perlu lagi — mengetik tiga huruf lebih cepat daripada
  // menggulir, berapa pun urutannya.
  //
  // GoPay, OVO, DANA, ShopeePay dan LinkAja dibuang: ini daftar bank,
  // dan e-wallet di dalamnya membuat orang mengira transfer ke sana
  // sudah dilayani.
  //
  // Tiga entri dibetulkan menurut daftar peserta SKNBI Bank Indonesia:
  // BTPN sudah menjadi Bank SMBC Indonesia, Riau Kepri sudah menjadi
  // Riau Kepri Syariah, dan Commonwealth dibuang karena sudah dilebur
  // ke OCBC dan tidak lagi terdaftar sebagai peserta.
  'Allo Bank',
  'Artha Graha',
  'Bali',
  'BCA',
  'BJB',
  'Blu BCA Digital',
  'BNI',
  'BRI',
  'BSI',
  'BTN',
  'Bukopin',
  'CIMB Niaga',
  'Citibank Indonesia',
  'Danamon',
  'DBS Indonesia',
  'DKI',
  'HSBC Indonesia',
  'Jago',
  'Jateng',
  'Jatim',
  'Kalbar',
  'Kalsel',
  'Kaltimtara',
  'Krom',
  'Mandiri',
  'Maybank',
  'Mega',
  'Muamalat',
  'Nagari',
  'Neo Commerce',
  'NTB Syariah',
  'OCBC',
  'Panin',
  'Papua',
  'Permata',
  'Riau Kepri Syariah',
  'Seabank',
  'Sinarmas',
  'SMBC',
  'Standard Chartered',
  'Sulselbar',
  'Sumsel Babel',
  'Sumut',
  'Superbank',
  'UOB Indonesia',
];

/// Kode transfer tiga digit, untuk bank yang kodenya terverifikasi.
///
/// SUMBERNYA BUKAN BI, dan itu disengaja: daftar peserta BI-FAST dan
/// SKNBI yang diterbitkan Bank Indonesia memuat kode BIC/SWIFT
/// (`BMRIIDJA`), bukan sandi tiga digit yang dipakai orang saat
/// transfer. Kodenya diambil dari daftar Jaringan PRIMA, jaringan
/// switching-nya sendiri, dan tiga bank digital (Jago, Seabank,
/// Superbank) dari sumber yang saling menguatkan.
///
/// Yang tidak ada di sini SENGAJA kosong — Citibank Indonesia, Kalsel
/// dan NTB Syariah tidak ketemu di sumber mana pun yang bisa
/// dipertanggungjawabkan. Kode bank yang dikarang mengirim uang ke
/// tempat yang salah, dan itu kesalahan yang tidak bisa ditarik
/// kembali. Lebih baik kosong daripada salah.
const kKodeBank = <String, String>{
  'Allo Bank': '567',
  'Artha Graha': '037',
  'Bali': '129',
  'BCA': '014',
  'BJB': '110',
  'Blu BCA Digital': '501',
  'BNI': '009',
  'BRI': '002',
  'BSI': '451',
  'BTN': '200',
  'Bukopin': '441',
  'CIMB Niaga': '022',
  'Danamon': '011',
  'DBS Indonesia': '046',
  'DKI': '111',
  'HSBC Indonesia': '087',
  'Jago': '542',
  'Jateng': '113',
  'Jatim': '114',
  'Kalbar': '123',
  'Kaltimtara': '124',
  'Krom': '459',
  'Mandiri': '008',
  'Maybank': '016',
  'Mega': '426',
  'Muamalat': '147',
  'Nagari': '118',
  'Neo Commerce': '490',
  'OCBC': '028',
  'Panin': '019',
  'Papua': '132',
  'Permata': '013',
  'Riau Kepri Syariah': '119',
  'Seabank': '535',
  'Sinarmas': '153',
  'SMBC': '213',
  'Standard Chartered': '050',
  'Sulselbar': '126',
  'Sumsel Babel': '120',
  'Sumut': '117',
  'Superbank': '562',
  'UOB Indonesia': '023',
};

/// Kode bank [nama], atau null kalau kodenya belum terverifikasi.
String? kodeBank(String? nama) {
  final n = nama?.trim() ?? '';
  if (n.isEmpty) return null;
  for (final e in kKodeBank.entries) {
    if (e.key.toLowerCase() == n.toLowerCase()) return e.value;
  }
  return null;
}

/// Daftar pilihan untuk sebuah nilai yang sudah tersimpan.
///
/// Data lama diketik tangan sebelum daftar ini ada, jadi isinya belum
/// tentu ada di sini. Yang tidak ada disisipkan apa adanya supaya
/// menyunting rekening lama tidak diam-diam mengganti banknya jadi yang
/// pertama di daftar — kekeliruan yang tidak terlihat sampai uangnya
/// dikirim ke tempat yang salah.
List<String> daftarBankUntuk(String? tersimpan) {
  final nilai = tersimpan?.trim() ?? '';
  if (nilai.isEmpty) return kDaftarBank;
  final adaSama =
      kDaftarBank.any((b) => b.toLowerCase() == nilai.toLowerCase());
  return adaSama ? kDaftarBank : [nilai, ...kDaftarBank];
}

/// Nilai yang cocok di daftar, mengabaikan besar-kecil hurufnya.
///
/// Dipakai supaya "bca" yang tersimpan dari data lama tetap terpilih
/// sebagai "BCA", bukan tampil sebagai pilihan kedua yang mirip.
String? bankTerpilih(String? tersimpan, List<String> pilihan) {
  final nilai = tersimpan?.trim() ?? '';
  if (nilai.isEmpty) return null;
  for (final b in pilihan) {
    if (b.toLowerCase() == nilai.toLowerCase()) return b;
  }
  return null;
}
