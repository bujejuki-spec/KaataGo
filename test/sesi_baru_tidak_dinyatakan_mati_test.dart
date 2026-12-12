import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Pelanggan memilih merchant, masuk, lalu dilempar kembali ke daftar
/// merchant. Percobaan kedua berhasil.
///
/// Sebabnya bukan di layar daftar merchant: baris sesi yang BELUM ADA di
/// server dibaca sebagai sesi yang SUDAH DIAKHIRI. `setResto` menulis
/// barisnya tanpa ditunggu, langganannya terpasang sepersekian detik
/// lebih awal, snapshot pertamanya kosong — dan sesi yang baru lahir
/// langsung dinyatakan mati.
///
/// Percobaan kedua berhasil karena sessionId-nya dipakai ulang dan
/// barisnya sudah sampai.
///
/// Tes ini menjaga perbedaan antara "belum diketahui" dan "sudah mati".
/// Keduanya mudah sekali menyatu lagi jadi satu `bool`.
void main() {
  final repo = File('lib/db/session_repository.dart').readAsStringSync();
  final layar =
      File('lib/screens/customer_home_screen.dart').readAsStringSync();

  test('watchActive membedakan belum diketahui dari sudah mati', () {
    expect(repo, contains('Stream<bool?> watchActive'),
        reason: 'Dengan `Stream<bool>` tidak ada tempat untuk "belum '
            'diketahui", dan satu-satunya nilai yang tersisa untuk '
            'baris kosong adalah false — artinya mati.');
    expect(repo, contains('rows.isEmpty ? null'));
    expect(repo.contains('rows.isEmpty ? false'), isFalse,
        reason: 'Inilah barisnya. Kosong berarti barisnya belum sampai, '
            'atau pelanggannya offline — bukan sesinya hangus.');
  });

  test('layar hanya bertindak atas penolakan yang tegas', () {
    final i = layar.indexOf('watchActive');
    expect(i, greaterThan(-1));
    final blok = layar.substring(i, (i + 700).clamp(0, layar.length));
    expect(blok, contains('active == false'),
        reason: '`!active` memperlakukan null sama dengan false, yang '
            'mengembalikan bug ini lewat pintu lain.');
    expect(blok.contains('if (!active'), isFalse);
    expect(blok, contains('applyRemoteEnded'));
  });
}
