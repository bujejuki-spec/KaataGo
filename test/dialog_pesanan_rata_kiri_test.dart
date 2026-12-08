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

/// Chip pertama milik satu kelompok level, benar-benar miliknya.
///
/// Dicari lewat kunci kelompoknya, bukan lewat "Column terdekat":
/// semua chip di dialog ini tinggal di satu Column yang sama, jadi
/// pencarian itu selalu menunjuk chip pertama SELURUH dialog — dan
/// tesnya lulus karena kebetulan, bukan karena benar.
///
/// Diukur dari KOTAK chip-nya, bukan tulisan di dalamnya: chip yang
/// terpilih menyisipkan centang di depan labelnya, jadi tulisannya
/// mundur sendiri walau kotaknya sudah rata kiri.
Rect _chipPertama(WidgetTester tester, String kelompok) => tester.getRect(find
    .descendant(
      of: find.byKey(ValueKey('level-$kelompok')),
      matching: find.byType(ChoiceChip),
    )
    .first);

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

  testWidgets('di tablet, pilihan level sebaris dengan nama kelompoknya',
      (tester) async {
    await _buka(tester, const Size(1280, 800));

    for (final kelompok in ['Ukuran', 'Level Es', 'Level Gula']) {
      final judul = tester.getRect(find.text(kelompok));
      final chip = _chipPertama(tester, kelompok);

      // Di kanannya, bukan di bawahnya. Sama persis masih benar:
      // tulisan namanya memenuhi kotak selebar 120 yang disediakan
      // untuknya, jadi tepi kanannya memang bertemu tepi kiri chip.
      expect(chip.left, greaterThanOrEqualTo(judul.right),
          reason: 'pilihan $kelompok masih bertumpuk di bawah namanya');
      // Dan sebaris: tengahnya ketemu.
      expect((chip.center.dy - judul.center.dy).abs(), lessThan(14),
          reason: 'pilihan $kelompok tidak sebaris dengan namanya');
    }

    // Tepi kiri pilihannya rata antar kelompok — itu seluruh gunanya
    // lebar nama kelompok ditetapkan, bukan mengikuti isinya.
    final kiri = [
      for (final k in ['Ukuran', 'Level Es', 'Level Gula'])
        _chipPertama(tester, k).left,
    ];
    expect(kiri.reduce((a, b) => a > b ? a : b) -
            kiri.reduce((a, b) => a < b ? a : b),
        lessThan(1),
        reason: 'tepi kiri pilihannya bergerigi antar kelompok');
  });

  testWidgets('di ponsel, pilihan level tetap bertumpuk dan rata kiri',
      (tester) async {
    await _buka(tester, const Size(400, 900));

    for (final kelompok in ['Ukuran', 'Level Es', 'Level Gula']) {
      final judul = tester.getRect(find.text(kelompok));
      final chip = _chipPertama(tester, kelompok);

      // Di bawahnya: dialog ponsel terlalu sempit untuk satu kolom
      // nama di kiri.
      expect(chip.top, greaterThan(judul.bottom - 1),
          reason: 'pilihan $kelompok naik ke samping namanya di ponsel');
      expect(chip.left - judul.left, lessThan(12),
          reason: 'pilihan $kelompok terdorong jauh dari tepi kiri');
    }
  });
}
