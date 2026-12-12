import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pos_app/models/receipt_data.dart';

/// Baris-baris struk harus berjumlah totalnya.
///
/// ── Yang terjadi ────────────────────────────────────────────────────
///
/// Diskon dipotong dari total, lalu tidak pernah dicetak. Struknya
/// merinci barang senilai 100 ribu dan menutup dengan total 90 ribu,
/// tanpa satu baris pun yang menjelaskan sepuluh ribunya. Yang
/// memegang struk itu membacanya sebagai salah hitung — dan tidak
/// seorang pun bisa membuktikan sebaliknya dari kertas itu.
///
/// Untuk penjualan kasir, potongannya bahkan tidak pernah DISIMPAN.
/// Jadi bukan cuma tidak dicetak: angkanya hilang pada detik
/// pembayaran, dan struk yang dicetak ulang bulan depan tidak punya
/// apa pun untuk dipulihkan.
///
/// ── Suku yang hilang menggeser tiga angka ───────────────────────────
///
/// [ReceiptData.subtotal] diturunkan MUNDUR dari total. Tanpa diskon
/// di rumusnya, subtotalnya kurang sebesar potongan — dan karena
/// persen service dan PPN dihitung TERHADAP subtotal itu, persen yang
/// tercetak ikut salah. Satu suku yang hilang, tiga angka keliru, dan
/// tidak ada satu pun galat.
///
/// Berkas ini sudah pernah memperingatkan bentuk yang sama persis
/// untuk appFeeAmount, dengan kalimat yang nyaris sama. Peringatan
/// yang menyebut satu medan dibaca sebagai peringatan tentang medan
/// itu, bukan tentang polanya.
void main() {
  ReceiptData struk({
    required int total,
    int? service,
    int? ppn,
    int? biayaApp,
    int? bulat,
    int? diskon,
    String? namaDiskon,
  }) =>
      ReceiptData(
        restoName: 'Uji',
        reference: '#UJI',
        dateTime: DateTime(2026, 12, 12),
        headerRows: const [],
        lines: const [],
        footerRows: const [],
        total: total,
        serviceAmount: service,
        ppnAmount: ppn,
        appFeeAmount: biayaApp,
        roundingAmount: bulat,
        discountAmount: diskon,
        discountName: namaDiskon,
      );

  group('subtotal kembali ke harga barang', () {
    test('diskon dikembalikan, bukan dikurangi lagi', () {
      // Barang 100.000, diskon 10.000, tidak ada pungutan lain.
      // Dibayar 90.000 — subtotalnya tetap 100.000.
      expect(struk(total: 90000, diskon: 10000).subtotal, 100000);
    });

    test('diskon bersama pungutan lain', () {
      // Barang 100.000, diskon 10.000 -> 90.000. Service 5% = 4.500;
      // PPN 11% atas 94.500 = 10.395; pembulatan -895.
      // 90.000 + 4.500 + 10.395 - 895 = 104.000.
      final d = struk(
        total: 104000,
        diskon: 10000,
        service: 4500,
        ppn: 10395,
        bulat: -895,
      );
      expect(d.subtotal, 100000);
    });

    test('tanpa diskon hasilnya tidak berubah', () {
      // Penjualan tanpa potongan harus menghasilkan angka yang sama
      // persis seperti sebelum medan diskonnya ada.
      expect(struk(total: 100000).subtotal, 100000);
      expect(struk(total: 111000, service: 5000, ppn: 6000).subtotal, 100000);
    });
  });

  group('persen yang tercetak dihitung dari dasar yang benar', () {
    test('service dan PPN memakai harga sesudah diskon', () {
      // Barang 100.000, diskon 20.000 -> dasar pungutan 80.000.
      // Service 5% = 4.000; PPN 11% atas 84.000 = 9.240.
      final d = struk(
        total: 93240,
        diskon: 20000,
        service: 4000,
        ppn: 9240,
      );
      expect(d.subtotal, 100000);
      // Kalau diskonnya tidak dikembalikan ke subtotal, label ini
      // akan menyebut persen yang tidak pernah dipakai.
      expect(d.serviceLabel, contains('5%'),
          reason: 'persen service dihitung dari harga sebelum potongan, '
              'jadi tercetak lebih kecil daripada yang dipakai');
      expect(d.ppnLabel, contains('11%'));
      // Dua angka, dua pertanyaan: barangnya 100.000, pungutannya
      // dihitung dari 80.000.
      expect(d.dasarPungutan, 80000);
    });
  });

  group('barisnya benar-benar dicetak', () {
    test('ketiga penyaji struk mencetak diskon', () {
      // Tiga penyaji: layar, gambar untuk dibagikan, dan teks untuk
      // printer termal. Struk yang benar di layar dan hilang barisnya
      // di kertas adalah justru yang paling berbahaya -- yang dipegang
      // pelanggan adalah kertasnya.
      for (final f in const [
        'lib/widgets/receipt_view.dart',
        'lib/utils/receipt_image.dart',
        'lib/utils/struk_teks.dart',
      ]) {
        final isi = File(f).readAsStringSync();
        expect(isi, contains('discountAmount'),
            reason: '$f tidak mencetak baris diskon');
        expect(isi, contains('discountLabel'),
            reason: '$f mencetak angkanya tanpa menyebut potongan apa');
      }
    });

    test('kasir menyimpan potongannya, bukan cuma memakainya', () {
      final isi = File('lib/providers/cart_provider.dart').readAsStringSync();
      expect(isi, contains('discountAmount: applied?.amount ?? 0'),
          reason: 'potongan kasir tidak ikut tersimpan di transaksi, '
              'jadi struknya tidak akan pernah bisa mencetaknya');

      final model = File('lib/models/transaction.dart').readAsStringSync();
      expect(model, contains('discountAmount'));
      expect(model, contains("'discountAmount': discountAmount"),
          reason: 'medannya ada tapi tidak ikut ditulis ke baris '
              'database — hilang begitu layar strukya ditutup');

      final db = File('lib/db/database_helper.dart').readAsStringSync();
      expect(db, contains('discountAmount INTEGER'),
          reason: 'kolomnya tidak ada di tabel, jadi penyimpanannya '
              'gagal diam-diam');
      expect(db, contains('ADD COLUMN discountAmount'),
          reason: 'HP yang sudah terpasang tidak akan pernah punya '
              'kolom itu tanpa migrasi');
    });

    test('kedua pembangun struk meneruskannya', () {
      for (final f in const [
        'lib/screens/receipt_screen.dart',
        'lib/screens/customer_receipt_screen.dart',
      ]) {
        expect(File(f).readAsStringSync(), contains('discountAmount:'),
            reason: '$f membangun struk tanpa potongannya');
      }
    });
  });
}
