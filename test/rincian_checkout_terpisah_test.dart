import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:pos_app/utils/tax_calculator.dart';
import 'package:pos_app/widgets/charge_summary.dart';

/// Rincian di layar checkout dipisah, sama seperti di struk.
///
/// Dulu PPN barang tidak disebut sama sekali di sini — hanya diakui
/// lewat catatan "harga sudah termasuk PPN" di bawah total, sementara
/// service dan PPN atas service dilipat jadi satu baris. Yang membayar
/// lalu memegang struk yang merinci PPN sebagai barisnya sendiri,
/// dengan angka yang tidak pernah muncul di layar yang baru saja dia
/// setujui.
String _rapat(String s) => s.replaceAll(RegExp(r'\s+'), ' ');

void main() {
  final currency = NumberFormat.decimalPattern('id_ID');

  // Satu Kopi Aren: harga dasar 20.000, PPN 11%, service 5%, Dine In.
  final rincian = calculateCharges(
    lines: const [TaxableLine(baseTotal: 20000)],
    ppnPercent: 11,
    servicePercent: 5,
    serviceApplies: true,
  );

  Future<void> gambar(WidgetTester tester, {bool dineIn = true}) =>
      tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: ChargeSummary(
            charges: rincian,
            ppnPercent: 11,
            servicePercent: 5,
            serviceApplies: dineIn,
            currency: currency,
          ),
        ),
      ));

  testWidgets('angkanya persis seperti di struk', (tester) async {
    await gambar(tester);
    expect(tester.takeException(), isNull);

    expect(find.text('Subtotal'), findsOneWidget);
    expect(find.text('20.000'), findsOneWidget);
    expect(find.text('Biaya Service 5%'), findsOneWidget);
    expect(find.text('1.000'), findsOneWidget);
    expect(find.text('PPN 11%'), findsOneWidget);
    // 11% dari 20.000 — subtotal saja. Dulu 2.310, yaitu 11% dari
    // 21.000 (subtotal + service). Lihat catatan di calculateCharges:
    // service tidak lagi ikut dipajaki, dan itu keputusan merchant.
    expect(find.text('2.200'), findsOneWidget);
    expect(find.text('23.200'), findsOneWidget);
  });

  testWidgets('tidak lagi mengaku harga sudah termasuk PPN', (tester) async {
    // PPN-nya ditagihkan sebagai barisnya sendiri di atas. Mengatakan
    // sudah termasuk DAN menagihkannya terpisah adalah dua pernyataan
    // yang bertentangan dalam satu kotak.
    await gambar(tester);
    expect(find.textContaining('termasuk PPN'), findsNothing);
  });

  testWidgets('Take Away: tanpa service, PPN tetap disebut', (tester) async {
    await gambar(tester, dineIn: false);
    expect(find.textContaining('Biaya Service'), findsNothing);
    expect(find.text('PPN 11%'), findsOneWidget);
    expect(find.text('Subtotal'), findsOneWidget);
  });

  testWidgets('resto tanpa pajak: hanya Total, tanpa baris kosong',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: ChargeSummary(
          charges: calculateCharges(
            lines: const [TaxableLine(baseTotal: 20000)],
            ppnPercent: 0,
            servicePercent: 0,
            serviceApplies: true,
          ),
          ppnPercent: 0,
          servicePercent: 0,
          serviceApplies: true,
          currency: currency,
        ),
      ),
    ));
    expect(find.text('Subtotal'), findsNothing);
    expect(find.textContaining('PPN'), findsNothing);
    expect(find.text('20.000'), findsOneWidget);
  });

  test('barisnya diambil dari TaxBreakdown, bukan dari selisih total', () {
    // Diturunkan dari selisih, barisnya ikut menyerap diskon dan
    // tercetak sebagai service negatif.
    final kode =
        _rapat(File('lib/widgets/charge_summary.dart').readAsStringSync());
    expect(kode, contains('currency.format(charges.base)'));
    expect(kode, contains('currency.format(charges.ppn)'));
    expect(kode, isNot(contains('charges.total - menuSubtotal')));
  });

  group('baris itemnya memakai harga dasar, bukan harga ber-PPN', () {
    // Berisi harga ber-PPN, kolom angkanya tidak bisa dijumlahkan ke
    // bawah: baris 22.200, Subtotal 20.000, tanpa penjelasan apa pun
    // untuk selisihnya.
    for (final f in const [
      'lib/screens/checkout_screen.dart',
      'lib/screens/customer_cart_screen.dart',
    ]) {
      test(f, () {
        final kode = _rapat(File(f).readAsStringSync());
        expect(kode, contains('unitPrice: item.effectiveUnitPrice'));
        expect(kode, contains('lineTotal: item.subtotal'));
        expect(kode, isNot(contains('unitPrice: cart.menuSubtotalOf')));
      });
    }
  });

  group('labelPungutan dipakai bersama', () {
    test('menghitung persen dari angkanya sendiri', () {
      expect(labelPungutan('Biaya Service', 1000, 20000), 'Biaya Service 5%');
      expect(labelPungutan('PPN', 2310, 21000), 'PPN 11%');
    });

    test('polos saat tidak bisa dihitung', () {
      expect(labelPungutan('PPN', 0, 20000), 'PPN');
      expect(labelPungutan('PPN', null, 20000), 'PPN');
      expect(labelPungutan('PPN', 100, 0), 'PPN');
    });

    test('detail pembayaran tertunda ikut memakainya', () {
      final kode = _rapat(
          File('lib/screens/pending_payment_screen.dart').readAsStringSync());
      // Spasi sesudah kurung dibuang dari polanya: itu cuma bekas
      // `dart format` memecah barisnya, dan letak pecahannya berubah
      // setiap kali panjang barisnya bergeser. Yang dijaga di sini
      // labelnya dipakai, bukan di kolom berapa ia ditulis.
      expect(kode.replaceAll('( ', '('),
          contains("labelPungutan('Biaya Service'"));
      expect(kode, contains("labelPungutan('PPN'"));
      expect(kode, isNot(contains("_row(context, 'PPN',")));
    });
  });
}
