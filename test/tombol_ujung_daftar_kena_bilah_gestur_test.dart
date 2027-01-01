import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Tombol di ujung bawah daftar tidak boleh tertutup bilah gestur.
///
/// Kotak Masuk menutup daftarnya dengan "Tandai Semua Dibaca" dan
/// "Hapus Semua". Padding bawahnya dipaku 24 — cukup di HP bertombol,
/// tidak cukup di HP bergestur, yang bilah gesturnya memakan sekitar
/// 48px di tepi bawah.
///
/// Bentuk kegagalannya tidak pernah berupa galat: tombolnya ada,
/// terhitung tergambar, dan tetap bisa ditemukan tes yang cuma mencari
/// widget-nya. Yang kena cuma orang yang memegang HP-nya.
void main() {
  group('mekanismenya', () {
    /// Seberapa jauh ujung bawah daftar dari tepi bawah layar.
    Future<double> sisaDiBawahTombol(
      WidgetTester tester, {
      required bool ikutBilahGestur,
    }) async {
      const bilah = 48.0;
      const tinggiLayar = 600.0;

      await tester.pumpWidget(MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(400, tinggiLayar),
            viewPadding: EdgeInsets.only(bottom: bilah),
            padding: EdgeInsets.only(bottom: bilah),
          ),
          child: Builder(builder: (context) {
            return ListView(
              padding: EdgeInsets.fromLTRB(
                16,
                14,
                16,
                24 +
                    (ikutBilahGestur
                        ? MediaQuery.viewPaddingOf(context).bottom
                        : 0),
              ),
              children: [
                const SizedBox(height: 1200),
                TextButton(
                    onPressed: () {}, child: const Text('Hapus Semua')),
              ],
            );
          }),
        ),
      ));

      // Digulir sampai mentok: inilah keadaan yang dilihat orangnya
      // saat ia mencari tombol di ujung daftar.
      await tester.drag(find.byType(ListView), const Offset(0, -2000));
      await tester.pumpAndSettle();

      final tombol = tester.getRect(find.text('Hapus Semua'));
      return tinggiLayar - tombol.bottom;
    }

    testWidgets('padding tetap membiarkan tombolnya di balik bilah gestur',
        (tester) async {
      final sisa = await sisaDiBawahTombol(tester, ikutBilahGestur: false);
      expect(sisa, lessThan(48),
          reason: 'kalau ini lolos, bug-nya bukan soal bilah gestur lagi');
    });

    testWidgets('padding yang ikut bilah gestur menyisakan ruangnya',
        (tester) async {
      final sisa = await sisaDiBawahTombol(tester, ikutBilahGestur: true);
      expect(sisa, greaterThanOrEqualTo(48),
          reason: 'tombolnya harus berhenti di atas bilah gesturnya');
    });
  });

  group('kedua kotak masuk memakainya', () {
    for (final f in const [
      'lib/screens/inbox_screen.dart',
      'lib/screens/customer_inbox_screen.dart',
    ]) {
      test(f, () {
        final kode = File(f).readAsStringSync().replaceAll(RegExp(r'\s+'), ' ');
        expect(kode,
            contains('24 + MediaQuery.viewPaddingOf(context).bottom'),
            reason: 'tombol Hapus Semua ada di ujung daftar ini');
        expect(kode, isNot(contains('EdgeInsets.fromLTRB(16, 14, 16, 24)')),
            reason: 'padding bawah yang dipaku tidak boleh kembali');
      });
    }
  });
}
