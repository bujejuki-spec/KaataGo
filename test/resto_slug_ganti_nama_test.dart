import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Ganti nama tabel gagal di tempat yang jauh dari tempat ia ditulis.
///
/// Dua hal yang TIDAK ikut terbawa `alter table ... rename`:
///
/// 1. **Badan fungsi.** `_slug_qr_bebas` dan `_pasang_slug_qr` memuat
///    nama tabelnya sebagai teks. Yang tertinggal tidak gagal saat
///    rename-nya jalan — gagal saat merchant BERIKUTNYA didaftarkan,
///    berminggu-minggu kemudian, sebagai satu insert yang ditolak tanpa
///    sebab yang terlihat.
///
/// 2. **Nama kebijakan RLS.** Kebijakannya ikut pindah, namanya tidak.
///    Dan kalau kebijakannya sampai hilang, setiap pemindaian QR oleh
///    tamu berhenti bekerja — tamu adalah hampir seluruh pemakainya.
void main() {
  final sql = File('supabase/resto_slug_ganti_nama_dan_bersihkan.sql')
      .readAsStringSync();
  final kode =
      sql.split('\n').where((b) => !b.trimLeft().startsWith('--')).join('\n');

  test('tabelnya diganti nama', () {
    expect(kode, contains('alter table resto_id_lama rename to resto_slug'));
  });

  test('kedua fungsi dibuat ulang memakai nama baru', () {
    for (final fungsi in ['_slug_qr_bebas', '_pasang_slug_qr']) {
      expect(kode, contains('create or replace function $fungsi'),
          reason: '$fungsi harus dibuat ulang, bukan dibiarkan');
    }
    // Dan tidak ada satu pun nama lama yang tertinggal di badannya.
    final setelahRename = kode.substring(kode.indexOf('rename to resto_slug'));
    expect(setelahRename, isNot(contains('from resto_id_lama')));
    expect(setelahRename, isNot(contains('into resto_id_lama')));
    expect(setelahRename, isNot(contains('update resto_id_lama')));
  });

  test('kebijakan baca publik tetap ada sesudahnya', () {
    // Tanpa ini tamu tidak bisa menukar slug jadi id, dan setiap QR
    // meja berhenti bekerja sekaligus.
    expect(kode, contains('create policy "resto_slug: baca publik"'));
    expect(kode, contains('for select using (true)'));
  });

  test('slug warisan dibuang, dan dilaporkan sesudah dibuang', () {
    // `returning` adalah satu-satunya catatan yang tersisa: baris yang
    // sudah dihapus tidak bisa dilihat lagi dengan select biasa.
    expect(kode, contains('delete from resto_slug'));
    expect(kode, contains('where not untuk_qr'));
    expect(kode, contains('returning slug, uuid_baru'));
  });

  test('slug QR yang sedang dipakai tidak ikut terbuang', () {
    // `where not untuk_qr`, bukan delete tanpa syarat. Tanpa syarat
    // itu, 17 merchant kehilangan alamat QR-nya sekaligus.
    expect(kode, isNot(contains('delete from resto_slug;')));
  });

  test('aplikasi sudah menunjuk tabel baru, dan tidak ada sisa', () {
    final dart = File('lib/utils/tautan_meja.dart').readAsStringSync();
    expect(dart, contains("from('resto_slug')"));
    expect(dart, isNot(contains('resto_id_lama')));
  });
}
