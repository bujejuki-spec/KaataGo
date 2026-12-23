import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Nomor diskon bukan UUID, dan RPC-nya harus menerimanya apa adanya.
///
/// ── Kejadian yang membuat berkas ini ada ────────────────────────────
///
/// `ubah_pesanan_tertunda` mendeklarasikan `p_discount_id uuid`,
/// padahal `discounts.id` dan `orders.discount_id` dua-duanya `text`
/// dan nomornya berbentuk "1797695477399951".
///
/// Akibatnya SETIAP pesanan berdiskon gagal disimpan saat kasir
/// mengubahnya — bukan kadang-kadang, selalu — dengan
/// `22P02 invalid input syntax for type uuid`. Dan karena penyaring
/// galat membuang isinya, yang terbaca kasir adalah "Terjadi gangguan
/// sesaat. Coba lagi sebentar lagi." Ia mencoba lagi. Gagal persis
/// sama. Pesanan yang tidak berdiskon berhasil, jadi kegagalannya
/// terlihat acak.
void main() {
  final sql = File('supabase/ubah_pesanan_tertunda.sql').readAsStringSync();

  group('ubah_pesanan_tertunda menerima nomor diskon apa adanya', () {
    test('p_discount_id bertipe text, bukan uuid', () {
      expect(sql, contains('p_discount_id    text,'));
      expect(sql, isNot(contains('p_discount_id    uuid,')));
    });

    // Tipe parameter tidak bisa diubah oleh `create or replace`, dan
    // tanda tangan baru tanpa membuang yang lama meninggalkan DUA
    // fungsi bernama sama — PostgREST menolak dengan "could not choose
    // the best candidate function", dan yang terbaca kasir lagi-lagi
    // kalimat umum.
    test('fungsi lama dibuang lebih dulu', () {
      final iDrop = sql.indexOf('drop function if exists');
      final iCreate = sql.indexOf('create or replace function', iDrop);
      expect(iDrop, greaterThan(-1),
          reason: 'tanpa drop, tanda tangan uuid yang lama tetap hidup');
      expect(iDrop, lessThan(iCreate),
          reason: 'drop harus mendahului create');
    });

    test('drop menyebut tanda tangan LAMA (uuid), bukan yang baru', () {
      final awal = sql.indexOf('drop function if exists');
      final drop =
          sql.substring(awal, sql.indexOf('create or replace function', awal));
      expect(drop, contains('uuid, text, text'),
          reason: 'yang dibuang harus yang bertipe uuid');
    });

    test('revoke dan grant memakai tanda tangan yang baru', () {
      final akhir = sql.substring(sql.indexOf('revoke all on function'));
      expect(akhir, contains('integer, text, text, text) from public;'));
      expect(akhir, contains('integer, text, text, text) to authenticated;'));
      expect(akhir, isNot(contains('integer, uuid, text, text)')),
          reason: 'grant untuk tanda tangan yang sudah dibuang tidak ada '
              'gunanya, dan menyembunyikan bahwa tipenya berubah');
    });
  });

  group('sisi Dart sudah konsisten', () {
    test('Discount.id bertipe String', () {
      final kode = File('lib/models/discount.dart').readAsStringSync();
      expect(kode, contains('final String id;'));
    });

    test('repositori mengirim nomornya tanpa mengubah bentuk', () {
      final kode = File('lib/db/order_repository.dart').readAsStringSync();
      expect(kode, contains("'p_discount_id': hitungan.diskon?.discount.id"));
    });
  });
}
