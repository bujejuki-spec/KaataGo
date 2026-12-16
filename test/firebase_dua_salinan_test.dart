import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Konfigurasi Firebase web ditulis di DUA tempat, dan keduanya harus
/// sama.
///
/// ── Kenapa dua ──────────────────────────────────────────────────────
///
/// `lib/firebase_web_options.dart` dipakai aplikasi Flutter-nya.
/// `web/firebase-messaging-sw.js` berjalan di luar aplikasi itu — ia
/// hidup sendiri di peramban dan tetap dibangunkan saat seluruh tab
/// KaataGo sudah ditutup, jadi konfigurasinya tidak bisa dibaca dari
/// kode Dart yang pada saat itu sudah tidak berjalan.
///
/// Duplikasinya tidak bisa dihilangkan, jadi yang bisa dilakukan
/// memastikan ia tidak berpisah.
///
/// ── Kenapa dijaga tes ───────────────────────────────────────────────
///
/// Berpisahnya tidak menghasilkan satu pun galat. Aplikasinya tetap
/// terbuka, login tetap jalan, notifikasi dengan tab terbuka tetap
/// muncul — yang hilang hanya notifikasi saat tabnya tertutup, yaitu
/// satu-satunya keadaan yang membuat notifikasi ada gunanya.
///
/// Dan itu keadaan yang paling jarang diuji orang sebelum rilis.
///
/// ── Kenapa BUKAN dipindah ke .env ───────────────────────────────────
///
/// Pernah diusulkan. `--dart-define` tidak sampai ke service worker —
/// ia bukan Dart. Memindahkan salinan Dart-nya saja berarti satu sisi
/// ikut lingkungan dan satu sisi tertulis di kode, yaitu persis
/// perpisahan yang dijaga berkas ini.
void main() {
  final dart = File('lib/firebase_web_options.dart').readAsStringSync();
  final sw = File('web/firebase-messaging-sw.js').readAsStringSync();

  /// Nilai sebuah medan, apa pun gaya kutipnya.
  String? nilai(String isi, String medan) =>
      RegExp("$medan:\\s*'([^']+)'").firstMatch(isi)?.group(1) ??
      RegExp('$medan:\\s*"([^"]+)"').firstMatch(isi)?.group(1);

  // measurementId sengaja tidak ikut: service worker tidak memakai
  // analytics, dan menuntutnya ada di sana berarti tes yang gagal
  // karena hal yang tidak dipakai.
  const medan = [
    'apiKey',
    'authDomain',
    'projectId',
    'storageBucket',
    'messagingSenderId',
    'appId',
  ];

  group('kedua salinan menyebut proyek yang sama', () {
    for (final m in medan) {
      test(m, () {
        final a = nilai(dart, m);
        final b = nilai(sw, m);
        expect(a, isNotNull,
            reason: '$m hilang dari firebase_web_options.dart');
        expect(b, isNotNull, reason: '$m hilang dari firebase-messaging-sw.js');
        expect(b, a,
            reason: '$m berbeda: aplikasinya "$a", service worker "$b". '
                'Notifikasi saat tab tertutup akan berhenti datang, '
                'tanpa satu pun galat.');
      });
    }
  });

  group('anti-kosong', () {
    test('keduanya memang terbaca', () {
      // Berkas yang pindah membuat seluruh tes di atas membandingkan
      // null dengan null dan lulus tanpa menjaga apa pun.
      expect(dart, contains('FirebaseOptions('));
      expect(sw, contains('firebase.initializeApp('));
      expect(nilai(dart, 'projectId'), isNotEmpty);
    });

    test('kunci VAPID ada — tanpa itu getToken di web selalu gagal', () {
      expect(dart, contains('kVapidKey'));
      expect(RegExp(r"kVapidKey\s*=\s*\n?\s*'(.{50,})'").hasMatch(dart), isTrue,
          reason: 'kunci VAPID kosong atau terpotong');
    });
  });

  group('rahasia tidak ikut ke sisi klien', () {
    test('tidak ada service account maupun server key', () {
      // Kunci Firebase Web memang dirancang terlihat. Yang di bawah
      // tidak: service account melewati seluruh pemeriksaan, dan ia
      // dipakai Edge Function dari sisi server.
      final isi = dart.replaceAll(RegExp(r'^\s*///.*$', multiLine: true), '') +
          sw.replaceAll(RegExp(r'^\s*//.*$', multiLine: true), '');
      for (final r in const [
        'private_key',
        'service_account',
        'BEGIN PRIVATE KEY',
        'AAAA', // awalan server key FCM lama
      ]) {
        expect(isi, isNot(contains(r)), reason: '$r tidak boleh di sisi klien');
      }
    });
  });
}
