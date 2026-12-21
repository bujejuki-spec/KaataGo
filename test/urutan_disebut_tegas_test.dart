import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

/// Tiap `.order()` harus menyebut `ascending`.
///
/// Tanda tangannya di postgrest-dart adalah `bool ascending = false`,
/// jadi `.order('nama')` memberi Z-A — pada `select()` maupun pada
/// aliran realtime. Daftar Master Bank sempat tayang terbalik berbulan-
/// bulan karena itu, dan daftar karyawan, restoran, kode GL, banner
/// promo, serta grup level ikut terbalik tanpa ada yang menyadarinya.
///
/// Urutan yang salah tidak pernah bergalat. Ia cuma terlihat aneh, dan
/// orang menyangka memang begitu adanya.
void main() {
  test('tidak ada .order() yang bergantung pada default', () {
    final pelanggar = <String>[];

    for (final f in Directory('lib').listSync(recursive: true)) {
      if (f is! File || !f.path.endsWith('.dart')) continue;
      final baris = f.readAsLinesSync();

      for (var n = 0; n < baris.length; n++) {
        final b = baris[n];
        // Komentar bukan kode.
        if (b.trimLeft().startsWith('//')) continue;
        if (!b.contains('.order(')) continue;

        // `ascending` boleh ada di baris berikutnya kalau panggilannya
        // dipecah oleh pemformat.
        final cuplikan =
            baris.skip(n).take(3).join(' ');
        if (cuplikan.contains('ascending:')) continue;

        pelanggar.add('${f.path}:${n + 1}  ${b.trim()}');
      }
    }

    expect(pelanggar, isEmpty,
        reason: 'sebutkan `ascending:` secara tegas — termasuk saat '
            'memang mau menurun:\n${pelanggar.join('\n')}');
  });
}
