import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/customer_order.dart';
import '../models/receipt_data.dart';
import '../utils/tax_calculator.dart' show labelPungutan;
import '../theme.dart';

/// Rincian satu pesanan: dari harga barang sampai yang benar-benar
/// dibayar.
///
/// ── Kenapa ada ──────────────────────────────────────────────────────
///
/// Riwayat pesanan dulu menampilkan barang-barangnya lalu totalnya,
/// tanpa satu baris pun di antaranya. Selama tidak ada pungutan dan
/// tidak ada potongan, keduanya memang sama. Begitu ada, angkanya tidak
/// cocok — dan yang membaca tidak punya cara menduga sebabnya diskon,
/// PPN, atau salah hitung.
///
/// Urutannya sama dengan urutan menghitungnya, dan sama dengan struk:
/// harga barang, potongan, pungutan, pembulatan, total. Dua tempat yang
/// menampilkan angka yang sama dengan urutan berbeda akan dibaca
/// sebagai dua angka yang berbeda.
class RincianPungutan extends StatelessWidget {
  final CustomerOrder pesanan;

  const RincianPungutan({super.key, required this.pesanan});

  @override
  Widget build(BuildContext context) {
    final rp =
        NumberFormat.currency(locale: 'id_ID', symbol: 'Rp ', decimalDigits: 0);
    final muted = KaataTheme.mutedOf(context);

    // Dihitung dari barangnya sendiri, bukan diturunkan mundur dari
    // total. Total sudah dipotong diskon dan ditambah pungutan; menebak
    // balik dari sana berarti satu suku yang terlewat diam-diam
    // menggeser seluruh baris.
    final subtotal = pesanan.items.fold<int>(0, (a, i) => a + i.subtotal);

    final diskon = pesanan.discountAmount;
    final service = pesanan.serviceAmount ?? 0;
    final ppn = pesanan.ppnAmount ?? 0;
    final biayaApp = pesanan.appFeeAmount ?? 0;
    final bulat = pesanan.roundingAmount ?? 0;

    // Tidak ada pungutan, tidak ada potongan: totalnya sama dengan
    // jumlah barangnya, dan rincian yang isinya satu baris berulang
    // cuma menambah yang harus dibaca.
    if (diskon == 0 &&
        service == 0 &&
        ppn == 0 &&
        biayaApp == 0 &&
        bulat == 0) {
      return const SizedBox.shrink();
    }

    Widget baris(String label, String nilai, {bool tebal = false}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Row(
            children: [
              Expanded(
                child: Text(label,
                    style: TextStyle(
                        fontSize: 12.5,
                        color: tebal ? null : muted,
                        fontWeight: tebal ? FontWeight.w600 : null)),
              ),
              Text(nilai,
                  style: TextStyle(
                      fontSize: 12.5,
                      color: tebal ? null : muted,
                      fontWeight: tebal ? FontWeight.w600 : null)),
            ],
          ),
        );

    // Label pungutannya dipinjam dari struk, lengkap dengan persen yang
    // dihitung dari angka pesanan ini sendiri — bukan dari setelan
    // resto hari ini. Setelan bisa berubah; pesanan ini sudah lewat.
    final dasarPpn = subtotal - diskon + service;

    return Column(
      children: [
        const Divider(height: 18),
        baris('Harga barang', rp.format(subtotal)),
        if (diskon > 0)
          baris(
              (pesanan.discountName != null &&
                      pesanan.discountName!.trim().isNotEmpty)
                  ? 'Diskon — ${pesanan.discountName!.trim()}'
                  : 'Diskon',
              '-${rp.format(diskon)}'),
        if (service > 0)
          baris(labelPungutan('Biaya Service', service, subtotal - diskon),
              rp.format(service)),
        if (ppn > 0) baris(labelPungutan('PPN', ppn, dasarPpn), rp.format(ppn)),
        if (biayaApp > 0) baris('Biaya Layanan Aplikasi', rp.format(biayaApp)),
        if (bulat != 0) baris(ReceiptData.labelPembulatan, rp.format(bulat)),
        const Divider(height: 14),
        baris('Total', rp.format(pesanan.total), tebal: true),
      ],
    );
  }
}
