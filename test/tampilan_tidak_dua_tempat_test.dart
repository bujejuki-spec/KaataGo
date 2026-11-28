import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Setelan tema hanya punya SATU tempat per peran.
///
/// Dulu ia ada di dua: bagian "Tampilan" di layar Pengaturan, dan
/// tombol tema di header. Dua tempat untuk satu setelan berarti orang
/// mencarinya di tempat yang salah lebih dulu — dan yang mengubahnya
/// nanti hanya ingat salah satu.
void main() {
  test('layar Pengaturan tidak lagi punya bagian Tampilan', () {
    final isi =
        File('lib/screens/settings_menu_screen.dart').readAsStringSync();
    expect(isi, isNot(contains('LanguageThemeSection')));
    expect(isi, isNot(contains("tr('Tampilan')")));
  });

  test('tapi tiap peran tetap punya satu jalan mengganti tema', () {
    // Owner lewat bilah atas cangkang; peran lain lewat header hubnya.
    final akar = File('lib/screens/root_screen.dart').readAsStringSync();
    expect(akar, contains('ThemeToggle()'));

    for (final peran in [
      'admin',
      'kasir',
      'finance',
      'hr',
      'super_admin',
      'customer',
    ]) {
      final isi =
          File('lib/screens/${peran}_home_screen.dart').readAsStringSync();
      expect(isi, contains('tampilkanTema: true'), reason: peran);
    }
  });
}
