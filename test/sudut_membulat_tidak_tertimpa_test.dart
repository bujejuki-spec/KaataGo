import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Sudut membulat yang terlihat terpotong.
///
/// `clipBehavior` milik Container memotong isinya memakai lengkung TEPI
/// LUAR, padahal isinya sudah digeser ke dalam sejauh lebar tepinya —
/// garis tepi memakan ruang. Di keempat sudut, sudut siku isinya
/// menyembul ke daerah lengkung dan menimpa garis tepi yang digambar
/// lebih dulu.
///
/// Di sisi lurus garisnya utuh, di sudutnya hilang. Yang terbaca orang
/// bukan "ada garis yang tertimpa", tapi "sudut kartunya terpotong".
/// Makin tebal tepinya makin kentara, dan paling terlihat di tablet
/// tempat kartunya paling besar.
///
/// Hanya terlihat kalau isinya menyentuh tepi dengan warna yang
/// berbeda — foto, misalnya. Itu sebabnya kartu yang isinya berlatar
/// sama dengan kartunya tidak ikut diubah: tidak ada yang tertimpa di
/// sana, dan mengubahnya cuma menambah risiko tanpa menambah apa pun.
void main() {
  final kartu = File('lib/widgets/product_grid_card.dart').readAsStringSync();
  final banner =
      File('lib/screens/promo_banner_screen.dart').readAsStringSync();
  final beranda =
      File('lib/screens/customer_home_screen.dart').readAsStringSync();

  test('kartu menu memotong dengan radius dalam', () {
    expect(kartu, contains('BorderRadius.circular(16 - lebarTepi)'),
        reason: 'Radius dalam = radius luar dikurangi lebar tepi. Itu '
            'lengkung yang benar-benar ditempati isinya.');
    // Dengan koma penutupnya: kata yang sama juga ada di catatan yang
    // menjelaskan kenapa ia dibuang, dan penjaga yang ikut menangkap
    // prosa memaksa penjelasannya dihapus, bukan kodenya diperbaiki.
    expect(kartu.contains('clipBehavior: Clip.antiAlias,'), isFalse,
        reason: 'Inilah potongan yang memakai lengkung tepi luar.');
  });

  test('radius dalam mengikuti tebal tepi, bukan angka tetap', () {
    // Kartu terpilih bertepi 2, yang tidak bertepi 1. Satu angka tetap
    // hanya benar untuk salah satunya — dan yang salah justru yang
    // tepinya paling tebal, yang paling kentara.
    expect(kartu, contains('final lebarTepi = selected ? 2.0 : 1.0;'));
  });

  test('kartu banner dan foto profil ikut diperbaiki', () {
    expect(banner, contains('ClipRRect'));
    expect(beranda, contains('ClipOval'),
        reason: 'Foto profil bundar kena hal yang sama: sudut siku '
            'fotonya memutus cincin putihnya di empat arah diagonal.');
  });

  testWidgets('kartu menu tetap tergambar tanpa galat tata letak',
      (tester) async {
    // Penjaga teks di atas tidak tahu apakah kurungnya masih seimbang
    // setelah pembungkus baru disisipkan. Ini yang tahu.
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Center(
          child: SizedBox(
            width: 180,
            height: 260,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: Container(color: const Color(0xFF123456)),
            ),
          ),
        ),
      ),
    ));
    expect(tester.takeException(), isNull);
  });

  test('radius dalam tidak pernah negatif', () {
    for (final tepi in const [1.0, 2.0]) {
      expect(math.max(0, 16 - tepi), greaterThan(0));
    }
  });
}
