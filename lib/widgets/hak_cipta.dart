import 'package:flutter/material.dart';

import '../theme.dart';

/// Pemilik dan tahun terbit KaataGo.
///
/// Satu sumber untuk seluruh aplikasi. Ditulis ulang di tiap layar yang
/// menampilkannya, dua di antaranya akan berselisih suatu saat — dan
/// nama badan hukum yang berbeda di dua layar adalah persis hal yang
/// tidak boleh terjadi pada keterangan hak cipta.
const String pemilikKaataGo = 'PT Zero State Tech';

/// Tahun KaataGo pertama terbit.
const int tahunMulaiKaataGo = 2026;

/// Keterangan hak cipta, mengikuti tahun berjalan.
///
/// Rentangnya tumbuh sendiri: '© 2026' selama masih 2026, lalu
/// '© 2026–2027' dan seterusnya. Tahun yang dipatok di dalam teks akan
/// basi persis pada 1 Januari, dan tidak ada yang mengingatnya sampai
/// ada yang menyadari aplikasinya mengaku terbit tahun lalu.
///
/// [sekarang] hanya untuk tes.
String teksHakCipta({DateTime? sekarang}) {
  final tahun = (sekarang ?? DateTime.now()).year;
  final rentang = tahun > tahunMulaiKaataGo
      ? '$tahunMulaiKaataGo–$tahun'
      : '$tahunMulaiKaataGo';
  return '© $rentang $pemilikKaataGo';
}

/// Baris hak cipta, seragam di tiap layar yang memuatnya.
class HakCipta extends StatelessWidget {
  const HakCipta({super.key, this.padding, this.rataTengah = true});

  final EdgeInsetsGeometry? padding;

  /// Rata tengah di layar yang memusatkan isinya; rata kiri saat ia
  /// berdiri sebaris dengan keterangan lain, seperti nomor versi di
  /// laci menu — dua baris kecil yang tidak sejajar terbaca seperti
  /// salah satunya salah tempat.
  final bool rataTengah;

  @override
  Widget build(BuildContext context) {
    final teks = Text(
      teksHakCipta(),
      textAlign: rataTengah ? TextAlign.center : TextAlign.start,
      style: TextStyle(
        color: KaataTheme.mutedOf(context),
        fontSize: 11.5,
      ),
    );
    return padding == null ? teks : Padding(padding: padding!, child: teks);
  }
}
