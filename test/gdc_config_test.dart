// Penjaga keamanan setelan GDCPay.
//
// Yang dijaga di sini bukan tampilannya, melainkan dua hal yang kalau
// lolos berarti uang bisa dialihkan: alamat API yang boleh disimpan,
// dan tidak adanya medan kunci penandatangan di model ini.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pos_app/db/gdc_config_repository.dart';

void main() {
  group('Alamat API GDC', () {
    test('sandbox dan produksi GDC diterima', () {
      expect(
          KonfigGdc.galatAlamat('https://neo-sandbox-api.gdc.co.id'), isNull);
      expect(KonfigGdc.galatAlamat('https://neo-api.gdc.co.id'), isNull);
    });

    test('domain selain gdc.co.id DITOLAK', () {
      // Inilah penjaga yang paling penting: alamat yang bisa disunting
      // dari layar berarti akun super admin yang bocor bisa mengarahkan
      // panggilan pembayaran ke server penyerang yang menjawab "VA
      // terbit" sambil mencatat tiap nominal yang lewat.
      for (final jahat in [
        'https://gdc.co.id.penyerang.com',
        'https://penyerang.com',
        'https://neo-api.gdc.co.id.evil.net',
        'https://gdc-co-id.example.com',
      ]) {
        expect(KonfigGdc.galatAlamat(jahat), isNotNull, reason: jahat);
      }
    });

    test('http polos ditolak', () {
      expect(KonfigGdc.galatAlamat('http://neo-api.gdc.co.id'), isNotNull);
    });

    test('kosong ditolak', () {
      expect(KonfigGdc.galatAlamat('   '), isNotNull);
    });

    test('jalur di belakang domain ditolak', () {
      // Alamat dengan jalur bisa dipakai menyelipkan pengalihan.
      expect(
          KonfigGdc.galatAlamat('https://neo-api.gdc.co.id/../x'), isNotNull);
    });
  });

  group('Kunci penandatangan tidak pernah lewat sini', () {
    test('model tidak punya medan Client Secret maupun private key', () {
      final sumber =
          File('lib/db/gdc_config_repository.dart').readAsStringSync();
      // Disebut di komentar boleh — justru harus, supaya orang tahu ke
      // mana mencarinya. Yang tidak boleh: medan yang menyimpannya.
      final kode = sumber
          .split('\n')
          .where((b) =>
              !b.trimLeft().startsWith('//') && !b.trimLeft().startsWith('///'))
          .join('\n');
      for (final terlarang in [
        'clientSecret',
        'privateKey',
        'client_secret',
        'private_key',
      ]) {
        expect(kode, isNot(contains(terlarang)),
            reason: '$terlarang tidak boleh pernah tersimpan di tabel '
                'maupun terbaca aplikasi — tempatnya Supabase Secrets.');
      }
    });

    test('yang disimpan hanya empat medan', () {
      const k = KonfigGdc(
          baseUrl: 'https://neo-api.gdc.co.id',
          clientKey: 'ck',
          partnerId: 'pid',
          channelId: 'cid');
      expect(k.lengkap, isTrue);
      expect(k.sandbox, isFalse);
      expect(const KonfigGdc().lengkap, isFalse);
      expect(const KonfigGdc().sandbox, isTrue);
    });
  });

  group('SQL tabelnya', () {
    final berkas = File('supabase/gdc_config.sql').readAsStringSync();
    // Komentarnya dibuang dulu: berkas itu MENGUTIP `USING (true)`
    // milik setelan_platform sebagai pembanding, dan penjaga yang
    // membaca komentar akan berbunyi untuk kalimat yang justru
    // menjelaskan kenapa polanya dihindari.
    final sql = berkas
        .split('\n')
        .where((b) => !b.trimLeft().startsWith('--'))
        .join('\n');

    test('RLS dinyalakan', () {
      expect(sql, contains('enable row level security'));
    });

    test('TIDAK ADA kebijakan baca untuk umum', () {
      // setelan_platform punya `USING (true)` dan karenanya terbaca
      // siapa pun yang memegang anon key — dan anon key tertanam di
      // dalam APK. Satu baris seperti itu di sini menerbitkan Client
      // Key dan Partner ID ke setiap pengunduh aplikasi.
      expect(sql, isNot(contains('using (true)')));
      expect(sql, isNot(contains('USING (true)')));
      expect(sql, contains('is_super_admin()'));
    });

    test('alamat dibatasi domain gdc.co.id di database juga', () {
      expect(sql, contains('gdc_config_alamat_gdc_saja'));
      expect(berkas, contains(r'gdc\.co\.id'));
    });

    test('hanya boleh satu baris', () {
      expect(sql, contains('gdc_config_satu_baris'));
    });
  });
}
