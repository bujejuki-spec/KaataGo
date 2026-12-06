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

  /// Berkas yang MEMANG harus menyebut ref lama.
  ///
  /// `pindah_ref_proyek.sql` menulis ulang ref itu dan
  /// `periksa_proyek_lama.sql` mencarinya — keduanya harus menyebut yang
  /// jadi sasarannya. `arsip/` dan
  /// `LAMA-MENGOSONGKAN` adalah salinan apa yang dulu dijalankan,
  /// disimpan untuk dibaca, bukan untuk dijalankan lagi. Berkas tes ini
  /// sendiri jelas harus menyebutnya.
  bool dikecualikan(String jalur) =>
      jalur.endsWith('pindah_ref_proyek.sql') ||
      jalur.endsWith('periksa_proyek_lama.sql') ||
      jalur.contains('/arsip/') ||
      jalur.contains('LAMA-MENGOSONGKAN') ||
      jalur.endsWith('tidak_menunjuk_proyek_lama_test.dart');

  test('tidak ada acuan proyek lama di kode, skrip, SQL, maupun fungsi', () {
    // ── Kenapa supabase/ ikut diperiksa ──────────────────────────────
    //
    // Dulu bagian ini cuma membaca lib/ dan scripts/, dan lolos bersih
    // sementara dua acuan hidup duduk di luar jangkauannya: satu pemicu
    // push yang memanggil edge function proyek LAMA, dan selusin
    // perintah `supabase functions deploy --project-ref` di komentar
    // yang akan men-deploy ke proyek lama bagi siapa pun yang
    // mengikutinya.
    //
    // Komentar ikut dihitung dengan sengaja. Perintah deploy yang salah
    // proyek tidak kalah berbahaya dari kode yang salah proyek — yang
    // membedakan cuma siapa yang mengeksekusinya.
    final tersisa = <String>[];
    for (final dir in ['lib', 'scripts', 'supabase', 'test', 'web']) {
      final d = Directory(dir);
      if (!d.existsSync()) continue;
      for (final f in d.listSync(recursive: true)) {
        if (f is! File) continue;
        if (!RegExp(r'\.(dart|sh|py|sql|ts|js|html|json|yaml)$')
            .hasMatch(f.path)) {
          continue;
        }
        if (dikecualikan(f.path)) continue;
        if (f.readAsStringSync().contains(_refLama)) tersisa.add(f.path);
      }
    }
    expect(tersisa, isEmpty,
        reason: 'berkas ini masih menunjuk proyek lama: ${tersisa.join(", ")}');
  });

  test('penjaganya memeriksa sesuatu, bukan folder kosong', () {
    // Anti-kosong. Daftar folder yang salah ketik membuat tes di atas
    // lolos tanpa membaca satu berkas pun — penjaga yang sudah mati
    // tapi lampunya hijau.
    var jumlah = 0;
    for (final dir in ['lib', 'scripts', 'supabase', 'test']) {
      jumlah += Directory(dir)
          .listSync(recursive: true)
          .whereType<File>()
          .length;
    }
    expect(jumlah, greaterThan(200),
        reason: 'Cuma $jumlah berkas yang terbaca — jalur foldernya salah?');
  });

  test('landing page menunjuk proyek baru', () {
    // Dulu repo terpisah, dan justru karena terpisah ia terlewat:
    // halaman harga publik memanggil rpc/paket_publik dengan URL dan
    // kunci proyek lama sampai hari proyek itu dimatikan.
    //
    // Sekarang halamannya ada di repo ini, di web/landing-page/, jadi
    // tidak ada lagi alasan melewatkannya — dan tidak ada lagi
    // `existsSync` yang membuat tes ini lulus tanpa memeriksa apa pun.
    final web = File('web/landing-page/index.html');
    expect(web.existsSync(), isTrue,
        reason: 'landing page hilang dari web/landing-page/');
    final isi = web.readAsStringSync();
    expect(isi, isNot(contains(_refLama)),
        reason: 'Landing page masih memanggil proyek Supabase lama.');
    expect(isi, contains(SupabaseConfig.url),
        reason: 'Landing page dan aplikasi menunjuk proyek yang BERBEDA.');
  });
}
