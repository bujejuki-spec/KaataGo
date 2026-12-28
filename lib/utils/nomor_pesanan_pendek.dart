/// Nomor pesanan pendek yang disebutkan orang ke orang.
///
/// ── Kenapa ini ada di satu tempat ────────────────────────────────────
///
/// Aturannya pernah ditulis ulang di lima tempat, dan salah satunya
/// memakai angka yang berbeda: layar "bayar di kasir" menampilkan
/// DELAPAN aksara, sementara pemberitahuan, layar dapur, layar status,
/// dan email struk memakai ENAM.
///
/// Layar itu menyuruh pelanggannya menyebutkan nomor pesanan ke kasir —
/// jadi pelanggan menyebut AFEADA7F sementara kasirnya mencari AFEADA.
/// Dua orang membaca pesanan yang sama dengan dua nomor berbeda, saat
/// keduanya sedang berdiri berhadapan.
///
/// DELAPAN yang dipakai, karena itu yang sudah ditulis basis data:
/// seluruh jurnal, setoran, dan pemberitahuan sisi server memakai
/// `upper(substr(id::text, 1, 8))`. Aplikasi yang memakai enam justru
/// memotong dua aksara dari nomor yang sama.
const int panjangNomorPendek = 8;

String nomorPesananPendek(String id) => id.length >= panjangNomorPendek
    ? id.substring(0, panjangNomorPendek).toUpperCase()
    : id.toUpperCase();
