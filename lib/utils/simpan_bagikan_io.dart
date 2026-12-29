import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

const _saluran = MethodChannel('kaatago/simpan');

/// Menaruh berkas di folder Download HP, atau membuka lembar bagikan
/// kalau itu tidak bisa.
///
/// Memulangkan nama berkas yang tersimpan, atau null kalau yang terbuka
/// lembar bagikan — layar pemanggilnya memakai itu untuk memutuskan
/// perlu-tidaknya mengatakan di mana berkasnya berada. Lembar bagikan
/// menceritakan dirinya sendiri; penyimpanan diam-diam tidak.
///
/// ── Kenapa tidak lagi selalu lembar bagikan ──────────────────────────
///
/// Dulu setiap ekspor membuka lembar bagikan, karena Android sejak
/// versi 10 melarang menulis ke folder umum dengan path biasa. Yang
/// terlewat: MediaStore justru menyediakan jalannya TANPA izin
/// penyimpanan sama sekali. Jadi larangannya nyata, tapi kesimpulannya
/// keliru — lembar bagikan bukan satu-satunya jalan yang tersisa.
///
/// Nama yang dipulangkan datang dari sistem, bukan dari yang diminta:
/// Android menambahkan "(1)" sendiri daripada menimpa berkas yang sudah
/// ada, dan yang menyebutkan nama permintaan akan menyuruh orangnya
/// mencari berkas yang tidak ada.
Future<String?> simpanLaluBagikan(
    Uint8List bytes, String nama, String tipe) async {
  if (Platform.isAndroid) {
    try {
      final tersimpan = await _saluran.invokeMethod<String>('keUnduhan', {
        'isi': bytes,
        'nama': nama,
        'tipe': tipe,
      });
      if (tersimpan != null && tersimpan.isNotEmpty) return tersimpan;
    } on PlatformException {
      // Jatuh ke lembar bagikan. Berkasnya sudah jadi dan orangnya
      // sudah menunggu — menggagalkan seluruh ekspor karena satu jalan
      // tertutup berarti pekerjaannya terbuang untuk alasan yang bisa
      // dilewati.
    } on MissingPluginException {
      // Mesin Flutter tanpa MainActivity-nya — tes widget, misalnya.
    }
  }

  final dir = await getTemporaryDirectory();
  final berkas = File('${dir.path}/$nama');
  await berkas.writeAsBytes(bytes);
  await Share.shareXFiles([XFile(berkas.path, mimeType: tipe)], subject: nama);
  return null;
}
