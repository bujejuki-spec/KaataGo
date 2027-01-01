import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pos_app/models/receipt_data.dart';
import 'package:pos_app/utils/tax_calculator.dart';

/// Pembulatan total ke bawah.
///
/// ── Masalah yang diselesaikan ────────────────────────────────────────
///
/// Total Rp 68.765. Tidak ada warung yang punya uang Rp 65, dan tidak
/// ada kasir yang mau menahan antrean untuk mencarinya. Yang terjadi:
/// kasir membulatkannya sendiri, laci tidak cocok dengan laporan, dan
/// selisihnya dicari di akhir hari oleh orang yang tidak ada di sana
/// saat itu.
void main() {
  group('arah dan besarannya', () {
    test('ke bawah, bukan ke terdekat', () {
      // Ke terdekat kadang MENAIKKAN yang dibayar pelanggan — Rp 68.765
      // jadi Rp 68.800. Angka itu tidak pernah disetujui siapa pun:
      // pelanggan membayar Rp 35 lebih dari harga menu yang dia lihat,
      // dan kasir tidak punya penjelasan selain "sistemnya begitu".
      expect(bulatkanKeBawah(68765, 100), -65);
      expect(68765 + bulatkanKeBawah(68765, 100), 68700);
    });

    test('selalu nol atau negatif', () {
      for (final n in [1, 99, 100, 101, 68765, 1000000]) {
        for (final k in [0, 1, 100, 500, 1000]) {
          expect(bulatkanKeBawah(n, k), lessThanOrEqualTo(0),
              reason: 'bulatkanKeBawah($n, $k) menaikkan totalnya.');
        }
      }
    });

    test('yang sudah pas tidak disentuh', () {
      expect(bulatkanKeBawah(68700, 100), 0);
      expect(bulatkanKeBawah(50000, 500), 0);
    });

    test('kelipatan 0 dan 1 berarti mati', () {
      expect(bulatkanKeBawah(68765, 0), 0);
      expect(bulatkanKeBawah(68765, 1), 0);
    });

    test('total nol tidak jadi minus', () {
      // Sisa bagi angka negatif di Dart bertanda sama dengan yang
      // dibagi, jadi tanpa penjaga ini pembulatannya MENAMBAH total.
      expect(bulatkanKeBawah(0, 100), 0);
      expect(bulatkanKeBawah(-500, 100), 0);
    });

    test('kelipatan 500 dan 1000 juga ke bawah', () {
      expect(68765 + bulatkanKeBawah(68765, 500), 68500);
      expect(68765 + bulatkanKeBawah(68765, 1000), 68000);
    });
  });

  group('tempatnya di dalam perhitungan', () {
    List<TaxableLine> satu(int harga) =>
        [TaxableLine(baseTotal: harga, ppnExempt: false, serviceExempt: false)];

    test('dihitung dari total yang sudah lengkap, bukan per komponen', () {
      // Dibulatkan per komponen, tiap pembulatan kecil menumpuk dan
      // jumlahnya tidak lagi sama dengan totalnya — dan yang menemukan
      // selisihnya adalah yang mencocokkan setoran kasir di akhir hari.
      final b = calculateCharges(
        lines: satu(60000),
        ppnPercent: 11,
        servicePercent: 5,
        serviceApplies: true,
        pembulatan: 100,
      );
      expect(b.base + b.service + b.ppn + b.appFee + b.rounding, b.total,
          reason: 'Invarian penjumlahannya pecah.');
      expect(b.total % 100, 0);
    });

    test('rounding disimpan bertanda minus', () {
      // Yang membaca `base + service + ppn + appFee + rounding = total`
      // tidak perlu tahu tanda mana yang dipakai, dan tidak ada tempat
      // yang bisa salah menambahkan.
      final b = calculateCharges(
        lines: satu(68765),
        ppnPercent: 0,
        servicePercent: 0,
        serviceApplies: false,
        pembulatan: 100,
      );
      expect(b.rounding, -65);
      expect(b.total, 68700);
    });

    test('tanpa pembulatan, tidak ada yang berubah', () {
      final b = calculateCharges(
        lines: satu(68765),
        ppnPercent: 11,
        servicePercent: 5,
        serviceApplies: true,
      );
      expect(b.rounding, 0);
      expect(b.hasRounding, isFalse);
    });

    test('hasAny ikut memperhitungkannya', () {
      // Tanpa ini, tagihan yang satu-satunya penyesuaiannya pembulatan
      // tidak memunculkan blok rincian sama sekali — dan barisnya
      // hilang dari layar yang menampilkannya.
      final b = calculateCharges(
        lines: satu(68765),
        ppnPercent: 0,
        servicePercent: 0,
        serviceApplies: false,
        pembulatan: 100,
      );
      expect(b.hasAny, isTrue);
    });
  });

  group('pembulatan terjadi PALING AKHIR', () {
    final sumber = File('lib/providers/cart_provider.dart').readAsStringSync();

    test('sesudah potongan, bukan sebelum', () {
      // Dulu diperiksa dari urutan baris di payableFor: potongan
      // dikurangkan di sana, lalu dibulatkan. Sejak potongannya pindah
      // ke DALAM calculateCharges, urutan baris itu tidak lagi
      // menceritakan apa pun — jadi yang diperiksa sekarang hasilnya.
      //
      // Yang dijaga tetap sama: kalau pembulatannya terjadi sebelum
      // potongan, hasil akhirnya bukan kelipatan apa pun lagi, dan
      // kasir tetap harus mencari uang Rp 5.
      for (final potongan in const [0, 1, 4321, 15000]) {
        final b = calculateCharges(
          lines: [const TaxableLine(baseTotal: 68765)],
          ppnPercent: 11,
          servicePercent: 5,
          serviceApplies: true,
          potongan: potongan,
          pembulatan: 100,
        );
        expect(b.total % 100, 0,
            reason: 'Potongan $potongan membuat totalnya bukan kelipatan '
                '100 lagi — pembulatannya terjadi terlalu awal.');
      }
    });

    test('pembulatannya tetap dihitung di provider, bukan dua kali', () {
      // chargesFor sengaja TIDAK meneruskan pembulatan; yang
      // membulatkan payableFor. Diteruskan juga, pembulatannya terjadi
      // dua kali atas angka yang berbeda.
      expect(sumber, contains('// Pembulatannya TIDAK di sini'));
      expect(sumber, contains('int pembulatanFor(OrderType orderType)'));
    });

    test('yang tersimpan sama dengan yang ditampilkan', () {
      // Dua perhitungan untuk satu angka berarti struk dan layar
      // checkout bisa berbeda — dan yang menemukannya pelanggan yang
      // membandingkan keduanya.
      expect(sumber, contains('final bulat = bulatkanKeBawah(sebelumBulat'));
      expect(sumber, contains('roundingAmount: bulat,'));
    });
  });

  group('tersimpan, bukan dihitung ulang', () {
    test('ada di transaksi lokal dan di pesanan server', () {
      // Kelipatannya bisa berubah atau dimatikan merchant kapan saja,
      // dan struk yang dicetak ulang bulan depan harus memperlihatkan
      // angka yang BENAR-BENAR dibayar.
      expect(File('lib/models/transaction.dart').readAsStringSync(),
          contains('final int? roundingAmount;'));
      expect(File('lib/models/customer_order.dart').readAsStringSync(),
          contains("'rounding_amount': roundingAmount"));
    });

    test('kolom lokalnya ikut dibuat dan dimigrasikan', () {
      final db = File('lib/db/database_helper.dart').readAsStringSync();
      // Nomor versinya TIDAK dipaku. Memaku angkanya membuat tes ini
      // gagal pada setiap penambahan kolom berikutnya — termasuk yang
      // benar — dan tes yang gagal karena perubahan yang sah akan
      // ditambal angkanya, bukan dibaca maksudnya. Yang perlu dijaga
      // adalah skemanya naik melewati versi ini, bukan berhenti di
      // sini.
      final versi =
          int.parse(RegExp(r'version:\s*(\d+),').firstMatch(db)!.group(1)!);
      expect(versi, greaterThanOrEqualTo(20),
          reason: 'versi skema turun di bawah migrasi pembulatan');
      expect(db, contains('roundingAmount INTEGER'));
      expect(db, contains('oldVersion < 20'));
      expect(
          db, contains('ALTER TABLE transactions ADD COLUMN roundingAmount'));
    });

    test('Info Resto tidak mematikan setelan orang lain', () {
      // `Restaurant.toMap()` selalu mengirim `rounding_step`, dan
      // bawaannya 0. Tidak dibawa, menyimpan Info Resto akan MEMATIKAN
      // pembulatan yang disetel di layar lain — tanpa satu pun galat
      // dan tanpa ada yang menyentuh setelannya.
      final info =
          File('lib/screens/restaurant_info_screen.dart').readAsStringSync();
      expect(info, contains('roundingStep: _roundingStep,'));
      expect(info, contains('_roundingStep = resto.roundingStep;'));
    });
  });

  group('terlihat di checkout dan di struk', () {
    test('labelnya satu, dipakai semua', () {
      // Tiga perender dengan tiga ejaan label membuat yang
      // membandingkan struk dengan layar menyangka keduanya dua hal
      // yang berbeda.
      expect(ReceiptData.labelPembulatan, 'Pembulatan');
      for (final p in [
        'lib/utils/struk_teks.dart',
        'lib/utils/receipt_image.dart',
        'lib/widgets/receipt_view.dart',
        'lib/widgets/charge_summary.dart',
        'lib/screens/checkout_screen.dart',
      ]) {
        expect(
            File(p).readAsStringSync(), contains('ReceiptData.labelPembulatan'),
            reason: '$p tidak memakai label bersamanya.');
      }
    });

    test('tandanya tidak ditambahkan dua kali', () {
      // Angkanya sudah bertanda minus. "− -100" adalah hal yang pernah
      // tercetak di aplikasi kasir lain.
      for (final p in [
        'lib/utils/struk_teks.dart',
        'lib/widgets/charge_summary.dart',
      ]) {
        final s = File(p).readAsStringSync();
        expect(s, isNot(contains(r"'− ${currency.format(pembulatan")));
        expect(s, isNot(contains(r"'-' + uang.format(data.roundingAmount")));
      }
    });

    test('subtotal strukmya mengurangi pembulatan, bukan menambah', () {
      // Angka minus yang ditambahkan akan mengecilkan subtotal dua kali
      // lipat besar pembulatannya, dan hasilnya struk yang
      // baris-barisnya tidak berjumlah totalnya.
      final d = ReceiptData(
        restoName: 'Warung',
        reference: '#A1',
        dateTime: DateTime(2026, 12, 5),
        lines: const [],
        total: 68700,
        roundingAmount: -65,
      );
      expect(d.subtotal, 68765);
      expect(d.hasCharges, isTrue);
    });
  });

  group('yang dijaga server', () {
    final sql = File('supabase/pembulatan_total.sql').readAsStringSync();

    test('yang dikirim perangkat tidak dipercaya', () {
      // Dibiarkan, perangkat yang setelannya kedaluwarsa — atau yang
      // sengaja diubah — bisa mengirim pembulatan sebesar apa pun, dan
      // yang menanggungnya merchant.
      expect(sql, contains('v_bulat := -(v_sebelum % v_step);'));
      expect(sql, contains('new.rounding_amount := v_bulat;'));
    });

    test('totalnya dikembalikan dulu sebelum dibulatkan ulang', () {
      // Dihitung langsung dari total yang datang, pembulatannya
      // dikenakan dua kali — dan tiap kali baris itu disentuh ulang,
      // totalnya turun lagi satu kelipatan.
      expect(
          sql,
          contains(
              'v_sebelum := new.total - coalesce(new.rounding_amount, 0);'));
    });

    test('pemicunya berjalan SESUDAH pemicu biaya layanan', () {
      // Pemicu biaya layanan menggeser `total` kalau penanggungnya
      // berubah — dan total yang digeser sesudah dibulatkan bukan
      // kelipatan apa pun lagi. Urutan pemicu di Postgres mengikuti
      // nama, abjad.
      expect(sql, contains('trg_z_set_order_rounding'));
      expect('trg_set_order_app_fee'.compareTo('trg_z_set_order_rounding'),
          lessThan(0));
    });

    group('jalur UPDATE ikut dijaga', () {
      // `trg_z_set_order_rounding` adalah `before insert` saja, jadi
      // pesanan yang diubah kasir lewat `ubah_pesanan_tertunda` tidak
      // pernah melewatinya — apa pun total yang dikirim perangkat
      // masuk apa adanya. Itu yang terjadi antara 3.31.2 dan 3.33.0:
      // lima pesanan tersimpan Rp 120–293 lebih tinggi daripada uang
      // yang benar-benar diterima kasir.
      final sqlUpdate =
          File('supabase/pembulatan_juga_saat_diubah.sql').readAsStringSync();

      test('ada pemicu untuk update, memakai fungsi yang sama', () {
        expect(sqlUpdate, contains('before update on orders'));
        expect(sqlUpdate, contains('execute function set_order_rounding()'));
      });

      test('pesanan lunas tidak ikut dihitung ulang', () {
        // Kalau rounding_step diganti kemudian, pesanan lama yang
        // tersentuh akan bergeser totalnya diam-diam — uang yang sudah
        // diterima, dijurnal, dan dicocokkan berubah sendiri.
        expect(sqlUpdate, contains("new.payment_status = 'pending'"));
      });

      test('baris yang totalnya tidak berubah dilewati', () {
        expect(
            sqlUpdate, contains('new.total is distinct from old.total'));
      });

      test('namanya tetap diawali z, karena urutannya masih penting', () {
        expect(sqlUpdate, contains('trg_z_set_order_rounding_update'));
        expect(
            'trg_set_order_app_fee'
                .compareTo('trg_z_set_order_rounding_update'),
            lessThan(0));
      });
    });

    test('kelipatannya dibatasi, dan batasnya sama dengan di aplikasi', () {
      expect(sql, contains('rounding_step >= 0 and rounding_step <= 1000'));
      expect(sql, contains('p_step < 0 or p_step > 1000'));
    });

    test('yang boleh menyetel owner, finance, admin, dan KaataGo', () {
      expect(sql, contains("array['owner', 'finance', 'admin']"));
      expect(sql, contains('is_super_admin()'));
    });

    test('bawaannya mati', () {
      // Merchant yang belum memilih tidak boleh diam-diam mulai
      // mengurangi totalnya sendiri.
      expect(sql, contains('rounding_step smallint not null default 0'));
    });

    test('blok transaksinya seimbang', () {
      expect(RegExp(r'^begin;', multiLine: true).allMatches(sql).length,
          RegExp(r'^commit;', multiLine: true).allMatches(sql).length);
    });

    test('laporannya tidak memanggil fungsi yang dijaga peran', () {
      // Peran login CLI bukan super admin maupun pegawai resto mana
      // pun, jadi memanggil set_rounding_step dari sana akan selalu
      // ditolak — dan galat merah di baris terakhir skrip yang berhasil
      // membuat orang menjalankannya ulang.
      final laporan = sql.substring(sql.lastIndexOf('-- Laporan'));
      expect(laporan, isNot(contains('select set_rounding_step')));
      expect(laporan, contains('information_schema.columns'));
    });
  });

  group('bisa disetel dari tiga tempat', () {
    test('Owner/Finance: Mapping GL Account', () {
      final s =
          File('lib/screens/finance_gl_mapping_screen.dart').readAsStringSync();
      expect(s, contains('_PembulatanRow('));
      expect(s, contains('setRoundingStep(restoId, _pembulatan)'));
    });

    test('KaataGo Admin: form resto', () {
      final s =
          File('lib/screens/restaurant_create_screen.dart').readAsStringSync();
      expect(s, contains('roundingStep: _pembulatan,'));
      expect(s, contains('TarifPajakMerchant('));
    });

    test('Owner/Admin merchant: Info Merchant', () {
      // Pemilik warung tidak perlu meminta tolong peran lain untuk
      // mengubah pembulatan dan tarifnya sendiri.
      final s =
          File('lib/screens/restaurant_info_screen.dart').readAsStringSync();
      expect(s, contains('TarifPajakMerchant('));
      expect(s, contains('roundingStep: _roundingStep,'));
    });

    test('pilihannya tetap, bukan kotak isian bebas', () {
      // Kotak isian menerima 10000, dan kelipatan 10000 pada tagihan
      // Rp 12.000 membuangnya jadi Rp 10.000 — seperlima pendapatan
      // merchant, hilang tanpa satu pun galat. Yang menemukannya baru
      // sesudah sehari penuh berjualan.
      //
      // Daftar pilihannya kini tinggal di dua tempat, bukan tersebar:
      // widget bersama yang dipakai Info Merchant dan form resto, dan
      // barisnya sendiri di Mapping GL Account.
      for (final p in [
        'lib/screens/finance_gl_mapping_screen.dart',
        'lib/widgets/tarif_pajak_merchant.dart',
      ]) {
        final s = File(p).readAsStringSync();
        final blok = s.substring(s.indexOf("0: 'Mati',"));
        expect(blok, contains("1000: 'Rp 1.000',"), reason: p);
        expect(blok.substring(0, 200), isNot(contains('10000:')), reason: p);
      }
    });
  });
}
