import 'package:flutter/material.dart';

import '../theme.dart';
import '../utils/field_rules.dart';

/// Tarif PPN, Biaya Service, dan Pembulatan Total — satu blok, dipakai
/// bersama.
///
/// Dulu blok ini ditulis dua kali: di Edit Merchant milik KaataGo dan di
/// Mapping GL Account milik Finance. Saat owner dan admin ikut boleh
/// mengaturnya, salinan ketiga berarti tiga tempat yang harus diubah
/// setiap kali satu kalimat keterangannya dibetulkan — dan yang
/// terlewat akan menerangkan aturan yang sudah tidak berlaku.
class TarifPajakMerchant extends StatelessWidget {
  final TextEditingController ppnCtrl;
  final TextEditingController serviceCtrl;
  final int pembulatan;
  final ValueChanged<int> onPembulatan;
  final bool editing;

  const TarifPajakMerchant({
    super.key,
    required this.ppnCtrl,
    required this.serviceCtrl,
    required this.pembulatan,
    required this.onPembulatan,
    required this.editing,
  });

  /// Teks isian untuk sebuah tarif. Kosong berarti nol — kotak berisi
  /// "0" membuat orang mengira ada yang sudah disetel.
  static String teksTarif(double value) => value == 0
      ? ''
      : value.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '');

  /// Angka tarif dari isiannya. Koma diterima: papan ketik Indonesia
  /// memberi koma, dan `double.tryParse` menolaknya.
  static double nilaiTarif(String text) =>
      double.tryParse(text.trim().replaceAll(',', '.')) ?? 0;

  @override
  Widget build(BuildContext context) {
    final muted = KaataTheme.mutedOf(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: _isian(context,
                  label: 'PPN (%)', ctrl: ppnCtrl, namaGalat: 'PPN'),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _isian(context,
                  label: 'Service (%)',
                  ctrl: serviceCtrl,
                  namaGalat: 'Biaya service'),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          // Keterangannya dulu berbunyi "sudah termasuk keduanya", dan
          // itu tidak benar: harga menu hanya memuat PPN. Biaya Service
          // sengaja ditinggalkan di luar — ia pungutan per tagihan yang
          // cuma berlaku Dine In, dan memasukkannya ke harga membuat
          // satu menu punya dua harga tergantung cara memesannya.
          'Harga menu yang dilihat pelanggan sudah termasuk PPN. Biaya '
          'Service ditambahkan saat checkout, dan hanya untuk Dine In.',
          style: TextStyle(fontSize: 11.5, color: muted),
        ),
        const SizedBox(height: 14),
        // Pilihan tetap, bukan kotak isian. Kotak isian menerima 10000,
        // dan kelipatan 10000 pada tagihan Rp 12.000 membuangnya jadi
        // Rp 10.000 — seperlima pendapatan merchant, hilang tanpa satu
        // pun galat.
        const Text('Pembulatan Total',
            style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final e in const <int, String>{
              0: 'Mati',
              100: 'Rp 100',
              500: 'Rp 500',
              1000: 'Rp 1.000',
            }.entries)
              ChoiceChip(
                label: Text(e.value),
                selected: pembulatan == e.key,
                onSelected: editing ? (_) => onPembulatan(e.key) : null,
              ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          'Total dibulatkan KE BAWAH, jadi pelanggan tidak pernah membayar '
          'lebih dari harga menunya. Rp 68.765 dengan kelipatan Rp 100 '
          'menjadi Rp 68.700.',
          style: TextStyle(fontSize: 11.5, color: muted),
        ),
      ],
    );
  }

  Widget _isian(
    BuildContext context, {
    required String label,
    required TextEditingController ctrl,
    required String namaGalat,
  }) =>
      TextFormField(
        controller: ctrl,
        enabled: editing,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: rateFormatters,
        decoration: InputDecoration(
          labelText: label,
          filled: !editing,
          fillColor: editing ? null : KaataTheme.disabledFillOf(context),
        ),
        validator: (v) => validateRate(v, label: namaGalat),
      );
}
