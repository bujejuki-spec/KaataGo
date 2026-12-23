import 'package:flutter/foundation.dart';

/// Mengubah sebuah galat jadi satu kalimat yang boleh dibaca orang.
///
/// ── Kenapa berkas ini ada ────────────────────────────────────────────
///
/// Layar Waiters pernah menampilkan ini, di tengah layar, kepada
/// pegawai warung:
///
///     Gagal memuat pesanan.
///     RealtimeSubscribeException(status: channelError, details:
///     Exception: Unable to subscribe to changes with given parameters.
///     ... [event: *, schema: public, table: orders, filters:
///     [{"resto_id", "eq", "f0ba76a8-28cd-404d-b714-43713205c81b", ...
///
/// Tiga hal bocor sekaligus: nama skema dan tabel kami, bentuk filter
/// yang dipakai, dan UUID merchant itu sendiri. Yang membacanya bukan
/// cuma pegawai yang kebingungan — layar pelanggan memakai jalur galat
/// yang sama, jadi siapa pun yang memindai QR di meja bisa melihatnya
/// dengan menunggu jaringannya jelek sebentar.
///
/// Pesan galat mentah adalah PETA. Ia memberi tahu orang di luar sana
/// tabel apa yang ada, kolom apa yang dipakai menyaring, dan nilai apa
/// yang dicocokkan — tiga hal yang justru harus ditebak kalau mau
/// mencoba menembusnya.
///
/// ── Yang dilakukannya ────────────────────────────────────────────────
///
/// Galat aslinya TETAP ditulis lengkap ke log pengembang lewat
/// [debugPrint]. Yang dibatasi apa yang sampai ke layar, bukan apa yang
/// bisa kita periksa. Kalimat yang dikembalikan dipilih dari daftar
/// tetap di bawah; tidak ada satu pun cabang yang mengembalikan isi
/// galatnya.
///
/// Kalimatnya menyebut APA YANG BISA DILAKUKAN orangnya. "Terjadi
/// kesalahan" tanpa langkah berikutnya membuat orang menekan tombol
/// yang sama berulang-ulang, lalu menyimpulkan aplikasinya rusak.
String pesanGalat(Object? galat) {
  if (galat == null) return _umum;

  // Lengkap, untuk kita. Tidak pernah untuk layar.
  debugPrint('[Galat] ${galat.runtimeType}: $galat');

  final jejak = '${galat.runtimeType} $galat'.toLowerCase();

  // Jaringan. Paling sering, dan satu-satunya yang benar-benar bisa
  // diperbaiki sendiri oleh yang membacanya.
  if (galatJaringan(galat)) return _jaringan;

  // Langganan realtime putus. Datanya sendiri biasanya masih bisa
  // dibaca; yang hilang cuma pembaruan otomatisnya.
  for (final tanda in const [
    'realtimesubscribeexception',
    'channelerror',
    'unable to subscribe',
  ]) {
    if (jejak.contains(tanda)) return _realtime;
  }

  // Izin ditolak database. Bukan gangguan — akunnya memang tidak boleh.
  for (final tanda in const [
    'row-level security',
    'permission denied',
    'violates row-level',
    '42501',
    'jwt expired',
    'invalid jwt',
  ]) {
    if (jejak.contains(tanda)) return _izin;
  }

  // Tidak cocok satu pun. Pesannya tetap kalimat yang sama, tapi
  // kalau galatnya membawa kode baku, kodenya ikut.
  //
  // ── Kenapa kode, padahal berkas ini soal menyembunyikan ──────────
  //
  // Nama produk kosong bisa disimpan dan checkout pelanggan gagal
  // dengan kalimat ini. Keduanya dilaporkan lewat foto layar, dan foto
  // layar kalimat ini tidak mengandung apa pun — ia justru pesan yang
  // artinya "tidak satu pun dugaan kami cocok". Tanpa perangkat yang
  // tersambung ke logcat, jejaknya berhenti di situ.
  //
  // Kode SQLSTATE menunjuk GOLONGANNYA tanpa menyebutkan isinya:
  // 23514 batasan check, 23502 kolom wajib, 23503 kunci asing, 23505
  // tabrakan nilai unik. Tidak ada nama tabel, nama kolom, maupun
  // nilai di dalam lima aksara itu.
  //
  // Bentuknya disaring ketat, bukan diambil apa adanya. Yang diterima
  // hanya lima angka SQLSTATE atau PGRST tiga angka; apa pun selain
  // itu dibuang. Mengambil "apa yang ada sesudah code:" akan
  // mengembalikan berkas ini ke keadaan yang membuatnya ditulis —
  // karena galat yang isinya diatur orang lain bisa menaruh apa saja
  // di sana.
  final kode = _kodeBaku('$galat');
  return kode.isEmpty ? _umum : '$_umum ($kode)';
}

