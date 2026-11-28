import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// APK rilis tidak membawa arsitektur emulator.
///
/// x86 dan x86_64 hanya dipakai emulator; tidak ada HP yang
/// menjalankannya. Ikut terbawa, mereka menambah 71 MB ke setiap
/// unduhan merchant — lebih dari sepertiga berkasnya adalah kode yang
/// tidak akan pernah dijalankan di perangkat yang memasangnya.
void main() {
  test('Gradle menyaring arsitekturnya', () {
    final gradle = File('android/app/build.gradle').readAsStringSync();
    expect(gradle, contains('abiFilters'));
    expect(gradle, contains("'armeabi-v7a', 'arm64-v8a'"));
    expect(gradle, isNot(contains("'x86'")));
  });

  test('HP 32-bit lama tetap kebagian', () {
    // arm64 saja akan memangkas 35 MB lagi, tapi APK yang menolak
    // dipasang di HP merchant adalah kegagalan yang jauh lebih mahal.
    final gradle = File('android/app/build.gradle').readAsStringSync();
    final blok = gradle.substring(gradle.indexOf('ndk {'));
    expect(blok.substring(0, blok.indexOf('}')), contains('armeabi-v7a'));
  });

  test('disetel di satu tempat, bukan dua', () {
    // Pustaka native pihak ketiga datang sebagai AAR; --target-platform
    // di baris perintah hanya menyaring milik Flutter sendiri, jadi
    // menyetelnya di sana memberi rasa aman yang keliru.
    final rilis = File('scripts/release.sh').readAsStringSync();
    expect(rilis, isNot(contains('--target-platform')));
  });
}
