import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Nomor build tidak boleh turun di bawah yang sudah beredar.
///
/// APK `--split-per-abi` menambahkan offset ke versionCode: +1000 untuk
/// armeabi-v7a, +2000 untuk arm64-v8a. Beberapa APK arm64 sempat
/// dibagikan langsung, dan yang terpasang dari sana bernomor 2167.
///
/// Android menolak memasang versionCode yang lebih kecil daripada yang
/// terpasang — dan yang terlihat orangnya cuma "App not installed",
/// tanpa satu pun alasan. Rilis 3.14.0 bernomor 168 tertolak persis
/// karena itu.
void main() {
  /// Nomor tertinggi yang pernah sampai ke HP orang.
  const sudahBeredar = 2167;

  test('nomor build melewati yang sudah terpasang', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final m = RegExp(r'^version: [0-9.]+\+(\d+)', multiLine: true)
        .firstMatch(pubspec);
    expect(m, isNotNull, reason: 'Baris version: tidak terbaca.');

    final nomor = int.parse(m!.group(1)!);
    expect(nomor, greaterThan(sudahBeredar),
        reason: 'Build $nomor akan ditolak Android sebagai penurunan '
            'versi di HP yang memasang APK split (versionCode '
            '$sudahBeredar). Yang terlihat orangnya cuma '
            '"App not installed".');
  });

  test('rilis tidak lagi memakai --split-per-abi', () {
    // Offset-nya lahir dari sana. Dipakai lagi, nomor rilis berikutnya
    // akan tertinggal lagi di belakang APK yang dibagikan.
    final rilis = File('scripts/release.sh').readAsStringSync();
    expect(rilis, isNot(contains('--split-per-abi')));
    final gradle = File('android/app/build.gradle').readAsStringSync();
    expect(gradle, contains('abiFilters'));
  });
}
