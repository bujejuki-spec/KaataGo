// Penjaga: hanya pesanan tunai yang boleh diubah atau dibatalkan kasir.
//
// Pesanan non-tunai sudah menyerahkan nomor VA atau QRIS ke tangan
// pelanggan, terikat pada nominal yang sudah terbit di sisi penyedia
// pembayaran. Mengubah isinya membuat yang dibayar berbeda dari yang
// ditagihkan; membatalkannya membuat pelanggan membayar pesanan yang
// sudah tidak ada. Keduanya berakhir sebagai pengembalian dana.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pos_app/models/customer_order.dart';
import 'package:pos_app/models/order_type.dart';
import 'package:pos_app/screens/pending_payment_screen.dart';

CustomerOrder pesanan(String? metode) => CustomerOrder(
      id: 'o1',
      createdAt: DateTime.now(),
      items: const [],
      total: 19000,
      customerLabel: 'Tyrex',
      paymentMethod: metode,
      paymentStatus: OrderPaymentStatus.pending,
      restoId: 'r1',
      sessionId: 's1',
      orderType: OrderType.dineIn,
    );

void main() {
  group('Hanya tunai yang boleh diubah kasir', () {
    test('tunai boleh', () {
      expect(bolehDiubahKasir(pesanan('cash')), isTrue);
    });

    test('qris, qris statis, transfer, dan VA tidak boleh', () {
      for (final m in ['qris', 'qris_static', 'transfer', 'va', 'gdc']) {
        expect(bolehDiubahKasir(pesanan(m)), isFalse, reason: m);
      }
    });

    test('pesanan lama tanpa metode dianggap tunai', () {
      // Itulah satu-satunya metode yang ada sebelum kolomnya diisi.
      // Menganggapnya non-tunai berarti pesanan lama mendadak tidak
      // bisa dibatalkan sama sekali.
      expect(bolehDiubahKasir(pesanan(null)), isTrue);
    });

    test('huruf besar dan spasi tidak membuatnya lolos sebagai lain', () {
      expect(bolehDiubahKasir(pesanan(' CASH ')), isTrue);
      expect(bolehDiubahKasir(pesanan(' QRIS ')), isFalse);
    });
  });

  group('Penjagaan ada di tindakan, bukan cuma di tombol', () {
    final sumber =
        File('lib/screens/pending_payment_screen.dart').readAsStringSync();

    test('_ubahPesanan dan _batalkan memeriksa sendiri', () {
      // Tombol yang mati adalah tampilan; yang memanggil fungsi itu
      // belum tentu tombolnya.
      for (final fungsi in ['_ubahPesanan', '_batalkan']) {
        final mulai = sumber.indexOf('Future<void> $fungsi(');
        expect(mulai, greaterThan(-1), reason: '$fungsi tidak ditemukan');
        final cuplikan = sumber.substring(mulai, mulai + 400);
        expect(cuplikan, contains('if (!bolehDiubahKasir(order))'),
            reason: '$fungsi tidak memeriksa metode bayarnya');
      }
    });

    test('kedua tombolnya ikut dimatikan', () {
      expect('!bolehDiubahKasir(order)'.allMatches(sumber).length,
          greaterThanOrEqualTo(4));
    });

    test('alasannya terbaca di kartu, bukan tombol mati tanpa keterangan', () {
      expect(sumber, contains('Non-tunai: nomor bayarnya sudah terbit'));
    });

    test('Terima Pembayaran TIDAK ikut dimatikan', () {
      // Pesanan QRIS yang sudah dibayar tetap harus bisa dilunaskan
      // kasir. Yang dilarang cuma mengubah dan membatalkan.
      final mulai = sumber.indexOf('final terima = FilledButton.icon(');
      expect(mulai, greaterThan(-1));
      final cuplikan = sumber.substring(mulai, mulai + 300);
      expect(cuplikan, isNot(contains('bolehDiubahKasir')));
    });
  });
}
