import 'dart:convert';

import 'package:flutter/material.dart';

import '../db/bukti_tagihan_repository.dart';
import '../models/billing.dart';
import '../theme.dart';

/// Pratinjau bukti bayar sebuah tagihan, diambil saat kartunya digambar.
///
/// ── Yang berubah, dan yang tidak ────────────────────────────────────
///
/// Tampilannya TIDAK berubah: kotak 140 piksel yang bisa diketuk untuk
/// melihatnya utuh, sama seperti sebelumnya. Yang berubah kapan
/// buktinya diminta.
///
/// Dulu seluruhnya ikut di daftar — sampai 500 tagihan x 83 kB sekali
/// buka, dibuka atau tidak satu pun buktinya. Sekarang yang diminta
/// hanya kartu yang benar-benar digambar, dan hasilnya diingat selama
/// sesi berjalan.
///
/// Dipilih begini, bukan diganti ikon seperti di kotak masuk, karena
/// di sini pratinjaunya memang dipakai: Super Admin memeriksa sekilas
/// mana yang buktinya meyakinkan tanpa membuka satu per satu.
class BuktiTagihanGambar extends StatefulWidget {
  final BillingInvoice tagihan;

  const BuktiTagihanGambar({super.key, required this.tagihan});

  @override
  State<BuktiTagihanGambar> createState() => _BuktiTagihanGambarState();
}

class _BuktiTagihanGambarState extends State<BuktiTagihanGambar> {
  late Future<String?> _bukti;

  @override
  void initState() {
    super.initState();
    _bukti = widget.tagihan.buktiSudahDimuat
        ? Future.value(widget.tagihan.proofBase64)
        : BuktiTagihanRepository().satu(widget.tagihan.id);
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<String?>(
      future: _bukti,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          // Tingginya ditahan 140 supaya kartu di bawahnya tidak
          // melompat begitu buktinya mendarat.
          return Container(
            height: 140,
            decoration: BoxDecoration(
              color: KaataTheme.softFillOf(context),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Center(
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          );
        }
        final data = snap.data;
        if (data == null || data.isEmpty) return const SizedBox.shrink();
        return GestureDetector(
          onTap: () => showDialog<void>(
            context: context,
            // Dialognya dibuka di navigator yang SAMA dengan yang
            // menutupnya. Lihat catatan di dialog_di_navigator_test.dart.
            useRootNavigator: false,
            builder: (_) => Dialog(
              child: InteractiveViewer(child: Image.memory(base64Decode(data))),
            ),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: Image.memory(
              base64Decode(data),
              height: 140,
              width: double.infinity,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => const SizedBox.shrink(),
            ),
          ),
        );
      },
    );
  }
}
