import 'package:flutter/material.dart';

import 'cangkang_menu.dart';

/// Tombol kiri-atas sebuah AppBar: menu, kembali, atau tidak ada.
///
/// ── Kenapa satu widget untuk tiga hal ────────────────────────────────
///
/// Slot `leading` cuma satu. Begitu ia diisi, AppBar berhenti menggambar
/// panah kembalinya sendiri — jadi tombol menu yang ditaruh di sana akan
/// menelan panah kembali pada layar yang memang perlu kembali.
///
/// Yang benar ditentukan di tempat ketukannya terjadi, bukan di tiap
/// layar:
///
/// * ada rute di bawahnya  → panah kembali, seperti biasa;
/// * layar pertama di dalam cangkang → tombol menu;
/// * di luar cangkang dan tidak bisa kembali → tidak ada apa-apa, dan
///   AppBar-nya kembali seperti semula.
///
/// Ditentukan per layar, cabang ketiga itu yang paling mudah terlupa:
/// layar yang sama dibuka dari dua tempat, dan yang satu mendapat
/// tombol yang menutupi judulnya.
class TombolMenuCangkang extends StatelessWidget {
  const TombolMenuCangkang({super.key});

  @override
  Widget build(BuildContext context) {
    // Rute di bawahnya dulu. Sub-layar di dalam menu tetap butuh panah
    // kembalinya — cangkangnya tidak tahu jalan pulang ke tengah-tengah
    // sebuah alur.
    final bisaKembali = ModalRoute.of(context)?.canPop ?? false;
    if (bisaKembali) return const BackButton();

    final cangkang = CangkangMenu.of(context);
    if (cangkang == null) return const SizedBox.shrink();

    return IconButton(
      icon: const Icon(Icons.menu),
      tooltip: 'Buka menu',
      onPressed: cangkang.buka,
    );
  }
}
