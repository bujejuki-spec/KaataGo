/// Alamat proyek Supabase dan kunci publiknya.
///
/// ── Kenapa dari lingkungan, bukan ditulis di sini ───────────────────
///
/// Pernah terjadi: konsol web tayang berbulan-bulan menunjuk proyek
/// Supabase yang sudah ditinggalkan, karena nilainya tertulis di berkas
/// ini dan tidak ada yang sadar berkas inilah yang menentukannya.
/// Pindah proyek berarti menyunting kode, membangun ulang, dan berharap
/// tidak ada salinan lain yang ketinggalan.
///
/// Sekarang nilainya datang dari `--dart-define` saat dibangun. Di
/// mesin lokal isinya dari berkas `.env` (lihat `.env.example`); di
/// Vercel dan GitHub Actions dari variabel lingkungan proyeknya.
///
/// ── Nilai bawaannya sengaja ada ─────────────────────────────────────
///
/// `flutter run` dan `flutter build apk` tanpa define apa pun harus
/// tetap jalan — kalau tidak, satu orang yang lupa menyetel lingkungan
/// menghasilkan APK yang tidak bisa masuk sama sekali, dan galatnya
/// baru terlihat sesudah dipasang.
///
/// ── Ini BUKAN tempat menyimpan rahasia ──────────────────────────────
///
/// Ketiga nilai di bawah publik, dan memang harus publik: publishable
/// key dirancang untuk ikut ke klien — yang menjaga datanya kebijakan
/// RLS di basis data, bukan kerahasiaan kunci ini — dan Client ID
/// Google terbaca siapa pun yang membuka halaman masuk.
///
/// Siapa pun bisa membacanya dari bundel JS yang dilayani. Memindahkan
/// nilainya ke `.env` TIDAK menyembunyikannya; yang berubah cuma
/// gampangnya menggantinya. Service role key, Client Secret, dan kunci
/// Xendit tidak boleh ikut ke sini dengan cara apa pun.
class SupabaseConfig {
  static const url = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: 'https://rqxuwcylaackdoojjycv.supabase.co',
  );

  static const anonKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
    defaultValue: 'sb_publishable_bXrCthpp93tyt8C0rGOFKA_5oKENCvQ',
  );

  /// Client ID Google untuk web — dipakai sebagai `serverClientId`
  /// GoogleSignIn supaya audience token-nya cocok dengan yang
  /// diverifikasi Supabase.
  static const googleWebClientId = String.fromEnvironment(
    'GOOGLE_WEB_CLIENT_ID',
    defaultValue:
        '1015088896093-5k1bi18rhsifjd67bduvu58hhd9s7sv3.apps.googleusercontent.com',
  );

  /// Nama tiap kunci, satu tempat. Dibaca skrip pembangun dan tesnya —
  /// kunci baru yang lupa didaftarkan di sini akan ketahuan di tes,
  /// bukan di halaman yang gagal masuk.
  static const kunci = <String>[
    'SUPABASE_URL',
    'SUPABASE_ANON_KEY',
    'GOOGLE_WEB_CLIENT_ID',
  ];
}
