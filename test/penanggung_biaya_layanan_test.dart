import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:pos_app/models/billing.dart';
import 'package:pos_app/utils/tax_calculator.dart';

/// Biaya Layanan Aplikasi: siapa yang menanggungnya.
///
/// ── Dua angka yang mudah dikira satu ─────────────────────────────────
///
/// `akrual` adalah yang DITAGIHKAN ke merchant. `untuk` adalah yang
/// DIBAYAR PELANGGAN. Untuk yang ditanggung pelanggan keduanya sama
/// besar, dan itulah yang membuat penggabungannya terasa wajar — sampai
/// ada satu merchant yang menanggung biayanya sendiri, dan di sana
/// keduanya berselisih sebesar seluruh tagihannya.
void main() {
  const tarif = TarifLayananAplikasi(
    mode: ModeBiayaLayanan.tetap,
    tetap: 1000,
  );

  group('ditanggung pelanggan: seperti sebelumnya', () {
    test('pelanggan membayarnya, dan merchant ditagih sebesar itu juga', () {
      expect(tarif.untuk(50000), 1000);
      expect(tarif.akrual(50000), 1000);
    });

    test('ikut menambah total', () {
      final r = calculateCharges(
        lines: const [TaxableLine(baseTotal: 50000)],
        ppnPercent: 0,
        servicePercent: 0,
        serviceApplies: false,
        tarifLayanan: tarif,
      );
      expect(r.appFee, 1000);
      expect(r.total, 51000);
    });
  });

  group('ditanggung merchant: pelanggan tidak melihatnya', () {
    const beban = TarifLayananAplikasi(
      mode: ModeBiayaLayanan.tetap,
      tetap: 1000,
      penanggung: PenanggungBiaya.merchant,
    );

    test('pelanggan tidak membayarnya', () {
      expect(beban.untuk(50000), 0);
    });

    test('tapi merchant tetap ditagih sebesar tarifnya', () {
      // Inilah inti setelan ini. Kalau yang ini nol juga, setelannya
      // bukan memindahkan beban — ia menggratiskan biayanya.
      expect(beban.akrual(50000), 1000);
    });

    test('totalnya tidak bertambah sama sekali', () {
      final r = calculateCharges(
        lines: const [TaxableLine(baseTotal: 50000)],
        ppnPercent: 0,
        servicePercent: 0,
        serviceApplies: false,
        tarifLayanan: beban,
      );
      expect(r.appFee, 0);
      expect(r.total, 50000);
      // Tanpa appFee, struk tidak menampilkan barisnya: ReceiptData
      // menyembunyikannya saat nominalnya nol.
      expect(r.hasAppFee, isFalse);
    });

    test('tidak terbaca gratis', () {
      // `memungut` dibaca `RestoBilling.gratis`, dan dari situ layar
      // yang memutuskan perlu-tidaknya mengingatkan soal tagihan.
      // Dihitung dari `untuk`, merchant yang menanggung biayanya sendiri
      // terbaca gratis — lalu tidak diingatkan apa pun sampai aplikasinya
      // terkunci.
      expect(beban.memungut, isTrue);

      const setelan = RestoBilling(restoId: 'r', tarifLayanan: beban);
      expect(setelan.gratis, isFalse);
    });

    test('mati tetap mati, siapa pun penanggungnya', () {
      const mati = TarifLayananAplikasi(penanggung: PenanggungBiaya.merchant);
      expect(mati.akrual(50000), 0);
      expect(mati.memungut, isFalse);
    });
  });

  group('penanggung terbawa ke server dan kembali', () {
    test('kodenya seperti yang disimpan server', () {
      expect(tarif.kodePenanggung, 'customer');
      expect(
          const TarifLayananAplikasi(penanggung: PenanggungBiaya.merchant)
              .kodePenanggung,
          'merchant');
    });

    test('baris setelan membawanya', () {
      final map = const RestoBilling(
        restoId: 'r',
        tarifLayanan: TarifLayananAplikasi(
          mode: ModeBiayaLayanan.tetap,
          tetap: 1000,
          penanggung: PenanggungBiaya.merchant,
        ),
      ).toMap();
      expect(map['app_fee_bearer'], 'merchant');
    });

    test('dibaca kembali dari baris server', () {
      final s = RestoBilling.fromMap({
        'resto_id': 'r',
        'app_fee_mode': 'flat',
        'app_fee_flat': 1000,
        'app_fee_percent': 0,
        'app_fee_bearer': 'merchant',
      });
      expect(s.tarifLayanan.penanggung, PenanggungBiaya.merchant);
    });

    test('baris lama tanpa kolomnya terbaca ditanggung pelanggan', () {
      // Bawaan yang salah di sini memindahkan beban seluruh merchant
      // yang barisnya belum ikut diperbarui.
      final s = RestoBilling.fromMap({
        'resto_id': 'r',
        'app_fee_mode': 'flat',
        'app_fee_flat': 1000,
      });
      expect(s.tarifLayanan.penanggung, PenanggungBiaya.pelanggan);
    });

    test('keadaan dari server juga membacanya', () {
      final k = BillingState.fromMap({
        'locked': false,
        'active': true,
        'app_fee_mode': 'flat',
        'app_fee_flat': 1000,
        'app_fee_bearer': 'merchant',
        'berjalan': 25000,
      });
      expect(k.tarifLayanan.penanggung, PenanggungBiaya.merchant);
      expect(k.berjalan, 25000);
    });
  });

  group('yang dijaga server', () {
    final sql =
        File('supabase/penanggung_biaya_layanan.sql').readAsStringSync();

    test('dua kolom, dua arti', () {
      expect(sql, contains('add column if not exists app_fee_accrued'));
      // Tiga nilai, bukan dua: 'split' lahir di
      // `biaya_layanan_split.sql`, dan berkas ini ikut menyebutnya
      // supaya daftarnya tidak MENYEMPIT saat ia dijalankan ulang
      // sesudahnya — daftar yang menyempit menolak baris yang sudah
      // memakai nilai baru, dan galatnya menuduh datanya yang salah.
      expect(
          sql, contains("app_fee_bearer in ('customer', 'merchant', 'split')"));
    });

    test('pesanan lama diisi, supaya tagihannya tidak jadi nol', () {
      // Tanpa pengisian ini, tagihan berikutnya menjumlahkan kolom yang
      // masih kosong — hasilnya nol, dan tagihan nol tidak diterbitkan.
      expect(sql, contains('set app_fee_accrued = app_fee_amount'));
    });

    test('tagihan menjumlahkan yang diakru, bukan yang dibayar pelanggan', () {
      expect(sql, contains('sum(o.app_fee_accrued)'));
      final blok = sql.substring(sql.indexOf('function app_fee_terkumpul'));
      expect(blok.substring(0, blok.indexOf(r'$$;', 200)),
          isNot(contains('sum(o.app_fee_amount)')));
    });

    test('hanya bagian pelanggan yang masuk total', () {
      // Bebannya tidak lagi diputuskan di dalam berkas ini. Sejak
      // penanggung ketiga lahir, berkas ini yang dijalankan ULANG akan
      // menimpa pemicu yang tahu soal split dengan pemicu yang tidak —
      // dan merchant 'split' memungut biaya PENUH dari pelanggan tanpa
      // satu pun galat. Jadi keputusannya dibaca dari satu fungsi yang
      // dipakai bersama.
      expect(sql, contains('bagian_pelanggan_biaya(new.resto_id'));
      expect(sql, isNot(contains("v_penanggung = 'merchant'")));
      expect(sql, contains('new.app_fee_accrued := v_akrual;'));
      expect(sql, contains('new.app_fee_amount := v_beban;'));
    });

    test(
        'tarif yang dibaca aplikasi dijawab off untuk yang ditanggung '
        'merchant', () {
      // APK versi lama tidak tahu kolom penanggung ada. Diberi tarif apa
      // adanya, ia memungut biaya yang sudah dipindahkan ke merchant —
      // dan pelanggan membayarnya dua kali.
      expect(
          sql,
          contains(
              "when coalesce(b.app_fee_bearer, 'customer') = 'merchant' then 'off'"));
    });

    test('layar billing merchant TIDAK dijawab off', () {
      // Layar itu justru harus menyebutkan tarif yang akan ditagihkan.
      // Dipaksa off, ia berbunyi "Tanpa biaya layanan" pada merchant
      // yang tagihannya berjalan.
      final blok = sql.substring(sql.indexOf('function resto_billing_state'));
      expect(blok, contains("coalesce(s.app_fee_mode, 'off'),"));
      expect(blok, contains("coalesce(s.app_fee_bearer, 'customer'),"));
    });

    test('jurnal pesanan ikut melewatkannya sendiri', () {
      // Tidak diubah di berkas ini, dan memang tidak perlu: pagarnya
      // `app_fee_amount > 0`, dan kolom itu nol untuk yang ditanggung
      // merchant. Diperiksa supaya pagar itu tidak dilepas orang yang
      // tidak tahu ia sedang menahan hal ini juga.
      final lama =
          File('supabase/biaya_layanan_aplikasi.sql').readAsStringSync();
      expect(lama, contains('if coalesce(new.app_fee_amount, 0) > 0 then'));
    });

    test('blok transaksinya seimbang', () {
      expect(RegExp(r'^begin;', multiLine: true).allMatches(sql).length,
          RegExp(r'^commit;', multiLine: true).allMatches(sql).length);
    });
  });

  group('batas periode tagihan', () {
    final lama = File('supabase/biaya_layanan_aplikasi.sql').readAsStringSync();
    final sql =
        File('supabase/penanggung_biaya_layanan.sql').readAsStringSync();

    // Contoh yang dipakai memeriksanya: tanggal tagih 25.
    //
    //   periode yang ditutup   25 bulan lalu .. 24 bulan ini
    //   periode berjalan       25 bulan ini  .. hari ini
    //
    // Jadi transaksi tanggal 25 dan sesudahnya masuk tagihan tanggal 25
    // BULAN BERIKUTNYA. Jadwalnya 00.05 WIB, jadi saat tagihan terbit
    // belum ada transaksi tanggal 25 sama sekali.
    test('periode yang ditutup berakhir sehari sebelum tanggal terbit', () {
      final blok =
          lama.substring(lama.indexOf('function generate_billing_invoices'));
      expect(blok, contains("v_akhir := current_date - interval '1 day';"));
      expect(blok,
          contains("v_mulai := (current_date - interval '1 month')::date;"));
    });

    test('periode berjalan mulai PADA tanggal terbitnya', () {
      // Kalau mulainya sehari sesudah tanggal terbit, transaksi tanggal
      // 25 tidak masuk periode mana pun — tidak ditagih, tidak terlihat,
      // dan tidak ada galat yang memberi tahu.
      final blok = sql.substring(sql.indexOf('function resto_billing_state'));
      expect(
          blok,
          contains('when current_date >= _billing_day_in_month('
              's.billing_day, current_date)'));
      expect(blok, isNot(contains('current_date + 1,\n        current_date)')));
    });

    test('jatuh tempo dan tenggang dihitung dari tanggal terbit', () {
      final blok =
          lama.substring(lama.indexOf('function generate_billing_invoices'));
      expect(blok, contains('v_due   := current_date + b.term_days;'));
      // Tenggang menumpang di atas jatuh tempo, bukan menggantikannya.
      expect(lama, contains('current_date > t.due_date + s.grace_days'));
    });
  });
}
