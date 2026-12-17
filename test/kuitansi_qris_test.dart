import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Rincian kuitansi QRIS disimpan sebagai kolomnya sendiri.
///
/// Semuanya sudah ada di kolom `raw` sejak awal, tapi terkubur di dalam
/// JSON ia tidak bisa dicari, diurutkan, atau dicocokkan baris-per-baris
/// dengan mutasi di dashboard penyedia — dan itu persis yang dibutuhkan
/// saat ada satu pembayaran yang angkanya tidak cocok.
void main() {
  final sql = File('supabase/qris_receipt_fields.sql').readAsStringSync();

  const medan = {
    'transaction_id': 'ID Transaksi',
    'qr_id': 'ID QR',
    'product_id': 'ID Product',
    'partner_code': 'Mitra',
    'partner_name': 'Partner',
    'partner_receipt_id': 'ID Kuitansi Mitra',
    'payment_source': 'Sumber',
    'acquirer_id': 'ID Pengakuisisi',
    'customer_pan': 'Customer PAN',
  };

  group('kolomnya', () {
    test('seluruh medan yang diminta punya kolomnya', () {
      for (final e in medan.entries) {
        expect(sql, contains('add column if not exists ${e.key} text'),
            reason: e.value);
      }
    });

    test('ID Referensi memang sudah ada sejak awal', () {
      final asal = File('supabase/payment_gateway.sql').readAsStringSync();
      expect(asal, contains('reference_id text not null unique'));
    });

    test('yang sering dicocokkan punya indeksnya', () {
      expect(sql, contains('payment_charges_transaction_idx'));
      expect(sql, contains('payment_charges_partner_receipt_idx'));
    });
  });

  // Grup 'pengisiannya' dicabut bersama xendit-webhook.
  //
  // Ia memeriksa bahwa webhook Xendit mengisi kesembilan kolom di atas.
  // Fungsinya sudah dibuang; kolomnya TIDAK, karena berisi riwayat
  // pembayaran yang sudah terlanjur masuk dan masih harus bisa
  // dicocokkan dengan mutasi.
  //
  // Saat QRIS dipasangi GDCPay nanti, penjaga serupa perlu ditulis
  // ulang untuk fungsi barunya — dan daftar `medan` di atas adalah
  // persis apa yang harus diisi.

  group('yang lama ikut terisi', () {
    test('pembayaran sebelum berkas ini dijalankan ikut dibaca dari raw', () {
      // Tanggal pemasangan bukan garis pemisah antara yang bisa
      // dicocokkan dan yang tidak.
      expect(sql, contains('update payment_charges c'));
      expect(sql, contains('where raw is not null'));
    });

    test('yang sudah terisi tidak ditimpa', () {
      expect(sql, contains('coalesce(c.transaction_id,'));
    });

    test('raw tetap disimpan sebagai sumber kebenarannya', () {
      expect(sql, isNot(contains('drop column')));
      expect(sql, contains('select raw from payment_charges'));
    });
  });
}
