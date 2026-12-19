import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_app/theme.dart';
import 'package:pos_app/widgets/tarif_pajak_merchant.dart';

/// Tarif PPN, Biaya Service, dan Pembulatan bisa diatur owner dan admin
/// dari Info Merchant — bukan hanya Finance lewat Mapping GL Account.
void main() {
  group('blok tarifnya satu, dipakai bersama', () {
    test('Info Merchant dan Edit Merchant memakai widget yang sama', () {
      for (final p in const [
        'lib/screens/restaurant_info_screen.dart',
        'lib/screens/restaurant_create_screen.dart',
      ]) {
        final isi = File(p).readAsStringSync();
        expect(isi, contains('TarifPajakMerchant('), reason: p);
      }
    });

    test('tidak ada lagi salinan isian tarif yang ditulis tangan', () {
      final isi =
          File('lib/screens/restaurant_create_screen.dart').readAsStringSync();
      expect(isi.contains("labelText: 'PPN (%)'"), isFalse);
      expect(isi.contains("String _pctText"), isFalse);
    });

    test('Info Merchant mengembalikan tarif saat Batal', () {
      final isi =
          File('lib/screens/restaurant_info_screen.dart').readAsStringSync();
      // Tanpa ini, Batal mengurungkan segalanya kecuali angka yang
      // paling berakibat di layar itu.
      expect(isi, contains("'ppn': _ppnCtrl.text"));
      expect(isi, contains("_ppnCtrl.text = _snapshot['ppn']"));
      expect(isi, contains("'pembulatan': _roundingStep"));
    });
  });

  group('keterangannya tidak menjanjikan yang tidak terjadi', () {
    testWidgets('harga menu disebut termasuk PPN saja, bukan service',
        (tester) async {
      await tester.pumpWidget(MaterialApp(
        theme: KaataTheme.light(),
        home: Scaffold(
          body: SingleChildScrollView(
            child: TarifPajakMerchant(
              ppnCtrl: TextEditingController(text: '11'),
              serviceCtrl: TextEditingController(text: '5'),
              pembulatan: 500,
              onPembulatan: (_) {},
              editing: true,
            ),
          ),
        ),
      ));
      await tester.pumpAndSettle();

      // Biaya Service sengaja TIDAK ikut harga menu: ia pungutan per
      // tagihan yang cuma berlaku Dine In.
      expect(find.textContaining('sudah termasuk keduanya'), findsNothing);
      expect(find.textContaining('sudah termasuk PPN'), findsOneWidget);
      expect(find.textContaining('hanya untuk Dine In'), findsOneWidget);
    });

    testWidgets('pembulatan jadi pilihan tetap, bukan kotak isian',
        (tester) async {
      await tester.pumpWidget(MaterialApp(
        theme: KaataTheme.light(),
        home: Scaffold(
          body: SingleChildScrollView(
            child: TarifPajakMerchant(
              ppnCtrl: TextEditingController(),
              serviceCtrl: TextEditingController(),
              pembulatan: 0,
              onPembulatan: (_) {},
              editing: true,
            ),
          ),
        ),
      ));
      await tester.pumpAndSettle();

      for (final l in const ['Mati', 'Rp 100', 'Rp 500', 'Rp 1.000']) {
        expect(find.text(l), findsOneWidget);
      }
    });
  });

  group('angka dan teksnya pulang-pergi tanpa berubah', () {
    test('nol berarti kosong, bukan "0"', () {
      expect(TarifPajakMerchant.teksTarif(0), '');
      expect(TarifPajakMerchant.nilaiTarif(''), 0);
    });

    test('desimal bertahan, koma pun diterima', () {
      expect(TarifPajakMerchant.teksTarif(10.48), '10.48');
      expect(TarifPajakMerchant.nilaiTarif('10.48'), 10.48);
      expect(TarifPajakMerchant.nilaiTarif('10,48'), 10.48);
      expect(TarifPajakMerchant.teksTarif(11), '11');
    });
  });
}
