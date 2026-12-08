import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_app/models/product.dart';
import 'package:pos_app/widgets/quantity_dialog.dart';

/// Tata letak popup input pesanan: label dan pilihan sama-sama rata kiri.
///
/// ── Yang dilaporkan ──────────────────────────────────────────────────
///
/// Dua hal di popup yang sama, sebabnya satu. Label "BARU" di bawah
/// foto rata tengah, dan pilihan level (Ukuran, Level Es, Level Gula)
/// juga rata tengah — sementara nama kelompoknya rata kiri, jadi
/// keduanya tidak berdiri di garis yang sama.
///
/// ── Kenapa dijaga tes ────────────────────────────────────────────────
///
/// Kolom isi dialog ini memusatkan anak-anaknya: fotonya dan pengatur
/// jumlahnya memang duduk di tengah. Jadi `Wrap` telanjang yang selebar
/// isinya akan ikut terdorong ke tengah TANPA ada satu baris pun yang
/// menyuruhnya — rata tengah di sini adalah keadaan bawaan, bukan
/// pilihan. Siapa pun yang menambah kelompok pilihan baru nanti akan
/// mendapatkannya kembali tanpa sadar, dan tes inilah yang
/// memberitahunya.
Product _menu() => Product(
      id: 'p1',
      name: 'Kopi Aren',
      category: 'Minuman',
      price: 18000,
      stock: 10,
      badges: const ['new'],
      levelGroups: const ['Ukuran', 'Level Es', 'Level Gula'],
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
  expect(tester.takeException(), isNull);
}

void main() {
  testWidgets('label BARU rata kiri, bukan di tengah', (tester) async {
    await _buka(tester, const Size(1280, 800));

    final label = tester.getRect(find.text('BARU'));
    final dialog = tester.getRect(find
        .descendant(
            of: find.byType(AlertDialog), matching: find.byType(Material))
        .first);

    // Tepi kirinya jauh lebih dekat ke tepi kiri dialog daripada ke
    // tengahnya. Diukur begitu, bukan dengan angka mutlak, supaya
    // tesnya tidak ikut rusak saat jarak isi dialognya diubah.
    final ketengah = (dialog.center.dx - label.left).abs();
    final kekiri = label.left - dialog.left;
    expect(kekiri, lessThan(ketengah),
        reason: 'label masih terdorong ke tengah dialog');
    expect(kekiri, lessThan(40), reason: 'label tidak menempel tepi kiri');
  });

  testWidgets('pilihan level rata kiri, segaris dengan nama kelompoknya',
      (tester) async {
    await _buka(tester, const Size(1280, 800));

    for (final kelompok in ['Ukuran', 'Level Es', 'Level Gula']) {
      final judul = tester.getRect(find.text(kelompok));
      // Diukur dari KOTAK chip-nya, bukan tulisan di dalamnya: chip
      // yang terpilih menyisipkan centang di depan labelnya, jadi
      // tulisannya mundur sendiri walau kotaknya sudah rata kiri.
      final chip = tester.getRect(find
          .descendant(
            of: find.ancestor(
              of: find.text(kelompok),
              matching: find.byType(Column),
            ).first,
            matching: find.byType(ChoiceChip),
          )
          .first);
      expect(chip.left - judul.left, lessThan(12),
          reason: 'pilihan $kelompok terdorong jauh dari tepi kiri');
    }
  });
}
