import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/receipt_data.dart';
import '../theme.dart';
import '../utils/tax_calculator.dart';

/// Rincian tagihan di atas tombol bayar: harga barang, service, PPN,
/// Biaya Layanan Aplikasi, lalu totalnya.
///
/// Semuanya dipisah, SAMA PERSIS dengan rincian di struk.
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

  /// Pembulatan — nol atau NEGATIF.
  ///
  /// Nol kalau tagihan ini punya potongan: di sana pembulatannya
  /// dihitung SESUDAH potongan, jadi barisnya duduk di kotak potongan
  /// bersama angka yang benar-benar dibayar. Dua baris Pembulatan di
  /// satu layar lebih membingungkan daripada satu di tempat yang
  /// sedikit tidak terduga.
  final int pembulatan;

  /// Total yang ditampilkan, kalau bukan [charges.total] — dipakai saat
  /// pembulatan sudah masuk ke dalamnya.
  final int? totalTampil;

  const ChargeSummary({
    super.key,
    required this.charges,
    required this.ppnPercent,
    required this.servicePercent,
    required this.serviceApplies,
    required this.currency,
    this.pembulatan = 0,
    this.totalTampil,
  });

  @override
  Widget build(BuildContext context) {
    // Diambil dari TaxBreakdown, yang menjamin
    // base + service + ppn + appFee = total. Diturunkan dari selisih (seperti sebelumnya), barisnya
    // ikut menyerap diskon dan tercetak sebagai service negatif.
    final showService = serviceApplies && charges.service > 0;
    final showPpn = charges.ppn > 0;
    final showAppFee = charges.appFee > 0;

    return Column(
      children: [
        if (showService || showPpn || showAppFee || pembulatan != 0) ...[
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
          if (showAppFee) ...[
            const SizedBox(height: 4),
            // Tanpa persen di labelnya, walau tarifnya bisa berupa
            // persen. Angkanya sama untuk Dine In dan Take Away, dan
            // persen yang ditempel di sini akan dibaca pelanggan sebagai
            // pungutan ketiga di atas PPN dan service — yang lebih sulit
            // dijelaskan kasir daripada satu baris bernilai jelas.
            _row(
              context,
              TarifLayananAplikasi.label,
              currency.format(charges.appFee),
              muted: true,
            ),
          ],
          if (pembulatan != 0) ...[
            const SizedBox(height: 4),
            // Angkanya sudah bertanda minus. Tidak ada tanda yang
            // ditambahkan di sini, dan tidak boleh — "− -100" adalah
            // hal yang pernah tampil di aplikasi kasir lain.
            _row(
              context,
              ReceiptData.labelPembulatan,
              currency.format(pembulatan),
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
              currency.format(totalTampil ?? charges.total),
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
