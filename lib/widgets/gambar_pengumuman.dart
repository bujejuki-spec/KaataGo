import 'dart:convert';

import 'package:flutter/material.dart';

import '../db/gambar_pengumuman_repository.dart';
import '../models/announcement.dart';
import '../theme.dart';

/// Gambar sebuah pengumuman, diambil saat benar-benar akan dilihat.
///
/// Daftar kotak masuk tidak lagi membawa `image_base64` — lihat
/// [GambarPengumumanRepository]. Widget ini yang mengambilnya, dan
/// hanya untuk pengumuman yang sedang dibuka.
class GambarPengumuman extends StatefulWidget {
  final Announcement pengumuman;

  const GambarPengumuman({super.key, required this.pengumuman});

  @override
  State<GambarPengumuman> createState() => _GambarPengumumanState();
}

class _GambarPengumumanState extends State<GambarPengumuman> {
  late Future<String?> _gambar;

  @override
  void initState() {
    super.initState();
    // Yang barisnya kebetulan sudah membawa gambarnya tidak perlu
    // bertanya lagi.
    _gambar = widget.pengumuman.gambarSudahDimuat
        ? Future.value(widget.pengumuman.imageBase64)
        : GambarPengumumanRepository().satu(widget.pengumuman.id);
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<String?>(
      future: _gambar,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          // Tingginya ditahan supaya teks di bawahnya tidak melompat
          // begitu gambarnya mendarat.
          return const SizedBox(
            height: 140,
            child: Center(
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
        return ClipRRect(
          borderRadius: BorderRadius.circular(12),
          // Gambar promo ditampilkan utuh, bukan dipotong pas kotak:
          // yang dipotong biasanya justru nominal diskon atau tanggal
          // berlakunya, yang ditaruh perancangnya di tepi gambar.
          child: Image.memory(
            base64Decode(data),
            fit: BoxFit.contain,
            errorBuilder: (_, __, ___) => const SizedBox.shrink(),
          ),
        );
      },
    );
  }
}

/// Penanda "ada gambarnya" di DAFTAR — tanpa mengambil gambarnya.
///
/// ── Kenapa bukan thumbnail aslinya ──────────────────────────────────
///
/// Thumbnail 56 piksel itu dulu digambar dari base64 utuh. Empat
/// pengumuman bergambar menyumbang 2,02 MB dari 2,15 MB seluruh tabel,
/// jadi kotak yang lebarnya setengah kuku itu berharga setengah
/// megabita sendiri — dan ikut terbawa tiap kali daftarnya dibuka,
/// dibuka atau tidak pengumumannya.
///
/// Yang hilang: rupa gambarnya di daftar. Yang tetap: pelanggan tahu
/// ada gambarnya, dan melihatnya utuh begitu dibuka.
class PenandaGambarPengumuman extends StatelessWidget {
  const PenandaGambarPengumuman({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 56,
      height: 56,
      decoration: BoxDecoration(
        color: KaataTheme.softFillOf(context),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Icon(
        Icons.image_outlined,
        size: 24,
        color: KaataTheme.mutedOf(context),
      ),
    );
  }
}
