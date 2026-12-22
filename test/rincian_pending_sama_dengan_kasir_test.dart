// Penjaga rincian di layar Detail pesanan tertunda.
//
// Angkanya DIBACA dari pesanannya, bukan dikira-kira dari totalnya.
// `total - service - ppn` salah pada setiap pesanan yang punya diskon,
// pembulatan, biaya layanan, atau voucher: keempatnya ikut menempel di
// total, jadi selisihnya bocor ke baris "Subtotal".
//
// Kejadian nyata, 23 Des 2026: barang Rp 120.000 dengan diskon
// Rp 12.000 tampil sebagai "Subtotal Rp 108.126", dan persennya ikut
// bohong — "Biaya Service 4.99%" dan "PPN 10.99%" padahal setelannya
// 5% dan 11%.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pos_app/utils/tax_calculator.dart' show labelPungutan;

void main() {
  // Angka dari tangkapan layar kejadiannya, apa adanya.
  const barang = 120000;
  const diskon = 12000;
  const service = 5400;
  const ppn = 12474;
  const pembulatan = 126;
  const total = 126000;

  group('Angka dari kejadian nyata', () {
    test('yang dulu tampil memang bukan harga barangnya', () {
      const caraLama = total - service - ppn;
      expect(caraLama, 108126);
      expect(caraLama, isNot(barang));
    });

    test('dibaca dari pesanannya, angkanya utuh lagi', () {
      expect(barang - diskon + service + ppn + pembulatan, total);
    });
  });

  group('Persen yang tertulis cocok dengan setelan resto', () {
    // Dasar pungutan adalah harga barang SESUDAH potongan: diskon
    // memotong lebih dulu, baru service dan PPN dihitung dari sisanya.
    const dasarPungutan = barang - diskon;

    test('Biaya Service tertulis 5%, bukan 4.99%', () {
      expect(labelPungutan('Biaya Service', service, dasarPungutan),
          'Biaya Service 5%');
    });

    test('PPN tertulis 11%, bukan 10.99%', () {
      expect(labelPungutan('PPN', ppn, dasarPungutan + service), 'PPN 11%');
    });

    test('dasar yang keliru itulah yang dulu membuat persennya bohong', () {
      const dasarLama = total - service - ppn;
      expect(labelPungutan('Biaya Service', service, dasarLama),
          isNot('Biaya Service 5%'));
    });
  });

  group('Sumber angkanya', () {
    final sumber =
        File('lib/screens/pending_payment_screen.dart').readAsStringSync();

    test('subtotal membaca baseAmount lebih dulu', () {
      expect(sumber, contains('order.baseAmount ??'));
    });

    test('pungutan dihitung dari dasar sesudah potongan', () {
      expect(sumber, contains('int get _dasarPungutan => _dasar - order.discountAmount;'));
      expect(sumber, contains("labelPungutan(\n                        'Biaya Service', order.serviceAmount, _dasarPungutan)"));
    });

    test('diskon, pembulatan, biaya layanan, dan voucher punya barisnya', () {
      for (final baris in [
        "order.discountAmount > 0",
        "'Pembulatan'",
        "'Biaya Layanan Aplikasi'",
        "'Voucher'",
      ]) {
        expect(sumber, contains(baris), reason: baris);
      }
    });

    test('pesanan lama tanpa baseAmount tetap menampilkan sesuatu', () {
      // Tidak sempurna, tapi tidak ada angka lain yang bisa dipakai.
      expect(sumber,
          contains('(order.total - (order.serviceAmount ?? 0) - (order.ppnAmount ?? 0))'));
    });
  });
}
