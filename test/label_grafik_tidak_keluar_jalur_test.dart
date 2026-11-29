import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_app/widgets/grafik_laporan.dart';

/// Label tanggal di grafik tren tidak boleh menggantung ke luar.
///
/// Label digambar TERPUSAT di bawah titiknya. Titik pertama dan
/// terakhir duduk persis di tepi sumbu, jadi separuh tulisannya jatuh
/// di luar area grafik — paling parah pada rentang pendek berisi dua
/// titik, di mana kedua labelnya mepet ke tepi kartu.
/// Memeriksa SETIAP salinan label itu, bukan yang pertama saja.
///
/// fl_chart menggambar sebagian labelnya dua kali — satu terlihat, satu
/// untuk pengukuran. Mengambil yang pertama berarti separuh peluang
/// memeriksa yang salah, dan penjaga yang benar separuh waktu tidak
/// menjaga apa pun.
void periksa(WidgetTester tester, String teks, Rect kotak) {
  final f = find.text(teks);
  expect(f, findsAtLeastNWidgets(1), reason: teks);
  for (final e in f.evaluate()) {
    // Diukur dari render object-nya langsung. Mencarinya lagi lewat
    // find.byWidget mengembalikan salinan yang mana saja, karena dua
    // Text berisi tulisan sama tidak bisa dibedakan dengan cara itu —
    // dan yang terukur lalu bukan yang dimaksud.
    final box = e.renderObject! as RenderBox;
    final r = box.localToGlobal(Offset.zero) & box.size;
    expect(r.left, greaterThanOrEqualTo(kotak.left),
        reason: '$teks menggantung di kiri');
    expect(r.right, lessThanOrEqualTo(kotak.right),
        reason: '$teks menggantung di kanan');
  }
}

void main() {
  Future<Rect> gambar(
    WidgetTester tester, {
    required List<double> nilai,
    required List<String> label,
    Size layar = const Size(1280, 800),
  }) async {
    tester.view.physicalSize = layar;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Center(
          child: SizedBox(
            width: layar.width * 0.78, // selebar kartu laporannya
            height: 240,
            child: GrafikTren(
              nilai: nilai,
              label: label,
              format: (v) => v.toStringAsFixed(0),
            ),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    return tester.getRect(find.byType(GrafikTren));
  }

  testWidgets('rentang dua titik: kedua label tetap di dalam grafik',
      (tester) async {
    // Persis keadaan yang dilaporkan: Mingguan, dua minggu.
    final kotak = await gambar(
      tester,
      nilai: const [12, 4],
      label: const ['23 Nov', '30 Nov'],
    );

    for (final teks in const ['23 Nov', '30 Nov']) {
      periksa(tester, teks, kotak);
    }
  });

  testWidgets('deret panjang: label ujungnya juga di dalam', (tester) async {
    final kotak = await gambar(
      tester,
      nilai: [for (var i = 0; i < 30; i++) (i % 7) * 1000.0],
      label: [for (var i = 1; i <= 30; i++) '$i Nov'],
    );

    // Yang pertama dan yang terakhir selalu digambar — sisanya
    // dijarangkan sampai muat.
    for (final teks in const ['1 Nov', '30 Nov']) {
      periksa(tester, teks, kotak);
    }
  });

  testWidgets('satu titik saja tidak membuatnya rusak', (tester) async {
    // Rentang satu hari: lebar sumbunya nol sebelum diberi ruang, dan
    // pembagian dengan nol di dalam grafiknya menggambar kotak kosong
    // di tempat laporannya.
    final kotak = await gambar(
      tester,
      nilai: const [5000],
      label: const ['30 Nov'],
    );
    periksa(tester, '30 Nov', kotak);
  });

  testWidgets('di layar ponsel pun tetap di dalam', (tester) async {
    final kotak = await gambar(
      tester,
      nilai: const [12, 4],
      label: const ['23 Nov', '30 Nov'],
      layar: const Size(400, 880),
    );
    for (final teks in const ['23 Nov', '30 Nov']) {
      periksa(tester, teks, kotak);
    }
  });
}
