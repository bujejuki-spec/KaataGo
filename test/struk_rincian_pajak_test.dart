import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pos_app/models/receipt_data.dart';

/// Struk memisahkan harga barang, service, dan PPN — masing-masing
/// dengan persentasenya.
///
/// Persentasenya dihitung dari angka yang tercetak di struk itu sendiri,
/// bukan dari setelan resto hari ini. Setelan bisa diubah besok; struk
/// adalah potret satu transaksi yang sudah lewat, dan "PPN 12%" di
/// sebelah angka yang sebenarnya 11% lebih buruk daripada "PPN" saja.
ReceiptData _struk({int total = 23310, int? service = 1000, int? ppn = 2310}) =>
    ReceiptData(
      restoName: 'Kopi Maman',
      reference: '#007',
      dateTime: DateTime(2026, 11, 29),
      lines: const [],
      total: total,
      serviceAmount: service,
      ppnAmount: ppn,
    );

void main() {
  group('kasus yang dilaporkan: item 20.000, service 5%, PPN 11%', () {
    final d = _struk();

    test('harga barangnya berdiri sendiri, tanpa PPN di dalamnya', () {
      expect(d.subtotal, 20000);
    });

    test('ketiganya menjumlah ke total', () {
      expect(d.subtotal + d.serviceAmount! + d.ppnAmount!, d.total);
    });

    test('persentase service ikut tercetak', () {
      expect(d.serviceLabel, 'Biaya Service 5%');
    });

    test('persentase PPN dihitung dari subtotal + service', () {
      // 2.310 / 21.000 = 11%. Dari subtotal saja ia akan tercetak
      // 11,55% — angka yang tidak pernah disetel siapa pun.
      expect(d.ppnLabel, 'PPN 11%');
    });
  });

  group('saat persentasenya tidak bisa dihitung, labelnya polos', () {
    test('tanpa service', () {
      expect(_struk(total: 22200, service: 0, ppn: 2200).serviceLabel,
          'Biaya Service');
    });

    test('tanpa PPN', () {
      expect(_struk(total: 21000, service: 1000, ppn: 0).ppnLabel, 'PPN');
    });

    test('tanpa keduanya — transaksi sebelum pajak ada', () {
      final d = _struk(total: 20000, service: null, ppn: null);
      expect(d.serviceLabel, 'Biaya Service');
      expect(d.ppnLabel, 'PPN');
      expect(d.subtotal, 20000);
    });

    test('struk bernilai nol tidak membagi dengan nol', () {
      final d = _struk(total: 0, service: 0, ppn: 0);
      expect(d.serviceLabel, 'Biaya Service');
      expect(d.ppnLabel, 'PPN');
    });
  });

  test('persentase pecahan tidak tercetak dengan nol menggantung', () {
    // Service 2,5% dari 20.000 = 500.
    expect(_struk(total: 20500, service: 500, ppn: 0).serviceLabel,
        'Biaya Service 2.5%');
  });

  group('kedua pencetaknya memakai label yang sama', () {
    // Struk di layar dan PNG/PDF yang tersimpan adalah dua berkas yang
    // berbeda. Memperbaiki salah satunya saja berarti yang memegang
    // kertas dan yang melihat layar membaca dua struk berbeda.
    for (final f in const [
      'lib/widgets/receipt_view.dart',
      'lib/utils/receipt_image.dart',
    ]) {
      test(f, () {
        final kode = File(f).readAsStringSync();
        expect(kode, contains('data.serviceLabel'));
        expect(kode, contains('data.ppnLabel'));
        // Label mentahnya tidak boleh tertinggal di mana pun.
        expect(kode, isNot(contains("('Biaya Service',")));
        expect(kode, isNot(contains("('PPN',")));
      });
    }
  });
}
