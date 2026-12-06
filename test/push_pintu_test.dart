import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Pintu masuk send-push: dua pengaturan yang saling bergantung.
///
/// ── Apa yang pernah terjadi ─────────────────────────────────────────
///
/// send-push dipanggil database lewat pg_net, jadi permintaannya tidak
/// membawa header Authorization. Supaya bisa masuk, verifikasi JWT
/// harus mati. Dulu itu diatur lewat bendera `--no-verify-jwt` saat
/// deploy — bendera yang tidak tercatat di mana pun, jadi ia hilang
/// begitu ada yang memasang ulang tanpa mengetiknya.
///
/// Itu terjadi 5 Desember 2026. Gerbang Supabase mulai menolak 401
/// sebelum fungsinya sempat jalan, dan `perform net.http_post` tidak
/// membaca jawaban — jadi tidak ada yang berbunyi. Baris menumpuk di
/// push_outbox tanpa terkirim, dan yang menyadarinya orang yang
/// menunggu notifikasi yang tidak pernah datang.
///
/// ── Kenapa keduanya dijaga bersama ──────────────────────────────────
///
/// Mematikan verifikasi JWT berarti siapa pun yang tahu URL-nya bisa
/// memanggil fungsinya. Yang tersisa menjaganya cuma PUSH_HOOK_SECRET.
/// Dulu pemeriksaannya berbunyi `if (expected && ...)` — kalau
/// variabelnya belum diisi, ia dilewati seluruhnya. Dua pengaturan itu
/// saling menutupi: selama verify_jwt keliru menyala, pintu yang
/// terbuka tidak kelihatan.
///
/// Jadi yang dijaga di sini bukan masing-masing, melainkan bahwa
/// keduanya tidak pernah berpisah lagi.
void main() {
  final berkasFungsi =
      File('supabase/functions/send-push/index.ts').readAsStringSync();
  final config = File('supabase/config.toml').readAsStringSync();

  /// Kodenya saja. Komentar di berkas itu memang mengutip bentuk lama
  /// yang dilarang — di situlah sejarahnya dijelaskan — jadi kalau
  /// komentarnya ikut dibaca, tesnya gagal justru karena penjelasannya
  /// ada.
  final fungsi =
      berkasFungsi.replaceAll(RegExp(r'^\s*//.*$', multiLine: true), '');

  test('verifikasi JWT dimatikan di config.toml, bukan di bendera', () {
    // Tercatat di repo berarti tiap deploy memakainya, termasuk deploy
    // orang yang tidak tahu ceritanya.
    final i = config.indexOf('[functions.send-push]');
    expect(i, isNot(-1), reason: 'blok [functions.send-push] tidak ada');
    // Sampai blok berikutnya, supaya verify_jwt milik fungsi lain tidak
    // terbaca sebagai milik yang ini.
    var akhir = config.indexOf('\n[', i + 1);
    if (akhir == -1) akhir = config.length;
    expect(config.substring(i, akhir), contains('verify_jwt = false'));
  });

  test('tanpa PUSH_HOOK_SECRET fungsinya menolak, bukan mengizinkan', () {
    // Bentuk lamanya. Kalau ia kembali, pintunya kembali terbuka.
    expect(fungsi, isNot(contains('if (expected &&')));
    expect(fungsi, contains('if (!expected)'));
    // Dan penolakannya harus sebelum apa pun yang menyentuh body.
    final tolak = fungsi.indexOf('if (!expected)');
    final body = fungsi.indexOf('await req.json()');
    expect(tolak, lessThan(body));
  });

  test('rahasianya dibandingkan utuh, bukan sebagian', () {
    expect(fungsi,
        contains('req.headers.get("x-kaata-hook-secret") !== expected'));
  });

  test('trigger mengirim rahasia yang sama', () {
    final sql = File('supabase/push_trigger_pg_net.sql').readAsStringSync();
    expect(sql, contains("'x-kaata-hook-secret', v_config.secret"));
    // Trigger memang tidak mengirim Authorization — itu justru sebabnya
    // verify_jwt harus mati. Kalau suatu saat ia mengirimnya, tes ini
    // yang pertama memberi tahu bahwa ceritanya berubah.
    expect(sql, isNot(contains("'Authorization'")));
  });

  test('url-nya dibaca dari tabel, bukan ditulis di trigger', () {
    final sql = File('supabase/push_trigger_pg_net.sql').readAsStringSync();
    expect(sql, contains('url := v_config.function_url'));
  });

  group('anti-kosong', () {
    test('berkasnya memang terbaca', () {
      expect(berkasFungsi.length, greaterThan(5000));
      // Pembuang komentarnya tidak ikut membuang kodenya.
      expect(fungsi, contains('const expected = Deno.env.get'));
      expect(config.length, greaterThan(1000));
      expect(fungsi, contains('Deno.serve'));
    });
  });
}
