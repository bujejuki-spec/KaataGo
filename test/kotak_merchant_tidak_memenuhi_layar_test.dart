import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Kotak pilih-merchant tidak boleh memenuhi layar tablet mendatar.
///
/// Dipaku tingginya, di tablet yang dipegang mendatar (±720px, isinya
/// tinggal sekitar 600px) kotak ini memakan separuh layar dan bagian
/// di bawahnya — "Masa Berlaku" — tinggal terlihat satu baris di tepi.
///
/// Yang membuatnya buntu bukan cuma tingginya. Daftar di dalam kotak
/// adalah penggulir tersendiri, dan seretan yang mendarat di atasnya
/// TIDAK diteruskan ke formulir di luarnya. Kotak yang memenuhi layar
/// berarti nyaris tidak ada tempat tersisa untuk menyeret formulirnya,
/// jadi bagian bawahnya tidak bisa dicapai sama sekali.
void main() {
  const berkas = {
    'lib/screens/billing_discount_screen.dart': 300,
    'lib/screens/voucher_screen.dart': 240,
  };

  berkas.forEach((f, batas) {
    group(f, () {
      final kode =
          File(f).readAsStringSync().replaceAll(RegExp(r'\s+'), ' ');

      test('tingginya ikut tinggi layar, bukan dipaku', () {
        expect(kode, isNot(contains('BoxConstraints(maxHeight: $batas)')));
        expect(kode, contains('MediaQuery.sizeOf(context).height * 0.32'));
      });

      test('tetap punya batas atas dan batas bawah', () {
        // Tanpa batas bawah, layar yang sangat pendek menyisakan kotak
        // setinggi satu baris — daftar merchant yang tidak bisa dibaca.
        // Tanpa batas atas, layar desktop yang jangkung membuatnya
        // memanjang sampai bagian di bawahnya tergeser keluar lagi.
        expect(kode, contains('.clamp(160, $batas)'));
      });
    });
  });

  test('di tablet mendatar kotaknya menyisakan ruang untuk sisanya', () {
    // 720px tinggi layar → 230px. Dengan AppBar dan kolom di atasnya,
    // masih ada ratusan piksel tersisa untuk menyeret formulirnya.
    double tinggi(double layar, double batas) =>
        (layar * 0.32).clamp(160, batas).toDouble();

    expect(tinggi(720, 300), closeTo(230.4, 0.1));
    expect(tinggi(720, 300), lessThan(300));

    // Ponsel tegak: tidak lebih tinggi daripada sebelumnya.
    expect(tinggi(892, 300), lessThanOrEqualTo(300));

    // Layar sangat pendek tetap kebagian kotak yang bisa dibaca.
    expect(tinggi(400, 300), 160);

    // Desktop jangkung tetap kena batas atasnya.
    expect(tinggi(1400, 300), 300);
  });
}
