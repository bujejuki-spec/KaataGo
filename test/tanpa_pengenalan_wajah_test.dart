import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Absensi wajah dibuang, berikut seluruh bawaannya.
///
/// Layarnya sudah lama tidak terhubung ke mana pun — tidak ada satu
/// berkas pun yang mengimpornya. Tapi paketnya masih terdaftar di
/// pubspec, dan itu sudah cukup: model 23 MB dan empat pustaka native
/// tetap ikut dibungkus ke setiap APK. Membuang layar tidak membuang
/// isi APK; yang menentukan daftar paketnya.
///
/// Penjaga ini ada karena kembalinya tidak akan terlihat dari mana
/// pun. Menambahkan satu baris di pubspec membuat APK naik ~47 MB
/// tanpa satu galat, satu peringatan, atau satu tes merah.
void main() {
  final pubspec = File('pubspec.yaml').readAsStringSync();

  group('paketnya tidak kembali', () {
    for (final paket in const [
      'google_mlkit_face_detection',
      'tflite_flutter',
    ]) {
      test(paket, () {
        expect(pubspec, isNot(contains(paket)),
            reason: 'tidak dipakai satu baris kode pun, tapi menyeret '
                'pustaka native ke setiap APK');
      });
    }

    // camera dipakai HANYA oleh layar absen wajah. image_picker tetap
    // ada untuk memilih gambar, dan mobile_scanner untuk memindai QR.
    test('camera', () {
      expect(pubspec, isNot(contains(RegExp(r'^  camera:', multiLine: true))));
    });
  });

  test('modelnya tidak kembali', () {
    expect(Directory('assets/face').existsSync(), isFalse);
    expect(pubspec, isNot(contains('assets/face')));
  });

  test('tidak ada kode yang mengimpornya lagi', () {
    final tersangka = <String>[];
    for (final f in Directory('lib').listSync(recursive: true)) {
      if (f is! File || !f.path.endsWith('.dart')) continue;
      final isi = f.readAsStringSync();
      for (final p in const [
        'package:camera/',
        'package:google_mlkit_face_detection/',
        'package:tflite_flutter/',
      ]) {
        if (isi.contains(p)) tersangka.add('${f.path} → $p');
      }
    }
    expect(tersangka, isEmpty);
  });

  // Penjaga yang tidak pernah membaca apa pun selalu hijau.
  test('penjaga ini benar-benar membaca pubspec', () {
    expect(pubspec.length, greaterThan(1000));
    expect(pubspec, contains('mobile_scanner'));
  });
}
