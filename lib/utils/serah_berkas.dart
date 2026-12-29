import 'dart:typed_data';

import 'package:flutter/widgets.dart';

import '../widgets/app_toast.dart';

import 'simpan_bagikan.dart';

/// Menyerahkan berkas jadi ke orangnya — unduhan di peramban, folder
/// Download di ponsel.
///
/// Memulangkan nama berkas yang tersimpan, atau null kalau penyerahannya
/// sudah terlihat sendiri (unduhan peramban, lembar bagikan). Layar
/// pemanggilnya hanya perlu berkata "tersimpan di Download" saat ada
/// namanya.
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
Future<String?> serahkanBerkas({
  required Uint8List bytes,
  required String nama,
  required String tipe,
}) =>
    simpanLaluBagikan(bytes, nama, tipe);

const mimeXlsx =
    'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';
const mimePdf = 'application/pdf';

/// Menyerahkan berkas, lalu mengatakan di mana ia berada kalau perlu.
///
/// Penyimpanan ke folder Download tidak menampilkan apa pun sendiri —
/// tidak ada lembar yang terbuka, tidak ada bilah unduhan. Tanpa kabar
/// ini, menekan Ekspor terasa seperti tidak terjadi apa-apa, dan
/// orangnya menekannya lagi.
///
/// Nama berkasnya ikut disebut karena bisa berbeda dari yang diminta:
/// Android menambahkan "(1)" daripada menimpa laporan sebelumnya.
Future<void> serahkanBerkasLaluKabari(
  BuildContext context, {
  required Uint8List bytes,
  required String nama,
  required String tipe,
}) async {
  final tersimpan = await serahkanBerkas(bytes: bytes, nama: nama, tipe: tipe);
  if (tersimpan == null || !context.mounted) return;
  showAppToast(context, 'Tersimpan di Download/$tersimpan');
}
