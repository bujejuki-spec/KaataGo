import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pos_app/utils/tax_calculator.dart';

/// Urutan hitung satu tagihan, sesudah diubah atas keputusan merchant:
///
///     dasar   = subtotal − diskon
///     service = dasar × service%
///     ppn     = dasar × ppn%        ← service TIDAK ikut dipajaki
///     total   = dasar + service + ppn + biaya layanan + pembulatan
///
/// Dua hal di sini adalah KEPUTUSAN, bukan perbaikan bug, dan keduanya
/// memperkecil angka yang keluar:
///
/// - PPN dari subtotal saja. PB1 restoran di Indonesia memungut atas
///   service juga, jadi angka ini tidak akan cocok dengan hitungan
///   pajak restoran yang lazim.
/// - Diskon memotong subtotal, jadi service dan PPN ikut mengecil
///   bersamanya.
///
/// Ditulis supaya yang membacanya nanti tahu ini dipilih, bukan
/// kelupaan.
void main() {
  group('urutan hitung', () {
    test('diskon memotong lebih dulu, pungutan menyusul', () {
      final b = calculateCharges(
        lines: [const TaxableLine(baseTotal: 215000)],
        ppnPercent: 10,
        servicePercent: 10,
        serviceApplies: true,
        potongan: 11000,
      );

      expect(b.base, 215000, reason: 'Baris Subtotal tetap harga menunya.');
      expect(b.dasarPungutan, 204000);
      expect(b.service, 20400);
      // 10% dari 204.000 + 20.400 — service ikut dipajaki.
      expect(b.ppn, 22440);
      expect(b.total, 204000 + 20400 + 22440);
    });

    test('service IKUT dipajaki', () {
      final b = calculateCharges(
        lines: [const TaxableLine(baseTotal: 215000)],
        ppnPercent: 10,
        servicePercent: 10,
        serviceApplies: true,
      );
      expect(b.service, 21500);
      expect(b.ppn, 23650, reason: '10% dari 215.000 + 21.500');
      expect(b.ppn, isNot(21500),
          reason: '21.500 adalah PPN atas subtotal saja — rumus lama.');
    });

    test('komponennya selalu berjumlah totalnya kembali', () {
      for (final harga in const [1, 999, 7777, 33333, 123456, 1000000]) {
        for (final potongan in const [0, 1, 500, 99999]) {
          final b = calculateCharges(
            lines: [TaxableLine(baseTotal: harga)],
            ppnPercent: 11,
            servicePercent: 5,
            serviceApplies: true,
            potongan: potongan,
          );
          expect(
            b.base - b.discount + b.service + b.ppn + b.appFee + b.rounding,
            b.total,
            reason: 'Jumlahnya meleset di $harga dengan potongan $potongan',
          );
        }
      }
    });

    test('potongan dibagi sebanding, bukan dipotong dari satu baris', () {
      // Tiap baris punya pembebasannya sendiri. Dipotong dari baris
      // pertama saja, pungutan baris lain dihitung dari harga yang
      // tidak jadi dibayar.
      final b = calculateCharges(
        lines: [
          const TaxableLine(baseTotal: 60000),
          const TaxableLine(baseTotal: 40000, ppnExempt: true),
        ],
        ppnPercent: 10,
        servicePercent: 0,
        serviceApplies: true,
        potongan: 10000,
      );
      expect(b.ppn, 5400, reason: '10% dari 60.000 − 6.000');
    });

    test('tidak ada pungutan negatif, berapa pun potongannya', () {
      final b = calculateCharges(
        lines: [const TaxableLine(baseTotal: 10000)],
        ppnPercent: 11,
        servicePercent: 5,
        serviceApplies: true,
        potongan: 999999,
      );
      expect(b.discount, 10000);
      expect(b.service, 0);
      expect(b.ppn, 0);
      expect(b.total, 0);
    });
  });

  group('tidak dikurangkan dua kali', () {
    // Potongan sekarang dihitung DI DALAM chargesFor. Dikurangkan lagi
    // di provider, pelanggan mendapat diskonnya dua kali — tanpa galat
    // apa pun, cuma tagihan yang terlalu murah.
    for (final p in const [
      'lib/providers/cart_provider.dart',
      'lib/providers/customer_cart_provider.dart',
    ]) {
      test('$p tidak mengurangi potongan sendiri', () {
        final t = File(p).readAsStringSync();
        expect(t.contains('total - (applied?.amount ?? 0)'), isFalse);
        expect(t.contains('.total - (discountFor(orderType)?.amount ?? 0)'),
            isFalse);
        expect(t, contains('potongan: discountFor(orderType)?.amount ?? 0'),
            reason: 'Potongannya harus masuk ke chargesFor.');
      });

      test('$p mengukur ambang diskon dari subtotal', () {
        final t = File(p).readAsStringSync();
        expect(t, contains('total: subtotalMenu'),
            reason: 'Ambang yang diukur dari total tagihan bisa terpenuhi '
                'oleh pungutan, bukan oleh belanjanya.');
      });
    }
  });

  test('layar pelanggan menampilkan pembulatan seperti layar kasir', () {
    // Tanpa ini pelanggan membaca Total yang belum dibulatkan,
    // sementara nominal QRIS-nya sudah — dua angka untuk satu pesanan.
    final t = File('lib/screens/customer_cart_screen.dart').readAsStringSync();
    final i = t.indexOf('ChargeSummary(');
    expect(i, greaterThan(-1));
    final blok = t.substring(i, (i + 900).clamp(0, t.length));
    expect(blok, contains('pembulatan:'));
    expect(blok, contains('totalTampil:'));
  });
}
