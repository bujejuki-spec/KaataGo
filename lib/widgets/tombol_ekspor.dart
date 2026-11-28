import 'package:flutter/material.dart';

/// Satu tombol ekspor untuk semua laporan: PDF atau XLSX.
///
/// Ditulis sekali, bukan disalin ke tiap layar laporan. Menu yang
/// disalin akan berbeda suatu saat — satu layar mendapat pilihan baru
/// dan yang lain tidak, dan yang memakai layar lain tidak punya cara
/// tahu pilihan itu ada.
///
/// Keadaan "sedang mengekspor" ikut dipegang di sini: tanpa penanda
/// itu, laporan besar membuat tombolnya tampak tidak bereaksi, dan yang
/// menekannya menekan lagi — lalu berkasnya dibuat dua kali.
class TombolEkspor extends StatelessWidget {
  /// Dipanggil dengan true untuk PDF, false untuk XLSX.
  final Future<void> Function({required bool pdf}) onEkspor;

  final bool sedangBekerja;

  /// Laporan ini punya versi PDF-nya.
  ///
  /// Kalau tidak, menunya tidak ditawarkan sama sekali — ketukannya
  /// langsung membuat XLSX. Menu berisi satu pilihan memaksa dua
  /// ketukan untuk sesuatu yang tidak punya pilihan.
  final bool adaPdf;

  const TombolEkspor({
    super.key,
    required this.onEkspor,
    required this.sedangBekerja,
    this.adaPdf = true,
  });

  @override
  Widget build(BuildContext context) {
    if (sedangBekerja) {
      return const Padding(
        padding: EdgeInsets.symmetric(horizontal: 16),
        child: Center(
          child: SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      );
    }

    if (!adaPdf) {
      return IconButton(
        icon: const Icon(Icons.download_outlined),
        tooltip: 'Ekspor XLSX',
        onPressed: () => onEkspor(pdf: false),
      );
    }

    return PopupMenuButton<String>(
      icon: const Icon(Icons.download_outlined),
      tooltip: 'Ekspor',
      onSelected: (v) => onEkspor(pdf: v == 'pdf'),
      itemBuilder: (_) => const [
        PopupMenuItem(value: 'pdf', child: Text('Ekspor PDF')),
        PopupMenuItem(value: 'xlsx', child: Text('Ekspor XLSX')),
      ],
    );
  }
}
