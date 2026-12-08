import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pos_app/utils/tax_calculator.dart';

/// Biaya Layanan Aplikasi yang dibagi pelanggan dan merchant.
///
/// ── Yang diminta ─────────────────────────────────────────────────────
///
/// "Pembebanan biaya layanan ditambah split, jadi sebagian diambil dari
///  customer dan sebagian dari merchant. Tapi nominal yang ditampilkan
///  di struk dan checkout hanya yang dibebankan ke customer — misal
///  1000 dan pakai split, yang dimunculkan 500 saja; 500 sisanya di
///  perhitungan tagihan."
///
/// Jadi ada dua angka yang HARUS tetap berbeda, dan satu yang harus
/// tetap utuh:
///
///   akrual   yang ditagihkan ke merchant — penuh, siapa pun
///            penanggungnya. Ini pendapatan KaataGo dan split tidak
///            menguranginya.
///   untuk    yang dilihat dan dibayar pelanggan — sebagian.
///
/// Yang paling mudah salah: mengurangi akrual ikut-ikutan. Tidak ada
/// galat yang muncul kalau itu terjadi — KaataGo cuma menagih separuh
/// dari yang disepakati, tiap bulan, sampai ada yang membandingkan
/// tagihan dengan jumlah transaksi.
void main() {
  group('pembagiannya', () {
    const tarif = TarifLayananAplikasi(
      mode: ModeBiayaLayanan.tetap,
      tetap: 1000,
      penanggung: PenanggungBiaya.split,
      bagianPelangganPersen: 50,
    );

    test('pelanggan melihat 500 dari tarif 1000', () {
      expect(tarif.untuk(50000), 500);
    });

    test('yang ditagihkan tetap 1000', () {
      // Angka inilah yang dijumlahkan tagihan. Ikut terbagi, KaataGo
      // berhenti menagih separuh pendapatannya tanpa satu pun galat.
      expect(tarif.akrual(50000), 1000);
    });

    test('sisanya persis bagian merchant', () {
      expect(tarif.akrual(50000) - tarif.untuk(50000), 500);
    });

    test('split 100% sama dengan ditanggung pelanggan', () {
      const t = TarifLayananAplikasi(
        mode: ModeBiayaLayanan.tetap,
        tetap: 1000,
        penanggung: PenanggungBiaya.split,
        bagianPelangganPersen: 100,
      );
      expect(t.untuk(50000), t.akrual(50000));
    });

    test('split 0% sama dengan ditanggung merchant', () {
      const t = TarifLayananAplikasi(
        mode: ModeBiayaLayanan.tetap,
        tetap: 1000,
        penanggung: PenanggungBiaya.split,
        bagianPelangganPersen: 0,
      );
      expect(t.untuk(50000), 0);
      // Tapi tetap ditagihkan penuh.
      expect(t.akrual(50000), 1000);
    });

    test('bagian ganjil dibulatkan, bukan dibuang', () {
      const t = TarifLayananAplikasi(
        mode: ModeBiayaLayanan.tetap,
        tetap: 1000,
        penanggung: PenanggungBiaya.split,
        bagianPelangganPersen: 33,
      );
      expect(t.untuk(50000), 330);
    });

    test('dua penanggung lama tidak tersentuh', () {
      const pelanggan =
          TarifLayananAplikasi(mode: ModeBiayaLayanan.tetap, tetap: 1000);
      const merchant = TarifLayananAplikasi(
          mode: ModeBiayaLayanan.tetap,
          tetap: 1000,
          penanggung: PenanggungBiaya.merchant,
          // Diisi, dan harus diabaikan: kolomnya punya bawaan 50 di
          // basis data, jadi SETIAP baris membawa angka ini — termasuk
          // yang penanggungnya bukan split.
          bagianPelangganPersen: 50);
      expect(pelanggan.untuk(50000), 1000);
      expect(merchant.untuk(50000), 0);
      expect(merchant.akrual(50000), 1000);
    });
  });

  group('tarifnya yang dibagi, bukan hasil hitungnya', () {
    // Dua pembulatan yang bertumpuk menggeser angkanya serupiah dari
    // yang dihitung server — dan selisih itu ditutup server dengan
    // menggeser `total`, jadi uang yang masuk laci tidak sama dengan
    // yang tertera di layar saat pelanggan membayar.
    const t = TarifLayananAplikasi(
      mode: ModeBiayaLayanan.persen,
      persen: 2,
      penanggung: PenanggungBiaya.split,
      bagianPelangganPersen: 50,
    );

    test('subtotal 1025, tarif 2%, split 50% → 10', () {
      // Dibagi tarifnya : round(1025 × 1%)            = round(10.25) = 10
      // Dibagi hasilnya : round(round(1025 × 2%) ÷ 2) = round(10.5)  = 11
      //
      // Yang benar yang pertama, karena itulah yang dihitung server —
      // dan `tarif_layanan_aplikasi()` memang mengirim tarif 1% ke
      // aplikasi, bukan 2% berikut pesan "bagi dua sendiri".
      expect(t.untuk(1025), 10);
      expect(t.akrual(1025), 21);
    });

    test('tarif bagian pelanggan memang tarif yang diskalakan', () {
      expect(t.tarifBagianPelanggan.persen, 1);
      expect(t.tarifBagianPelanggan.mode, ModeBiayaLayanan.persen);
    });

    test('tarif yang diskalakan tidak lagi membagi dirinya', () {
      // Inilah yang diterima APK versi lama: tarif yang sudah dibagi,
      // tanpa tahu split ada. Kalau hasil skalanya masih berpenanggung
      // split, ia akan membagi dua sekali lagi.
      expect(t.tarifBagianPelanggan.penanggung, PenanggungBiaya.pelanggan);
      expect(t.tarifBagianPelanggan.untuk(1025), 10);
    });
  });

  group('di dalam total', () {
    test('yang masuk total hanya bagian pelanggan', () {
      final hasil = calculateCharges(
        lines: const [TaxableLine(baseTotal: 100000)],
        ppnPercent: 0,
        servicePercent: 0,
        serviceApplies: false,
        tarifLayanan: const TarifLayananAplikasi(
          mode: ModeBiayaLayanan.tetap,
          tetap: 1000,
          penanggung: PenanggungBiaya.split,
          bagianPelangganPersen: 50,
        ),
      );
      expect(hasil.appFee, 500);
      expect(hasil.total, 100500);
    });

    test('invarian penjumlahannya tetap utuh', () {
      // base + service + ppn + appFee + rounding = total. Tiap tempat
      // yang MENURUNKAN subtotal dengan mengurangi total bergantung
      // pada ini — yang patah di sini muncul sebagai subtotal yang
      // salah di struk orang, tanpa galat.
      final hasil = calculateCharges(
        lines: const [TaxableLine(baseTotal: 73000)],
        ppnPercent: 11,
        servicePercent: 5,
        serviceApplies: true,
        tarifLayanan: const TarifLayananAplikasi(
          mode: ModeBiayaLayanan.persen,
          persen: 2,
          penanggung: PenanggungBiaya.split,
          bagianPelangganPersen: 40,
        ),
      );
      expect(
          hasil.base +
              hasil.service +
              hasil.ppn +
              hasil.appFee +
              hasil.rounding,
          hasil.total);
      expect(hasil.appFee, lessThan(hasil.base * 2 ~/ 100));
    });

    test('split tetap terbaca memungut', () {
      // `memungut` yang salah membuat merchant terbaca gratis, dan
      // merchant gratis tidak diingatkan apa pun soal tagihan — yang
      // tetap datang.
      const t = TarifLayananAplikasi(
        mode: ModeBiayaLayanan.tetap,
        tetap: 1000,
        penanggung: PenanggungBiaya.split,
        bagianPelangganPersen: 0,
      );
      expect(t.memungut, isTrue);
    });
  });

  group('bolak-balik ke server', () {
    test('kodenya split', () {
      const t = TarifLayananAplikasi(penanggung: PenanggungBiaya.split);
      expect(t.kodePenanggung, 'split');
    });

    test('terbaca kembali dari baris database', () {
      final t = TarifLayananAplikasi.fromMap({
        'mode': 'flat',
        'flat': 1000,
        'persen': 0,
        'penanggung': 'split',
        'bagian_pelanggan': 35,
      });
      expect(t.penanggung, PenanggungBiaya.split);
      expect(t.bagianPelangganPersen, 35);
      expect(t.untuk(50000), 350);
    });

    test('nilai tak dikenal jatuh ke pelanggan, bukan ke split', () {
      // Bawaan yang memindahkan beban diam-diam memindahkannya untuk
      // seluruh merchant yang barisnya kebetulan tidak terbaca.
      final t = TarifLayananAplikasi.fromMap(
          {'mode': 'flat', 'flat': 1000, 'penanggung': 'entah'});
      expect(t.penanggung, PenanggungBiaya.pelanggan);
      expect(t.untuk(50000), 1000);
    });

    test('baris lama tanpa kolom bagian tetap terbaca', () {
      final t = TarifLayananAplikasi.fromMap(
          {'mode': 'flat', 'flat': 1000, 'penanggung': 'customer'});
      expect(t.untuk(50000), 1000);
    });

    test('ikut dikirim saat disimpan', () {
      final billing = File('lib/models/billing.dart').readAsStringSync();
      expect(billing, contains("'app_fee_customer_percent'"));
    });
  });

  group('skripnya', () {
    final sql = File('supabase/biaya_layanan_split.sql').readAsStringSync();

    test("'split' masuk daftar penanggung yang sah", () {
      expect(
          sql,
          contains(
              "check (app_fee_bearer in ('customer', 'merchant', 'split'))"));
    });

    test('kolom bagiannya dibatasi 0..100', () {
      expect(sql, contains('app_fee_customer_percent >= 0'));
      expect(sql, contains('app_fee_customer_percent <= 100'));
    });

    test('bawaannya tidak memindahkan beban siapa pun', () {
      // Kolomnya hanya dibaca saat bearer = 'split', dan tidak ada satu
      // baris pun yang bernilai itu sampai seseorang memilihnya.
      expect(sql, contains('not null default 50'));
    });

    test('akrualnya dihitung dari tarif penuh', () {
      // `hitung_biaya_layanan`, bukan `bagian_pelanggan_biaya`. Tertukar,
      // tagihan KaataGo menyusut sebesar bagian merchant — dan itu tidak
      // menimbulkan satu pun galat.
      final blok = sql.substring(sql.indexOf('function set_order_app_fee'));
      final i = blok.indexOf('new.app_fee_accrued');
      expect(blok.substring(0, i), contains('hitung_biaya_layanan'));
    });

    test('bebannya dihitung dari bagian pelanggan', () {
      final blok = sql.substring(sql.indexOf('function set_order_app_fee'));
      // Baris penugasannya, bukan `new.app_fee_amount` yang pertama —
      // yang pertama ada di deklarasi `v_dikirim`, yaitu nilai yang
      // dikirim aplikasi dan justru tidak dipercaya.
      final i = blok.indexOf('new.app_fee_amount := ');
      expect(i, greaterThan(0));
      expect(blok.substring(0, i), contains('bagian_pelanggan_biaya'));
    });

    test('totalnya digeser oleh selisihnya, bukan ditambah', () {
      // Perangkat lama mengirim biaya penuh di dalam totalnya. Yang
      // kurang saja yang ditambahkan, pelanggan membayar biaya yang
      // sudah dipindahkan ke merchant.
      expect(sql, contains('new.total + (v_beban - v_dikirim)'));
    });

    test('tarif yang dikirim aplikasi sudah diskalakan', () {
      // Alasannya APK versi lama: diberi tarif penuh, ia memungut lebih
      // dari yang akan ditagihkan ke merchant, dan selisihnya diam-diam
      // jadi keuntungan merchant atas nama KaataGo.
      final blok =
          sql.substring(sql.indexOf('function tarif_layanan_aplikasi'));
      expect(blok, contains('app_fee_customer_percent'));
      expect(blok, contains("= 'split'"));
    });

    test('split 0% dijawab off, bukan tarif nol', () {
      final blok =
          sql.substring(sql.indexOf('function tarif_layanan_aplikasi'));
      final i = blok.indexOf("coalesce(b.app_fee_customer_percent, 50) = 0");
      expect(i, greaterThan(0));
      expect(blok.substring(i, i + 120), contains("'off'"));
    });

    test('layar billing merchant melihat tarif PENUH', () {
      // Di layar itu merchant harus melihat yang akan ditagihkan
      // kepadanya, bukan bagian yang dipungutnya dari pelanggan.
      final blok = sql.substring(sql.indexOf('function resto_billing_state'));
      expect(blok, contains('coalesce(s.app_fee_mode'));
      expect(blok, isNot(contains('app_fee_customer_percent) / 100')));
    });

    test('resto_billing_state tidak kehilangan kolom', () {
      // Daftar kolomnya tetap, jadi menambah satu berarti menuliskannya
      // ulang utuh — dan satu baris yang lupa disalin mematikan gerbang
      // billing di layar pertama yang dilihat orang.
      final blok = sql.substring(sql.indexOf('function resto_billing_state'));
      for (final kolom in const [
        'locked boolean',
        'due_date date',
        'days_left integer',
        'amount bigint',
        'invoice_id text',
        'invoice_status text',
        'monthly_price bigint',
        'billing_day smallint',
        'active boolean',
        'app_fee_mode text',
        'app_fee_flat bigint',
        'app_fee_percent numeric',
        'app_fee_bearer text',
        'app_fee_customer_percent numeric',
        'paket text',
        'trial_until date',
        'next_due_date date',
        'berjalan bigint',
      ]) {
        expect(blok, contains(kolom), reason: 'Kolom "$kolom" hilang.');
      }
    });

    test('definisi terbaru resto_billing_state memuat semua kolom lama', () {
      // `resto_billing_state` didefinisikan ulang oleh LIMA migrasi,
      // masing-masing menambah kolom. Yang berlaku di server adalah
      // yang TERAKHIR dijalankan — jadi menjalankan ulang migrasi lama
      // mengembalikan fungsinya ke bentuk lamanya, dan layar yang
      // membaca kolom yang hilang jatuh ke nilai bawaannya tanpa satu
      // pun galat.
      //
      // Berkas lamanya TIDAK bisa disamakan: di titik ia berjalan pada
      // proyek baru, kolom yang ditambahkan migrasi berikutnya memang
      // belum ada. Jadi yang dijaga di sini arahnya — definisi terbaru
      // harus memuat seluruh kolom dari setiap definisi sebelumnya,
      // supaya migrasi berikutnya tidak diam-diam menjatuhkan satu.
      List<String> kolom(String isi) {
        final i = isi.indexOf('function resto_billing_state');
        if (i < 0) return const [];
        final j = isi.indexOf('returns table (', i);
        if (j < 0) return const [];
        final k = isi.indexOf(')\nlanguage', j);
        // Meledak di sini dulu pernah terjadi: berkas yang menulis
        // `returns table(` tanpa spasi membuat j = -1, dan
        // substring(-1) melempar RangeError. Penjaga yang mati karena
        // bentuk tulisan tidak menjaga apa pun -- dan yang
        // membacanya menyangka ada yang rusak di migrasinya.
        if (k < 0) return const [];
        final blok = isi.substring(j + 'returns table ('.length, k);
        return [
          for (final m in RegExp(
                  r'^\s*(\w+)\s+(?:boolean|date|integer|bigint|text|numeric|smallint)\s*,?\s*$',
                  multiLine: true)
              .allMatches(blok))
            m.group(1)!,
        ];
      }

      // Yang TERBARU tidak ditentukan dari nama berkasnya.
      //
      // Dulu berkas ini sendiri yang dianggap terbaru. Itu benar
      // sampai migrasi berikutnya ditulis -- lalu penjaganya diam-diam
      // membandingkan definisi lama dengan definisi lama, dan lulus
      // tanpa menyentuh yang sebenarnya berlaku di server.
      //
      // Jadi yang dicari di sini himpunan kolom terbesar, lalu
      // dibuktikan ia memuat seluruh kolom dari setiap definisi lain.
      // Tidak ada nama berkas yang perlu diingat, dan tidak ada yang
      // perlu diperbarui saat migrasi berikutnya ditambahkan.
      final semua = <String, Set<String>>{};
      for (final f in Directory('supabase').listSync()) {
        if (f is! File || !f.path.endsWith('.sql')) continue;
        if (f.path.endsWith('JALANKAN-INI.sql')) continue;
        final k = kolom(f.readAsStringSync());
        if (k.isEmpty) continue;
        semua[f.path] = k.toSet();
      }

      // Anti-kosong: pola yang tidak lagi cocok membuat pemeriksaan di
      // bawah tidak membandingkan apa pun dan lulus.
      expect(semua.length, greaterThanOrEqualTo(3),
          reason: 'Definisi resto_billing_state tidak terbaca sama sekali — '
              'polanya kemungkinan sudah tidak cocok.');

      final terbaru =
          semua.values.reduce((a, b) => a.length >= b.length ? a : b);
      expect(terbaru, contains('app_fee_customer_percent'));
      // Kolom yang ditambahkan rilis 3.24.9.
      expect(terbaru, contains('next_due_date'));
      expect(terbaru, contains('berjalan'));

      semua.forEach((berkas, k) {
        expect(terbaru.containsAll(k), isTrue,
            reason: 'Definisi di $berkas punya kolom yang tidak ada di '
                'definisi terlengkap: ${k.where((x) => !terbaru.contains(x))}');
      });
    });

    test('begin dan commit-nya seimbang', () {
      expect(RegExp(r'^begin;', multiLine: true).allMatches(sql).length,
          RegExp(r'^commit;', multiLine: true).allMatches(sql).length);
    });

    test('menyebut prasyaratnya', () {
      expect(sql, contains('penanggung_biaya_layanan.sql'));
    });
  });

  group('layarnya menyebutkannya', () {
    test('KaataGo Admin bisa memilih split', () {
      final s = File('lib/screens/super_admin_billing_screen.dart')
          .readAsStringSync();
      expect(s, contains('PenanggungBiaya.split'));
      expect(s, contains('Bagian pelanggan'));
    });

    test('merchant diberi tahu tagihannya tetap utuh', () {
      // Disebut cuma bagiannya, merchant mengira tagihannya ikut
      // berkurang — lalu membantahnya saat datang.
      final s = File('lib/screens/billing_screen.dart').readAsStringSync();
      final i = s.indexOf('PenanggungBiaya.split');
      expect(i, greaterThan(0));
      expect(s.substring(i, i + 500), contains('tarif penuh'));
    });
  });
}
