// Penjaga: pelanggan hanya boleh membatalkan sendiri pesanan TUNAI.
//
// Pasangan dari ubah_batal_hanya_tunai_test.dart, yang menjaga sisi
// kasir. Sisi pelanggan tertinggal lebih lama, dan akibatnya lebih
// tajam di sana: yang memilih QRIS sudah mengirim uangnya dan sedang
// menunggu konfirmasi dari pihak ketiga. Tombol Batalkan yang menyala
// sepanjang jeda itu menawarkan sesuatu yang tidak bisa ditepati --
// pesanannya batal, uangnya sudah terkirim, dan pengembaliannya bukan
// urusan yang selesai lewat satu ketukan.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pos_app/models/customer_order.dart';
import 'package:pos_app/models/order_type.dart';
import 'package:pos_app/screens/pending_payment_screen.dart';

CustomerOrder pesanan(
  String? metode, {
  OrderPaymentStatus status = OrderPaymentStatus.pending,
  KitchenStatus dapur = KitchenStatus.waiting,
  OrderSource sumber = OrderSource.customer,
}) =>
    CustomerOrder(
      id: 'o1',
      createdAt: DateTime.now(),
      items: const [],
      total: 19000,
      customerLabel: 'Tyrex',
      paymentMethod: metode,
      paymentStatus: status,
      kitchenStatus: dapur,
      source: sumber,
      restoId: 'r1',
      sessionId: 's1',
      orderType: OrderType.dineIn,
    );

void main() {
  group('Pelanggan hanya boleh membatalkan pesanan tunai', () {
    test('tunai boleh', () {
      expect(pesanan('cash').canBeCancelledByCustomer, isTrue);
    });

    test('qris dan qris statis tidak boleh', () {
      // Inilah yang diminta: yang sudah memindai QR dianggap sudah
      // membayar, dan yang tersisa cuma menunggu konfirmasi.
      for (final m in ['qris', 'qris_static']) {
        expect(pesanan(m).canBeCancelledByCustomer, isFalse, reason: m);
      }
    });

    test('transfer, va, dan gdc juga tidak boleh', () {
      for (final m in ['transfer', 'va', 'gdc']) {
        expect(pesanan(m).canBeCancelledByCustomer, isFalse, reason: m);
      }
    });

    test('pesanan lama tanpa metode dianggap tunai', () {
      expect(pesanan(null).canBeCancelledByCustomer, isTrue);
    });

    test('huruf besar dan spasi tidak membuatnya lolos', () {
      expect(pesanan(' CASH ').canBeCancelledByCustomer, isTrue);
      expect(pesanan(' QRIS ').canBeCancelledByCustomer, isFalse);
    });
  });

  group('Syarat yang sudah ada tidak ikut longgar', () {
    test('sudah dibayar tidak bisa dibatalkan walau tunai', () {
      expect(
        pesanan('cash', status: OrderPaymentStatus.paid)
            .canBeCancelledByCustomer,
        isFalse,
      );
    });

    test('dapur sudah memasak tidak bisa dibatalkan walau tunai', () {
      expect(
        pesanan('cash', dapur: KitchenStatus.onProgress).canBeCancelledByCustomer,
        isFalse,
      );
    });

    test('pesanan input kasir bukan urusan pelanggan', () {
      expect(
        pesanan('cash', sumber: OrderSource.kasir).canBeCancelledByCustomer,
        isFalse,
      );
    });
  });

  group('Aturannya satu, bukan dua salinan', () {
    test('kasir dan pelanggan memakai sumber yang sama', () {
      // Dulu masing-masing menulis ulang perbandingannya sendiri. Dua
      // salinan aturan yang sama akan berbeda pada hari salah satunya
      // diperbaiki, dan yang tertinggal tidak menimbulkan galat apa pun.
      for (final m in ['cash', 'qris', 'qris_static', null, ' CASH ']) {
        expect(bolehDiubahKasir(pesanan(m)), pesanan(m).dibayarTunai,
            reason: '$m');
      }
    });

    test('tombolnya ikut aturan itu, bukan punya syarat sendiri', () {
      final sumber =
          File('lib/widgets/cancel_order_button.dart').readAsStringSync();
      expect(sumber, contains('canBeCancelledByCustomer'));
    });

    test('penjaga ini benar-benar membaca berkasnya', () {
      final sumber =
          File('lib/widgets/cancel_order_button.dart').readAsStringSync();
      expect(sumber, contains('Batalkan Pesanan'));
    });
  });
}
