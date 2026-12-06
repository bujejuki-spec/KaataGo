import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Rilis APK: urutannya yang menentukan, bukan langkahnya.
///
/// ── Dua langkah yang merusak kalau didahulukan ──────────────────────
///
/// 1. Mengumumkan pembaruan sebelum APK-nya terunggah membuat setiap
///    orang mengunduh 109 MB untuk memasang versi yang sudah mereka
///    punya. Pengumuman yang sudah terbit tidak bisa ditarik dari layar
///    orang — yang tersisa cuma pengumuman kedua yang menjelaskan yang
///    pertama.
///
/// 2. Mengosongkan kolom gambar lama sebelum APK baru BEREDAR — bukan
///    sebelum diumumkan — membuat QRIS, logo merchant, dan bukti
///    setoran hilang dari layar orang yang belum memperbarui.
///
/// `tool/rilis.sh` sengaja berhenti di depan keduanya.
void main() {
  final skrip = File('tool/rilis.sh');
  final isi = skrip.readAsStringSync();
  final pubspec = File('pubspec.yaml').readAsStringSync();
  final versi = RegExp(r'^version:\s*([0-9.]+)\+',
          multiLine: true)
      .firstMatch(pubspec)!
      .group(1)!;

  group('dua nama aset, dan keduanya wajib', () {
    test('KaataGo.apk — yang dicari aplikasi terpasang', () {
      // releases/latest/download/KaataGo.apk. Hilang = pembaruan dalam
      // aplikasi mati untuk semua orang, tanpa galat di mana pun.
      expect(isi, contains('"KaataGo.apk"'));
    });

    test('KaataGo-<versi>.apk — yang dipakai tombol Download', () {
      // Dipatok per versi supaya tautan yang sudah dibagikan tetap
      // hidup sesudah rilis berikutnya.
      expect(isi, contains(r'BERKAS="KaataGo-${VERSI}.apk"'));
    });
  });

  group('urutannya dijaga skripnya sendiri', () {
    int posisi(String p) => isi.indexOf(p);

    test('tes lengkap sebelum build', () {
      expect(posisi('flutter test'), lessThan(posisi('bangun_apk.sh')));
    });

    test('build sebelum unggah', () {
      expect(posisi('bangun_apk.sh'), lessThan(posisi('uploads.github.com')));
    });

    test('tautan landing page diperbarui SESUDAH unggah', () {
      // Tombol Download yang menunjuk rilis yang belum ada memberi 404
      // kepada calon merchant — orang yang paling tidak punya alasan
      // mencoba lagi.
      expect(posisi('uploads.github.com'), lessThan(posisi('var APK_URL')));
    });

    test('berhenti sebelum mengumumkan dan sebelum mengosongkan', () {
      // Keduanya keputusan, bukan perintah. Skrip yang mengerjakannya
      // sendiri berarti satu kali jalan tanpa berpikir sudah cukup
      // untuk merusak.
      //
      // Yang diperiksa MENJALANKAN, bukan menyebut: pesan penutup
      // skripnya memang harus menyebut keduanya, supaya yang
      // menjalankannya tahu apa yang tersisa.
      expect(isi, isNot(contains('supabase db query')),
          reason: 'skrip rilis tidak boleh menyentuh basis data');
      expect(isi, isNot(contains('insert into')),
          reason: 'pengumuman diterbitkan orang, bukan skrip');
      expect(isi, contains('Yang TIDAK dikerjakan skrip ini'));
      expect(isi, contains('kosongkan_kolom_lama'),
          reason: 'justru harus disebut di pesan penutupnya');
    });
  });

  group('rahasia tidak bocor', () {
    test('token dibaca dari berkas, tidak pernah jadi argumen', () {
      // Argumen perintah terbaca siapa pun di mesin itu lewat `ps`.
      expect(isi, contains(r'TOKEN=$(tr -d'));
      expect(isi, contains(r'Authorization: Bearer $TOKEN'));
      expect(isi, isNot(contains('ghp_')));
      expect(isi, isNot(contains('github_pat_')));
    });

    test('token tidak ikut ke repo', () {
      expect(isi, contains(r'$HOME/.config/kaatago/release-token'));
      final abai = File('.gitignore').readAsStringSync();
      expect(abai, isNot(contains('release-token')),
          reason: 'token memang di luar repo, bukan diabaikan di dalamnya');
    });
  });

  group('penjaga yang memeriksa hasilnya sendiri', () {
    test('menolak rilis kalau alamat QR tidak ikut ke dalam APK', () {
      // .env yang tidak terbaca menghasilkan APK dengan alamat bawaan,
      // dan itu baru ketahuan sesudah terpasang di ponsel orang — saat
      // QR yang dibuat menunjuk alamat lama.
      expect(isi, contains('.env tidak terbaca saat build'));
      // `grep -c`, bukan `grep -q`: yang kedua berhenti begitu ketemu,
      // `strings` mati kena SIGPIPE, dan `set -o pipefail` membacanya
      // sebagai pipeline gagal. Penjaganya menyala tepat saat
      // alamatnya ADA — satu rilis yang benar sudah ditolak karena
      // ini.
      expect(isi, contains(r'grep -cF "$HOST"'));
      expect(isi, isNot(contains(r'grep -q "$HOST"')));
    });

    test('menolak rilis dari pohon kerja yang kotor', () {
      // APK dari pohon kotor tidak sama dengan commit mana pun, dan
      // setahun lagi tidak ada cara tahu isinya apa.
      expect(isi, contains('git status --porcelain'));
    });
  });

  group('tautan di landing page sejalan dengan versinya', () {
    test('tombol Download menunjuk versi yang sedang dirilis', () {
      // Dua tempat yang menyebut nomor versi; yang tertinggal membuat
      // tombol Download memberi versi lama tanpa ada yang sadar.
      final web = File('web/landing-page/index.html').readAsStringSync();
      final url = RegExp(r'var APK_URL = "([^"]+)"').firstMatch(web)!.group(1)!;
      expect(url, contains('/v$versi/'),
          reason: 'pubspec $versi, tapi tombol Download menunjuk $url');
      expect(url, endsWith('KaataGo-$versi.apk'));
    });
  });
}
