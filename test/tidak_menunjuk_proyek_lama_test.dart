import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pos_app/supabase_config.dart';

/// Tidak boleh ada yang masih menunjuk proyek Supabase lama.
///
/// ── Kenapa ini dijaga ────────────────────────────────────────────────
///
/// Proyek lama masih hidup selama masa peralihan. Artinya acuan yang
/// tertinggal TIDAK gagal — ia berhasil, menulis ke database yang tidak
/// dibaca siapa pun. Pesanan mendarat di tempat yang salah, pengumuman
/// rilis terkirim ke kotak masuk yang tidak dibuka, dan tidak ada satu
/// pun galat yang memberitahukannya.
///
/// Baru ketahuan saat proyek lama dimatikan — dan saat itu yang hilang
/// bukan cuma jalurnya, tapi juga data yang terlanjur menumpuk di sana.
const _refLama = 'xizpwtycczigjhzxegen';

void main() {
  test('konfigurasi aplikasi menunjuk proyek baru', () {
    expect(SupabaseConfig.url, isNot(contains(_refLama)));
    expect(SupabaseConfig.url, startsWith('https://'));
    expect(SupabaseConfig.url, endsWith('.supabase.co'));
  });

  test('kunci yang ditanam di APK adalah kunci klien, bukan rahasia', () {
    // sb_secret_ / service_role melewati SELURUH RLS. Tertanam di APK,
    // siapa pun yang membongkarnya membaca data seluruh merchant.
    expect(SupabaseConfig.anonKey, isNot(startsWith('sb_secret_')));
    expect(SupabaseConfig.anonKey, isNot(contains('service_role')));
    expect(SupabaseConfig.anonKey, isNotEmpty);
  });

  test('tidak ada acuan proyek lama di kode maupun skrip', () {
    final tersisa = <String>[];
    for (final dir in ['lib', 'scripts']) {
      for (final f in Directory(dir).listSync(recursive: true)) {
        if (f is! File || !RegExp(r'\.(dart|sh|py)$').hasMatch(f.path)) {
          continue;
        }
        if (f.readAsStringSync().contains(_refLama)) tersisa.add(f.path);
      }
    }
    expect(tersisa, isEmpty,
        reason: 'berkas ini masih menunjuk proyek lama: ${tersisa.join(", ")}');
  });
}
