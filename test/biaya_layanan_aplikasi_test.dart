import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pos_app/models/receipt_data.dart';
import 'package:pos_app/utils/tax_calculator.dart';

/// Biaya Layanan Aplikasi — pungutan per transaksi yang jadi dasar
/// tagihan bulanan merchant.
///
/// ── Apa yang dijaga di sini ─────────────────────────────────────────
///
/// 1. Rumusnya SAMA dengan rumus di server. Angka yang menagih dihitung
///    pemicu di `biaya_layanan_aplikasi.sql`; yang di aplikasi cuma
///    untuk ditampilkan. Dua rumus yang berbeda satu rupiah menghasilkan
///    selisih yang tidak bisa dijelaskan antara angka yang disetujui
///    pelanggan dan angka yang ditagihkan — dan selisih kecil yang tidak
///    bisa dijelaskan lebih merusak kepercayaan daripada biaya besar
///    yang konsisten.
///
/// 2. Invarian penjumlahannya. Dulu `base + service + ppn = total`;
///    sekarang biaya ini ikut di dalamnya. Tiap tempat yang MENURUNKAN
///    subtotal dengan mengurangi total harus ikut mengurangi biaya itu.
///    Yang lupa menampilkan subtotal yang kelebihan — dan karena persen
///    service dan PPN di struk dihitung terhadap subtotal itu, persen
///    yang tercetak ikut salah. Satu kelalaian, tiga angka keliru, nol
///    galat.
void main() {
  group('tarif', () {
    test('mati tidak memungut apa pun', () {
      expect(TarifLayananAplikasi.mati.untuk(100000), 0);
      expect(TarifLayananAplikasi.mati.memungut, isFalse);
    });

    test('rupiah tetap dikenakan per pesanan, bukan per nilainya', () {
      const t = TarifLayananAplikasi(
          mode: ModeBiayaLayanan.tetap, tetap: 1000);
      expect(t.untuk(10000), 1000);
      expect(t.untuk(5000000), 1000,
          reason: 'Rupiah tetap tidak boleh ikut membesar.');
      expect(t.memungut, isTrue);
    });

    test('persen dihitung dari subtotal dan dibulatkan', () {
      const t = TarifLayananAplikasi(
          mode: ModeBiayaLayanan.persen, persen: 2.5);
      expect(t.untuk(100000), 2500);
      // Dibulatkan, sama dengan `round()` di SQL. Dipotong ke bawah
      // (truncate), tiap transaksi kehilangan sampai satu rupiah — kecil
      // sekali, sampai dikalikan sebulan dan tagihannya tidak cocok
      // dengan jumlah barisnya.
      expect(t.untuk(10001), 250);
      expect(t.untuk(1234), 31);
    });

    test('pesanan nol atau negatif tidak dipungut', () {
      const t = TarifLayananAplikasi(
          mode: ModeBiayaLayanan.tetap, tetap: 1000);
      expect(t.untuk(0), 0,
          reason: 'Pesanan tanpa nilai tidak boleh menimbulkan biaya.');
      expect(t.untuk(-5000), 0);
    });

    test('dibaca dari baris server', () {
      final t = TarifLayananAplikasi.fromMap(
          {'mode': 'percent', 'flat': 0, 'persen': 1.5});
      expect(t.mode, ModeBiayaLayanan.persen);
      expect(t.untuk(200000), 3000);

      // Mode yang tidak dikenali jatuh ke mati, bukan ke tarif tertinggi.
      expect(TarifLayananAplikasi.fromMap({'mode': 'xyz'}).mode,
          ModeBiayaLayanan.mati);
      expect(TarifLayananAplikasi.fromMap(const {}).mode,
          ModeBiayaLayanan.mati);
    });
  });

  group('masuk ke dalam total', () {
    const lines = [TaxableLine(baseTotal: 100000)];

    test('keempatnya berjumlah total', () {
      final b = calculateCharges(
        lines: lines,
        ppnPercent: 11,
        servicePercent: 5,
        serviceApplies: true,
        tarifLayanan: const TarifLayananAplikasi(
            mode: ModeBiayaLayanan.tetap, tetap: 1000),
      );
      expect(b.base + b.service + b.ppn + b.appFee, b.total,
          reason: 'Invarian penjumlahan pecah.');
      expect(b.appFee, 1000);
      expect(b.hasAppFee, isTrue);
    });

    test('persennya dari subtotal, bukan dari total akhir', () {
      // Dihitung dari total akhir, KaataGo ikut menarik biaya atas PPN
      // yang disetor merchant ke negara — dan angkanya berubah hanya
      // karena pesanannya Dine In atau Take Away.
      final dineIn = calculateCharges(
        lines: lines,
        ppnPercent: 11,
        servicePercent: 5,
        serviceApplies: true,
        tarifLayanan: const TarifLayananAplikasi(
            mode: ModeBiayaLayanan.persen, persen: 1),
      );
      final takeAway = calculateCharges(
        lines: lines,
        ppnPercent: 11,
        servicePercent: 5,
        serviceApplies: false,
        tarifLayanan: const TarifLayananAplikasi(
            mode: ModeBiayaLayanan.persen, persen: 1),
      );
      expect(dineIn.appFee, 1000);
      expect(takeAway.appFee, dineIn.appFee,
          reason: 'Biaya layanan tidak boleh bergantung cara makan.');
    });

    test('tanpa tarif, hasilnya sama persis dengan sebelum fitur ini', () {
      final b = calculateCharges(
          lines: lines,
          ppnPercent: 11,
          servicePercent: 5,
          serviceApplies: true);
      expect(b.appFee, 0);
      expect(b.total, b.base + b.service + b.ppn);
    });
  });

  group('struk menurunkan subtotal dengan benar', () {
    ReceiptData struk({int? appFee}) => ReceiptData(
          restoName: 'Warung Maman',
          reference: 'TRX-001',
          dateTime: DateTime(2026, 12, 4),
          lines: const [
            ReceiptLine(
                name: 'Kopi', quantity: 1, unitPrice: 100000, subtotal: 100000)
          ],
          // 100.000 + 5.000 service + 11.550 PPN + 1.000 biaya layanan
          total: 117550,
          serviceAmount: 5000,
          ppnAmount: 11550,
          appFeeAmount: appFee,
        );

    test('biaya layanan ikut dikurangi dari subtotal', () {
      expect(struk(appFee: 1000).subtotal, 100000,
          reason: 'Subtotal kelebihan sebesar biaya layanan.');
    });

    test('persen service dan PPN tetap benar', () {
      // Inilah akibat berantainya: labelnya menghitung persen TERHADAP
      // subtotal, jadi subtotal yang kelebihan mencetak persen yang
      // salah di struk orang.
      final s = struk(appFee: 1000);
      expect(s.serviceLabel, 'Biaya Service 5%');
      expect(s.ppnLabel, 'PPN 11%');
    });

    test('struk lama tanpa biaya layanan tidak berubah', () {
      final s = struk();
      expect(s.subtotal, 101000);
      expect((s.appFeeAmount ?? 0) > 0, isFalse);
    });

    test('hasCharges mengakui biaya layanan', () {
      final hanyaBiaya = ReceiptData(
        restoName: 'Warung Maman',
        reference: 'TRX-002',
        dateTime: DateTime(2026, 12, 4),
        lines: const [
          ReceiptLine(
              name: 'Kopi', quantity: 1, unitPrice: 10000, subtotal: 10000)
        ],
        total: 11000,
        appFeeAmount: 1000,
      );
      expect(hanyaBiaya.hasCharges, isTrue,
          reason: 'Resto tanpa PPN dan tanpa service tetap punya rincian '
              'yang harus diuraikan — tanpa itu, totalnya terbaca lebih '
              'besar daripada jumlah barisnya tanpa penjelasan.');
    });
  });

  group('labelnya satu, dipakai bersama', () {
    final sumber = {
      'struk teks': File('lib/utils/struk_teks.dart').readAsStringSync(),
      'struk PDF': File('lib/utils/receipt_image.dart').readAsStringSync(),
      'struk layar': File('lib/widgets/receipt_view.dart').readAsStringSync(),
      'rincian checkout':
          File('lib/widgets/charge_summary.dart').readAsStringSync(),
      'layar pelanggan':
          File('lib/screens/customer_display_screen.dart').readAsStringSync(),
    };

    test('label yang sama di lima tempat', () {
      // Merchant yang ditanya "ini biaya apa" butuh jawaban yang sama
      // dengan yang tertulis di struk. Lima tulisan tangan yang mirip
      // tapi tidak sama adalah lima jawaban berbeda.
      expect(TarifLayananAplikasi.label, 'Biaya Layanan Aplikasi');
      sumber.forEach((nama, isi) {
        expect(isi, contains('TarifLayananAplikasi.label'),
            reason: '$nama tidak memakai label bersama.');
      });
    });

    test('nilainya tidak pernah ditulis tangan', () {
      sumber.forEach((nama, isi) {
        expect(isi, isNot(contains("'Biaya Layanan Aplikasi'")),
            reason: '$nama menulis labelnya sendiri — suatu hari yang '
                'satu diubah dan empat lainnya tidak.');
      });
    });
  });

  group('server dan aplikasi memakai rumus yang sama', () {
    final sql = File('supabase/biaya_layanan_aplikasi.sql').readAsStringSync();

    test('persen dari subtotal, dibulatkan', () {
      expect(sql, contains('app_fee_percent / 100'));
      expect(sql, contains('round('),
          reason: 'SQL harus membulatkan, sama dengan round() di Dart.');
    });

    test('server menimpa nilai yang dikirim aplikasi', () {
      // Ini pendapatan KaataGo. Dipercaya dari apa yang dikirim
      // aplikasi, siapa pun yang memegang token merchant bisa mengirim
      // nol — dan tagihannya ikut nol, tanpa galat yang tercatat.
      expect(sql, contains('new.app_fee_amount := v_benar'));
      expect(sql, contains('before insert on orders'));
    });

    test('hanya pesanan lunas yang masuk akumulasi', () {
      expect(sql, contains("o.payment_status = 'paid'"));
    });

    test('periode yang ditagih sudah tutup', () {
      // Tagihan untuk periode yang masih berjalan akan selalu kurang
      // dari pemakaian sebenarnya, tiap bulan, tanpa ada yang
      // menyadarinya.
      expect(sql, contains("v_akhir := current_date - interval '1 day'"));
    });

    test('tagihan nol tidak diterbitkan', () {
      // Tagihan Rp 0 yang menggantung tak terbayar akan mengunci
      // restonya.
      expect(sql, contains('continue when v_jumlah <= 0'));
    });
  });
}
