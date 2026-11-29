import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_app/utils/tutup_layar.dart';

/// Layar yang menutup dirinya sendiri harus memeriksa apakah ada yang
/// bisa ditutup.
///
/// Konsol web tidak mendorong layarnya ke atas apa pun: WebShellScreen
/// menaruh layar yang dipilih langsung di `body`. Di sana `pop()`
/// mencabut satu-satunya rute, dan yang tersisa Navigator kosong —
/// digambar PUTIH. Yang terlihat orang: menekan Kirim membuat seluruh
/// aplikasinya jadi halaman putih.
void main() {
  testWidgets('tidak menutup apa pun kalau tidak ada di bawahnya',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () => tutupLayar(context),
              child: const Text('Selesai'),
            ),
          ),
        ),
      ),
    ));

    await tester.tap(find.text('Selesai'));
    await tester.pumpAndSettle();

    // Layarnya masih berdiri — bukan halaman putih.
    expect(find.text('Selesai'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('tetap menutup kalau memang didorong', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (awal) => Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () => Navigator.of(awal).push(
                MaterialPageRoute(
                  builder: (ctx) => Scaffold(
                    body: Center(
                      child: ElevatedButton(
                        onPressed: () => tutupLayar(ctx),
                        child: const Text('Selesai'),
                      ),
                    ),
                  ),
                ),
              ),
              child: const Text('Buka'),
            ),
          ),
        ),
      ),
    ));

    await tester.tap(find.text('Buka'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Selesai'));
    await tester.pumpAndSettle();

    expect(find.text('Buka'), findsOneWidget);
    expect(find.text('Selesai'), findsNothing);
  });

  test('tombolnya berhenti berputar saat layarnya tidak bisa ditutup', () {
    // Keadaan "sedang mengirim" dulu tidak pernah dipulihkan karena
    // layarnya selalu hilang bersama keadaannya. Di konsol web layarnya
    // tinggal — dan tombol yang berputar selamanya membuat orang
    // menekannya lagi, lalu pengumumannya terkirim dua kali.
    final isi =
        File('lib/screens/publish_announcement_screen.dart').readAsStringSync();
    expect(isi, contains('final tertutup = navigator.canPop();'));
    expect(isi, contains('if (!tertutup && mounted)'));
    // Dan kolomnya dikosongkan: formulir yang masih berisi pengumuman
    // yang baru saja terkirim mengundang pengiriman kedua yang sama.
    expect(isi, contains('_titleCtrl.clear()'));
    expect(isi, contains('_bodyCtrl.clear()'));
  });

  test('layar pengumuman memakainya', () {
    // Inilah yang dilaporkan: mengirim pengumuman dari KaataGo Admin di
    // web membuat layarnya putih.
    final isi =
        File('lib/screens/publish_announcement_screen.dart').readAsStringSync();
    expect(isi, contains('tutupLayarDari(navigator)'));
    expect(isi, isNot(contains('navigator.pop();')));
  });
}
