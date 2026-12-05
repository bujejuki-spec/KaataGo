import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_app/models/product.dart';
import 'package:pos_app/widgets/quantity_dialog.dart';

/// Popup input pesanan: ringkas di tablet, bergambar besar di ponsel.
///
/// ── Yang dilaporkan ──────────────────────────────────────────────────
///
/// Di tablet, popupnya hampir seluruhnya foto. Satu gambar 4:3 selebar
/// dialog tablet berarti 400-an piksel sebelum satu pun pilihan
/// terlihat: level es, level gula, ukuran, topping, dan catatan semua
/// terdorong ke bawah lipatan.
///
/// Kasir yang sedang melayani antrean menggulir melewati foto yang
/// tidak dia butuhkan — dia sudah tahu menu apa yang dipesan, yang dia
/// butuhkan pilihannya.
Product _menu() => Product(
      id: 'p1',
      name: 'Kopi Aren',
      category: 'Minuman',
      price: 18000,
      stock: 10,
      levelGroups: const ['Ukuran', 'Level Es'],
    );

Future<void> _buka(WidgetTester tester, Size layar) async {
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
}

void main() {
  const tablet = Size(1280, 800);
  const ponsel = Size(390, 844);

  group('pilihan langsung bisa diketuk', () {
    testWidgets('level dipilih lewat chip, bukan dropdown', (tester) async {
      await _buka(tester, tablet);

      // Dropdown menyembunyikan pilihannya di balik satu ketukan, lalu
      // menuntut ketukan kedua untuk memilih. Tiga kelompok level
      // berarti enam ketukan sebelum satu item masuk keranjang.
      expect(find.byType(DropdownButtonFormField<String>), findsNothing);
      expect(find.byType(ChoiceChip), findsWidgets);
    });

    testWidgets('mengetuk chip mengganti pilihannya', (tester) async {
      await _buka(tester, tablet);

      ChoiceChip chipDari(String label) => tester.widget<ChoiceChip>(
            find.ancestor(
                of: find.text(label), matching: find.byType(ChoiceChip)),
          );

      // Opsi kedua kelompok 'Ukuran' — apa pun namanya di katalog.
      final chips = tester
          .widgetList<ChoiceChip>(find.byType(ChoiceChip))
          .toList();
      expect(chips.length, greaterThan(1),
          reason: 'Kelompok level tanpa pilihan berarti tidak ada yang '
              'bisa diuji — penjaganya sudah tidak menjaga apa pun.');

      final terpilihAwal = chips.where((c) => c.selected).length;
      expect(terpilihAwal, greaterThan(0),
          reason: 'Tiap kelompok level harus punya satu pilihan. Yang '
              'kosong terkirim ke dapur tanpa level sama sekali.');

      // Ketukan pada yang SUDAH terpilih tidak boleh melepasnya.
      final sudah = tester
          .widgetList<ChoiceChip>(find.byType(ChoiceChip))
          .firstWhere((c) => c.selected);
      final labelnya = (sudah.label as Text).data!;
      await tester.tap(find.ancestor(
          of: find.text(labelnya), matching: find.byType(ChoiceChip)));
      await tester.pumpAndSettle();
      expect(chipDari(labelnya).selected, isTrue,
          reason: 'Kelompok level jadi kosong karena pilihannya dilepas.');
    });
  });

  group('kepala dialog', () {
    testWidgets('di tablet fotonya tidak lagi memakan tinggi 4:3',
        (tester) async {
      await _buka(tester, tablet);
      // Menu uji ini tanpa foto, jadi yang diperiksa ketiadaan kotak
      // 4:3-nya — itulah yang mendorong pilihan ke bawah lipatan.
      expect(
          find.descendant(
              of: find.byType(AlertDialog),
              matching: find.byWidgetPredicate(
                  (w) => w is AspectRatio && w.aspectRatio == 4 / 3)),
          findsNothing);
    });

    testWidgets('pengatur jumlah cuma ada SATU', (tester) async {
      // Kepala ringkas membawa pengaturnya naik; yang di bawah harus
      // ikut hilang. Dua pengatur untuk satu angka berarti yang satu
      // menampilkan angka basi.
      await _buka(tester, tablet);
      expect(find.byIcon(Icons.add), findsOneWidget);
      expect(find.byIcon(Icons.remove), findsOneWidget);
    });

    testWidgets('di ponsel pengaturnya juga cuma satu', (tester) async {
      await _buka(tester, ponsel);
      expect(find.byIcon(Icons.add), findsOneWidget);
      expect(find.byIcon(Icons.remove), findsOneWidget);
    });
  });
}
