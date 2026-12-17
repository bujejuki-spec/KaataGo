// Penyedia VA tagihan: tepat satu, per merchant.
//
// Yang dijaga di sini bukan dropdown-nya, tapi apa yang tersimpan dan
// terbaca kembali — karena nilai inilah yang menentukan ke rekening
// siapa uang tagihan merchant mendarat.

import 'package:flutter_test/flutter_test.dart';
import 'package:pos_app/models/billing.dart';

void main() {
  group('Penyedia tagihan per merchant', () {
    test('bawaannya midtrans — yang sudah berjalan', () {
      expect(const RestoBilling(restoId: 'r1').penyediaTagihan, 'midtrans');
      expect(const RestoBilling(restoId: 'r1').tagihLewatGdc, isFalse);
    });

    test('baris lama tanpa kolomnya terbaca sebagai midtrans', () {
      // Bukan kosong: nilai kosong akan tersimpan balik dan ditolak
      // CHECK di database, dan merchant itu tidak akan bisa dibuatkan
      // VA oleh penyedia mana pun.
      final lama = RestoBilling.fromMap(const {
        'resto_id': 'r1',
        'payment_method': 'va',
      });
      expect(lama.penyediaTagihan, 'midtrans');
    });

    test('tersimpan dan terbaca kembali utuh', () {
      final gdc = const RestoBilling(restoId: 'r1', penyediaTagihan: 'gdc');
      expect(gdc.toMap()['penyedia_tagihan'], 'gdc');
      expect(RestoBilling.fromMap(gdc.toMap()).penyediaTagihan, 'gdc');
      expect(RestoBilling.fromMap(gdc.toMap()).tagihLewatGdc, isTrue);
    });

    test('copyWith memindahkan penyedianya', () {
      final pindah =
          const RestoBilling(restoId: 'r1').copyWith(penyediaTagihan: 'gdc');
      expect(pindah.tagihLewatGdc, isTrue);
      // Yang tidak disebut tidak ikut berubah.
      expect(pindah.paymentMethod, 'va');
    });

    test('hanya ada SATU medan penyedia — bukan dua saklar', () {
      // "Dua-duanya aktif" tidak bisa diungkapkan: satu medan bertipe
      // String, jadi tidak ada bentuk yang menyatakannya. Penjaga ini
      // berbunyi kalau suatu saat ada yang menambahkan saklar kedua.
      final peta = const RestoBilling(restoId: 'r1').toMap();
      final medanPenyedia = peta.keys
          .where((k) => k.contains('penyedia') || k.contains('gateway'))
          .toList();
      expect(medanPenyedia, ['penyedia_tagihan'],
          reason: 'Penyedia harus tetap satu medan, bukan sepasang saklar '
              'yang bisa menyala dua-duanya.');
    });
  });
}
