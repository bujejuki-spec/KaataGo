import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pos_app/widgets/daftar_riwayat_pesanan.dart';

/// Struk pelanggan menulis cara bayar yang BENAR-BENAR dipakai.
///
/// Pesanan yang datang dari pelanggan dulu selalu dicap QRIS, karena
/// begitulah pelanggan membayar sendiri. Tapi pesanan tunai menunggu di
/// Pending Payment sampai kasir menerima uangnya — dan saat itu kasir
/// memilih caranya. Struknya tetap menulis QRIS, bertentangan dengan
/// uang tunai yang baru saja berpindah tangan di depan orangnya.
void main() {
  final layar =
      File('lib/screens/customer_receipt_screen.dart').readAsStringSync();
  final rapat = layar.replaceAll(RegExp(r'\s+'), ' ');

  test('yang tersimpan dipakai lebih dulu, bukan ditebak dari asalnya', () {
    expect(rapat, contains('final tersimpan = order.paymentMethod;'));
    expect(rapat, contains('return labelMetodeDari(tersimpan);'));
  });

  test('QRIS tidak lagi dikembalikan tanpa syarat', () {
    // Baris lamanya: `return 'QRIS';` sebagai jawaban terakhir untuk
    // setiap pesanan pelanggan, apa pun yang tercatat di pesanannya.
    expect(
        rapat,
        isNot(contains(
            'return order.source == OrderSource.kasir ? order.paymentMethod ?? \'-\' : \'QRIS\';')));
    // QRIS hanya untuk yang memang tidak mencatat caranya.
    expect(rapat,
        contains("return order.source == OrderSource.kasir ? '-' : 'QRIS';"));
  });

  group('label yang dipakai sama dengan di Riwayat Pesanan', () {
    // Dua penerjemah untuk satu nilai akan berbeda suatu saat, dan yang
    // membandingkan struk dengan riwayatnya menyimpulkan datanya kacau.
    test(
        "'cash' terbaca Tunai", () => expect(labelMetodeDari('cash'), 'Tunai'));
    // "QRIS Dinamis", bukan "QRIS": sejak QRIS Statis ada, keduanya
    // harus bisa dibedakan saat dibaca orang — dan laporan serta
    // pemetaan GL sudah memakai nama panjang itu lebih dulu.
    test("'qris' terbaca QRIS Dinamis",
        () => expect(labelMetodeDari('qris'), 'QRIS Dinamis'));
    // Inilah yang dulu terbaca "Tunai", dan membuat saldo non-tunai
    // merchant nol sementara saldo tunainya kelebihan sebanyak itu.
    test("'qris_static' terbaca QRIS Statis",
        () => expect(labelMetodeDari('qris_static'), 'QRIS Statis'));
    test("'transfer' terbaca Transfer",
        () => expect(labelMetodeDari('transfer'), 'Transfer'));
  });

  group('struk dibuatkan begitu pembayarannya diterima', () {
    final pending =
        File('lib/screens/pending_payment_screen.dart').readAsStringSync();
    final pdg = pending.replaceAll(RegExp(r'\s+'), ' ');

    test('struknya dibuka sesudah tersimpan', () {
      expect(pdg, contains('await _bukaStruk(order.id);'));
      expect(pdg, contains('CustomerReceiptScreen(order: segar)'));
    });

    test('pesanannya diambil ULANG, bukan yang sudah basi di layar', () {
      // Yang dipegang layar ini masih versi sebelum pembayarannya
      // diterima — belum lunas, dan cara bayarnya belum yang baru saja
      // dipilih kasir. Mencetaknya akan mencetak keadaan sebelum
      // uangnya berpindah tangan.
      expect(pdg, contains('await _repo.satu(orderId)'));
      expect(pdg, isNot(contains('CustomerReceiptScreen(order: order)')));
    });

    test('gagal membuka struk tidak dianggap gagal membayar', () {
      // Uangnya sudah tercatat lunas. Galat merah di situ membuat kasir
      // menerima uangnya dua kali.
      final i = pdg.indexOf('Future<void> _bukaStruk(');
      expect(pdg.substring(i, i + 700), contains('catch'));
      expect(pdg.substring(i, i + 700),
          contains('Struknya bisa dibuka dari Riwayat Pesanan.'));
    });
  });
}
