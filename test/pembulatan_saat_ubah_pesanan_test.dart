import 'package:flutter_test/flutter_test.dart';
import 'package:pos_app/models/customer_order.dart';
import 'package:pos_app/models/order_type.dart';
import 'package:pos_app/models/product.dart';
import 'package:pos_app/utils/hitung_ulang_pesanan.dart';
import 'package:pos_app/utils/tax_calculator.dart';

/// Pembulatan saat pesanan tertunda dihitung ulang.
///
/// `calculateCharges` SUDAH membulatkan dan sudah memasukkan hasilnya
/// ke `total`. `hitungUlangPesanan` dulu membulatkan `pajak.total`
/// sekali lagi — yang selalu memulangkan nol, karena angka yang sudah
/// bulat memang habis dibagi.
///
/// Totalnya tetap benar, jadi tidak ada yang bergalat. Yang hilang:
/// baris "Pembulatan" di layar Ubah Pesanan, dan `rounding_amount`
/// pesanannya ikut tersimpan nol — sehingga struk pelanggan sesudah
/// diubah kehilangan barisnya, dan subtotal yang dihitung mundur dari
/// total berselisih sebesar pembulatan yang tidak tercatat itu.
void main() {
  final produk = {
    'p1': Product(id: 'p1', name: 'Dirty Latte', price: 25000, category: 'Kopi'),
    'p2': Product(id: 'p2', name: 'Kopi Ameri', price: 15000, category: 'Kopi'),
  };

  HitunganPesanan hitung({required List<CustomerOrderItem> items}) =>
      hitungUlangPesanan(
        items: items,
        produk: produk,
        orderType: OrderType.dineIn,
        ppnPercent: 11,
        servicePercent: 5,
        tarifLayanan: const TarifLayananAplikasi(mode: ModeBiayaLayanan.tetap, tetap: 500),
        pembulatan: 1000,
      );

  CustomerOrderItem baris(String id, String nama, int harga) =>
      CustomerOrderItem(
        productId: id,
        productName: nama,
        price: harga,
        quantity: 1,
      );

  test('pembulatan tercatat, bukan nol', () {
    // 40.000 + 2.000 service + 4.620 PPN + 500 layanan = 47.120.
    final h = hitung(items: [
      baris('p1', 'Dirty Latte', 25000),
      baris('p2', 'Kopi Ameri', 15000),
    ]);

    expect(h.pajak.base, 40000);
    expect(h.pembulatan, -120, reason: 'inilah baris yang dulu hilang');
    expect(h.total, 47000);
  });

  test('rinciannya berjumlah persis ke totalnya', () {
    final h = hitung(items: [
      baris('p1', 'Dirty Latte', 25000),
      baris('p2', 'Kopi Ameri', 15000),
    ]);

    expect(
      h.pajak.base -
          h.pajak.discount +
          h.pajak.service +
          h.pajak.ppn +
          h.pajak.appFee +
          h.pembulatan,
      h.total,
      reason: 'struk menjumlahkan barisnya; harus sampai ke totalnya',
    );
  });

  test('pembulatan tidak dikurangkan dua kali dari total', () {
    final h = hitung(items: [baris('p1', 'Dirty Latte', 25000)]);
    expect(h.total, h.pajak.total,
        reason: 'pajak.total sudah memuat pembulatannya');
  });

  test('yang sudah bulat tidak mengarang pembulatan', () {
    final h = hitungUlangPesanan(
      items: [baris('p1', 'Dirty Latte', 25000)],
      produk: produk,
      orderType: OrderType.takeAway,
      ppnPercent: 0,
      servicePercent: 0,
      pembulatan: 1000,
    );
    expect(h.pembulatan, 0);
    expect(h.total, 25000);
  });
}
