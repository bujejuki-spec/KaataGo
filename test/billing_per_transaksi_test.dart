import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pos_app/models/billing.dart';
import 'package:pos_app/utils/tax_calculator.dart';

/// Pindah dari langganan bulanan ke billing per transaksi.
///
/// ── Ranjau yang ditinggalkan perpindahan ini ────────────────────────
///
/// Harga bulanan tidak dibuang, cuma berhenti dipakai — tagihan lama
/// mengacu pada angka itu. Akibatnya `monthly_price` kini NOL untuk
/// semua merchant, dan setiap tempat yang memakai `monthly_price > 0`
/// sebagai syarat berubah arti secara diam-diam:
///
///   - syarat mengunci  → tidak ada resto yang bisa terkunci lagi,
///                        tunggakan berapa pun tidak berakibat apa-apa
///   - syarat mengingat → pengingat H-3 tidak pernah muncul untuk
///                        siapa pun, tagihan jatuh tempo tanpa satu pun
///                        peringatan, lalu restonya terkunci
///   - syarat "gratis"  → setiap merchant terbaca gratis, termasuk yang
///                        tagihannya berjalan
///
/// Tidak ada satu pun dari ketiganya yang menimbulkan galat. Berkas ini
/// yang menjaganya.
void main() {
  group('syarat harga bulanan tidak tertinggal di mana pun', () {
    final sql =
        File('supabase/biaya_layanan_aplikasi.sql').readAsStringSync();
    final model = File('lib/models/billing.dart').readAsStringSync();

    test('penguncian tidak lagi mensyaratkan harga bulanan', () {
      final fungsi = sql.substring(sql.indexOf('resto_billing_state'));
      expect(fungsi, isNot(contains('s.monthly_price > 0')),
          reason: 'Dengan harga bulanan nol untuk semua orang, syarat ini '
              'membuat tunggakan berapa pun tidak pernah mengunci siapa '
              'pun.');
    });

    test('pengingat H-3 tidak lagi mensyaratkannya', () {
      final blok = model.substring(model.indexOf('bool get perluDiingatkan'));
      expect(blok.substring(0, blok.indexOf(';')),
          isNot(contains('monthlyPrice > 0')),
          reason: 'Pengingat yang tidak pernah muncul berarti tagihan '
              'jatuh tempo tanpa peringatan, lalu restonya terkunci.');
    });

    test('"gratis" diukur dari tarifnya, bukan harga bulanannya', () {
      const tanpaTarif = RestoBilling(restoId: 'r1');
      expect(tanpaTarif.gratis, isTrue);

      const ditagih = RestoBilling(
        restoId: 'r1',
        tarifLayanan: TarifLayananAplikasi(
            mode: ModeBiayaLayanan.tetap, tetap: 1000),
      );
      expect(ditagih.gratis, isFalse,
          reason: 'Merchant yang tarifnya berjalan terbaca gratis — '
              'layarnya akan menulis "Gratis" di atas tagihan yang '
              'sedang menunggu dibayar.');
    });
  });

  group('tanggal tagihan berubah arti', () {
    final sql =
        File('supabase/biaya_layanan_aplikasi.sql').readAsStringSync();

    test('billing_day jadi tanggal terbit, dengan term_days sebagai tempo',
        () {
      expect(sql, contains('v_due   := current_date + b.term_days'));
      expect(sql, contains('continue when b.billing_day <> v_hari'),
          reason: 'Tagihan harus terbit pada tanggal terbitnya sendiri.');
    });

    test('bawaan temponya 7 hari', () {
      const s = RestoBilling(restoId: 'r1');
      expect(s.termDays, 7);
    });

    test('pembatalan tagihan tidak lagi dipicu pergeseran tanggal', () {
      // Dibiarkan, pemicu lama membatalkan SETIAP tagihan baru begitu
      // setelan restonya disentuh — termasuk tagihan atas sebulan
      // pemakaian yang benar-benar terjadi. Tidak ada galat; tagihannya
      // cuma lenyap.
      final blok =
          sql.substring(sql.indexOf('_bersihkan_tagihan_tak_berlaku'));
      expect(blok, isNot(contains('due_date <> v_due')));
    });

    test('tunggakan tidak bisa dibatalkan dengan mengubah setelan', () {
      expect(sql, contains('and due_date > current_date'),
          reason: 'Mengubah satu angka di setelan tidak boleh jadi cara '
              'membatalkan tunggakan.');
    });
  });

  group('tarifnya bisa dibaca yang perlu menampilkannya', () {
    final sql =
        File('supabase/biaya_layanan_aplikasi.sql').readAsStringSync();

    test('pelanggan QR yang tidak masuk akun pun bisa', () {
      // `resto_billing` cuma boleh dibaca owner/admin/finance, dan itu
      // benar. Tapi yang perlu MENAMPILKAN biayanya adalah kasir dan
      // pelanggan di meja. Tanpa pintu ini, biayanya masuk ke total
      // tanpa satu pun baris yang menjelaskannya.
      expect(sql, contains('grant execute on function '
          'tarif_layanan_aplikasi(uuid) to anon, authenticated'));
    });

    test('yang dibuka cuma tarifnya, bukan seluruh barisnya', () {
      final fungsi = sql.substring(
          sql.indexOf('create or replace function tarif_layanan_aplikasi'));
      final badan = fungsi.substring(0, fungsi.indexOf('\$\$;'));
      for (final rahasia in ['note', 'grace_days', 'monthly_price']) {
        expect(badan, isNot(contains(rahasia)),
            reason: 'Kolom "$rahasia" ikut terbuka ke pelanggan.');
      }
    });
  });
}
