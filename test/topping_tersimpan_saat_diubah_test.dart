import 'package:flutter_test/flutter_test.dart';
import 'package:pos_app/models/product.dart';
import 'package:pos_app/providers/customer_cart_provider.dart';

/// Topping yang ditambahkan lewat "ubah pesanan" di layar keranjang
/// tidak pernah masuk.
///
/// `updateLine` MENERIMA `selectedToppings`, dan pemanggilnya MENGIRIM
/// topping yang baru dipilih — tapi tidak ada satu baris pun yang
/// memasangnya ke itemnya. Level dipasang, catatan dipasang, topping
/// dilewati.
///
/// Tidak ada galat, dialognya menutup seperti biasa, dan yang hilang
/// bukan cuma namanya di layar dapur: harga topping ikut tidak terhitung,
/// jadi merchant menyajikan sesuatu yang tidak dibayar.
///
/// Tes ini memeriksa PERILAKUNYA, bukan teks kodenya — satu baris yang
/// tidak ada tidak bisa dijaga dengan mencari teks.
void main() {
  final produk = Product(
    id: 'p1',
    name: 'Kopi Warbun',
    category: 'Minuman',
    price: 20000,
    toppings: const [
      Topping(name: 'Boba', price: 5000),
      Topping(name: 'Keju', price: 3000),
    ],
    maxToppings: 2,
  );

  CustomerCartProvider keranjangBerisi() {
    final cart = CustomerCartProvider();
    cart.addLine(produk, quantity: 1);
    return cart;
  }

  test('topping yang ditambahkan saat mengubah baris ikut tersimpan', () {
    final cart = keranjangBerisi();
    final baris = cart.items.single;

    cart.updateLine(
      baris.lineId,
      quantity: 1,
      selectedToppings: const ['Boba'],
    );

    expect(cart.items.single.selectedToppings, const ['Boba']);
  });

  test('harganya ikut naik sebesar harga toppingnya', () {
    final cart = keranjangBerisi();
    expect(cart.items.single.subtotal, 20000);

    cart.updateLine(
      cart.items.single.lineId,
      quantity: 1,
      selectedToppings: const ['Boba', 'Keju'],
    );

    // 20.000 + 5.000 + 3.000. Inilah bagian yang membuatnya bukan
    // sekadar tampilan: merchant menyajikan topping yang tidak dibayar.
    expect(cart.items.single.subtotal, 28000);
  });

  test('topping bisa dibuang lagi', () {
    final cart = keranjangBerisi();
    final id = cart.items.single.lineId;
    cart.updateLine(id, quantity: 1, selectedToppings: const ['Boba']);

    cart.updateLine(id, quantity: 1, selectedToppings: const []);

    expect(cart.items.single.selectedToppings, isEmpty);
    expect(cart.items.single.subtotal, 20000);
  });

  test('baris yang jadi kembar setelah diubah digabung, bukan ditumpuk', () {
    final cart = CustomerCartProvider();
    cart.addLine(produk, quantity: 1, selectedToppings: const ['Boba']);
    cart.addLine(produk, quantity: 2);
    expect(cart.items.length, 2);

    // Baris kedua diberi topping yang sama dengan baris pertama.
    cart.updateLine(
      cart.items.last.lineId,
      quantity: 2,
      selectedToppings: const ['Boba'],
    );

    // Kalau toppingnya dipasang SESUDAH variantKey dibaca, kunci yang
    // dipakai menggabungkan sudah basi dan keduanya tetap terpisah.
    expect(cart.items.length, 1);
    expect(cart.items.single.quantity, 3);
    expect(cart.items.single.selectedToppings, const ['Boba']);
  });
}
