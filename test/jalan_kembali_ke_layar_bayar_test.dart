import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Pesanan yang menunggu pembayaran punya jalan kembali ke layar
/// bayarnya.
///
/// Sebelum ini layar bayar — QRIS dinamis, QR merchant, petunjuk bayar
/// di kasir — hanya pernah dibuka dari SATU tempat: pushReplacement
/// tepat sesudah checkout. Ditekan kembali sekali, hilang selamanya.
/// Yang tersisa cuma label "Menunggu Pembayaran", dan label bukan jalan:
/// satu-satunya cara membayar jadi membatalkan lalu memesan ulang.
void main() {
  final tombol =
      File('lib/widgets/tombol_bayar_sekarang.dart').readAsStringSync();
  final status =
      File('lib/screens/customer_order_status_screen.dart').readAsStringSync();
  final riwayat =
      File('lib/screens/customer_history_screen.dart').readAsStringSync();
  final keranjang =
      File('lib/screens/customer_cart_screen.dart').readAsStringSync();

  test('ketiga layar bayar bisa dicapai lagi', () {
    for (final layar in const [
      'CustomerCashPendingScreen',
      'CustomerQrisStatisScreen',
      'CustomerQrisScreen',
    ]) {
      expect(tombol, contains(layar),
          reason: '$layar tidak punya jalan kembali, jadi pelanggan yang '
              'memilih cara bayar itu tetap terkunci.');
    }
  });

  test('cabangnya sama dengan yang di keranjang', () {
    // Kalau keduanya berbeda, pelanggan yang memilih QR merchant kembali
    // ke QRIS dinamis — dan membayar ke tempat yang salah.
    for (final kode in const ["'cash'", "'qris_static'"]) {
      expect(keranjang, contains(kode));
      expect(tombol, contains(kode),
          reason: 'Cara bayar $kode ada di keranjang tapi tidak di tombol '
              'ini, jadi pemiliknya diarahkan ke layar yang salah.');
    }
  });

  test('push, bukan pushReplacement', () {
    expect(tombol, contains('Navigator.of(context).push('));
    // `pushReplacement(` dengan kurungnya: kata itu juga muncul di
    // catatan widget-nya, dan penjaga yang ikut menangkap prosa akan
    // memaksa catatannya dihapus, bukan kodenya diperbaiki.
    expect(tombol.contains('pushReplacement('), isFalse,
        reason: 'Yang dibuka dari daftar pesanan harus bisa ditutup '
            'kembali ke daftarnya.');
  });

  test('hanya untuk pesanan yang benar-benar masih menunggu uangnya', () {
    expect(tombol, contains('OrderPaymentStatus.pending'));
    expect(tombol, contains('!pesanan.dibatalkan'),
        reason: 'Yang hangus dan yang dibatalkan cuma akan melihat QR '
            'yang tidak bisa dipakai.');
  });

  test('ada di KEDUA tempat pelanggan melihat pesanannya', () {
    for (final entry in {
      'Pesanan Saya': status,
      'Riwayat': riwayat,
    }.entries) {
      expect(entry.value, contains('TombolBayarSekarang'),
          reason: 'Tombol yang cuma ada di salah satu layar adalah fitur '
              'yang dianggap tidak ada — ${entry.key} kehilangan jalannya.');
    }
  });

  test('syarat tampilnya tidak diikat ke syarat batal', () {
    // canBeCancelledByCustomer ikut melihat apakah dapur sudah memasak.
    // Pesanan yang sedang dimasak tapi belum dibayar tetap harus bisa
    // dibayar.
    for (final layar in [status, riwayat]) {
      final i = layar.indexOf('TombolBayarSekarang');
      final awal = (i - 400).clamp(0, layar.length);
      expect(layar.substring(awal, i).contains('canBeCancelledByCustomer'),
          isFalse,
          reason: 'Diikat ke syarat batal, pesanan yang sudah mulai '
              'dimasak kehilangan jalan bayarnya.');
    }
  });
}
