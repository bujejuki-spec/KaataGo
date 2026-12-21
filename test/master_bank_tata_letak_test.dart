import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_app/widgets/kotak_cari.dart';

/// Kotak cari harus punya lebar yang benar-benar bisa dipakai.
///
/// Dulu ia berbagi baris dengan tombol "Get Latest" berlabel. Di layar
/// 360px medan carinya tinggal 83px — cukup untuk ikon kacanya saja,
/// teks petunjuknya terpotong habis — dan di layar yang lebih sempit
/// tombolnya sendiri terdorong keluar sampai hilang.
///
/// Tidak ada galat yang muncul untuk itu. Row memang mengecilkan yang
/// bisa dikecilkan lebih dulu, dan yang bisa dikecilkan adalah medan
/// teksnya; yang terlihat orang cuma kotak cari yang tidak bisa diketik
/// dan tombol yang "tidak ada".
void main() {
  testWidgets('medan cari dapat lebar penuh di layar HP', (t) async {
    t.view.physicalSize = const Size(360, 800);
    t.view.devicePixelRatio = 1.0;
    addTearDown(t.view.reset);

    final c = TextEditingController();
    addTearDown(c.dispose);

    await t.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            children: [
              KotakCari(
                controller: c,
                petunjuk: 'Cari nama, sandi, atau BIC',
                onUbah: (_) {},
                padding: EdgeInsets.zero,
              ),
            ],
          ),
        ),
      ),
    ));

    final medan = t.getRect(find.byType(TextField));
    // 360 dikurangi padding layar 12+12 = 336.
    expect(medan.width, greaterThan(300),
        reason: 'medan cari tergencet jadi ${medan.width.toStringAsFixed(0)}px');

    // Teks petunjuknya benar-benar terbaca, bukan cuma ada di pohon.
    expect(find.text('Cari nama, sandi, atau BIC'), findsOneWidget);
  });
}
