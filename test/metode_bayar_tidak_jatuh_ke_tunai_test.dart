import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pos_app/models/metode_bayar.dart';

/// Metode bayar tidak boleh digolongkan lewat daftar yang ditulis ulang
/// di tiap layar.
///
/// Tiga layar pernah punya `switch` sendiri berisi 'cash'/'qris'/
/// 'transfer'. Saat QRIS Statis lahir, tidak satu pun ikut ditambahi:
/// pembayaran lewat QR cetak jatuh ke cabang terakhir dan tercatat
/// sebagai TUNAI — di layar yang justru dipakai mencocokkan laci.
void main() {
  group('semua kode dikenali', () {
    test('qris_static bukan tunai', () {
      final m = MetodeBayar.dariKode('qris_static');
      expect(m, MetodeBayar.qrisStatis);
      expect(m, isNot(MetodeBayar.tunai));
    });

    test('tiap nilai enum bisa dibaca balik dari kodenya', () {
      for (final m in MetodeBayar.values) {
        expect(MetodeBayar.dariKode(m.kode), m, reason: m.kode);
      }
    });

    test('kode warisan berhuruf kecil maupun besar sama-sama dikenali', () {
      expect(MetodeBayar.dariKode('tunai'), MetodeBayar.tunai);
      expect(MetodeBayar.dariKode('Tunai'), MetodeBayar.tunai);
      expect(MetodeBayar.dariKode('QRIS Statis'), MetodeBayar.qrisStatis);
      expect(MetodeBayar.dariKode('qris statis'), MetodeBayar.qrisStatis);
    });

    test('labelnya tidak pernah membocorkan kode mentah', () {
      for (final m in MetodeBayar.values) {
        expect(MetodeBayar.labelDari(m.kode), m.label);
        expect(MetodeBayar.labelDari(m.kode), isNot(contains('_')));
      }
    });
  });

  group('layar tidak menggolongkan sendiri', () {
    const berkas = [
      'lib/screens/finance_income_screen.dart',
      'lib/screens/transaction_history_screen.dart',
      'lib/widgets/order_card.dart',
    ];

    test('tidak ada daftar metode yang ditulis tangan', () {
      for (final p in berkas) {
        final isi = File(p).readAsStringSync();
        expect(isi, contains('metode_bayar.dart'),
            reason: '$p harus memakai sumber bersama');
        expect(isi.contains("'cash': 'Tunai'"), isFalse,
            reason: '$p menulis ulang daftar labelnya');
      }
    });
  });
}
