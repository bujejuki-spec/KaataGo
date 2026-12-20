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

// ─────────────────────────────────────────────────────────────────────
// Master dari basis data
// ─────────────────────────────────────────────────────────────────────

/// Daftar dan kode yang SEDANG dipakai.
///
/// TIDAK ADA daftar bawaan di kode. Satu-satunya sumbernya master di
/// tabel `bank_codes`, diurus dari KaataGo Admin — ditambah, dihapus,
/// atau ditarik ulang lewat Get Latest. Lihat
/// `lib/db/bank_repository.dart`.
///
/// Sebelum master pernah terbaca sekali pun, daftarnya KOSONG, dan
/// layar rekening mengatakannya terang-terangan alih-alih menampilkan
/// droplist kosong tanpa penjelasan. Yang menjaga pemilik tetap bisa
/// memilih bank saat luring bukan daftar tandingan di kode, melainkan
/// salinan master yang tersimpan di perangkat sejak pembacaan terakhir
/// yang berhasil.
List<String> _bankAktif = const [];
Map<String, String> _kodeAktif = const {};

/// Memasang master yang baru terbaca.
///
/// Kosong berarti kosong: master yang memang dikosongkan — dihapus
/// semua sebelum Get Latest — tercermin apa adanya. Yang TIDAK boleh
/// sampai ke sini adalah pembacaan yang GAGAL; penanganannya ada di
/// `BankRepository`, yang tidak memanggil fungsi ini saat gagal.
void pasangMasterBank(Map<String, String?> namaKeSandi) {
  _bankAktif = namaKeSandi.keys.toList();
  _kodeAktif = {
    for (final e in namaKeSandi.entries)
      if (e.value != null && e.value!.isNotEmpty) e.key: e.value!,
  };
}

/// Mengosongkan master yang terpasang. Dipakai tes.
void kembalikanMasterBawaan() {
  _bankAktif = const [];
  _kodeAktif = const {};
}

/// Seluruh bank yang bisa dipilih saat ini.
List<String> get daftarBank => _bankAktif;

/// Sandi bank [nama], atau null kalau masternya tidak mencatatnya.
String? kodeBank(String? nama) {
  final n = nama?.trim() ?? '';
  if (n.isEmpty) return null;
  for (final e in _kodeAktif.entries) {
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
  if (nilai.isEmpty) return daftarBank;
  final adaSama =
      daftarBank.any((b) => b.toLowerCase() == nilai.toLowerCase());
  return adaSama ? daftarBank : [nilai, ...daftarBank];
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
