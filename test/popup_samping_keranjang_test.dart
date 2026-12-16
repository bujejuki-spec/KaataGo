import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_app/widgets/side_cart_dialog.dart';

/// Popup berdiri di tengah layar, di lebar mana pun.
///
/// Dulu ia minggir ke kiri di layar lebar supaya panel keranjang di
/// kanan tetap terbaca. Minggirnya dicabut atas permintaan: popup yang
/// berdiri jauh dari tengah layar terbaca seperti salah tempat, dan
/// itu terlihat pada tiap popup -- sementara keranjang yang tertutup
/// cuma mengganggu saat sedang dibaca.
///
/// Sisa berkas ini tetap menjaga panel keranjangnya sendiri, yang
/// tidak ikut berubah.
void main() {
  Future<void> buka(WidgetTester tester, Size layar) async {
    tester.view.physicalSize = layar;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () => showDialogBesideCart<void>(
                context: context,
                builder: (_) => const AlertDialog(
                  key: Key('popup'),
                  title: Text('Bakmi Goreng Sapi'),
                  content: SizedBox(height: 200),
                ),
              ),
              child: const Text('buka'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('buka'));
    await tester.pumpAndSettle();
  }

  testWidgets('di tablet lebar, popup berdiri di tengah layar', (tester) async {
    await buka(tester, const Size(1280, 800));

    final kotak = tester.getRect(find.byKey(const Key('popup')));
    expect((kotak.center.dx - 640).abs(), lessThan(2),
        reason: 'popup masih condong ke salah satu sisi');
  });

  testWidgets('di HP, popup tetap di tengah seperti biasa', (tester) async {
    await buka(tester, const Size(400, 800));

    final kotak = tester.getRect(find.byKey(const Key('popup')));
    expect((kotak.center.dx - 200).abs(), lessThan(2));
  });

  testWidgets('popupnya tetap cukup lebar untuk dibaca', (tester) async {
    await buka(tester, const Size(1280, 800));
    final kotak = tester.getRect(find.byKey(const Key('popup')));
    expect(kotak.width, greaterThan(300));
  });

  group('panel keranjang di layar lebar', () {
    final kasir = File('lib/screens/pos_home_screen.dart').readAsStringSync();
    final pelanggan =
        File('lib/screens/customer_home_screen.dart').readAsStringSync();
    final keranjang =
        File('lib/screens/customer_cart_screen.dart').readAsStringSync();

    test('keduanya memakai lebar panel yang sama', () {
      // Dua angka terpisah akan berpisah, dan yang terlihat adalah
      // popup yang menutupi keranjang sedikit — persis cukup untuk
      // menyembunyikan baris terakhirnya.
      expect(kasir, contains('width: kSideCartWidth,'));
      expect(pelanggan, contains('width: kSideCartWidth,'));
      expect(kasir, isNot(contains('width: 360,')));
    });

    test('popup keduanya lewat satu pintu yang sama', () {
      // Satu pembungkus, supaya letak popup pesanan tidak jadi dua
      // keputusan terpisah yang berbeda di dua layar.
      expect(kasir, contains('showDialogBesideCart<QuantityDialogResult>('));
      expect(
          pelanggan, contains('showDialogBesideCart<QuantityDialogResult>('));
      expect(kasir, isNot(contains('showDialog<QuantityDialogResult>(')));
      expect(pelanggan, isNot(contains('showDialog<QuantityDialogResult>(')));
    });

    test('panel pelanggan memakai halaman keranjang yang sama', () {
      // Menyalinnya berarti dua tempat yang harus diingat berbarengan
      // tiap kali aturan pembayarannya berubah, dan yang kedua selalu
      // ketinggalan.
      expect(pelanggan, contains('CustomerCartScreen(embedded: true)'));
      expect(keranjang, contains('if (widget.embedded) return isi;'));
    });

    test('yang ditanam tidak membawa Scaffold sendiri', () {
      // Scaffold di dalam Scaffold membawa AppBar kedua dan latar yang
      // menimpa panelnya.
      final blok =
          keranjang.substring(keranjang.indexOf('if (widget.embedded)'));
      expect(blok.indexOf('return isi;'), lessThan(blok.indexOf('Scaffold(')));
    });

    test('bar bawah menghilang saat panelnya tampil', () {
      // Bar yang menawarkan jalan ke tempat yang sedang terbuka.
      expect(pelanggan,
          contains('bottomNavigationBar: Breakpoints.isWide(context)'));
      expect(
          kasir, contains('bottomNavigationBar: Breakpoints.isWide(context)'));
    });
  });
}
