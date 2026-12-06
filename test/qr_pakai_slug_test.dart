import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pos_app/utils/tautan_meja.dart';

/// QR meja memakai nama pendek resto, bukan uuid-nya.
///
/// ── Apa yang ini perbaiki, dan apa yang TIDAK ──────────────────────
///
/// Uuid resto bukan rahasia: yang memindai QR meja memang harus bisa
/// melihat menu resto itu, dan yang menjaga sisanya RLS. Jadi ini
/// bukan penutup lubang keamanan, dan tidak boleh diperlakukan
/// begitu — melonggarkan RLS karena "id-nya sudah tidak kelihatan"
/// adalah kesalahan yang jauh lebih mahal daripada yang diperbaiki
/// di sini.
///
/// Yang diperbaiki: identitas internal basis data berhenti tercetak
/// di stiker yang ditempel di meja umum. Dan tautannya jadi jauh
/// lebih pendek, yang berarti kode QR dengan kotak lebih besar —
/// terbaca kamera murah di ruangan remang.
void main() {
  group('pembacanya menerima keduanya', () {
    test('slug dibaca', () {
      final h = bacaTautanMeja('https://x.test/?resto=kopi-maman&meja=3');
      expect(h?.restoId, 'kopi-maman');
      expect(h?.meja, '3');
    });

    test('uuid tetap dibaca', () {
      // Stiker yang sudah tertempel berisi uuid dan tidak bisa ditarik
      // kembali. Menolaknya berarti mematikan meja yang tadinya bisa
      // dipakai, tanpa satu pun perubahan di meja itu.
      const u = '435f95cd-8943-4a9f-b8b7-1d0591bd6eec';
      expect(bacaTautanMeja('https://x.test/?resto=$u&meja=1')?.restoId, u);
    });

    test('bentuk paling tua pun masih dibaca', () {
      expect(bacaTautanMeja('RESTO:kopi-maman|TABLE:7')?.meja, '7');
    });
  });

  group('penghasilnya memakai slug kalau ada', () {
    final layar = File('lib/screens/table_qr_generator_screen.dart')
        .readAsStringSync();

    test('slug dipakai, uuid jadi cadangan', () {
      // Cadangannya wajib: resto yang slugnya belum terisi harus tetap
      // menghasilkan QR yang BEKERJA. Stiker yang gagal dicetak jauh
      // lebih buruk daripada stiker yang isinya kurang rapi.
      expect(layar, contains('tautanMeja(_slugResto ?? restoId, table)'));
    });

    test('slugnya dicari terpisah dari nama restonya', () {
      // Nama resto cuma judul di layar; slug menentukan ISI stiker.
      // Digabung, nama yang gagal dimuat membuat QR-nya diam-diam
      // kembali memakai uuid.
      final potong = layar.substring(layar.indexOf('_loadRestoName'));
      expect(potong.indexOf('PetaRestoLama.slugUntuk'),
          lessThan(potong.indexOf('try {')));
    });
  });

  group('petanya satu tabel, bukan dua', () {
    test('slug dibaca dan ditulis di resto_id_lama', () {
      // Tabel itu sudah ada sejak migrasi uuid, dan sudah dibaca
      // PetaRestoLama.terjemahkan. Tabel kedua yang artinya sama akan
      // berbeda isinya suatu saat — dan yang menemukannya pelanggan
      // yang QR-nya membuka merchant lain.
      final peta = File('lib/utils/tautan_meja.dart').readAsStringSync();
      expect(peta, contains("from('resto_id_lama')"));
      final sql =
          File('supabase/slug_resto_untuk_qr.sql').readAsStringSync();
      expect(sql, contains('insert into resto_id_lama'));
      expect(sql, isNot(contains('create table if not exists resto_slug')));
    });

    test('slug yang sudah ada tidak pernah diubah', () {
      // Mengubahnya berarti stiker yang sudah tertempel menunjuk resto
      // yang tidak ada.
      final sql =
          File('supabase/slug_resto_untuk_qr.sql').readAsStringSync();
      expect(sql, contains('on conflict (slug) do nothing'));
    });

    test('nama yang bentrok tidak menghasilkan slug yang sama', () {
      // Dua "Kopi Maman" di dua kota bukan hal aneh, dan slug bentrok
      // berarti QR satu cabang membuka menu cabang lain.
      final sql =
          File('supabase/slug_resto_untuk_qr.sql').readAsStringSync();
      expect(sql, contains('row_number() over (partition by dasar.slug'));
    });
  });

  group('gagal bertanya tidak menggagalkan cetak', () {
    test('slugUntuk mengembalikan uuid-nya saat gagal', () {
      final peta = File('lib/utils/tautan_meja.dart').readAsStringSync();
      final potong = peta.substring(peta.indexOf('static Future<String> slugUntuk'));
      expect(potong.substring(0, 900), contains('return uuid;'));
    });
  });
}
