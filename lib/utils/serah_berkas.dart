import 'dart:typed_data';

import 'simpan_bagikan.dart';

/// Menyerahkan berkas jadi ke orangnya — unduhan di peramban, lembar
/// bagikan di ponsel.
///
/// Bedanya diurus impor bersyarat di [simpanLaluBagikan], bukan
/// percabangan `kIsWeb` di sini: `dart:io` tidak punya wujud apa pun
/// di peramban, dan satu impor tanpa syarat sudah cukup membuat
/// seluruh konsol web gagal dibangun.
///
/// Dulu tinggal di `absensi_export.dart` dan ikut terbuang bersama
/// fitur absensi — padahal empat layar yang bertahan memakainya:
/// Pemasukan, Jurnal, Laporan Keuangan, dan Laporan Merchant. Rumah
/// barunya di sini supaya namanya menyebut apa yang ia kerjakan.
Future<void> serahkanBerkas({
  required Uint8List bytes,
  required String nama,
  required String tipe,
}) =>
    simpanLaluBagikan(bytes, nama, tipe);

const mimeXlsx =
    'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';
const mimePdf = 'application/pdf';
