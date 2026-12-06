import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pos_app/kunci_bangun.dart';
import 'package:pos_app/supabase_config.dart';
import 'package:pos_app/utils/tautan_meja.dart';

/// Konfigurasi ditentukan saat membangun, bukan ditulis di kode.
///
/// ── Kenapa dijaga tes ───────────────────────────────────────────────
///
/// Pernah terjadi: konsol web tayang berbulan-bulan menunjuk proyek
/// Supabase yang sudah ditinggalkan, karena nilainya tertulis di
/// `supabase_config.dart` dan tidak ada yang sadar berkas itulah yang
/// menentukannya. Yang menemukannya tagihan egress di proyek yang
/// seharusnya sudah tidak dipakai.
///
/// Yang paling mudah membatalkan perbaikan itu bukan penghapusan, tapi
/// kemudahan: satu orang yang butuh cepat menulis ulang nilainya
/// langsung sebagai `const`, dan semuanya kembali seperti semula tanpa
/// ada yang gagal.
void main() {
  // Dua berkas, karena kuncinya tersebar di keduanya: yang tentang
  // Supabase di satu, yang tercetak ke stiker di satu lagi.
  final kode = File('lib/supabase_config.dart').readAsStringSync() +
      File('lib/utils/tautan_meja.dart').readAsStringSync();
  final tanpaKomentar =
      kode.replaceAll(RegExp(r'^\s*///.*$', multiLine: true), '');

  group('tiap kunci dibaca dari lingkungan', () {
    for (final k in kKunciBangun) {
      test(k, () {
        expect(tanpaKomentar, contains("'$k',"),
            reason: '$k tidak lagi dibaca dari --dart-define');
      });
    }

    test('tidak ada nilai yang ditulis langsung sebagai const', () {
      // `static const url = 'https://...'` adalah bentuk yang
      // dipakai sebelum ini, dan bentuk yang akan dipakai lagi oleh
      // siapa pun yang sedang buru-buru.
      expect(tanpaKomentar, isNot(matches(RegExp(r"static const \w+ = '"))));
      expect(tanpaKomentar, isNot(matches(RegExp(r"^const kAlamatWeb = '",
          multiLine: true))));
    });
  });

  group('.env.example sejalan dengan kodenya', () {
    final contoh = File('.env.example').readAsStringSync();

    for (final k in kKunciBangun) {
      test('$k tercatat di .env.example', () {
        // Kunci yang ada di kode tapi tidak di contohnya adalah kunci
        // yang tidak akan pernah disetel siapa pun — dan diamnya
        // berarti aplikasi memakai nilai bawaan tanpa ada yang tahu.
        expect(contoh, contains('$k='), reason: '$k belum ada di .env.example');
      });
    }

    test('tidak ada kunci di contohnya yang tidak dikenal kode', () {
      final diContoh = RegExp(r'^([A-Z_]+)=', multiLine: true)
          .allMatches(contoh)
          .map((m) => m.group(1)!)
          .toSet();
      expect(diContoh, equals(kKunciBangun.toSet()));
    });

    test('skrip pembangun berhasil walau tidak ada kunci yang terisi', () {
      // `[ -n "$x" ] && printf …` mewariskan statusnya ke skrip: kunci
      // TERAKHIR yang kosong membuat skrip keluar dengan status 1, dan
      // pemanggilnya ikut gagal. Di mesin yang punya .env lengkap itu
      // tidak pernah terlihat — yang menemukannya build di CI, tempat
      // .env memang tidak ada. Satu build gagal karena ini.
      final skrip = File('tool/dart_define.sh').readAsStringSync();
      expect(skrip, isNot(contains(r'[ -n "$nilai" ] && printf')));
      expect(skrip.trimRight(), endsWith('exit 0'),
          reason: 'tanpa exit 0 di ujungnya, status keluarnya ikut '
              'perintah terakhir yang kebetulan berjalan');
    });

    test('skrip pembangun membaca kunci yang sama', () {
      // Skripnya punya daftarnya sendiri — bash tidak bisa membaca
      // konstanta Dart. Dua daftar untuk satu hal akan berpisah suatu
      // saat, dan yang menemukannya orang yang menyetel variabel yang
      // ternyata tidak diteruskan ke build.
      final skrip = File('tool/dart_define.sh').readAsStringSync();
      final baris = RegExp(r'^kunci=\((.*)\)$', multiLine: true)
          .firstMatch(skrip)
          ?.group(1);
      expect(baris, isNotNull, reason: 'daftar kunci di dart_define.sh hilang');
      expect(baris!.split(RegExp(r'\s+')).where((s) => s.isNotEmpty).toSet(),
          equals(kKunciBangun.toSet()));
    });
  });

  group('rahasia tidak ikut ke sini', () {
    test('tidak ada nama kunci rahasia di kode maupun contohnya', () {
      // Ketiga nilai yang dikelola di sini publik, dan memang ikut ke
      // bundel yang dilayani pengunjung. Yang di bawah TIDAK, dan
      // menaruhnya di sini berarti menyiarkannya — service role key
      // melewati seluruh kebijakan RLS.
      // Komentarnya dibuang dulu: peringatan "jangan taruh service
      // role key di sini" menyebut namanya, dan tes yang membaca
      // komentar akan gagal justru karena peringatannya ada.
      final isi = tanpaKomentar +
          File('.env.example')
              .readAsStringSync()
              .replaceAll(RegExp(r'^\s*#.*$', multiLine: true), '');
      for (final rahasia in const [
        'SERVICE_ROLE',
        'service_role',
        'CLIENT_SECRET',
        'XENDIT',
        'PUSH_HOOK_SECRET',
        'FCM_SERVICE_ACCOUNT',
      ]) {
        expect(isi, isNot(contains(rahasia)),
            reason: '$rahasia tidak boleh ada di konfigurasi sisi klien');
      }
    });

    test('.env tidak ikut ke git', () {
      final abai = File('.gitignore').readAsStringSync();
      expect(abai.split('\n').map((s) => s.trim()), contains('.env'));
    });
  });

  group('nilai bawaannya tetap ada', () {
    test('build tanpa define apa pun tetap menghasilkan aplikasi yang jalan',
        () {
      // Tanpa bawaan, satu orang yang lupa menyetel lingkungan
      // menghasilkan APK yang tidak bisa masuk sama sekali — dan
      // galatnya baru terlihat sesudah dipasang di ponsel orang.
      expect(SupabaseConfig.url, startsWith('https://'));
      expect(SupabaseConfig.anonKey, isNotEmpty);
      expect(SupabaseConfig.googleWebClientId,
          contains('.apps.googleusercontent.com'));
      // Bawaannya alamat stiker yang sudah tertempel — bukan alamat
      // yang baru, dan bukan kosong.
      expect(kAlamatWeb, 'https://bujejuki-spec.github.io/');
      expect(tanpaKomentar, contains('defaultValue'));
    });
  });
}