/// Kode baku di dalam sebuah galat, atau teks kosong.
///
/// Sengaja TIDAK mengembalikan apa pun yang bentuknya tidak dikenali.
String _kodeBaku(String galat) {
  // Penutupnya WAJIB. Tanpa itu, `code: 1234567890` menyerahkan lima
  // angka pertamanya sebagai SQLSTATE yang tidak pernah ada.
  final m = RegExp(r'\bcode:\s*"?([0-9]{5}|PGRST[0-9]{3})"?(?![0-9A-Za-z_])')
      .firstMatch(galat);
  return m?.group(1) ?? '';
}

/// Benarkah [pesan] salah satu kalimat yang boleh muncul di layar —
/// termasuk kalimat umum yang membawa kode baku.
///
/// Dipakai `test/galat_tidak_bocor_test.dart`. Ada di sini, bukan di
/// tesnya, supaya aturan "apa yang boleh keluar" cuma ditulis sekali.
bool pesanGalatSah(String pesan) =>
    kSemuaPesanGalat.contains(pesan) ||
    RegExp('^${RegExp.escape(_umum)} \\((?:[0-9]{5}|PGRST[0-9]{3})\\)\$')
        .hasMatch(pesan);

const _jaringan = 'Sambungan internet sedang bermasalah. '
    'Periksa jaringannya, lalu coba lagi.';

const _realtime = 'Pembaruan otomatis sedang terputus. '
    'Tarik layar ke bawah untuk memuat ulang.';

const _izin = 'Akun ini tidak punya akses ke data tersebut. '
    'Hubungi pemilik merchant kalau seharusnya punya.';

const _umum = 'Terjadi gangguan sesaat. Coba lagi sebentar lagi.';

/// Daftar lengkap kalimat yang boleh muncul di layar.
///
/// Dipakai `test/galat_tidak_bocor_test.dart` untuk memastikan tidak ada
/// cabang baru yang diam-diam mengembalikan isi galatnya.
const kSemuaPesanGalat = [_jaringan, _realtime, _izin, _umum];

/// Kalimat yang memang DITULIS untuk dibaca orangnya, kalau ada.
///
/// Mengembalikan pesan `raise exception` dari SQL kita sendiri —
/// SQLSTATE `P0001`, yang hanya lahir dari `raise exception` di fungsi
/// buatan kita, tidak pernah dari Postgres sendiri. Selain itu: null,
/// dan pemanggilnya jatuh ke [pesanGalat] seperti biasa.
///
/// ── Kenapa pengecualian ini ada ─────────────────────────────────────
///
/// `ubah_pesanan_tertunda` menolak dengan "Pesanan ini sudah cancelled.
/// Isinya tidak bisa diubah lagi." `ambil_stok` menyebut nama menunya.
/// `batalkan_pesanan_lewat_tenggang` menjelaskan kalau kasir lain
/// menerima pembayarannya sedetik lebih dulu. Ketiganya kalimat
/// Indonesia yang ditulis untuk kasir, dan dua layar bahkan menulis
/// komentar bahwa kalimat itulah yang perlu dibaca — lalu memanggil
/// [pesanGalat], yang membuangnya.
///
/// Yang terbaca kasir jadi "Terjadi gangguan sesaat. Coba lagi
/// sebentar lagi." Ia mencoba lagi, ditolak persis sama, dan tidak
/// pernah tahu bahwa pesanannya sudah dibatalkan.
///
/// Ini TIDAK melonggarkan penyaringan. P0001 tidak pernah memuat nama
/// tabel, nama kolom, atau nilai yang tidak kita tulis sendiri —
/// berbeda dari 42501, 23505, atau galat realtime, yang kalimatnya
/// dikarang Postgres dan memuat peta skema.
String? pesanAturan(Object? galat) {
  if (galat == null) return null;
  final jejak = '$galat';
  if (!jejak.contains('P0001')) return null;

  final cocok =
      RegExp(r'message:\s*(.+?),\s*code:\s*"?P0001', dotAll: true)
          .firstMatch(jejak);
  final pesan = cocok?.group(1)?.trim();
  if (pesan == null || pesan.isEmpty) return null;

  // Kalimat kita selalu diakhiri titik dan tidak pernah memuat tanda
  // kurung pembuka khas jejak galat. Yang bentuknya tidak kita kenali
  // dibuang, dan pemanggilnya jatuh ke kalimat umum.
  if (pesan.contains('(') || pesan.length > 200) return null;
  return pesan;
}

