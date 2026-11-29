import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Kasir yang tidak diberi menu Shift Kasir tidak disuruh membukanya.
///
/// Pil "belum buka shift" adalah perintah: ia menyuruh orangnya membuka
/// layar Shift Kasir. Kalau UAM mencabut menu itu, layarnya tidak bisa
/// dibuka sama sekali — dan pil yang menyuruh melakukan sesuatu yang
/// tidak mungkin dilakukan cuma menuduh orang lalai atas sesuatu yang
/// bukan urusannya.
void main() {
  final banner =
      File('lib/widgets/shift_berjalan_banner.dart').readAsStringSync();

  /// Kodenya saja, tanpa komentar.
  ///
  /// Versi pertama penjaga ini gagal pada KOMENTAR yang menjelaskan
  /// dirinya sendiri — ia melarang sebuah panggilan lalu menemukan
  /// namanya di kalimat yang menerangkan kenapa panggilan itu dilarang.
  String kodeSaja(String s) => s
      .split('\n')
      .where((b) => !b.trimLeft().startsWith('//'))
      .join('\n');

  test('pilnya mensyaratkan akses Shift Kasir', () {
    expect(banner, contains("auth.aksesMenu['Shift Kasir']"));
    expect(banner, contains('final kasir = auth.isKasir && bolehShift;'));
  });

  test('dibaca dari AuthProvider, bukan AksesMenu.of(context)', () {
    // Widget ini dipasang DI ATAS AksesMenu di pohon widget — lihat
    // main.dart. Context-nya tidak akan pernah menemukannya, dan
    // pemeriksaan yang selalu menjawab "boleh" bukan pemeriksaan.
    expect(kodeSaja(banner), isNot(contains('AksesMenu.of(context)')));
    expect(kodeSaja(banner), isNot(contains('bolehLihatMenu(')));

    final main = File('lib/main.dart').readAsStringSync();
    expect(main.indexOf('ShiftBerjalanBanner'),
        lessThan(main.indexOf('AksesMenu(')),
        reason: 'Kalau AksesMenu naik ke atas banner, pembacaannya boleh '
            'pindah ke context — tapi selama ia di bawah, tidak.');
  });

  test('yang tidak dipetakan tetap dianggap boleh', () {
    // Sama dengan seluruh fitur akses menu: yang tidak jelas jatuh ke
    // "boleh", bukan ke "tertutup".
    expect(banner, contains('?? TingkatAkses.ubah'));
  });
}
