import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_app/widgets/tombol_menu_cangkang.dart';

/// Nama di kepala layar Waiters rata kiri, bukan terdorong ke tengah.
///
/// ── Yang dilaporkan ──────────────────────────────────────────────────
///
/// "Waiters kan ga ada sidebar-nya, nama dia di aplikasi itu dibuat ke
/// kiri aja, kalau sekarang agak ketengah."
///
/// ── Sebabnya ─────────────────────────────────────────────────────────
///
/// `leading` yang berisi apa pun — termasuk `SizedBox.shrink()` — tetap
/// memesan jatah lebarnya di AppBar, 56 piksel. Yang terlihat: tidak
/// ada tombol, tapi judulnya terdorong masuk sejauh itu.
///
/// Waiters satu-satunya beranda di LUAR cangkang menu: tidak ada tombol
/// menu untuk digambar, dan tidak ada rute di bawahnya untuk panah
/// kembali.
void main() {
  /// Posisi kiri judul sebuah AppBar yang leading-nya diisi [pakai].
  Future<double> kiriJudul(
    WidgetTester tester, {
    required bool sebagaiRuteKedua,
  }) async {
    Widget layar(BuildContext context) => Scaffold(
          appBar: AppBar(
            leading: TombolMenuCangkang.atau(context),
            title: const Text('Gamskahfi'),
          ),
        );

    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (c) => sebagaiRuteKedua
            ? Scaffold(
                body: TextButton(
                  onPressed: () => Navigator.of(c).push(
                      MaterialPageRoute(builder: (c2) => layar(c2))),
                  child: const Text('buka'),
                ),
              )
            : layar(c),
      ),
    ));
    if (sebagaiRuteKedua) {
      await tester.tap(find.text('buka'));
      await tester.pumpAndSettle();
    }
    return tester.getTopLeft(find.text('Gamskahfi')).dx;
  }

  testWidgets('tanpa cangkang dan tanpa rute di bawahnya: rata kiri',
      (tester) async {
    final x = await kiriJudul(tester, sebagaiRuteKedua: false);
    // 16 adalah jarak tepi bawaan AppBar tanpa leading. Yang salah
    // sebelumnya 56 + sedikit — satu slot tombol yang kosong.
    expect(x, lessThan(24),
        reason: 'Namanya masih terdorong masuk sejauh satu slot tombol '
            'yang tidak menggambar apa-apa.');
  });

  testWidgets('sebagai rute kedua: panah kembali tetap ada', (tester) async {
    // Kebalikannya harus tetap benar. Dibuat null di semua keadaan,
    // layar yang dibuka dari layar lain kehilangan jalan pulangnya.
    final x = await kiriJudul(tester, sebagaiRuteKedua: true);
    expect(find.byType(BackButton), findsOneWidget);
    expect(x, greaterThan(40),
        reason: 'Judulnya harus memberi tempat untuk panah kembali.');
  });

  test('layar Waiters memakai `atau`, bukan widgetnya langsung', () {
    // Tanpa ini, mengembalikan `const TombolMenuCangkang()` ke layar
    // itu akan lolos kedua tes di atas — keduanya menguji AppBar buatan
    // tes, bukan layar sungguhannya.
    final chef =
        File('lib/screens/chef_home_screen.dart').readAsStringSync();
    expect(chef, contains('leading: TombolMenuCangkang.atau(context),'));
    expect(chef, isNot(contains('leading: const TombolMenuCangkang(),')));
  });
}
