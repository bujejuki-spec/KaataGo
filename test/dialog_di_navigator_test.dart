import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_app/widgets/cangkang_menu.dart';
import 'package:pos_app/widgets/tombol_menu_cangkang.dart';

/// Dialog harus dibuka di navigator yang SAMA dengan yang menutupnya.
///
/// ── Bagaimana ini bisa rusak ─────────────────────────────────────────
///
/// `showDialog` secara bawaan memakai navigator AKAR
/// (`useRootNavigator: true`). Sebelum ada cangkang menu, navigator akar
/// memang satu-satunya navigator, jadi `Navigator.pop(context)` di dalam
/// dialognya selalu menutup dialog itu.
///
/// Sejak layar fitur hidup di dalam navigator BERSARANG milik cangkang,
/// keduanya berbeda: dialognya naik ke akar, sementara `pop` dengan
/// context layar menemukan yang bersarang — dan yang tertutup bukan
/// dialognya, melainkan layarnya sendiri.
///
/// Yang terlihat orang: menekan "Tambah" di Tambah Kategori tidak
/// menambah apa pun, dan dialognya tetap berdiri. Tidak ada galat, jadi
/// tidak ada yang bisa dicari.
void main() {
  test('tidak ada showDialog yang naik ke navigator akar diam-diam', () {
    final nakal = <String>[];
    for (final f in Directory('lib').listSync(recursive: true)) {
      if (f is! File || !f.path.endsWith('.dart')) continue;
      final isi = f.readAsStringSync();
      for (final m
          in RegExp(r'showDialog(?:<[^>]*>)?\(').allMatches(isi)) {
        // Potongan sampai `builder:` — tempat argumen navigatornya.
        final ekor = isi.substring(m.end);
        final batas = ekor.indexOf('builder:');
        final kepala = batas < 0 ? ekor : ekor.substring(0, batas);
        if (!kepala.contains('useRootNavigator')) {
          nakal.add('${f.path}: ${kepala.split('\n').first.trim()}');
        }
      }
    }
    expect(nakal, isEmpty,
        reason: 'showDialog tanpa useRootNavigator akan naik ke navigator '
            'akar, sementara pop-nya menemukan yang bersarang: $nakal');
  });

  testWidgets('dialog di dalam cangkang bisa ditutup oleh layarnya',
      (tester) async {
    // Inilah bentuk nyata bugnya: layar di dalam cangkang membuka
    // dialog, lalu menutupnya dengan context miliknya sendiri.
    String? hasil;

    await tester.pumpWidget(MaterialApp(
      home: CangkangMenu(
        namaOrang: 'Maman',
        labelPeran: 'Owner',
        beranda: (_) => Builder(
          builder: (layar) => Scaffold(
            appBar: AppBar(
              leading: const TombolMenuCangkang(),
              title: const Text('Kategori'),
            ),
            body: Center(
              child: ElevatedButton(
                onPressed: () async {
                  hasil = await showDialog<String>(
                    context: layar,
                    useRootNavigator: false,
                    builder: (_) => AlertDialog(
                      title: const Text('Tambah Kategori'),
                      actions: [
                        TextButton(
                          // Context LAYAR, bukan context dialog —
                          // persis seperti yang ditulis di puluhan
                          // layar aplikasi ini.
                          onPressed: () => Navigator.pop(layar, 'Kopi'),
                          child: const Text('Tambah'),
                        ),
                      ],
                    ),
                  );
                },
                child: const Text('Buka'),
              ),
            ),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Buka'));
    await tester.pumpAndSettle();
    expect(find.text('Tambah Kategori'), findsOneWidget);

    await tester.tap(find.text('Tambah'));
    await tester.pumpAndSettle();

    // Dialognya tertutup, nilainya kembali, dan LAYARNYA masih berdiri.
    expect(find.text('Tambah Kategori'), findsNothing);
    expect(hasil, 'Kopi');
    expect(find.text('Buka'), findsOneWidget);
  });
}
