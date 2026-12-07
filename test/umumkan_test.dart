import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Menerbitkan pengumuman adalah satu-satunya langkah rilis yang tidak
/// bisa dibatalkan.
///
/// Aset di GitHub bisa diganti dalam satu menit. Notifikasi yang sudah
/// mendarat di layar orang tetap di sana — menyuruh mereka memasang
/// versi yang mungkin baru saja ditarik. Itu sebabnya langkah ini
/// dipisah dari `tool/rilis.sh`, dan itu sebabnya penjaga-penjaga di
/// bawah ada.
void main() {
  final skrip = File('tool/umumkan.sh');
  final isi = skrip.readAsStringSync();

  // Komentarnya menyebut nama kolom, nama berkas SQL, dan kata
  // "service_role" untuk menjelaskan kenapa TIDAK dipakai. Menegaskan
  // sesuatu "tidak disebut" pada teks mentah berarti tes ini jatuh
  // karena penjelasannya sendiri.
  final kode = isi
      .split('\n')
      .where((b) => !b.trimLeft().startsWith('#'))
      .join('\n');

  test('skripnya ada dan bisa dijalankan', () {
    expect(skrip.existsSync(), isTrue);
    final mode = skrip.statSync().mode & 0x49; // --x--x--x
    expect(mode, isNot(0), reason: 'tool/umumkan.sh harus chmod +x');
  });

  group('penjaga sebelum apa pun terkirim', () {
    test('menolak kalau naskahnya tidak ada', () {
      // Tanpa ini, naskah yang salah nama jadi pengumuman berjudul
      // kosong.
      expect(kode, contains(r'if [ ! -f "$NASKAH" ]; then'));
      expect(kode, contains('rilis/${'\$'}{VERSI}.md'));
    });

    test('menolak kalau isinya kosong', () {
      // Judulnya tidak lagi bisa kosong: ia dibakukan dari versinya,
      // bukan diambil dari baris pertama naskah. Yang tersisa untuk
      // dijaga cuma isinya -- naskah kosong jadi pengumuman berjudul
      // benar yang tidak mengatakan apa pun.
      expect(kode, contains(r'${ISI// }'));
    });

    test('judulnya satu bentuk, dan versinya ikut rilisnya', () {
      // Baris pertama naskah dulu jadi judul, dan hasilnya judul
      // seperti "Pembaruan 3.24.4 -- saldo non-tunai yang hilang, dan
      // kartu QR yang tidak lagi polos": terpotong di tengah di kotak
      // masuk dan di notifikasi, jadi yang terbaca merchant separuh
      // kalimat yang berhenti tanpa sebab.
      expect(kode,
          contains(r'JUDUL="Pembaruan KaataGo ${VERSI} sudah tersedia"'));
      expect(kode, isNot(contains(r'JUDUL=$(head -1')));
    });

    test('baris pertama naskah tidak hilang', () {
      // Dulu dipotong jadi judul. Sekarang judulnya dibuat sendiri, jadi
      // baris itu harus tetap ikut sebagai isi -- di situ biasanya
      // tertulis pokok pembaruannya.
      expect(kode, isNot(contains('tail -n +2')));
    });

    test('versinya harus cocok dengan pubspec', () {
      // Pengumuman yang menyebut versi yang tidak ada membuat orang
      // mencari pembaruan yang tidak akan pernah muncul.
      expect(kode, contains('pubspec.yaml'));
      expect(kode, contains(r'if [ "${PUBSPEC%%+*}" != "$VERSI" ]'));
    });

    test('APK-nya harus sudah ada di GitHub Releases', () {
      // Penjaga paling berguna di seluruh skrip. Urutan yang benar:
      // unggah, pasang di satu HP, baru umumkan.
      expect(kode, contains("curl -sIL -o /dev/null -w '%{http_code}'"));
      expect(kode, contains(r'if [ "$KODE" != "200" ]'));
      expect(kode, contains('rilis.sh'));
    });

    test('tidak bertanya apa pun — jadi penjaganya mendahului insert', () {
      // Konfirmasinya dihapus atas permintaan pemiliknya, 7 Des 2026.
      // Yang hilang bukan cuma satu prompt: sejak itu penjaga otomatis
      // di atas adalah satu-satunya yang berdiri di antara perintah
      // dan notifikasi di layar orang. Jadi urutannya yang dijaga.
      expect(kode, isNot(contains('read -r')));
      final insert = kode.indexOf('insert into app_announcements');
      for (final penjaga in [
        r'if [ ! -f "$NASKAH" ]; then',
        r'if [ "${PUBSPEC%%+*}" != "$VERSI" ]',
        r'if [ "$KODE" != "200" ]',
      ]) {
        expect(kode.indexOf(penjaga), inInclusiveRange(0, insert),
            reason: '$penjaga harus ada DAN mendahului insert');
      }
    });
  });

  group('tidak ada kunci baru yang perlu disimpan', () {
    test('menulis lewat supabase db query, bukan REST', () {
      // REST ke app_announcements butuh service_role — kunci yang
      // melewati SELURUH kebijakan RLS — demi satu insert. CLI memakai
      // sesi yang sudah masuk.
      expect(kode, contains('supabase db query --linked -f'));
      expect(kode, isNot(contains('/rest/v1/')));
    });

    test('tidak ada kunci atau token yang tertanam', () {
      for (final pola in [
        'service_role',
        'sb_secret_',
        'SUPABASE_SERVICE',
        'eyJhbGci',
        'ghp_',
      ]) {
        expect(kode, isNot(contains(pola)), reason: '$pola bocor di skrip');
      }
    });
  });

  group('bentuk barisnya', () {
    test('category update, audience all, download_url ke aset berversi', () {
      expect(kode, contains("'update',"));
      expect(kode, contains("'all',"));
      expect(kode, contains(r'releases/download/v${VERSI}/KaataGo-${VERSI}.apk'));
    });

    test('teksnya dibungkus dollar-quote, dan kebocorannya dijaga', () {
      // Teks pengumuman ditulis manusia: ada apostrof dan baris baru di
      // dalamnya. Petik tunggal yang di-escape dan lolos tidak membuat
      // perintahnya gagal — itu akan menyenangkan — tapi memotong
      // isinya di tengah kalimat dan tetap mengirimkannya.
      expect(kode, contains(r'\$jdl\$%s\$jdl\$'));
      expect(kode, contains(r'\$isi\$%s\$isi\$'));
      expect(kode, contains(r"*'$jdl$'*|*'$isi$'*)"));
    });
  });

  group('tidak melakukan yang bukan tugasnya', () {
    test('tidak mengunggah APK, tidak menyentuh git', () {
      // Itu tugas rilis.sh. Dua skrip yang sama-sama bisa merilis
      // berarti dua tempat yang harus diperbaiki saat urutannya salah.
      expect(kode, isNot(contains('uploads.github.com')));
      expect(kode, isNot(contains('git push')));
      expect(kode, isNot(contains('git commit')));
    });

    test('tidak menjalankan kosongkan_kolom_lama', () {
      // Yang paling merusak dari seluruh urutan rilis: kolom gambar
      // lama dikosongkan sebelum APK baru BEREDAR — bukan sebelum
      // diumumkan — membuat QRIS, logo, dan bukti setoran hilang dari
      // layar orang yang belum memperbarui.
      final jalan = RegExp(r'supabase db query[^\n]*kosongkan_kolom_lama');
      expect(jalan.hasMatch(kode), isFalse);
    });
  });

  group('naskah 3.24.1', () {
    final naskah = File('rilis/3.24.1.md');

    test('ada, dengan judul di baris pertama dan isi sesudahnya', () {
      expect(naskah.existsSync(), isTrue);
      final baris = naskah.readAsLinesSync();
      expect(baris.first.trim(), isNotEmpty);
      expect(baris.skip(1).where((b) => b.trim().isNotEmpty), isNotEmpty);
    });

    test('memberi tahu bahwa QR lama tetap bisa dipindai', () {
      // Perubahan yang paling mudah disalahpahami di rilis ini.
      // Merchant yang mengira QR-nya mati akan mencetak ulang semuanya.
      expect(naskah.readAsStringSync(), contains('TETAP'));
    });
  });
}
