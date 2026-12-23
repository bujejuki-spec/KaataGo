import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Mengubah pesanan dari kasir berakhir seperti transaksi kasir biasa.
///
/// ── Kenapa ini diubah ───────────────────────────────────────────────
///
/// Dulu layar checkout berhenti setelah menyimpan. Kasir kembali ke
/// Pending Payment, mencari pesanan yang BARU SAJA diubahnya, menekan
/// "Terima Pembayaran", lalu memilih cara bayar untuk kedua kalinya —
/// padahal ia sudah memilihnya di layar sebelumnya, dan orangnya sudah
/// mengulurkan uang.
void main() {
  final kode = File('lib/screens/checkout_screen.dart').readAsStringSync();

  group('ubah lalu bayar jadi satu langkah', () {
    test('percabangan pesanan diubah memanggil _simpanLaluBayar', () {
      expect(kode, contains('_simpanLaluBayar(context, cart, method, diubah)'));
    });

    test('pembayarannya dicatat ke pesanan yang sudah ada', () {
      expect(kode, contains('settlePayment('));
    });

    // Pesanannya sudah ada di `orders`. Membuat penjualan kedua berarti
    // satu makanan tercatat terjual dua kali, stoknya terpotong dua
    // kali, dan laporannya menyebut omzet yang tidak pernah masuk laci.
    test('TIDAK membuat penjualan baru lewat cart.checkout', () {
      final mulai = kode.indexOf('Future<void> _simpanLaluBayar');
      final selesai = kode.indexOf('Future<void> _handlePayment');
      expect(mulai, greaterThan(-1));
      expect(selesai, greaterThan(mulai));
      expect(kode.substring(mulai, selesai), isNot(contains('cart.checkout')));
    });

    // Terbalik, kasir menghitung kembalian dari angka yang ternyata
    // gagal tersimpan.
    test('simpan dulu, baru minta uangnya', () {
      final mulai = kode.indexOf('Future<void> _simpanLaluBayar');
      final potongan = kode.substring(mulai, mulai + 2500);
      expect(potongan.indexOf('_simpanPerubahan('),
          lessThan(potongan.indexOf('CashPaymentDialog')));
    });

    test('simpan yang gagal menghentikan pembayaran', () {
      expect(kode,
          contains('if (!await _simpanPerubahan(context, cart, method, pesanan)) return;'));
    });

    // Perubahannya memang sudah tersimpan -- itu yang diminta kasir
    // saat menekan simpan. Yang belum terjadi cuma uangnya.
    test('dialog uang yang dibatalkan dikatakan terus terang', () {
      expect(kode,
          contains('Perubahan tersimpan. Pembayarannya belum diterima.'));
    });

    test('struknya dibuka dari pesanan yang tersimpan, bukan keranjang', () {
      expect(kode, contains('CustomerReceiptScreen(order: segar)'));
    });

    test('keranjang dikosongkan sesudah lunas', () {
      final mulai = kode.indexOf('Future<void> _simpanLaluBayar');
      final selesai = kode.indexOf('Future<void> _handlePayment');
      expect(kode.substring(mulai, selesai), contains('cart.clear();'));
    });
  });

  group('penyimpanan memberi tahu hasilnya', () {
    test('_simpanPerubahan mengembalikan bool', () {
      expect(kode, contains('Future<bool> _simpanPerubahan('));
    });

    // Yang menutup layar sekarang alur bayarnya, bukan penyimpanannya:
    // menutup lebih dulu berarti dialog uangnya tidak punya layar
    // untuk muncul di atasnya.
    test('_simpanPerubahan tidak lagi menutup layar sendiri', () {
      final mulai = kode.indexOf('Future<bool> _simpanPerubahan');
      final selesai = kode.indexOf('Future<void> _simpanLaluBayar');
      expect(kode.substring(mulai, selesai), isNot(contains('..pop(true)')));
    });
  });
}
