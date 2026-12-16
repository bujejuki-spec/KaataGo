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
  // Dua tes, bukan satu yang berulang dua ukuran: dialog pertama masih
  // terbuka saat ukuran kedua dicoba, dan ketukan untuk membukanya
  // mendarat di tirai dialog yang sudah ada.
  for (final (nama, layar) in [
    ('tablet', const Size(1280, 800)),
    ('ponsel', const Size(400, 900)),
  ]) {
    testWidgets('di $nama, label menu berdiri di ATAS nominalnya',
        (tester) async {
      await _buka(tester, layar);

      // Kotak lencananya, bukan tulisan di dalamnya: kotaknya punya
      // jarak dalam 7 piksel, jadi tulisannya memang mulai lebih ke
      // kanan daripada tepi kotaknya.
      final label = tester.getRect(find
          .ancestor(of: find.text('BARU'), matching: find.byType(Container))
          .first);
      // .first: nominal yang sama muncul dua kali — di kepala dan di
      // subtotal bawah. Yang di kepala lebih dulu di pohonnya.
      final harga = tester.getRect(find.textContaining('18.000').first);

      // Di atas: label menyifati menunya, bukan angkanya. Di bawah
      // harga ia terbaca sebagai keterangan baris yang mendahuluinya.
      expect(label.bottom, lessThanOrEqualTo(harga.top),
          reason: 'label masih di bawah nominal');
      // Segaris kiri dengan nominalnya — hanya di tablet, karena di
      // sana nominalnya memang rata kiri. Di ponsel nominalnya rata
      // tengah (textAlign: center di kolom selebar dialog), jadi
      // menuntut keduanya bertemu di kiri berarti menuntut salah satu
      // pindah tanpa ada yang memintanya.
      if (nama == 'tablet') {
        expect((label.left - harga.left).abs(), lessThan(2),
            reason: 'label tidak segaris dengan nominal');
      } else {
        // Di ponsel yang dijaga tepi kirinya sendiri: lencana tetap
        // rata kiri, tidak ikut ke tengah bersama harganya.
        final dialog = tester.getRect(find
            .descendant(
                of: find.byType(AlertDialog), matching: find.byType(Material))
            .first);
        expect(label.left - dialog.left, lessThan(32),
            reason: 'lencana tidak lagi rata kiri di ponsel');
        expect(label.left, lessThan(harga.left),
            reason: 'lencana ikut ke tengah bersama harganya');
      }
    });
  }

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
    expect(
        kiri.reduce((a, b) => a > b ? a : b) -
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
