import 'package:flutter_test/flutter_test.dart';
import 'package:pos_app/models/receipt_data.dart';
import 'package:pos_app/utils/tax_calculator.dart';

/// PPN dipungut dari subtotal DITAMBAH service — notasi "++" yang lazim
/// di rumah makan di Indonesia.
///
/// Dan persen yang tercetak di struk harus dihitung dari dasar yang
/// sama. Saat keduanya berselisih, angkanya benar tapi persennya
/// bohong: PPN 11% pernah tercetak sebagai "10.48%".
void main() {
  // Struk nyata: 2 menu Rp 120.000, diskon Rp 12.000, service 5%.
  TaxBreakdown hitung({bool adaService = true}) => calculateCharges(
        lines: const [
          TaxableLine(baseTotal: 100000),
          TaxableLine(baseTotal: 20000),
        ],
        ppnPercent: 11,
        servicePercent: 5,
        serviceApplies: adaService,
        potongan: 12000,
      );

  ReceiptData struk(TaxBreakdown h) => ReceiptData(
        restoName: 'Kopi Mamen',
        reference: '21E8A236',
        dateTime: DateTime(2026, 12, 20),
        lines: const [],
        discountAmount: h.discount,
        serviceAmount: h.service,
        ppnAmount: h.ppn,
        appFeeAmount: h.appFee,
        roundingAmount: h.rounding,
        total: h.total,
      );

  test('service ikut kena PPN', () {
    final h = hitung();

    expect(h.dasarPungutan, 108000);
    expect(h.service, 5400);

    // 11% dari (90.000 + 4.500) dan (18.000 + 900), dibulatkan per
    // baris lalu dijumlahkan.
    expect(h.ppn, 10395 + 2079);
    expect(h.ppn, 12474);

    // Yang dulu: 11% dari 108.000 saja.
    expect(h.ppn, isNot(11880), reason: 'service tidak boleh dilewati');
  });

  test('persen di struk sama dengan tarif yang dipungut', () {
    expect(struk(hitung()).ppnLabel, 'PPN 11%');
  });

  test('tanpa service, PPN tetap 11% dari subtotal', () {
    final h = hitung(adaService: false);

    expect(h.service, 0);
    expect(h.ppn, 11880);
    expect(struk(h).ppnLabel, 'PPN 11%');
  });

  test('totalnya tetap berjumlah utuh', () {
    final h = hitung();
    expect(
      h.base - h.discount + h.service + h.ppn + h.appFee + h.rounding,
      h.total,
    );
  });
}
