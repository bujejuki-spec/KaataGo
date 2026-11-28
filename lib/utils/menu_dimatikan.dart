/// Menu merchant yang sedang dimatikan sementara.
///
/// ── Kenapa satu daftar, bukan entrinya dihapus ───────────────────────
///
/// Empat menu ini tersebar di enam berkas — empat hub peran, konsol
/// web, dan sidebar cangkang. Menghapus enam belas entri lalu
/// memasangnya kembali nanti berarti enam belas kesempatan salah, dua
/// kali, untuk sesuatu yang memang disebut "sementara".
///
/// Dimatikan di sini, menghidupkannya kembali cukup membuang satu baris
/// — dan layar, query, serta tabelnya tidak disentuh sama sekali.
///
/// ── Apa yang TIDAK dimatikan ─────────────────────────────────────────
///
/// Tidak satu pun objek basis data dibuang. "Sementara" berarti bisa
/// dikembalikan, dan tabel yang di-drop membawa serta isinya — riwayat
/// setoran, pengeluaran petty cash, jurnalnya. Yang dimatikan jalan
/// masuknya: tanpa menu, tidak ada layar yang terbuka, jadi tidak ada
/// query yang berjalan.
///
/// Pembukuan KaataGo sendiri tidak ikut: namanya kebetulan sama
/// ("Saldo & Pengeluaran") tapi uangnya milik platform, bukan merchant
/// — lihat kPlatformRestoId. Karena itu penyaringan ini hanya dipasang
/// di jalur merchant.
const menuMerchantDimatikan = <String>{
  'Saldo & Pengeluaran',
  'Saldo Perusahaan',
  'Setor Saldo Cash',
  'Terima Cash Pickup',
};

/// Menu ini sedang boleh muncul untuk merchant.
bool menuMerchantAktif(String judul) => !menuMerchantDimatikan.contains(judul);
