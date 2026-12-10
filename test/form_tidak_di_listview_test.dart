import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// `Form` tidak boleh membungkus `ListView`.
///
/// ── Yang terjadi ────────────────────────────────────────────────────
///
/// Merchant tersimpan dengan nama KOSONG, padahal medannya berbintang
/// dan punya validator yang menolak kosong.
///
/// `ListView` hanya memasang anak yang terlihat. Medan yang tergulung
/// keluar layar dilepas, dan saat dilepas `FormFieldState`-nya mencabut
/// diri dari `Form` — jadi `validate()` tidak pernah memeriksanya. Yang
/// menekan Simpan dari bawah formulir panjang sedang menyimpan medan
/// yang tidak ada lagi.
///
/// Dua hal membuatnya sulit tertangkap:
///
///   * Ia bergantung pada GULUNGAN, bukan masukan. Formulir yang sama
///     menolak nama kosong kalau layarnya cukup tinggi, dan
///     menerimanya kalau tidak. Jadi ia lolos di tablet dan muncul di
///     ponsel, atau sebaliknya.
///   * Validatornya ADA dan benar. Membacanya tidak menunjukkan apa
///     pun yang salah — yang hilang bukan aturannya, melainkan
///     medannya.
///
/// Sepuluh layar memakai pola ini sekaligus. Semuanya diubah ke
/// `SingleChildScrollView` + `Column`, yang memasang seluruh anaknya
/// dan tidak pernah melepas satu pun.
///
/// `crossAxisAlignment: stretch` menyertainya karena `ListView`
/// merentangkan anaknya selebar layar sementara `Column` memusatkan.
/// Tanpa itu seluruh medan menyusut ke lebar isinya.
void main() {
  test('tidak ada Form yang anaknya ListView', () {
    final pelanggar = <String>[];

    for (final f in Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))) {
      final isi = f.readAsStringSync();

      for (final m in RegExp(r'\bForm\(').allMatches(isi)) {
        // `child:` PERTAMA sesudah Form(, bukan jendela sekian
        // aksara.
        //
        // Versi pertama tes ini membaca 400 aksara dan meleset:
        // customer_cart_screen menaruh sepuluh baris komentar antara
        // Form( dan child:-nya, jadi ListView-nya jatuh di luar
        // jendela. Penjaga yang batasnya diukur dengan panjang teks
        // akan selalu bisa dilewati dengan menulis lebih panjang.
        final anak = isi.indexOf('child:', m.end);
        if (anak < 0) continue;

        final sesudah = isi.substring(
            anak, (anak + 40).clamp(0, isi.length));

        if (RegExp(r'child:\s*ListView[(.]').hasMatch(sesudah)) {
          pelanggar.add('${f.path}:'
              '${isi.substring(0, m.start).split('\n').length}');
        }
      }
    }

    expect(pelanggar, isEmpty,
        reason: 'Form membungkus ListView di sini. Medan yang tergulung '
            'keluar layar dilepas dan mencabut diri dari Form, jadi '
            'validate() melewatinya — formulirnya tersimpan dengan '
            'isian yang tidak pernah diperiksa:\n  '
            '${pelanggar.join('\n  ')}');
  });

  test('formulir yang digulung memasang seluruh medannya', () {
    // Pasangan penggantinya harus utuh: SingleChildScrollView yang
    // isinya Column. Column sendirian tanpa gulungan akan meluap di
    // layar pendek, dan itu galat tata letak yang berisik — bukan
    // kegagalan diam seperti yang ini.
    final kurang = <String>[];

    for (final f in Directory('lib/screens')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))) {
      final isi = f.readAsStringSync();
      if (!isi.contains('key: _formKey,')) continue;
      if (!isi.contains('validator:')) continue;

      if (!isi.contains('SingleChildScrollView')) {
        kurang.add(f.path);
      }
    }

    expect(kurang, isEmpty,
        reason: 'layar ini punya Form dengan validator tapi tidak satu '
            'pun gulungan yang memasang semua medannya:\n  '
            '${kurang.join('\n  ')}');
  });
}
