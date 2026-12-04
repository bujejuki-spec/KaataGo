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
    if (jejak.contains(tanda)) return _jaringan;
  }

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

  return _umum;
}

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
