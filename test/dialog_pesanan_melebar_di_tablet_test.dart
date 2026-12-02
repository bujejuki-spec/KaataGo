import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_app/models/product.dart';
import 'package:pos_app/widgets/quantity_dialog.dart';

/// Popup input pesanan melebar mengikuti layar.
///
/// ── Yang dilaporkan ──────────────────────────────────────────────────
///
/// Di tablet, popup pilih jumlah/level/topping tetap selebar minimum
/// Material — sekitar 280 piksel — jadi isinya menumpuk jadi gulungan
/// panjang di tengah layar yang sebenarnya lega. Kasir yang sedang
/// melayani antrean menggulir itu satu per satu, untuk tiap item.
Product _menu() => Product(
      id: 'p1',
      name: 'Kopi Aren',
      category: 'Minuman',
      price: 18000,
      stock: 10,
      levelGroups: const ['Ukuran', 'Level Es', 'Level Gula'],
    );

Future<Rect> _lebarIsi(WidgetTester tester, Size layar) async {
  tester.view.physicalSize = layar;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(MaterialApp(
    home: Scaffold(
      body: Builder(
        builder: (c) => TextButton(
          onPressed: () => showDialog<void>(
            context: c,
            builder: (_) => QuantityDialog(product: _menu()),
          ),
          child: const Text('buka'),
        ),
      ),
    ),
  ));
  await tester.tap(find.text('buka'));
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull);
  // Diukur dari kotak dialognya, bukan widget AlertDialog-nya — yang
  // itu dibentangkan selebar layar oleh rute dialognya.
  return tester.getRect(find
      .descendant(of: find.byType(AlertDialog), matching: find.byType(Material))
      .first);
}

void main() {
  testWidgets('di tablet, dialognya melebar jauh di atas 280', (tester) async {
    final r = await _lebarIsi(tester, const Size(1280, 800));
    expect(r.width, greaterThan(600),
        reason: 'dialog masih selebar minimum Material di tablet');
    // Tapi tidak selebar layar: baris yang terlalu panjang justru sulit
    // dibaca sekilas, dan fotonya (4:3) ikut memakan tinggi yang sedang
    // dihemat.
    expect(r.width, lessThanOrEqualTo(760));
  });

  testWidgets('di ponsel, tetap muat tanpa meluber', (tester) async {
    final r = await _lebarIsi(tester, const Size(400, 900));
    expect(r.left, greaterThanOrEqualTo(0));
    expect(r.right, lessThanOrEqualTo(400));
  });

  testWidgets('di ponsel kecil (360) tidak meluber', (tester) async {
    // 360 piksel adalah lebar ponsel Android paling umum.
    //
    // Catatan untuk yang membaca kegagalan tes ini nanti: font uji
    // Flutter (Ahem) menggambar SETIAP huruf sebagai kotak selebar
    // penuh, jadi "Subtotal" terhitung 8×16 = 128 piksel — dua sampai
    // tiga kali lebar aslinya. Luber di sini belum tentu luber di
    // perangkat; yang pasti, barisnya harus tahan terhadap keduanya.
    final r = await _lebarIsi(tester, const Size(360, 780));
    expect(r.width, greaterThan(200));
    expect(r.right, lessThanOrEqualTo(360));
  });

  testWidgets('subtotal besar tidak memotong digitnya', (tester) async {
    // Yang terpotong saat baris meluber justru digit paling kiri, jadi
    // yang terbaca harga yang lebih murah daripada yang sebenarnya.
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (c) => TextButton(
            onPressed: () => showDialog<void>(
              context: c,
              builder: (_) => QuantityDialog(
                product: Product(
                  id: 'p1',
                  name: 'Paket Besar',
                  category: 'Makanan',
                  price: 1806525,
                  stock: 10,
                ),
              ),
            ),
            child: const Text('buka'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('buka'));
    await tester.pumpAndSettle();
    expect(find.textContaining('1.806.525'), findsWidgets);
  });
}
