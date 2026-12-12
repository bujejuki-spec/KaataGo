import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Kategori kembar dijaga di DATABASE, bukan di aplikasi.
///
/// Tes ini menjaga dua hal yang gampang hilang tanpa terasa:
///
/// 1. SQL-nya: indeks unik atas ekspresi (bukan atas kolom polos),
///    penyatuan yang mengalihkan produk sebelum membuang barisnya, dan
///    pemicu yang memberi pesan yang bisa dibaca.
/// 2. Aplikasinya: penolakan server TIDAK ditelan lagi. Itu barisnya
///    `.catchError((_) {})` yang membuat penjaga database tak
///    kelihatan — lihat §15.11 TSD, kegagalan yang melapor sukses.
void main() {
  final sql = File('supabase/kategori_tidak_kembar.sql').readAsStringSync();
  final provider =
      File('lib/providers/category_provider.dart').readAsStringSync();
  final layar =
      File('lib/screens/category_management_screen.dart').readAsStringSync();

  group('SQL', () {
    test('indeks unik atas ekspresi, bukan atas kolom polos', () {
      expect(
          sql,
          contains(
              'create unique index if not exists idx_categories_nama_unik'));
      expect(sql, contains('on categories (resto_id, lower(btrim(name)))'),
          reason: 'Unik atas kolom polos membiarkan "Minuman" dan '
              '"minuman" hidup berdampingan — persis yang dilaporkan.');
    });

    test('produk dialihkan SEBELUM baris kembarnya dibuang', () {
      final alih = sql.indexOf('update products p');
      final buang = sql.indexOf('delete from categories c');
      expect(alih, greaterThan(-1));
      expect(buang, greaterThan(-1));
      expect(alih, lessThan(buang),
          reason: 'Membuang dulu berarti produknya sempat menunjuk nama '
              'yang sudah tidak ada, dan urutannya tidak bisa dibalik '
              'setelah commit.');
    });

    test('penyatuannya satu transaksi', () {
      expect(sql, contains('begin;'));
      expect(sql, contains('commit;'));
    });

    test('yang disimpan dipilih dengan urutan tetap, bukan acak', () {
      expect(sql, contains('order by c.id'));
    });

    test('pemicu memberi pesan yang bisa dibaca', () {
      expect(sql, contains('before insert or update of name, resto_id'));
      expect(sql, contains("errcode = '23514'"));
      expect(sql, contains('security definer'));
      expect(sql, contains('set search_path to public'));
    });

    test('ada bukti yang bisa dibaca setelah dijalankan', () {
      expect(sql, contains('masih_kembar'));
      expect(sql, contains('indeks_terpasang'));
      expect(sql, contains('pemicu_terpasang'));
    });

    test('skema dasar ikut membawa indeksnya', () {
      for (final p in const [
        'supabase/categories.sql',
        'supabase/DDL-AIVEN.sql'
      ]) {
        expect(File(p).readAsStringSync(), contains('idx_categories_nama_unik'),
            reason: '$p dipakai memasang resto baru. Tanpa indeksnya, '
                'pemasangan baru lahir tanpa penjaga.');
      }
    });
  });

  group('aplikasi', () {
    test('penolakan server tidak ditelan di addCategory', () {
      final i = provider.indexOf('Future<void> addCategory');
      expect(i, greaterThan(-1));
      final blok = provider.substring(i, (i + 1600).clamp(0, provider.length));
      expect(blok.contains('.catchError((_) {})'), isFalse,
          reason: 'Inilah barisnya. Ia membuat kategori masuk ke salinan '
              'lokal padahal server menolaknya.');
      expect(blok, contains('galatJaringan'),
          reason: 'Hanya galat jaringan yang boleh ditelan — offline-first '
              'butuh itu. Penolakan server bukan gangguan jaringan.');
      expect(blok, contains('_repo.delete(category.id)'),
          reason: 'Tanpa ini, baris lokal yang ditolak server tetap '
              'tinggal dan bisa dipilih di form produk.');
    });

    test('kategori kembar punya kalimatnya sendiri', () {
      expect(provider, contains('class KategoriKembar'));
      expect(provider, contains('Nama kategori itu sudah ada'));
    });

    test('layar menangkapnya dan menampilkan kalimat itu', () {
      expect(layar, contains('on KategoriKembar'));
      expect(layar, contains('KategoriKembar.pesan'));
      expect(layar, contains('pesanGalat(e)'),
          reason: 'Penolakan lain tetap lewat pesanGalat, yang tidak '
              'membocorkan isi galatnya.');
    });
  });
}
