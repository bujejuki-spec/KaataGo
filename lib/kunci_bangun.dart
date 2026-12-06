/// Nama tiap nilai yang ditentukan saat membangun, di satu tempat.
///
/// Dibaca tesnya dan dibandingkan dengan `.env.example` dan
/// `tool/dart_define.sh` — kunci baru yang lupa didaftarkan di salah
/// satunya akan ketahuan di tes, bukan di halaman yang gagal masuk atau
/// di stiker QR yang sudah tercetak.
///
/// Semua nilainya PUBLIK: ketiganya ikut ke bundel yang dilayani
/// pengunjung, dan yang keempat memang dicetak ke stiker. Rahasia tidak
/// boleh ikut ke sini — lihat catatan di `supabase_config.dart`.
const kKunciBangun = <String>[
  'SUPABASE_URL',
  'SUPABASE_PUBLISHABLE_KEY',
  'GOOGLE_WEB_CLIENT_ID',
  'WEB_BASE_URL',
];
