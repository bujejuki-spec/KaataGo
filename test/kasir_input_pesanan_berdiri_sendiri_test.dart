import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

/// "Kasir / Input Pesanan" tidak pernah di dalam grup.
///
/// Inilah layar yang dibuka sepanjang jam buka. Menaruhnya di balik
/// satu ketukan tambahan berarti membuka grup yang sama ratusan kali
/// sehari untuk sampai ke layar yang sama.
///
/// Kasir dan owner sudah menaruhnya di tingkat teratas; admin sempat
/// menyimpannya di dalam grup Penjualan, dan bedanya tidak pernah
/// berbunyi — menunya ada, bisa dibuka, cuma satu lapis lebih dalam di
/// satu peran saja.
void main() {
  /// Isi `tiles: () => [...]` sebuah HubGroupTile, digabung jadi satu
  /// teks — inilah yang berarti "di dalam grup".
  String isiSemuaGrup(String kode) {
    final rapat = kode.replaceAll(RegExp(r'\s+'), ' ');
    final hasil = StringBuffer();
    var i = 0;
    while (true) {
      i = rapat.indexOf('tiles: () => [', i);
      if (i < 0) break;
      var dalam = 1;
      var j = i + 'tiles: () => ['.length;
      while (j < rapat.length && dalam > 0) {
        if (rapat[j] == '[') dalam++;
        if (rapat[j] == ']') dalam--;
        j++;
      }
      hasil.write(rapat.substring(i, j));
      i = j;
    }
    return hasil.toString();
  }

  for (final layar in const [
    'admin_home_screen',
    'kasir_home_screen',
    'owner_home_screen',
  ]) {
    group(layar, () {
      final kode = File('lib/screens/$layar.dart').readAsStringSync();

      test('menunya ada', () {
        expect(kode, contains("title: 'Kasir / Input Pesanan'"));
      });

      test('tidak di dalam grup mana pun', () {
        expect(isiSemuaGrup(kode),
            isNot(contains("title: 'Kasir / Input Pesanan'")),
            reason: 'dibuka ratusan kali sehari; jangan disembunyikan '
                'di balik satu ketukan tambahan');
      });
    });
  }

  test('grup Penjualan admin tidak lagi menjanjikan input pesanan', () {
    // Subtitle yang menyebut isinya padahal isinya sudah pindah
    // menyuruh orang membuka grup untuk mencari yang tidak ada di
    // dalamnya.
    final kode = File('lib/screens/admin_home_screen.dart').readAsStringSync();
    expect(kode, isNot(contains('Input pesanan, pesanan masuk')));
  });
}
