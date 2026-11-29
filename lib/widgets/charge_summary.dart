import 'package:flutter/material.dart';

import '../theme.dart';
import 'package:intl/intl.dart';

import '../utils/tax_calculator.dart';

/// Rincian tagihan di atas tombol bayar: harga barang, service, PPN,
/// lalu totalnya.
///
/// Ketiganya dipisah, SAMA PERSIS dengan rincian di struk.
///
/// Dulu service dan PPN atas service dilipat jadi satu baris, dan PPN
/// barangnya tidak disebut sama sekali — hanya diakui lewat catatan
/// "harga sudah termasuk PPN" di bawah total. Yang membayar lalu
/// memegang struk yang merinci PPN-nya sebagai barisnya sendiri, dengan
/// angka yang tidak ada di layar mana pun yang baru saja dia setujui.
/// Dua cara membaca satu tagihan, dan dia tidak punya cara tahu
/// keduanya menjumlah ke angka yang sama.
class ChargeSummary extends StatelessWidget {
  final TaxBreakdown charges;

  final double ppnPercent;
  final double servicePercent;
  final bool serviceApplies;
  final NumberFormat currency;

  const ChargeSummary({
    super.key,
    required this.charges,
    required this.ppnPercent,
    required this.servicePercent,
    required this.serviceApplies,
    required this.currency,
  });

  @override
  Widget build(BuildContext context) {
    // Diambil dari TaxBreakdown, yang menjamin base + service + ppn =
    // total. Diturunkan dari selisih (seperti sebelumnya), barisnya
    // ikut menyerap diskon dan tercetak sebagai service negatif.
    final showService = serviceApplies && charges.service > 0;
    final showPpn = charges.ppn > 0;

    return Column(
      children: [
        if (showService || showPpn) ...[
          _row(context, 'Subtotal', currency.format(charges.base),
              muted: true),
          if (showService) ...[
            const SizedBox(height: 4),
            _row(
              context,
              'Biaya Service ${formatPercent(servicePercent)}',
              currency.format(charges.service),
              muted: true,
            ),
          ],
          if (showPpn) ...[
            const SizedBox(height: 4),
            _row(
              context,
              'PPN ${formatPercent(ppnPercent)}',
              currency.format(charges.ppn),
              muted: true,
            ),
          ],
          const Divider(height: 16),
        ],
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text('Total', style: TextStyle(fontSize: 18)),
            Text(
              currency.format(charges.total),
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
          ],
        ),
        // Catatan "harga sudah termasuk PPN" sengaja tidak ada lagi di
        // sini. PPN-nya sudah berdiri sebagai barisnya sendiri di atas;
        // mengatakannya sudah termasuk DAN menagihkannya terpisah
        // adalah dua pernyataan yang bertentangan dalam satu kotak.
      ],
    );
  }

  Widget _row(BuildContext context, String label, String value,
      {bool muted = false}) {
    final style = TextStyle(
      fontSize: 13.5,
      color: muted ? KaataTheme.mutedOf(context) : null,
    );
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [Text(label, style: style), Text(value, style: style)],
    );
  }
}
