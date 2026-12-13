import 'package:flutter_test/flutter_test.dart';
import 'package:pos_app/models/discount.dart';
import 'package:pos_app/models/order_type.dart';
import 'package:pos_app/models/product.dart';
import 'package:pos_app/providers/customer_cart_provider.dart';

/// Diskon persen yang memotong lebih besar daripada seharusnya.
///
/// ── Yang dilaporkan ──────────────────────────────────────────────────
///
/// Diskon 10% atas barang seharga 100.000 memotong 11.000, bukan 10.000.
/// Sebelas ribu itu 10% dari 110.000 — harga yang sudah ditambah PPN.
///
/// ── Kenapa baru sekarang ─────────────────────────────────────────────
///
/// Dulu potongannya dikurangkan dari total yang SUDAH ber-PPN, jadi
/// dasar yang ber-PPN pun sejalan. Sejak urutannya diubah — potongan
/// memotong subtotal lebih dulu, baru service dan PPN dihitung dari
/// sisanya — dasar itu jadi salah: potongannya ikut memotong pajak yang
/// belum ada, lalu pajaknya dihitung lagi atas sisa yang sudah
/// terlanjur susut.
///
/// Ambangnya (`total:`) ikut diubah jadi subtotal saat itu, tapi dasar
/// potongannya (`subtotalOf:`) tidak. Jadi satu fungsi memakai dua dasar
/// berbeda di dua cabangnya.
///
/// ── Kenapa lolos tes yang ada ────────────────────────────────────────
///
/// discount_test memanggil `bestDiscountFor` dengan `subtotalOf` buatan
/// sendiri, jadi ia tidak pernah menyentuh `_dasarDiskon` milik
/// provider — tempat cacatnya berada. Tes ini lewat provider.
void main() {
  Product barang({int harga = 100000, List<Topping> topping = const []}) =>
      Product(
        id: 'p1',
        name: 'Barang Test',
        category: 'Umum',
        price: harga,
        toppings: topping,
        maxToppings: topping.length,
      );

  Discount golaa({
    int persen = 10,
    List<DiscountItem> items = const [DiscountItem(productId: 'p1')],
  }) =>
      Discount(
        id: 'd1',
        restoId: 'r1',
        name: 'golaa',
        basis: DiscountBasis.products,
        kind: DiscountKind.percent,
        value: persen,
        items: items,
        minPurchase: 0,
        compare: MinCompare.atLeast,
        active: true,
        createdAt: DateTime(2026, 1, 1),
      );

  CustomerCartProvider keranjang({
    double ppn = 10,
    Product? produk,
    List<Discount> diskon = const [],
  }) {
    final cart = CustomerCartProvider();
    cart.setRates(ppn: ppn, service: 0);
    cart.discounts = diskon;
    cart.addLine(produk ?? barang(), quantity: 1);
    return cart;
  }

  test('10% dari 100.000 adalah 10.000, bukan 11.000', () {
    final cart = keranjang(diskon: [golaa()]);

    expect(cart.discountFor(OrderType.dineIn)?.amount, 10000,
        reason: '11.000 berarti dasarnya 110.000 — harga yang sudah '
            'ditambah PPN.');
  });

  test('tanpa PPN hasilnya sama — dasarnya memang harga barangnya', () {
    // Kalau dasarnya benar, mematikan PPN tidak mengubah potongannya.
    // Kalau dasarnya ber-PPN, angkanya ikut berubah.
    final denganPpn = keranjang(ppn: 11, diskon: [golaa()]);
    final tanpaPpn = keranjang(ppn: 0, diskon: [golaa()]);

    expect(denganPpn.discountFor(OrderType.dineIn)?.amount,
        tanpaPpn.discountFor(OrderType.dineIn)?.amount);
  });

  test('PPN dihitung dari subtotal SESUDAH dipotong', () {
    final cart = keranjang(diskon: [golaa()]);
    final b = cart.chargesFor(OrderType.dineIn);

    expect(b.base, 100000);
    expect(b.discount, 10000);
    expect(b.dasarPungutan, 90000);
    expect(b.ppn, 9000, reason: '10% dari 90.000, bukan dari 100.000.');
  });

  test('potongan 100% tidak menyisakan sisa yang tak bisa dijelaskan', () {
    // Alasan lama memakai harga ber-PPN sebagai dasar. Dengan urutan
    // yang baru alasan itu hilang: memotong seluruh subtotal membuat
    // dasar pungutannya nol, jadi PPN-nya nol juga.
    final cart = keranjang(diskon: [golaa(persen: 100)]);
    final b = cart.chargesFor(OrderType.dineIn);

    expect(b.dasarPungutan, 0);
    expect(b.ppn, 0);
    expect(b.total, 0);
  });

  test('topping ikut dasar potongan dengan harga sebelum PPN', () {
    final produk = barang(topping: const [Topping(name: 'Boba', price: 5000)]);
    final cart = keranjang(produk: produk, diskon: [golaa()]);
    cart.updateLine(cart.items.single.lineId,
        quantity: 1, selectedToppings: const ['Boba']);

    // 10% dari 105.000.
    expect(cart.discountFor(OrderType.dineIn)?.amount, 10500);
  });
}
