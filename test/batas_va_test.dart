import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pos_app/models/billing.dart';

BillingInvoice _tagihan(int nominal) => BillingInvoice(
      id: 'INV-1',
      restoId: 'r1',
      periodStart: DateTime(2026, 11, 1),
      periodEnd: DateTime(2026, 11, 30),
      dueDate: DateTime(2026, 12, 15),
      amount: nominal,
      status: InvoiceStatus.unpaid,
    );

/// Tagihan kecil tidak ditawari Virtual Account.
///
/// Biaya kliring yang dipungut penyedia pembayaran nyaris tidak bergerak
/// mengikuti nominalnya: menagih Rp 4.000 lewat VA berarti sebagian
/// besar uangnya habis di ongkos memindahkannya.
void main() {
  group('batasnya', () {
    test('di bawah batas tidak boleh', () {
      expect(_tagihan(4000).bolehVa, isFalse);
      expect(_tagihan(BillingInvoice.minimalVa - 1).bolehVa, isFalse);
    });

    test('tepat di batas boleh', () {
      // Batas bawah yang inklusif: "mulai dari Rp 20.000" yang menolak
      // Rp 20.000 adalah kalimat yang berbohong.
      expect(_tagihan(BillingInvoice.minimalVa).bolehVa, isTrue);
    });

    test('di atas batas boleh', () {
      expect(_tagihan(150000).bolehVa, isTrue);
    });
  });

  test('aplikasi dan server memakai angka yang sama', () {
    // Dua angka terpisah akan berpisah, dan yang terlihat adalah
    // tombol VA yang muncul di aplikasi lalu ditolak servernya — atau
    // lebih buruk, tombol yang disembunyikan untuk tagihan yang
    // sebenarnya boleh.
    final fungsi = File('supabase/functions/create-billing-va/index.ts')
        .readAsStringSync();
    expect(fungsi, contains('const MINIMAL_VA = ${BillingInvoice.minimalVa};'));
  });

  test('servernya benar-benar menolak, bukan cuma punya angkanya', () {
    // Komentar dibuang: berkas itu menjelaskan alasannya panjang
    // lebar, dan prosa yang menyebut MINIMAL_VA bukan penjagaan.
    final kode = File('supabase/functions/create-billing-va/index.ts')
        .readAsLinesSync()
        .where((b) => !b.trimLeft().startsWith('//'))
        .join('\n');
    expect(kode, contains('inv.amount < MINIMAL_VA'),
        reason: 'server tidak menolak nominal di bawah batas');
  });
}
