import 'dart:typed_data';

import 'unduh_web.dart';

/// Di peramban, berkasnya diunduh langsung — tidak ada lembar bagikan
/// untuk dibuka, dan folder Unduhan memang tujuan yang diharapkan
/// orangnya.
///
/// Memulangkan null, bukan nama berkasnya: peramban sudah menampilkan
/// unduhannya sendiri, dan mengatakannya lagi lewat toast berarti dua
/// pemberitahuan untuk satu kejadian.
Future<String?> simpanLaluBagikan(
    Uint8List bytes, String nama, String tipe) async {
  unduhBerkasWeb(bytes, nama, tipe);
  return null;
}
