import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pos_app/models/billing.dart';

/// Tagihan berjalur Payment Link harus bisa ditanyakan statusnya.
///
/// ── Kejadian yang membuat berkas ini ada ────────────────────────────
///
/// Dua gerbang menuntut `vaNumber != null`: pemeriksaan otomatis saat
/// layar tagihan dibuka, dan tombol periksa status. Di jalur Payment
/// Link nomor VA TIDAK PERNAH ADA -- yang kita simpan tautannya.
///
/// Jadi keduanya tertutup sekaligus. Pembayaran yang sudah settlement
/// di Midtrans tidak punya satu pun cara masuk ke KaataGo selain
/// webhook, dan merchant yang webhook-nya hilang menatap tagihan
/// "Belum Dibayar" untuk uang yang sudah dikirimnya.
Map<String, dynamic> _baris({
  String? vaNumber,
  String? paymentUrl,
  String status = 'unpaid',
}) =>
    {
      'id': 'INV-x',
      'resto_id': 'r',
      'period_start': '2026-12-19',
      'period_end': '2026-12-23',
      'due_date': '2026-12-30',
      'amount': 43000,
      'status': status,
      'va_number': vaNumber,
      'payment_url': paymentUrl,
      'va_expires_at': '2027-01-06T23:59:59Z',
    };

void main() {
  group('bisaDiperiksa tidak menuntut nomor VA', () {
    test('jalur tautan: punya payment_url saja sudah cukup', () {
      final inv = BillingInvoice.fromMap(
          _baris(paymentUrl: 'https://app.sandbox.midtrans.com/x'));
      expect(inv.vaNumber, isNull);
      expect(inv.bisaDiperiksa, isTrue,
          reason: 'inilah yang dulu menutup kedua gerbangnya');
    });

    test('jalur VA: masih seperti dulu', () {
      final inv = BillingInvoice.fromMap(_baris(vaNumber: '9885782816618281'));
      expect(inv.bisaDiperiksa, isTrue);
    });

    test('belum ada keduanya: tidak ada yang bisa ditanyakan', () {
      expect(BillingInvoice.fromMap(_baris()).bisaDiperiksa, isFalse);
    });

    test('sudah lunas: tidak ditanyakan lagi', () {
      final inv = BillingInvoice.fromMap(
          _baris(paymentUrl: 'https://app.sandbox.midtrans.com/x', status: 'paid'));
      expect(inv.bisaDiperiksa, isFalse);
    });

    test('payment_url kosong bukan berarti ada', () {
      expect(BillingInvoice.fromMap(_baris(paymentUrl: '')).bisaDiperiksa,
          isFalse);
    });
  });

  group('kedua gerbang memakainya', () {
    final layar = File('lib/screens/billing_screen.dart').readAsStringSync();

    test('pemeriksaan otomatis', () {
      expect(layar, contains('if (!t.bisaDiperiksa) continue;'));
    });

    test('tombol periksa status', () {
      expect(layar, contains('onCekStatus: !t.bisaDiperiksa'));
    });

    test('tidak ada lagi gerbang yang menuntut nomor VA', () {
      expect(layar, isNot(contains('t.vaNumber == null')),
          reason: 'syarat itulah yang mengunci jalur tautan');
    });
  });
}
