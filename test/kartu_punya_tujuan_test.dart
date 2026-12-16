import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Tiap kartu menu yang membuka layar harus menyebutkan `destination`.
///
/// Tanpa itu kartunya tetap jalan dari beranda — `onTap`-nya mendorong
/// lewat context beranda, yang ada di dalam navigator bersarang — tapi
/// ketukan yang SAMA dari sidebar mendorong ke navigator akar dan
/// menelan seluruh cangkang. Jadi kartu tanpa `destination` tidak
/// terlihat rusak sampai orangnya memakai sidebar.
void main() {
  test('kartu menu owner menyebutkan destination', () {
    final isi = File('lib/screens/owner_home_screen.dart').readAsStringSync();

    // Tiap pemanggilan konstruktor kartu, dari nama kelas sampai
    // penutupnya. Bukan baris per baris: argumennya tersebar.
    final tanpaTujuan = <String>[];
    final pola = RegExp(r'\b(HubMenuTile|BadgedHubTile)\(');
    for (final m in pola.allMatches(isi)) {
      var i = m.end;
      var dalam = 1;
      while (i < isi.length && dalam > 0) {
        if (isi[i] == '(') dalam++;
        if (isi[i] == ')') dalam--;
        i++;
      }
      final blok = isi.substring(m.start, i);
      if (blok.contains('destination:')) continue;
      final judul = RegExp(r"title: '([^']*)'").firstMatch(blok)?.group(1);
      tanpaTujuan.add(judul ?? blok.substring(0, 60));
    }

    // Tidak ada pengecualian lagi. Keluar dulu jadi satu-satunya kartu
    // tanpa destination — dan justru itu yang membuatnya rusak: tanpa
    // destination, yang dipakai `onTap`, yang menangkap context
    // beranda, yang mati begitu satu menu dibuka. Keluar kini di kaki
    // sidebar, dipegang cangkang.
    expect(
      tanpaTujuan,
      isEmpty,
      reason: 'Kartu ini tidak punya destination, jadi membukanya dari '
          'sidebar akan menimpa cangkangnya: $tanpaTujuan',
    );
  });

  test('penjaga ini benar-benar membaca kartunya', () {
    // Kalau polanya tidak lagi cocok dengan kode, daftar kosong lolos
    // tanpa memeriksa apa pun — persis cara penjaga mati diam-diam.
    final isi = File('lib/screens/owner_home_screen.dart').readAsStringSync();
    // 12, dulu 20: beranda Owner kehilangan banyak menu. Angkanya
    // menjaga POLANYA masih cocok — daftar kosong lolos tanpa
    // memeriksa apa pun — bukan menghitung menunya.
    expect(RegExp(r'\bHubMenuTile\(').allMatches(isi).length,
        greaterThanOrEqualTo(12));
    expect(RegExp(r'destination: \(\) =>').allMatches(isi).length,
        greaterThanOrEqualTo(12));
  });

  test('destination tidak membaca context saat diketuk', () {
    // Closure destination dipanggil dari sidebar, bisa jadi lama
    // sesudah berandanya tercabut. `context.read` di dalamnya membaca
    // context mati — dan yang terlihat orang bukan galat, melainkan
    // layar putih kosong. Itu yang terjadi pada Tagihan Langganan.
    //
    // Nilainya ditangkap saat kartu dibangun, lalu ikut ke dalam
    // closure sebagai nilai biasa.
    final isi = File('lib/screens/owner_home_screen.dart').readAsStringSync();
    final pola = RegExp(r'destination:[\s\S]{0,240}?\n(\s{10,12})\),');
    final nakal = <String>[];
    for (final m in pola.allMatches(isi)) {
      final blok = m.group(0)!;
      if (blok.contains('context.read') || blok.contains('context.watch')) {
        nakal.add(blok.split('\n').first.trim());
      }
    }
    expect(nakal, isEmpty,
        reason: 'destination ini membaca context saat diketuk: $nakal');
  });
}
