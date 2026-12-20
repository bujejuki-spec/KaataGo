import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Menu KaataGo Admin ditulis DUA KALI, dan keduanya harus sejalan.
///
/// Konsol web membacanya dari `_superAdmin` di `web_menu.dart`; APK
/// tidak pernah menyentuh berkas itu — `root_screen.dart` memakai
/// cangkang web hanya saat `kIsWeb`, dan di ponsel yang tampil adalah
/// ubin-ubin di `super_admin_home_screen.dart`.
///
/// Menambah menu di salah satunya saja tidak menimbulkan galat apa pun:
/// layarnya ada, rutenya benar, tesnya hijau — dan menunya cuma tidak
/// pernah muncul di tempat orangnya mencari. Sudah terjadi dengan
/// Master Bank, dan yang menemukannya bukan pengujian melainkan
/// pengguna yang bilang "ga ada".
void main() {
  /// Judul menu di `_superAdmin` milik konsol web.
  Set<String> judulWeb() {
    final isi = File('lib/screens/web_menu.dart').readAsStringSync();
    final mulai = isi.indexOf('const _superAdmin');
    final blok = isi.substring(mulai, isi.indexOf('\n];', mulai));
    return RegExp(r"judul: '([^']+)'")
        .allMatches(blok)
        .map((m) => m.group(1)!)
        .toSet();
  }

  /// Judul ubin di beranda KaataGo Admin milik APK.
  ///
  /// Hanya `title:` milik HubMenuTile. Berkas yang sama juga memuat
  /// judul kelompok dan subtitle, dan menyapu seluruh `title:` di sana
  /// membuat penjaga ini menuduh kalimat keterangan sebagai menu yang
  /// hilang.
  Set<String> judulApk() {
    final isi =
        File('lib/screens/super_admin_home_screen.dart').readAsStringSync();
    final judul = <String>{};
    for (final potong in isi.split('HubMenuTile(').skip(1)) {
      final m = RegExp(r"title: '([^']+)'").firstMatch(potong);
      if (m != null) judul.add(m.group(1)!);
    }
    return judul;
  }

  /// Menu yang memang HANYA ada di konsol web.
  ///
  /// Bukan kelalaian: layar jurnal dan rekonsiliasi dibaca sambil
  /// menyandingkan kolom, dan itu pekerjaan di depan layar lebar.
  /// Daftar ini ditulis tangan dengan sengaja — menu web-saja yang baru
  /// harus ditambahkan ke sini oleh orang yang memutuskannya, bukan
  /// lolos diam-diam karena tidak ada yang memeriksa.
  const webSaja = {
    'Rekening Perusahaan',
    'Riwayat Langganan',
    'Diskon Langganan',
    'Voucher Pelanggan',
    'Saldo & Pengeluaran',
    'Mapping GL Account',
    'Jurnal GL KaataGo',
    'Jurnal GL Semua Merchant',
    'Kotak Masuk',
    'Customer Service',
  };

  /// Menu yang memang HANYA ada di APK.
  ///
  /// Printer Bluetooth tidak bisa disambungkan dari peramban, dan
  /// "Keluar" di konsol web ada di tempat lain, bukan sebagai menu.
  ///
  /// "Finance" adalah satu ubin payung yang di konsol web dipecah jadi
  /// beberapa menu tersendiri (jurnal GL, riwayat langganan, dan
  /// seterusnya) — bukan menu yang hilang dari web.
  const apkSaja = {
    'Printer',
    'Keluar',
    'Finance',
  };

  test('menu KaataGo Admin tidak hilang dari APK tanpa disengaja', () {
    final web = judulWeb();
    final apk = judulApk();

    expect(web, isNotEmpty, reason: 'daftar menu web tidak terbaca');
    expect(apk, isNotEmpty, reason: 'ubin beranda APK tidak terbaca');

    expect(web.difference(apk).difference(webSaja), isEmpty,
        reason: 'ada di konsol web tapi tidak di APK, dan tidak terdaftar '
            'sebagai web-saja — super admin yang memakai ponsel tidak akan '
            'menemukannya');

    expect(apk.difference(web).difference(apkSaja), isEmpty,
        reason: 'ada di APK tapi tidak di konsol web, dan tidak terdaftar '
            'sebagai APK-saja');
  });

  test('daftar web-saja tidak menyimpan nama yang sudah tidak ada', () {
    // Daftar kecualian yang basi melemahkan penjaganya tanpa suara:
    // nama yang sudah dihapus tetap "memaafkan" sesuatu yang tidak ada,
    // dan menu baru bernama sama ikut termaafkan.
    expect(webSaja.difference(judulWeb()), isEmpty,
        reason: 'nama ini tidak ada lagi di menu web');
    expect(apkSaja.difference(judulApk()), isEmpty,
        reason: 'nama ini tidak ada lagi di ubin APK');
  });
}
