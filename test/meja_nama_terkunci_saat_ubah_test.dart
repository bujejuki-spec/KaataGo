// Penjaga: meja dan nama dari pesanan pelanggan terisi sendiri dan
// terkunci saat kasir mengubah pesanan.
//
// Yang mengisinya adalah pelanggan yang memesan dari mejanya sendiri.
// Kasir yang mengubahnya memindahkan pesanan orang ke meja lain tanpa
// ada yang memintanya — dan makanannya sampai ke meja yang salah.
//
// Yang kosong tetap bisa diisi: pesanan lama memang ada yang tidak
// membawa keduanya.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final sumber = File('lib/screens/checkout_screen.dart').readAsStringSync();

  group('Prefill', () {
    test('diisi dari pesanan yang sedang diubah, sebelum layar dimuat', () {
      expect(sumber, contains('_prefillDariPesanan();'));
      final init = sumber.indexOf('void initState()');
      final prefill = sumber.indexOf('_prefillDariPesanan();', init);
      final muat = sumber.indexOf('_loadResto();', init);
      expect(prefill, lessThan(muat),
          reason: 'prefill harus mendahului pemuatan resto');
    });

    test('cara makan ikut dari pesanannya', () {
      // Pesanan Take Away yang dibuka dengan medan "Nomor Meja"
      // meminta kasir mengisi meja untuk pesanan yang tidak punya meja.
      expect(sumber, contains('_orderType = pesanan.orderType;'));
    });

    test('hanya yang terisi yang dipindahkan', () {
      expect(sumber, contains('if (meja.isNotEmpty) _tableCtrl.text = meja;'));
      expect(sumber,
          contains('if (nama.isNotEmpty) _customerNameCtrl.text = nama;'));
    });
  });

  group('Terkunci', () {
    test('kunci ditentukan oleh isi pesanannya, bukan oleh mode ubah', () {
      // Pesanan yang sedang diubah tapi namanya kosong tetap boleh
      // diisi kasir — itu memang yang diminta.
      expect(sumber, contains("widget.pesananDiubah?.tableNumber?.trim().isNotEmpty == true"));
      expect(sumber, contains("widget.pesananDiubah?.customerName?.trim().isNotEmpty == true"));
    });

    test('ketiga medan memakai readOnly, bukan sekadar terlihat mati', () {
      expect('readOnly: _mejaTerkunci'.allMatches(sumber).length, 1);
      expect('readOnly: _namaTerkunci'.allMatches(sumber).length, 2,
          reason: 'nama muncul di Dine In dan Take Away');
    });

    test('alasannya terbaca, bukan medan mati tanpa keterangan', () {
      expect('Dari pesanan pelanggan — tidak bisa diubah'
              .allMatches(sumber)
              .length,
          3);
    });
  });
}
