import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pos_app/models/billing.dart';

/// Tiap kolom yang dibaca model harus ikut diminta kuerinya.
///
/// ── Kejadian yang membuat berkas ini ada ────────────────────────────
///
/// `BillingInvoice.fromMap` membaca `payment_url`, tapi
/// `_kolomTagihan` -- daftar kolom yang diminta ke PostgREST -- tidak
/// menyebutnya. Kolom yang tidak diminta tidak ada di map, `as String?`
/// memulangkan null tanpa bergalat, `tautanHidup` selalu false, dan
/// kartu "Halaman Pembayaran" TIDAK PERNAH muncul.
///
/// Tautannya terbit, tersimpan benar di basis data, dan tidak ada satu
/// pun cara bagi pemilik merchant untuk melihatnya. Dari layar, yang
/// terlihat: tagihan dibuat, lalu tidak terjadi apa-apa.
///
/// Daftar kolomnya ditulis satu per satu dan bukan `*` dengan alasan
/// yang sah -- proof_base64 rata-rata 83 kB per baris. Harganya adalah
/// justru kegagalan diam ini.
void main() {
  final repo = File('lib/db/billing_repository.dart').readAsStringSync();
  final model = File('lib/models/billing.dart').readAsStringSync();

  // Daftar kolom yang benar-benar diminta ke PostgREST.
  final daftar = RegExp(r"const _kolomTagihan =(.*?);", dotAll: true)
      .firstMatch(repo)!
      .group(1)!;
  final diminta = RegExp(r"'([^']*)'")
      .allMatches(daftar)
      .expand((m) => m.group(1)!.split(','))
      .map((k) => k.trim())
      .where((k) => k.isNotEmpty)
      .toSet();

  group('kolom yang dibaca model ikut diminta kuerinya', () {
    test('payment_url diminta', () {
      expect(diminta, contains('payment_url'),
          reason: 'tanpa ini kartu tautan tidak pernah muncul');
    });

    // Penjaga yang sesungguhnya: setiap map['...'] di fromMap harus
    // punya pasangannya di daftar kolom. Kolom berikutnya yang lupa
    // didaftarkan akan ketahuan di sini, bukan dari laporan "ga ada
    // action apa2".
    test('SETIAP kolom yang dibaca fromMap ada di daftar', () {
      final awal = model.indexOf('factory BillingInvoice.fromMap');
      expect(awal, greaterThan(0));
      // Batasnya dirapatkan ke penutup factory-nya sendiri; kelewat
      // jauh, yang terbaca kolom milik kelas lain di bawahnya.
      final blok = model.substring(awal, model.indexOf('\n      );', awal));
      final dibaca = RegExp(r"map\['([a-z_]+)'\]")
          .allMatches(blok)
          .map((m) => m.group(1)!)
          .toSet();
      expect(dibaca, contains('payment_url'),
          reason: 'irisan factory-nya meleset');
      // `restaurants(name)` dan alias datarnya `resto_name` hanya ada
      // di varian lintas resto dan di hasil RPC, bukan di daftar ini.
      final kurang = dibaca.difference(diminta)
        ..removeWhere((k) => k == 'restaurants' || k == 'resto_name');
      expect(kurang, isEmpty,
          reason: 'kolom ini dibaca model tapi tidak pernah diminta: $kurang');
    });
  });

  group('tautan hidup begitu kolomnya terisi', () {
    test('payment_url terisi dan tagihan masih terbuka', () {
      final inv = BillingInvoice.fromMap({
        'id': 'INV-x',
        'resto_id': 'r',
        'period_start': '2026-12-19',
        'period_end': '2026-12-23',
        'due_date': '2026-12-30',
        'amount': 43000,
        'status': 'unpaid',
        'payment_url': 'https://app.sandbox.midtrans.com/payment-links/abc',
        'va_expires_at': '2027-01-06T23:59:59Z',
      });
      expect(inv.paymentUrl, isNotNull);
      expect(inv.tautanHidup, isTrue);
    });
  });
}
