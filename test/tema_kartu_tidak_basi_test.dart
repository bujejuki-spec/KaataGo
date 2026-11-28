import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_app/models/product.dart';
import 'package:pos_app/theme.dart';
import 'package:pos_app/widgets/product_category_list.dart';
import 'package:pos_app/widgets/product_grid_card.dart';

void main() {
  testWidgets('kartu produk ikut ganti tema', (tester) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final produk = [
      Product(id: 'p0', name: 'Menu 0', category: 'Kopi', price: 25000, stock: 5),
    ];

    Widget app(ThemeData t) => MaterialApp(
          theme: t,
          home: Scaffold(
            body: ProductCategoryList(
              products: produk,
              quantityOf: (_) => 0,
              ppnPercent: 11,
              onTapProduct: (_) {},
            ),
          ),
        );

    Color warnaKartu() {
      final kandidat = find.descendant(
        of: find.byType(ProductGridCard),
        matching: find.byType(Container),
      );
      for (final c in tester.widgetList<Container>(kandidat)) {
        final d = c.decoration;
        if (d is BoxDecoration && d.border != null && d.color != null) {
          return d.color!;
        }
      }
      throw StateError('kartu luar tidak ketemu');
    }

    await tester.pumpWidget(app(KaataTheme.light()));
    await tester.pumpAndSettle();
    final terang = warnaKartu();

    await tester.pumpWidget(app(KaataTheme.dark()));
    await tester.pumpAndSettle();
    final gelap = warnaKartu();
    expect(gelap, isNot(terang), reason: 'terang=$terang gelap=$gelap');


  });
}
