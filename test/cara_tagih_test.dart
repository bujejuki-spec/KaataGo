// Cara penagihan biaya aplikasi: boleh lebih dari satu, minimal satu.
//
// Yang dijaga di sini bukan tampilan ceklisnya, melainkan dua hal yang
// kalau lolos langsung terasa di merchant: setelan yang tidak
// berpengaruh, dan merchant yang punya tagihan tanpa cara membayarnya.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pos_app/models/billing.dart';

void main() {
  group('Model', () {
    test('bawaannya VA saja', () {
      const b = RestoBilling(restoId: 'r1');
      expect(b.caraTagih, {'va'});
      expect(b.tagihLewatVa, isTrue);
      expect(b.tagihLewatTransfer, isFalse);
    });

    test('dua-duanya boleh aktif bersamaan', () {
      const b = RestoBilling(restoId: 'r1', caraTagih: {'va', 'transfer'});
      expect(b.tagihLewatVa, isTrue);
      expect(b.tagihLewatTransfer, isTrue);
    });

    test('transfer saja mematikan VA', () {
      const b = RestoBilling(restoId: 'r1', caraTagih: {'transfer'});
      expect(b.tagihLewatVa, isFalse);
      expect(b.tagihLewatTransfer, isTrue);
    });

    test('tersimpan dan terbaca kembali utuh', () {
      const b = RestoBilling(restoId: 'r1', caraTagih: {'va', 'transfer'});
      expect(b.toMap()['cara_tagih'], containsAll(['va', 'transfer']));
      expect(RestoBilling.fromMap(b.toMap()).caraTagih, {'va', 'transfer'});
    });

    test('baris lama dibaca dari payment_method, bukan dari bawaan', () {
      // Merchant yang selama ini disetel transfer tidak boleh tiba-tiba
      // ditawari VA hanya karena aplikasinya diperbarui lebih dulu
      // daripada SQL-nya.
      final lama = RestoBilling.fromMap(const {
        'resto_id': 'r1',
        'payment_method': 'transfer',
      });
      expect(lama.caraTagih, {'transfer'});
      expect(lama.tagihLewatVa, isFalse);
    });
  });

  group('Minimum VA tetap 20 ribu', () {
    test('angkanya tidak bergeser', () {
      expect(BillingInvoice.minimalVa, 20000);
    });

    test('izin dan nominal adalah dua syarat terpisah', () {
      // Merchant boleh VA tapi tagihannya terlalu kecil: tetap tidak
      // bisa. Keduanya harus terpenuhi, bukan salah satu.
      const bolehVa = RestoBilling(restoId: 'r1', caraTagih: {'va'});
      expect(bolehVa.tagihLewatVa, isTrue);
      final kecil = BillingInvoice.fromMap(const {
        'id': 'i1',
        'resto_id': 'r1',
        'period_start': '2026-12-01',
        'period_end': '2026-12-31',
        'due_date': '2027-01-07',
        'amount': 19999,
        'status': 'unpaid',
      });
      expect(kecil.bolehVa, isFalse);
    });
  });

  group('Penjaga di luar aplikasi', () {
    test('server menolak VA untuk merchant yang tidak diizinkan', () {
      // Tombol yang disembunyikan aplikasi bukan penjagaan: yang
      // memanggil fungsi itu belum tentu aplikasi.
      final fn = File('supabase/functions/create-billing-va/index.ts')
          .readAsStringSync();
      expect(fn, contains('cara_tagih'));
      expect(fn, contains('!caraTagih.includes("va")'));
    });

    test('database menolak daftar kosong', () {
      // Daftar kosong berarti tagihan yang jatuh temponya berjalan
      // sementara tidak ada satu pun tombol di layar merchant.
      final sql = File('supabase/cara_tagih.sql').readAsStringSync();
      expect(sql, contains('resto_billing_cara_tagih_tidak_kosong'));
      expect(sql, contains('cardinality(cara_tagih) >= 1'));
      // cardinality, bukan array_length: array_length(x, 1) berbunyi
      // NULL untuk array kosong, dan CHECK yang NULL dianggap lolos.
      expect(sql, isNot(contains('array_length(cara_tagih')));
    });

    test('database menolak nilai di luar va dan transfer', () {
      final sql = File('supabase/cara_tagih.sql').readAsStringSync();
      expect(sql, contains('resto_billing_cara_tagih_sah'));
    });

    test('baris lama diisi dari payment_method saat SQL dijalankan', () {
      final sql = File('supabase/cara_tagih.sql').readAsStringSync();
      expect(sql, contains('update resto_billing'));
      expect(sql, contains("when payment_method = 'transfer'"));
    });
  });
}
