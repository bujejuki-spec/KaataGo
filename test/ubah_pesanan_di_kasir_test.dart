import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_app/models/customer_order.dart';

/// Mengubah pesanan tertunda lewat layar kasir.
///
/// Dua hal yang bisa salah di sini, dan keduanya soal uang:
///
/// 1. Checkout kasir membuat PENJUALAN BARU. Dipakai apa adanya untuk
///    mengubah pesanan, hasilnya pesanan kedua sementara yang lama
///    tetap menunggu dibayar.
/// 2. Harga satu baris dihitung dari produk + level + topping, bukan
///    disimpan apa adanya. Pesanan lama cuma menyimpan ringkasan
///    pilihannya sebagai kalimat; dimuat apa adanya, harga toppingnya
///    hilang dan kasir menagih kurang.
void main() {
  group('pilihan disimpan utuh, bukan cuma kalimatnya', () {
    test('level dan topping ikut tersimpan dan terbaca ulang', () {
      final asli = CustomerOrderItem(
        productId: 'p1',
        productName: 'Kopi Aren',
        price: 25000,
        quantity: 2,
        notes: 'Level Pedas: Pedas · Extra Shot',
        selectedLevels: {'Level Pedas': 'Pedas'},
        selectedToppings: ['Extra Shot'],
      );

      final ulang = CustomerOrderItem.fromMap(asli.toMap());

      expect(ulang.selectedLevels, {'Level Pedas': 'Pedas'});
      expect(ulang.selectedToppings, ['Extra Shot']);
      expect(ulang.bisaDimuatUlang, isTrue);
    });

    test('pesanan lama — ada catatan tapi tanpa pilihan — ditolak', () {
      // Inilah bentuk yang berbahaya: kalimatnya menyebutkan sesuatu,
      // tapi tidak ada data untuk memulihkannya.
      final lama = CustomerOrderItem(
        productId: 'p1',
        productName: 'Kopi Aren',
        price: 28000,
        quantity: 1,
        notes: 'Extra Shot',
      );
      expect(lama.bisaDimuatUlang, isFalse,
          reason: 'dimuat apa adanya, harga toppingnya hilang diam-diam');
    });

    test('baris polos tanpa catatan selalu aman', () {
      final polos = CustomerOrderItem(
        productId: 'p1',
        productName: 'Kopi Aren',
        price: 20000,
        quantity: 1,
      );
      expect(polos.bisaDimuatUlang, isTrue,
          reason: 'tidak ada yang perlu dipulihkan');
    });

    test('catatan kosong dianggap tidak ada', () {
      expect(
        CustomerOrderItem(
          productId: 'p1',
          productName: 'A',
          price: 1,
          quantity: 1,
          notes: '   ',
        ).bisaDimuatUlang,
        isTrue,
      );
    });
  });

  group('mode ubah tidak melahirkan penjualan kedua', () {
    final checkout = File('lib/screens/checkout_screen.dart').readAsStringSync();
    final kasir = File('lib/screens/pos_home_screen.dart').readAsStringSync();
    final pending =
        File('lib/screens/pending_payment_screen.dart').readAsStringSync();
    final cart = File('lib/providers/cart_provider.dart').readAsStringSync();

    test('checkout bercabang SEBELUM pembayaran dijalankan', () {
      // Cabangnya harus mendahului seluruh alur bayar. Ditaruh
      // belakangan, uangnya terlanjur diproses.
      final i = checkout.indexOf('final diubah = widget.pesananDiubah;');
      final j = checkout.indexOf('final tx = await cart.checkout(');
      expect(i, greaterThan(0), reason: 'mode ubah harus ada');
      expect(j, greaterThan(0));
      expect(i, lessThan(j),
          reason: 'cabang ubah harus mendahului pembuatan penjualan');
    });

    test('mode ubah memanggil ubahPesananTertunda, bukan checkout', () {
      expect(checkout, contains('ubahPesananTertunda('));

      // Sejak 3.29.4, menyimpan perubahan dilanjutkan menerima
      // pembayarannya di layar yang sama -- lihat
      // ubah_lalu_bayar_sekaligus_test.dart. Yang dijaga di sini tidak
      // berubah: SELURUH jalur ubah, menyimpan maupun melunasi, tidak
      // boleh membuat penjualan baru. Pesanannya sudah ada di `orders`,
      // dan yang kedua berarti satu makanan tercatat terjual dua kali.
      final i = checkout.indexOf('Future<bool> _simpanPerubahan(');
      final j = checkout.indexOf('Future<void> _handlePayment(');
      expect(i, greaterThan(0), reason: 'penyimpanannya harus ada');
      expect(j, greaterThan(i));
      final potongan = checkout.substring(i, j);
      expect(potongan.contains('cart.checkout('), isFalse,
          reason: 'jalur ubah tidak boleh membuat penjualan');
    });

    test('layar kasir meneruskan pesanan yang sedang diubah', () {
      expect(kasir, contains('final CustomerOrder? pesananDiubah;'));
      expect(kasir, contains('pesananDiubah: widget.pesananDiubah'));
      expect(kasir, contains("'Simpan Perubahan'"),
          reason: 'tombolnya tidak boleh tetap berbunyi "Bayar"');
    });

    test('keranjang dikosongkan apa pun hasilnya', () {
      // Kasir yang mundur tanpa menyimpan tidak boleh meninggalkan isi
      // pesanan orang lain di keranjang.
      final i = pending.indexOf('builder: (_) => PosHomeScreen(');
      final j = pending.indexOf('if (berubah == true && mounted)', i);
      expect(pending.substring(i, j), contains('cart.clear();'));
    });

    test('pemuat keranjang menolak, bukan memuat sebagian', () {
      final i = cart.indexOf('List<String> muatDariPesanan(');
      final j = cart.indexOf('void clear() {', i);
      final potongan = cart.substring(i, j);
      expect(potongan, contains('if (gagal.isNotEmpty) return gagal;'));
      expect(potongan.indexOf('if (gagal.isNotEmpty) return gagal;'),
          lessThan(potongan.indexOf('_items.clear();')),
          reason: 'penolakannya harus sebelum keranjang lama dibuang');
    });
  });
}
