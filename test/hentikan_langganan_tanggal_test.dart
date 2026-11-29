import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Berhenti berlangganan tidak boleh gagal karena tanggal tagihnya.
///
/// ── Bugnya ───────────────────────────────────────────────────────────
///
/// `v_sampai` bertipe `date`, tapi diisi ANGKA hari lebih dulu sebelum
/// dipakai sebagai tanggal:
///
///     v_sampai := least(v_hari, extract(day from ...)::integer);
///
/// Postgres mencoba mengubah "10" jadi tanggal dan menolaknya:
/// `invalid input syntax for type date: "10"`. Setiap merchant yang
/// tanggal tagihnya bukan tanggal 1 gagal berhenti berlangganan — dan
/// pesannya tidak menyebut-nyebut langganan sama sekali, jadi tidak ada
/// yang bisa dicari.
void main() {
  final sql = File('supabase/hentikan_langganan.sql').readAsStringSync();

  /// Badan fungsi hentikan_langganan saja.
  String badan() {
    final a = sql.indexOf('create or replace function hentikan_langganan(');
    expect(a, greaterThan(-1), reason: 'fungsinya tidak ketemu');
    return sql.substring(a, sql.indexOf('\$fn\$;', a));
  }

  test('angka hari punya variabelnya sendiri', () {
    final f = badan();
    expect(f, contains('v_tgl integer;'));
    expect(f, contains('v_bulan date;'));
  });

  test('tidak ada angka yang dijejalkan ke variabel bertipe date', () {
    // Inilah bentuk persisnya yang gagal. Dikembalikan, tesnya yang
    // menyebutkannya — bukan merchant yang menelepon.
    final f = badan();
    expect(f, isNot(contains('v_sampai := least(')));
    expect(
      f,
      isNot(contains("v_sampai := date_trunc('month', v_ini) + interval '1 month';")),
      reason: 'v_sampai diisi timestamp, lalu dipakai sebagai angka',
    );
  });

  test('tanggalnya tetap dihitung ulang di bulan berikutnya', () {
    // 31 Januari yang digeser satu bulan bukan 28 Februari di semua
    // penanggalan — jadi bulannya yang dipindah, lalu tanggalnya
    // dipotong ke umur bulan itu.
    final f = badan();
    expect(f, contains("v_bulan := (date_trunc('month', v_ini) + interval '1 month')::date;"));
    expect(f, contains('v_sampai := v_bulan + (v_tgl - 1);'));
  });

  test('urutannya sesudah billing_due_day, supaya pembantunya ada', () {
    final sh = File('scripts/gabung_sql.sh').readAsStringSync();
    expect(sh.indexOf('billing_due_day.sql'),
        lessThan(sh.indexOf('hentikan_langganan.sql')));
  });
}
