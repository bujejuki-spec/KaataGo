// Penjaga: mengubah baris di kasir ikut mengubah toppingnya.
//
// `updateLine` dulu menerima selectedToppings lalu mengabaikannya.
// Kasir yang menambah Extra Shot lewat popup melihat toppingnya
// tercatat, sementara harganya tidak pernah berubah — yang ditagihkan
// kurang dari yang disajikan, tanpa galat apa pun.

import 'package:flutter_test/flutter_test.dart';
import 'package:pos_app/models/order_type.dart';
import 'package:pos_app/models/product.dart';
import 'package:pos_app/providers/cart_provider.dart';
import 'package:pos_app/providers/customer_cart_provider.dart';

Product kopi() => Product(
      id: 'p1',
      name: 'Kopi Susu',
      price: 18000,
      category: 'Minuman',
      toppings: const [
        Topping(name: 'Extra Shot', price: 5000),
      ],
    );

void main() {
  test('kasir: topping yang ditambahkan ikut menaikkan harga baris', () {
    final cart = CartProvider();
    cart.addLine(kopi(), quantity: 1);
    final baris = cart.items.single;
    expect(baris.subtotal, 18000);

    cart.updateLine(baris.lineId,
        quantity: 1, selectedToppings: const ['Extra Shot']);

    expect(cart.items.single.selectedToppings, const ['Extra Shot']);
    expect(cart.items.single.subtotal, 23000,
        reason: 'harga topping harus ikut terhitung');
  });

  test('membuang toppingnya menurunkan harganya lagi', () {
    final cart = CartProvider();
    cart.addLine(kopi(), quantity: 1, selectedToppings: const ['Extra Shot']);
    expect(cart.items.single.subtotal, 23000);

    cart.updateLine(cart.items.single.lineId,
        quantity: 1, selectedToppings: const []);

    expect(cart.items.single.subtotal, 18000);
  });

  test('kasir dan pelanggan menghitung baris yang sama dengan angka sama', () {
    // Satu-satunya cara memastikan dua layar tidak menyimpang adalah
    // menghitung hal yang sama di keduanya dan membandingkannya.
    final kasir = CartProvider();
    final pelanggan = CustomerCartProvider();

    kasir.setRates(ppn: 11, service: 5, pembulatan: 100);
    pelanggan.setRates(ppn: 11, service: 5, pembulatan: 100);

    kasir.addLine(kopi(), quantity: 2, selectedToppings: const ['Extra Shot']);
    pelanggan.addLine(kopi(),
        quantity: 2, selectedToppings: const ['Extra Shot']);

    expect(kasir.subtotalMenu, pelanggan.subtotalMenu);
    for (final tipe in OrderType.values) {
      expect(kasir.chargesFor(tipe).total, pelanggan.chargesFor(tipe).total,
          reason: 'total $tipe berbeda antara kasir dan pelanggan');
      expect(kasir.payableFor(tipe), pelanggan.payableFor(tipe),
          reason: 'yang dibayar $tipe berbeda');
      expect(kasir.pembulatanFor(tipe), pelanggan.pembulatanFor(tipe));
    }
  });
}
