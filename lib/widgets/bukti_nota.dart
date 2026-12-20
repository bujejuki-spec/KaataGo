import 'dart:convert';

import 'package:flutter/material.dart';

import 'tombol_menu_cangkang.dart';

/// Bukti/nota yang tersimpan sebagai base64, berikut cara melihatnya.
///
/// ── Kenapa jadi widget bersama ───────────────────────────────────────
///
/// Penampil bukti dulu hidup sebagai kelas privat di dalam layar Saldo
/// Finance saja. Layar Pengeluaran — yang justru paling sering dipakai
/// untuk mencatatnya — tidak pernah menampilkannya sama sekali: notanya
/// tersimpan rapi di basis data, terlihat di dialog sebelum disimpan,
/// lalu lenyap begitu tersimpan.
///
/// Dua salinan penampil berarti yang satu bisa diperbaiki sementara
/// yang lain tidak, dan tidak ada yang menyadarinya sampai ada yang
/// membandingkan dua layar.
class BuktiNotaThumb extends StatelessWidget {
  final String base64Image;
  final double ukuran;

  const BuktiNotaThumb({super.key, required this.base64Image, this.ukuran = 40});

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: Image.memory(
        base64Decode(base64Image),
        width: ukuran,
        height: ukuran,
        fit: BoxFit.cover,
        // Blob yang rusak akan melempar di tengah penggambaran dan
        // menjatuhkan SELURUH daftar pengeluaran bersamanya.
        errorBuilder: (_, __, ___) => const Icon(Icons.broken_image_outlined),
      ),
    );
  }
}

class BuktiNotaViewer extends StatelessWidget {
  final String base64Image;
  final String keterangan;

  const BuktiNotaViewer({
    super.key,
    required this.base64Image,
    required this.keterangan,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        leading: const TombolMenuCangkang(),
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(keterangan, style: const TextStyle(fontSize: 15)),
      ),
      body: Center(
        child: InteractiveViewer(
          minScale: 0.5,
          maxScale: 5,
          child: Image.memory(
            base64Decode(base64Image),
            fit: BoxFit.contain,
            errorBuilder: (_, __, ___) => const Text(
              'Gambar tidak bisa ditampilkan.',
              style: TextStyle(color: Colors.white70),
            ),
          ),
        ),
      ),
    );
  }
}

/// Membuka buktinya layar penuh.
void bukaBuktiNota(BuildContext context, String base64Image, String keterangan) {
  Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) =>
          BuktiNotaViewer(base64Image: base64Image, keterangan: keterangan),
    ),
  );
}
