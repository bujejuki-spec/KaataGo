// Penjaga: satu penjualan kasir memakai SATU id, jadi "No." di
// strukkya sama di mana pun dibaca.
//
// Penjualan kasir menulis dua baris: satu di `transactions` dan satu
// cermin di `orders`. Delapan huruf pertama idnya dicetak sebagai
// "No." pada struk. Dulu kedua baris melahirkan idnya sendiri — yang
// satu dari Dart, yang satu dari basis data — jadi satu penjualan
// punya dua nomor.
//
// Yang terbaca tergantung layar: struk yang langsung keluar sesudah
// bayar membaca `transactions`; cetak ulang, Riwayat, Pemasukan, dan
// Jurnal membaca `orders`. Dua lembar struk dari satu pembelian
// menyebut nomor berbeda, dan tidak ada satu pun galat yang
// memberitahukannya.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pos_app/models/customer_order.dart';
import 'package:pos_app/models/order_type.dart';

CustomerOrder pesanan(String id) => CustomerOrder(
      id: id,
      createdAt: DateTime.now(),
      items: const [],
      total: 15000,
      customerLabel: 'Kasir',
      paymentStatus: OrderPaymentStatus.paid,
      source: OrderSource.kasir,
      restoId: 'r1',
      orderType: OrderType.dineIn,
    );

void main() {
  group('Id ikut dikirim saat insert', () {
    test('id yang sudah ada dipakai', () {
      final map = pesanan('11111111-2222-4333-8444-555555555555').toMap();
      expect(map['id'], '11111111-2222-4333-8444-555555555555');
    });

    test('id kosong diserahkan ke basis data', () {
      // Jalur pesanan mandiri: cuma satu baris, jadi tidak ada yang
      // perlu disamakan. Mengirim string kosong sebagai uuid justru
      // membuat insertnya ditolak.
      expect(pesanan('').toMap().containsKey('id'), isFalse);
    });
  });

  group('Cermin kasir memakai id transaksinya', () {
    final cart = File('lib/providers/cart_provider.dart').readAsStringSync();

    test('createReturningNo diberi tx.id, bukan string kosong', () {
      final potong = cart.substring(cart.indexOf('createReturningNo('));
      final kepala = potong.substring(0, 900);
      expect(kepala, contains('id: tx.id,'));
      expect(kepala, isNot(contains("id: '',")));
    });

    test('penjaga ini benar-benar membaca berkasnya', () {
      expect(cart, contains('createReturningNo('));
      expect(cart, contains('_txRepo.insert(tx)'));
    });
  });

  group('Struk membaca id yang sama dari dua sisi', () {
    test('kedua layar struk mencetak delapan huruf pertama id', () {
      // Keduanya sengaja dibiarkan membaca sumbernya masing-masing:
      // yang disamakan idnya, bukan layarnya. Menyatukan layarnya
      // berarti struk kasir kehilangan baris yang cuma ada di
      // transaksi, dan sebaliknya.
      for (final f in [
        'lib/screens/receipt_screen.dart',
        'lib/screens/customer_receipt_screen.dart',
      ]) {
        expect(File(f).readAsStringSync(),
            contains('.substring(0, 8).toUpperCase()'),
            reason: f);
      }
    });
  });

  group('Struk tidak kepotong bilah gestur', () {
    test('kedua layar struk memakai SafeArea', () {
      // Tanpa SafeArea, tombol di bawah digambar DI BAWAH bilah
      // gestur ponsel: separuhnya tertutup dan yang terlihat cuma
      // lengkungan yang terpotong tepi layar.
      //
      // Tata letak tidak pernah bergalat karena ini. Ia menggambar
      // dengan rapi, di tempat yang tidak bisa disentuh, dan analyze
      // maupun seluruh suite tetap hijau.
      for (final f in [
        'lib/screens/receipt_screen.dart',
        'lib/screens/customer_receipt_screen.dart',
      ]) {
        expect(File(f).readAsStringSync(), contains('SafeArea('), reason: f);
      }
    });
  });

  group('Dua lembar struk menyebut hal yang sama', () {
    final kasir = File('lib/screens/receipt_screen.dart').readAsStringSync();
    final ulang =
        File('lib/screens/customer_receipt_screen.dart').readAsStringSync();
    final cart = File('lib/providers/cart_provider.dart').readAsStringSync();
    final skema = File('lib/db/database_helper.dart').readAsStringSync();

    test('labelnya sama: Kasir, bukan Diinput oleh', () {
      expect(ulang, contains("('Kasir', order.cashierName!)"));
      expect(ulang, isNot(contains('Diinput oleh')));
      expect(kasir, contains("('Kasir', tx.cashierName!)"));
    });

    test('keduanya menyebut nomor meja', () {
      for (final s in [kasir, ulang]) {
        expect(s, contains('· Meja '));
      }
    });

    test('meja ikut tersimpan di baris transaksi', () {
      // Tanpa ini, struk kasir tidak punya apa pun untuk dicetak:
      // mejanya dulu hanya ikut ke cermin pesanan di server.
      expect(cart, contains('tableNumber: tableNumber,'));
      expect(skema, contains('version: 22'));
      expect(skema,
          contains('ALTER TABLE transactions ADD COLUMN tableNumber TEXT'));
      expect(skema, contains('tableNumber TEXT\n          )'));
    });

    test('uang bayar ikut tersalin ke cermin dan tercetak', () {
      // Dua baris terakhir struk tunai. Hanya ada di baris transaksi,
      // jadi cetak ulang kehilangan keduanya -- dan kasir yang
      // mencocokkan laci dengan struk cetak ulang tidak menemukan
      // angka yang dicarinya.
      expect(cart, contains('cashReceived: cashReceived,'));
      expect(ulang, contains('cashReceived: order.cashReceived,'));
    });

    test('penjaga ini benar-benar membaca berkasnya', () {
      expect(kasir, contains('kOrderTypeLabels'));
      expect(skema, contains('CREATE TABLE transactions'));
    });
  });
}
