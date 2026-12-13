import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_app/models/discount.dart';
import 'package:pos_app/models/order_type.dart';
import 'package:pos_app/models/product.dart';
import 'package:pos_app/providers/customer_cart_provider.dart';

/// Dua promo berlaku bersamaan — yang mana yang dipakai.
///
/// Dipakai tetap SATU: menumpuk dua memberi potongan yang tidak pernah
/// direncanakan siapa pun. Tapi yang terbesar belum tentu yang
/// dijanjikan ke pelanggan yang sedang berdiri di depan kasir, jadi
/// daftarnya dibuka dan orangnya yang memilih.
void main() {
  final produk = Product(
    id: 'p1',
    name: 'Barang Test',
    category: 'Umum',
    price: 100000,
  );

  Discount promo(String id, String nama, int persen) => Discount(
        id: id,
        restoId: 'r1',
        name: nama,
        basis: DiscountBasis.products,
        kind: DiscountKind.percent,
        value: persen,
        items: const [DiscountItem(productId: 'p1')],
        minPurchase: 0,
        compare: MinCompare.atLeast,
        active: true,
        createdAt: DateTime(2026, 1, 1),
      );

  CustomerCartProvider keranjang(List<Discount> diskon) {
    final cart = CustomerCartProvider();
    cart.setRates(ppn: 0, service: 0);
    cart.discounts = diskon;
    cart.addLine(produk, quantity: 1);
    return cart;
  }

  test('tanpa memilih, yang terbesar yang dipakai', () {
    final cart = keranjang([promo('a', 'Kecil', 5), promo('b', 'Besar', 20)]);

    expect(cart.discountFor(OrderType.dineIn)?.discount.id, 'b');
    expect(cart.discountFor(OrderType.dineIn)?.amount, 20000);
  });

  test('daftarnya urut terbesar lebih dulu', () {
    final cart = keranjang([
      promo('a', 'Kecil', 5),
      promo('c', 'Sedang', 10),
      promo('b', 'Besar', 20),
    ]);

    expect(
        [for (final d in cart.diskonTersedia(OrderType.dineIn)) d.discount.id],
        ['b', 'c', 'a']);
  });

  test('yang dipilih kasir dipakai, meski bukan yang terbesar', () {
    final cart = keranjang([promo('a', 'Kecil', 5), promo('b', 'Besar', 20)]);
    cart.pilihDiskon('a');

    expect(cart.discountFor(OrderType.dineIn)?.discount.id, 'a');
    expect(cart.discountFor(OrderType.dineIn)?.amount, 5000,
        reason: 'Yang dipotong harus promo yang dipilih, bukan yang lain.');
  });

  test('dipakai TETAP satu, bukan dijumlahkan', () {
    final cart = keranjang([promo('a', 'Kecil', 5), promo('b', 'Besar', 20)]);
    final b = cart.chargesFor(OrderType.dineIn);

    expect(b.discount, 20000, reason: '25.000 berarti keduanya ditumpuk.');
  });

  test('pilihan yang tidak lagi berlaku jatuh kembali ke yang terbesar', () {
    // Keranjang bisa berubah sesudah promonya dipilih. Diam-diam
    // memotong dengan promo yang syaratnya sudah tidak terpenuhi adalah
    // uang resto yang hilang tanpa ada yang memutuskannya.
    final cart = keranjang([promo('a', 'Kecil', 5), promo('b', 'Besar', 20)]);
    cart.pilihDiskon('a');
    cart.discounts = [promo('b', 'Besar', 20)];

    expect(cart.discountFor(OrderType.dineIn)?.discount.id, 'b');
  });

  test('keranjang dikosongkan: pilihannya ikut dilupakan', () {
    // Kalau tidak, pesanan berikutnya mewarisi promo yang dipilih untuk
    // pelanggan sebelumnya — diam, dan baru ketahuan saat tutup buku.
    final cart = keranjang([promo('a', 'Kecil', 5), promo('b', 'Besar', 20)]);
    cart.pilihDiskon('a');
    cart.clear();
    cart.addLine(produk, quantity: 1);

    expect(cart.diskonDipilih, isNull);
    expect(cart.discountFor(OrderType.dineIn)?.discount.id, 'b');
  });

  test('satu promo saja: tidak ada yang perlu dipilih', () {
    final cart = keranjang([promo('a', 'Satu-satunya', 5)]);
    expect(cart.diskonTersedia(OrderType.dineIn).length, 1);
  });

  group('pemilihnya terpasang di kedua layar', () {
    // Dua layar yang menghitung uang dengan cara berbeda adalah dua
    // angka yang suatu saat berselisih di depan orang yang sama —
    // pemesan melihat satu total di HP-nya, kasir melihat yang lain.
    for (final berkas in const [
      'lib/screens/checkout_screen.dart',
      'lib/screens/customer_cart_screen.dart',
    ]) {
      test(berkas, () {
        final isi = File(berkas).readAsStringSync();
        expect(isi, contains('cart.diskonTersedia('));
        expect(isi, contains('pilihan.length > 1'),
            reason: 'Tombol ganti hanya kalau memang ada pilihan lain.');
        expect(isi, contains('groupValue: terpilih'));
      });
    }
  });
}