/// Benarkah [galat] penolakan karena nilai yang harus unik sudah dipakai.
///
/// ── Kenapa fungsi ini ada, dan kenapa ia menerima galat ASLINYA ──────
///
/// Dua layar pernah menulis begini:
///
///     pesanGalat(e).contains('level_groups_resto_id_name_key')
///
/// Cabang itu TIDAK PERNAH sekali pun benar. [pesanGalat] justru
/// dibuat untuk membuang isi galatnya — yang dikembalikannya hanya
/// kalimat dari daftar tetap, paling banter ditambah kode lima angka.
/// Nama indeks tidak mungkin selamat melewatinya.
///
/// Akibatnya pelanggan merchant melihat "Terjadi gangguan sesaat.
/// Coba lagi sebentar lagi. (23505)" saat yang sebenarnya terjadi
/// adalah namanya sudah dipakai. Kalimat itu menyuruh mencoba lagi,
/// dan mencoba lagi akan gagal persis sama — selamanya.
///
/// Jadi fungsi ini membaca galat ASLINYA, sebelum disaring. Pemisahan
/// tugasnya tetap: yang memutuskan kalimat apa yang pantas muncul
/// adalah layarnya, dan yang mengarang kalimat untuk galat yang tidak
/// dikenali tetap [pesanGalat].
///
/// [indeks] boleh disebut kalau layarnya mau memastikan tabrakan yang
/// SPESIFIK; tanpa itu, kode 23505 saja sudah cukup di layar yang cuma
/// punya satu aturan unik.
bool galatNilaiKembar(Object? galat, {String? indeks}) {
  if (galat == null) return false;
  final jejak = '$galat'.toLowerCase();
  if (indeks != null && jejak.contains(indeks.toLowerCase())) return true;
  return jejak.contains('23505') || jejak.contains('duplicate key value');
}

/// Benarkah [galat] soal sambungan, bukan penolakan dari server.
///
/// Bedanya menentukan apa yang pantas dilakukan terhadapnya, dan dua
/// hal yang sering tertukar:
///
///   Tidak sampai   — tidak ada sinyal. Mencobanya lagi nanti masuk
///                    akal; memberitahukannya sekarang tidak, karena
///                    yang membacanya sudah tahu sinyalnya mati.
///
///   Sampai, lalu DITOLAK — RLS, kolom wajib, batasan. Mencobanya lagi
///                    seribu kali akan ditolak seribu kali. Yang perlu
///                    adalah memberitahukannya, sekarang.
///
/// Sate Marwadi golongan kedua, dan sinyalnya penuh.
bool galatJaringan(Object? galat) {
  if (galat == null) return false;
  final jejak = '${galat.runtimeType} $galat'.toLowerCase();
  for (final tanda in const [
    'socketexception',
    'failed host lookup',
    'clientexception',
    'connection closed',
    'connection refused',
    'connection reset',
    'network is unreachable',
    'software caused connection abort',
    'handshakeexception',
    'timeoutexception',
    'timed out',
  ]) {
    if (jejak.contains(tanda)) return true;
  }
  return false;
}
