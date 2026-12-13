import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pos_app/models/discount.dart';
import 'package:pos_app/models/order_type.dart';
import 'package:pos_app/models/product.dart';
import 'package:pos_app/providers/customer_cart_provider.dart';

/// Promo yang berhenti sendiri sesudah sekian transaksi.
///
/// "Sepuluh pembeli pertama" dulu tidak bisa dinyatakan: promo berlaku
/// sampai tanggalnya habis atau sampai ada yang mematikannya dengan
/// tangan — dan yang mematikan dengan tangan selalu terlambat, karena
/// ia baru tahu kuotanya lewat sesudah melihat laporannya.
void main() {
  final produk = Product(
    id: 'p1',
    name: 'Barang Test',
    category: 'Umum',
    price: 100000,
  );

  Discount promo({int quota = 0, int terpakai = 0, bool active = true}) =>
      Discount(
        id: 'd1',
        restoId: 'r1',
        name: 'Sepuluh pertama',
        basis: DiscountBasis.products,
        kind: DiscountKind.percent,
        value: 10,
        items: const [DiscountItem(productId: 'p1')],
        minPurchase: 0,
        compare: MinCompare.atLeast,
        active: active,
        quota: quota,
        terpakai: terpakai,
        createdAt: DateTime(2026, 1, 1),
      );

  CustomerCartProvider keranjang(List<Discount> diskon) {
    final cart = CustomerCartProvider();
    cart.setRates(ppn: 0, service: 0);
    cart.discounts = diskon;
    cart.addLine(produk, quantity: 1);
    return cart;
  }

  group('kuota', () {
    test('tanpa kuota berarti tanpa batas', () {
      final d = promo(terpakai: 9999);
      expect(d.kuotaHabis, isFalse);
      expect(d.sisaKuota, isNull);
      expect(d.isLive(), isTrue);
    });

    test('belum penuh: masih berlaku', () {
      final d = promo(quota: 10, terpakai: 9);
      expect(d.kuotaHabis, isFalse);
      expect(d.sisaKuota, 1);
      expect(d.isLive(), isTrue);
    });

    test('pas penuh: berhenti', () {
      final d = promo(quota: 10, terpakai: 10);
      expect(d.kuotaHabis, isTrue);
      expect(d.sisaKuota, 0);
      expect(d.isLive(), isFalse,
          reason: 'Transaksi ke-11 tidak boleh ikut dapat.');
    });

    test('lewat penuh tidak jadi sisa negatif', () {
      // Dua kasir yang menekan bersamaan bisa membuat hitungannya
      // melewati kuota. Sisa negatif akan terbaca sebagai promo yang
      // tiba-tiba punya jatah lagi kalau ada yang mengurangkannya.
      final d = promo(quota: 10, terpakai: 13);
      expect(d.sisaKuota, 0);
      expect(d.kuotaHabis, isTrue);
    });
  });

  group('di keranjang', () {
    test('kuota habis: tidak ada potongan sama sekali', () {
      final cart = keranjang([promo(quota: 10, terpakai: 10)]);
      expect(cart.discountFor(OrderType.dineIn), isNull);
      expect(cart.diskonTersedia(OrderType.dineIn), isEmpty);
      expect(cart.chargesFor(OrderType.dineIn).discount, 0);
    });

    test('masih bersisa: dipotong seperti biasa', () {
      final cart = keranjang([promo(quota: 10, terpakai: 9)]);
      expect(cart.discountFor(OrderType.dineIn)?.amount, 10000);
    });
  });

  test('terpakai tidak ikut disimpan ke server', () {
    // Ia dihitung dari orders. Menuliskannya kembali membuat angka yang
    // bisa berselisih dengan sumbernya sendiri — dan yang menemukan
    // selisihnya adalah pelanggan yang ditolak padahal kuotanya masih
    // ada.
    final map = promo(quota: 10, terpakai: 4).toMap();
    expect(map['quota'], 10);
    expect(map.containsKey('terpakai'), isFalse);
  });

  test('denganPemakaian tidak mengubah yang lain', () {
    final asli = promo(quota: 10);
    final diisi = asli.denganPemakaian(7);
    expect(diisi.terpakai, 7);
    expect(diisi.quota, 10);
    expect(diisi.id, asli.id);
    expect(diisi.value, asli.value);
    expect(diisi.items, asli.items);
  });

  group('SQL-nya', () {
    final sql = File('supabase/kuota_diskon.sql').readAsStringSync();

    test('kolom dan view-nya ada', () {
      expect(sql, contains('add column if not exists quota'));
      expect(sql, contains('create or replace view diskon_terpakai'));
    });

    test('hanya transaksi yang DIBAYAR yang menghabiskan kuota', () {
      // Pesanan yang dibatalkan atau kedaluwarsa tidak boleh
      // menghanguskan jatah: promo yang habis karena pesanan yang tidak
      // jadi adalah promo yang hangus tanpa ada yang menikmatinya.
      expect(sql, contains("o.payment_status = 'paid'"));
    });

    test('tidak ada kolom hitungan yang disimpan di discounts', () {
      expect(sql.contains('add column if not exists terpakai'), isFalse);
      expect(sql.contains('add column if not exists sudah_terpakai'), isFalse);
    });
  });
}
