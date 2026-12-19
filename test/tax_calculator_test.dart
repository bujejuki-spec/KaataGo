import 'package:flutter_test/flutter_test.dart';
import 'package:pos_app/utils/tax_calculator.dart';

void main() {
  group('menuPrice', () {
    test('adds PPN to the original price', () {
      expect(menuPrice(25000, ppnPercent: 11), 27750);
    });

    test('leaves an exempt product alone', () {
      expect(menuPrice(25000, ppnPercent: 11, ppnExempt: true), 25000);
    });

    test('leaves the price alone when there is no PPN', () {
      expect(menuPrice(25000, ppnPercent: 0), 25000);
    });

    test('never includes service — that is a per-bill Dine In charge', () {
      // Whatever the service rate, the menu figure only carries PPN.
      expect(menuPrice(100000, ppnPercent: 11), 111000);
    });
  });

  group('calculateCharges', () {
    test('builds base, service and PPN up from the original price', () {
      final result = calculateCharges(
        lines: [const TaxableLine(baseTotal: 100000)],
        ppnPercent: 11,
        servicePercent: 5,
        serviceApplies: true,
      );

      expect(result.base, 100000);
      expect(result.service, 5000);
      // 11% dari 105.000 — subtotal DITAMBAH service. Notasi "++".
      expect(result.ppn, 11550);
      expect(result.total, 116550);
    });

    test('service IKUT kena PPN — notasi "++"', () {
      // Harga, lalu service, lalu pajak atas keduanya: cara yang lazim
      // di rumah makan di Indonesia. Pernah diubah jadi `dasar × ppn%`
      // dan dikembalikan atas permintaan merchant. Lihat catatan di
      // calculateCharges.
      final result = calculateCharges(
        lines: [const TaxableLine(baseTotal: 100000)],
        ppnPercent: 11,
        servicePercent: 5,
        serviceApplies: true,
      );

      expect(result.ppn, ((result.base + result.service) * 0.11).round());
      expect(result.ppn, greaterThan((result.base * 0.11).round()));
    });

    test('diskon memotong subtotal, jadi service dan PPN ikut mengecil', () {
      final result = calculateCharges(
        lines: [const TaxableLine(baseTotal: 100000)],
        ppnPercent: 11,
        servicePercent: 5,
        serviceApplies: true,
        potongan: 20000,
      );

      // base tetap harga menunya, supaya baris "Subtotal" di struk
      // tetap menyebut harga menu.
      expect(result.base, 100000);
      expect(result.discount, 20000);
      expect(result.dasarPungutan, 80000);
      expect(result.service, 4000);
      // 11% dari 84.000 — dasar sesudah potongan, ditambah service.
      expect(result.ppn, 9240);
      expect(result.total, 80000 + 4000 + 9240);
    });

    test('potongan dibagi sebanding, menghormati pembebasan tiap baris', () {
      final result = calculateCharges(
        lines: [
          const TaxableLine(baseTotal: 60000),
          const TaxableLine(baseTotal: 40000, ppnExempt: true),
        ],
        ppnPercent: 10,
        servicePercent: 0,
        serviceApplies: true,
        potongan: 10000,
      );

      // Potongan 10.000 dibagi 60/40 → baris pertama kena 6.000.
      // PPN hanya dari baris pertama: 10% dari 54.000.
      expect(result.ppn, 5400);
    });

    test('potongan tidak pernah melebihi subtotalnya', () {
      final result = calculateCharges(
        lines: [const TaxableLine(baseTotal: 10000)],
        ppnPercent: 11,
        servicePercent: 5,
        serviceApplies: true,
        potongan: 999999,
      );

      expect(result.discount, 10000);
      expect(result.dasarPungutan, 0);
      expect(result.service, 0);
      // PPN minus adalah angka yang tidak ada artinya di mana pun.
      expect(result.ppn, 0);
      expect(result.total, 0);
    });

    test('drops service for take away but keeps PPN', () {
      final result = calculateCharges(
        lines: [const TaxableLine(baseTotal: 100000)],
        ppnPercent: 11,
        servicePercent: 5,
        serviceApplies: false,
      );

      expect(result.service, 0);
      expect(result.ppn, 11000);
      expect(result.total, 111000);
    });

    test('take away total matches the menu price exactly', () {
      // Nothing is added beyond PPN, so what the customer saw on the
      // menu is what they pay.
      const base = 25000;
      final result = calculateCharges(
        lines: [const TaxableLine(baseTotal: base)],
        ppnPercent: 11,
        servicePercent: 5,
        serviceApplies: false,
      );

      expect(result.total, menuPrice(base, ppnPercent: 11));
    });

    test('honours per-line exemptions', () {
      final result = calculateCharges(
        lines: [
          const TaxableLine(baseTotal: 100000),
          const TaxableLine(baseTotal: 100000, ppnExempt: true),
          const TaxableLine(baseTotal: 100000, serviceExempt: true),
        ],
        ppnPercent: 11,
        servicePercent: 5,
        serviceApplies: true,
      );

      expect(result.base, 300000);
      // Only the first two lines carry service.
      expect(result.service, 5000 + 5000);
      // Baris 1: 11% dari 105.000 (service-nya ikut). Baris 2: bebas
      // PPN. Baris 3: 11% dari 100.000 — bebas service, jadi tidak ada
      // service yang bisa ikut dipajaki.
      expect(result.ppn, 11550 + 0 + 11000);
    });

    test('components always add back up to the total', () {
      for (final amount in [1, 999, 7777, 33333, 123456, 1000000]) {
        final result = calculateCharges(
          lines: [TaxableLine(baseTotal: amount)],
          ppnPercent: 11,
          servicePercent: 5,
          serviceApplies: true,
        );
        expect(
            result.base -
                result.discount +
                result.service +
                result.ppn +
                result.appFee +
                result.rounding,
            result.total,
            reason: 'breakdown drifted for $amount');
      }
    });

    test('adds nothing when both rates are zero', () {
      final result = calculateCharges(
        lines: [const TaxableLine(baseTotal: 12345)],
        ppnPercent: 0,
        servicePercent: 0,
        serviceApplies: true,
      );

      expect(result.base, 12345);
      expect(result.service, 0);
      expect(result.ppn, 0);
      expect(result.total, 12345);
    });
  });

  group('menuPriceNote', () {
    test('names the PPN rate', () {
      expect(menuPriceNote(11), 'Harga sudah termasuk PPN 11%');
    });

    test('says nothing when there is no PPN', () {
      expect(menuPriceNote(0), isNull);
    });

    test('trims a trailing zero from the rate', () {
      expect(formatPercent(11), '11%');
      expect(formatPercent(2.5), '2.5%');
    });
  });

  group('yang harus dibayar', () {
    // Harga menu dan total tagihan adalah dua angka berbeda, dan
    // memakai yang keliru berarti pelanggan melihat nominal yang tidak
    // sama dengan yang ditagih QR-nya.
    const lines = [TaxableLine(baseTotal: 35000)];

    test('Dine In: total lebih besar daripada harga menunya', () {
      final charges = calculateCharges(
        lines: lines,
        ppnPercent: 11,
        servicePercent: 5,
        serviceApplies: true,
      );
      final hargaMenu = menuPrice(35000, ppnPercent: 11);

      expect(charges.total, greaterThan(hargaMenu));
      // Selisihnya service-nya BESERTA PPN atas service itu: harga
      // menu sudah memuat PPN atas menunya, yang tersisa cuma yang
      // ditambahkan service. Dulu selisihnya persis sebesar service
      // saja, waktu service belum ikut dipajaki.
      final ppnAtasService = (charges.service * 0.11).round();
      expect(charges.total - hargaMenu, charges.service + ppnAtasService);
    });

    test('Take Away: keduanya sama persis', () {
      // Inilah sebabnya selisih itu bisa lolos lama — separuh pesanan
      // memang tidak menunjukkannya sama sekali.
      final charges = calculateCharges(
        lines: lines,
        ppnPercent: 11,
        servicePercent: 5,
        serviceApplies: false,
      );
      expect(charges.total, menuPrice(35000, ppnPercent: 11));
    });
  });
}
