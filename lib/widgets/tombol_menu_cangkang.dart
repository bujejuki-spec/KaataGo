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

  /// Isi slot `leading` sebuah AppBar — atau null kalau tidak ada yang
  /// perlu digambar di sana.
  ///
  /// ── Kenapa null, bukan widget kosong ──────────────────────────────
  ///
  /// `leading` yang berisi apa pun — termasuk `SizedBox.shrink()` —
  /// tetap memesan jatah lebarnya di AppBar, 56 piksel. Yang terlihat:
  /// tidak ada tombol, tapi judulnya terdorong masuk sejauh itu, seolah
  /// sengaja ditaruh agak ke tengah.
  ///
  /// Itu yang terjadi di layar Waiters. Dia satu-satunya beranda yang
  /// berada DI LUAR cangkang menu — tidak ada tombol menu untuk
  /// digambar, dan tidak ada rute di bawahnya untuk panah kembali —
  /// jadi slotnya terisi widget kosong yang tetap menggeser namanya.
  ///
  /// Layar lain tidak kena karena semuanya dibuka sebagai rute di atas
  /// yang lain: di sana selalu ada panah kembali yang memang mengisi
  /// slot itu.
  static Widget? atau(BuildContext context) {
    final bisaKembali = ModalRoute.of(context)?.canPop ?? false;
    if (bisaKembali || CangkangMenu.of(context) != null) {
      return const TombolMenuCangkang();
    }
    return null;
  }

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
