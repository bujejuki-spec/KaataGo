import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Id penyewa platform tidak boleh ditulis di kode.
///
/// ── Apa yang pernah terjadi ─────────────────────────────────────────
///
/// Dulu nilainya konstanta teks `'kaatago'`, dan itu benar selama
/// `restaurants.id` masih teks. Sesudah kolomnya jadi uuid, setiap
/// layar keuangan KaataGo mengirim teks itu ke kolom uuid:
///
///   invalid input syntax for type uuid: "kaatago"
///
/// Yang menemukannya bukan tes maupun analyzer — keduanya diam, karena
/// bagi Dart itu String yang sah. Yang menemukannya orang yang menekan
/// Simpan di layar Rekening KaataGo.
///
/// ── Kenapa uuid-nya juga tidak boleh ditulis ────────────────────────
///
/// Godaan perbaikannya adalah menempelkan uuid hasil migrasi. Itu gagal
/// lebih sunyi lagi: nilainya berbeda di produksi, di proyek lama, dan
/// di basis data mana pun yang dibangun dari `JALANKAN-INI.sql`, dan
/// kalau salah ia tidak error — ia menunjuk merchant lain. Jadi yang
/// dijaga di sini bukan "jangan teks", melainkan "jangan ditulis".
void main() {
  final lib = Directory('lib')
      .listSync(recursive: true)
      .whereType<File>()
      .where((f) => f.path.endsWith('.dart'))
      .toList();

  /// Isi berkas tanpa komentar — komentar memang menyebut keduanya,
  /// dan justru harus boleh, karena di situlah sejarahnya dijelaskan.
  String kode(File f) => f
      .readAsStringSync()
      .replaceAll(RegExp(r'^\s*///.*$', multiLine: true), '')
      .replaceAll(RegExp(r'^\s*//.*$', multiLine: true), '');

  test('tidak ada slug teks "kaatago" sebagai id resto', () {
    for (final f in lib) {
      expect(kode(f), isNot(contains("'kaatago'")), reason: f.path);
    }
  });

  test('tidak ada uuid yang ditulis di kode', () {
    // Bentuk uuid apa pun. Di aplikasi ini id selalu datang dari
    // server; satu pun yang tertulis di kode adalah nilai yang akan
    // basi tanpa memberi tahu siapa-siapa.
    final uuid = RegExp(
        r"'[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-"
        r"[0-9a-fA-F]{4}-[0-9a-fA-F]{12}'");
    for (final f in lib) {
      final cocok = uuid.allMatches(kode(f)).map((m) => m.group(0)).toList();
      expect(cocok, isEmpty, reason: '${f.path}: $cocok');
    }
  });

  test('konstanta lamanya benar-benar hilang', () {
    for (final f in lib) {
      expect(kode(f), isNot(contains('kPlatformRestoId')), reason: f.path);
    }
  });

  test('yang dipakai penanda is_platform, bukan nama', () {
    final isi = File('lib/db/resto_platform.dart').readAsStringSync();
    expect(isi, contains("eq('is_platform', true)"));
    // Bukan dicari lewat namanya: nama bisa diganti dari layar mana
    // pun, penandanya tidak.
    expect(isi, isNot(contains("eq('name'")));
  });

  group('anti-kosong', () {
    test('berkasnya memang terbaca', () {
      // Daftar kosong membuat setiap perulangan di atas tidak berjalan
      // sama sekali, dan semuanya lulus tanpa memeriksa apa pun.
      expect(lib.length, greaterThan(100));
      expect(lib.map((f) => f.path), contains('lib/db/resto_platform.dart'));
    });

    test('pembuang komentarnya tidak membuang kode', () {
      final isi = kode(File('lib/db/resto_platform.dart'));
      expect(isi, contains('class RestoPlatform'));
      expect(isi, contains('class PemuatRestoPlatform'));
    });
  });
}
