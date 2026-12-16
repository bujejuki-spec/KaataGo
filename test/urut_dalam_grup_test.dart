import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_app/widgets/hub_menu_tile.dart';
import 'package:pos_app/widgets/tampak_menu.dart';

/// Di dalam KELOMPOK, menunya urut A–Z. Di halaman awal, tidak.
///
/// Di halaman awal urutannya punya arti — yang paling sering dipakai
/// ditaruh paling atas, dan mengurutkannya A–Z akan mendorong Kasir ke
/// tengah daftar hanya karena namanya berawalan K.
///
/// Di dalam kelompok arti itu hilang: isinya sudah satu bidang, dan
/// yang membukanya mencari satu nama tertentu.
void main() {
  HubMenuTile kartu(String judul) => HubMenuTile(
        icon: Icons.circle,
        title: judul,
        subtitle: 'contoh',
        color: const Color(0xFF4F46E5),
        onTap: () {},
      );

  List<String> judul(List<Widget> w) =>
      [for (final t in w) judulTile(t) ?? '?'];

  test('urut menaik menurut nama', () {
    final hasil = urutNamaMenu([
      kartu('Saldo Perusahaan'),
      kartu('Jurnal GL'),
      kartu('Mapping GL Account'),
    ]);
    expect(
        judul(hasil), ['Jurnal GL', 'Mapping GL Account', 'Saldo Perusahaan']);
  });

  test('huruf besar-kecil tidak memisahkan', () {
    // Diurutkan mentah, 'absensi' jatuh SESUDAH 'Zakat' karena huruf
    // kecil bernilai lebih besar — dan daftar yang urutannya begitu
    // terbaca sebagai tidak terurut sama sekali.
    final hasil = urutNamaMenu([kartu('Zakat'), kartu('absensi')]);
    expect(judul(hasil), ['absensi', 'Zakat']);
  });

  test('yang bukan kartu menu dibiarkan, bukan dibuang', () {
    final hasil = urutNamaMenu([
      const SizedBox(height: 8),
      kartu('B'),
      kartu('A'),
    ]);
    expect(hasil.length, 3);
    expect(judul(hasil).take(2), ['A', 'B']);
  });

  test('dipakai halaman kelompok DAN sidebar, bukan salah satunya', () {
    // Dua urutan berbeda untuk daftar yang sama membuat orang yang
    // hafal letaknya di satu tempat harus menghafalnya lagi di tempat
    // lain.
    final grup = File('lib/widgets/hub_group_tile.dart').readAsStringSync();
    expect(grup, contains('urutNamaMenu(tiles)'));
    final cangkang = File('lib/widgets/cangkang_menu.dart').readAsStringSync();
    expect(cangkang, contains('urutNamaMenu(tileTampak(context, w.tiles()))'));
  });

  test('halaman awal TIDAK ikut diurutkan', () {
    // tileBerjarak dan tileTampak dipakai halaman awal; keduanya harus
    // mengembalikan urutan apa adanya.
    final tampak = File('lib/widgets/tampak_menu.dart').readAsStringSync();
    final berjarak =
        tampak.substring(tampak.indexOf('List<Widget> tileBerjarak'));
    expect(berjarak.substring(0, berjarak.indexOf('\n}')),
        isNot(contains('urutNamaMenu')));
  });
}
