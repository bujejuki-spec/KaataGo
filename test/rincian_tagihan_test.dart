import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pos_app/models/billing.dart';

void main() {
  group('rincian tagihan', () {
    test('menjumlahkan transaksi dan totalnya', () {
      const r = RincianTagihan([
        BarisRincian(biaya: 1000, jumlah: 120),
      ]);
      expect(r.transaksi, 120);
      expect(r.total, 120000);
      expect(r.seragam, isTrue);
      expect(r.biayaSeragam, 1000);
    });

    test('tarif yang berubah di tengah periode tidak diratakan', () {
      // Rata-rata di kolom "Biaya" adalah angka yang tidak pernah
      // dibebankan kepada satu transaksi pun. Merchant yang
      // mengalikannya dengan QTY akan mendapat angka yang bukan
      // totalnya — lalu menyimpulkan tagihannya salah.
      const r = RincianTagihan([
        BarisRincian(biaya: 1000, jumlah: 80),
        BarisRincian(biaya: 1500, jumlah: 20),
      ]);
      expect(r.seragam, isFalse);
      expect(r.biayaSeragam, isNull);
      expect(r.transaksi, 100);
      expect(r.total, 110000);
    });

    test('rincian yang tidak berjumlah sama dengan tagihannya ditolak', () {
      // Inti dari seluruh fitur ini.
      //
      // Tagihan sebelum peralihan ke biaya per transaksi berisi harga
      // langganan bulanan — Rp 99.000 tetap, tidak ada hubungannya
      // dengan berapa kali transaksi. Rinciannya berjumlah beberapa ribu
      // rupiah dari pesanan yang kebetulan ada di periode yang sama.
      //
      // Dicetak apa adanya, dokumennya berbunyi "4 transaksi ×
      // Rp 1.000, Total Rp 99.000" — tagihan yang membantah dirinya
      // sendiri, dan merchant yang menolak membayarnya benar.
      const warisan = RincianTagihan([BarisRincian(biaya: 1000, jumlah: 4)]);
      expect(warisan.cocokDengan(99000), isFalse);
      expect(warisan.cocokDengan(4000), isTrue);
    });

    test('rincian kosong tidak pernah dianggap cocok', () {
      // Termasuk dengan tagihan nol rupiah: tabel tanpa satu pun baris
      // tidak menjelaskan apa pun.
      expect(RincianTagihan.kosong.cocokDengan(0), isFalse);
      expect(RincianTagihan.kosong.adaIsinya, isFalse);
    });
  });

  group('dokumen tagihan', () {
    final pdf = File('lib/utils/invoice_pdf.dart').readAsStringSync();

    test('judulnya Bukti Pembayaran hanya kalau sudah lunas', () {
      // Dokumen bertuliskan "Bukti Pembayaran" menyatakan uangnya sudah
      // diterima. Diterbitkan untuk tagihan yang belum dibayar, ia bisa
      // dipakai membuktikan pembayaran yang tidak pernah terjadi —
      // kepada kami, kepada pemeriksa pajak, atau kepada siapa pun yang
      // memintanya.
      expect(pdf, contains("'Bukti Pembayaran Biaya Layanan Aplikasi'"));
      expect(pdf, contains("'Tagihan Biaya Layanan Aplikasi'"));
      expect(pdf, contains('_lunas(invoice)'));
      expect(pdf, isNot(contains("'Bukti Pembayaran Langganan'")));
    });

    test('cap LUNAS tidak dicetak di tagihan yang belum dibayar', () {
      expect(pdf, contains("if (_lunas(invoice))"));
      expect(pdf, contains("'BELUM DIBAYAR'"));
    });

    test('tabelnya memuat empat kolom yang diminta', () {
      expect(pdf, contains("'Description'"));
      expect(pdf, contains("'Biaya'"));
      expect(pdf, contains("'QTY'"));
      expect(pdf, contains("'Total'"));
      expect(pdf, contains("'Biaya Layanan Aplikasi'"));
    });

    test('tabelnya digantung syarat cocok, bukan dicetak apa adanya', () {
      expect(
        pdf,
        contains(
            'rincian.cocokDengan(invoice.grossAmount ?? invoice.amount)'),
      );
    });

    test('nomor VA tidak pernah ikut tercetak', () {
      // Di dokumen "Lunas" ia undangan mentransfer dua kali; di dokumen
      // tagihan ia nomor yang bisa sudah kedaluwarsa saat kertasnya
      // dibaca.
      expect(pdf, isNot(contains('invoice.vaNumber')));
      expect(pdf, isNot(contains('vaBank')));
    });
  });

  group('rincian di layar tagihan', () {
    final layar = File('lib/screens/billing_screen.dart').readAsStringSync();

    test('ditampilkan dengan syarat yang sama dengan dokumennya', () {
      // Dua syarat yang berpisah berarti layar dan kertas menjawab
      // berbeda untuk tagihan yang sama.
      expect(
        layar,
        contains(
            'rincian.cocokDengan(invoice.grossAmount ?? invoice.amount)'),
      );
    });

    test('dimuat ulang saat dicetak, bukan dipakai dari layarnya', () {
      // Layar bisa dibuka lama dan rinciannya ikut berubah: pesanan
      // dibatalkan, atau dilunasi terlambat.
      final cetak = layar.substring(layar.indexOf('Future<void> _cetak('));
      expect(cetak.substring(0, cetak.indexOf('\n  }')),
          contains('await _repo.rincianOf(t.id)'));
    });
  });

  group('fungsi servernya', () {
    final sql = File('supabase/rincian_tagihan.sql').readAsStringSync();

    test('zona waktunya sama dengan yang menerbitkan tagihannya', () {
      // Satu pesanan jam 23.30 WIB di hari terakhir periode masuk
      // hitungan di satu tempat dan tidak di tempat lain kalau yang satu
      // memakai UTC — lalu rinciannya tidak berjumlah sama dengan
      // tagihannya, selisih satu pesanan, tiap akhir bulan.
      expect(sql, contains("at time zone 'Asia/Jakarta'"));
      expect(sql, contains("payment_status = 'paid'"));
      expect(sql, contains('coalesce(o.app_fee_accrued, 0) > 0'));
    });

    test('security invoker, supaya RLS yang menjaganya', () {
      // Definer akan membuat satu nomor tagihan milik orang lain cukup
      // untuk membaca rincian transaksi resto itu.
      //
      // Komentarnya dibuang dulu: berkas itu MENJELASKAN kenapa ia bukan
      // security definer, jadi kata itu memang ada di dalamnya. Penjaga
      // yang tersandung kalimat penjelas mengundang satu jalan keluar
      // yang salah -- menghapus kalimatnya.
      final kode = sql
          .split('\n')
          .where((b) => !b.trimLeft().startsWith('--'))
          .join('\n');
      expect(kode, isNot(contains('security definer')));
      expect(kode, contains('create or replace function rincian_tagihan'));
    });
  });
}
