// Penjaga gerbang GDCPay.
//
// Gerbang memegang satu-satunya salinan kunci GDC untuk tiga aplikasi.
// Yang dijaga di sini: kunci tidak tersalin, token tidak tersimpan
// mentah, dan penandatanganannya tetap memakai modul yang sama dengan
// Edge Function — bukan salinan yang bisa menyimpang.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final gerbang = File('server/gdc-gerbang/gerbang.mjs').readAsStringSync();
  final kirim = File('server/gdc-gerbang/kirim.sh').readAsStringSync();
  final pasang = File('server/gdc-gerbang/pasang.sh').readAsStringSync();
  final terbitToken =
      File('server/gdc-gerbang/token-baru.mjs').readAsStringSync();

  group('Modul tanda tangan tidak bercabang', () {
    test('tidak ada salinan gdc.ts di dalam folder gerbang', () {
      // Dua salinan yang bisa berbeda adalah persis cara tanda tangan
      // mulai ditolak tanpa ada yang tahu sebabnya: GDC menjawab 401
      // tanpa menyebut bagian mana yang meleset.
      final folder = Directory('server/gdc-gerbang');
      final salinan = folder
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.ts'))
          .toList();
      expect(salinan, isEmpty,
          reason: 'modul bersama diambil saat dikirim, bukan disalin');
    });

    test('dikirim langsung dari supabase/functions/_shared', () {
      expect(kirim, contains('supabase/functions/_shared'));
      expect(kirim, contains('gdc.ts'));
      expect(kirim, contains('gdc_va.ts'));
    });

    test('gerbang mengimpor modul itu, bukan menulis kripto sendiri', () {
      expect(gerbang, contains('from "./bersama/gdc.ts"'));
      expect(gerbang, contains('tandaTanganToken'));
      expect(gerbang, contains('tandaTanganTransaksi'));
      expect(gerbang, isNot(contains('createSign')));
      expect(gerbang, isNot(contains('createHmac')));
    });

    test('Node yang dipasang cukup baru untuk memuat .ts', () {
      // Pelepasan tipe TypeScript baru jalan tanpa flag sejak Node
      // 22.18. Node 20 memuat gerbangnya sampai baris import, lalu mati.
      expect(pasang, contains('setup_24.x'));
      expect(pasang, contains(r'-lt 22'));
    });
  });

  group('Kunci dan token', () {
    test('kunci dibaca dari berkas, tidak pernah dari badan permintaan', () {
      expect(gerbang, contains('GDC_PRIVATE_KEY_FILE'));
      expect(gerbang, contains('readFileSync'));
    });

    test('kirim.sh tidak menyentuh private key', () {
      // Skrip yang menyentuh kunci menyentuhnya setiap kali dijalankan,
      // dan riwayat shell menyimpan setiap kali.
      expect(kirim, isNot(contains('gdc-private.pem')));
    });

    test('token disimpan sebagai sidik, bukan apa adanya', () {
      expect(terbitToken, contains("createHash(\"sha256\")"));
      expect(gerbang, contains("createHash(\"sha256\")"));
    });

    test('token dibandingkan tanpa bocor lewat waktu', () {
      expect(gerbang, contains('timingSafeEqual'));
    });

    test('menerbitkan token baru membatalkan yang lama', () {
      // Satu aplikasi satu token, supaya mencabut berarti benar-benar
      // mencabut.
      expect(terbitToken, contains('delete daftar[s]'));
    });

    test('berkas token hanya bisa dibaca pemiliknya', () {
      expect(terbitToken, contains('mode: 0o600'));
    });
  });

  group('Penjagaan permintaan', () {
    test('bank di luar daftar GDC ditolak sebelum memanggil GDC', () {
      expect(gerbang, contains('KODE_BANK[bank]'));
    });

    test('nominal pecahan dan nol ditolak', () {
      // Nominal rupiah disimpan sebagai integer. Pecahan yang lolos
      // sampai GDC jadi selisih sen yang baru ketahuan saat rekonsiliasi.
      expect(gerbang, contains('Number.isInteger(amount)'));
      expect(gerbang, contains('amount <= 0'));
    });

    test('X-External-Id wajib dan berpola', () {
      expect(gerbang, contains(r'/^[A-Za-z0-9._:-]{6,64}$/'));
    });

    test('alamat GDC selain gdc.co.id ditolak', () {
      expect(gerbang, contains(r'/^https:\/\/[a-z0-9.-]+\.gdc\.co\.id$/'));
    });

    test('badan permintaan dibatasi ukurannya', () {
      expect(gerbang, contains('64 * 1024'));
    });

    test('jatah permintaan dipisah per aplikasi', () {
      // Satu aplikasi yang mengamuk tidak boleh menghabiskan jatah dua
      // aplikasi lain.
      expect(gerbang, contains('lajuPerAplikasi'));
      expect(gerbang, contains('429'));
    });
  });

  group('Catatan', () {
    test('isi permintaan tidak pernah masuk catatan', () {
      // Di dalamnya ada nominal dan nomor VA.
      expect(gerbang, isNot(contains('console.log(badan')));
      expect(gerbang, isNot(contains('JSON.stringify(badan)')));
    });
  });
}
