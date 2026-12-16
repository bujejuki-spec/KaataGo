import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:pos_app/models/menu_access.dart';
import 'package:pos_app/utils/akses_menu.dart';
import 'package:pos_app/widgets/hub_menu_tile.dart';
import 'package:pos_app/widgets/tampak_menu.dart';

/// Jarak antarkartu disisipkan SESUDAH menu yang dicabut UAM dibuang.
///
/// ── Kenapa berkas ini ada ────────────────────────────────────────────
///
/// Beranda Owner menuliskan jaraknya sendiri di antara kartu. Selama
/// semua menunya muncul, hasilnya rapi. Begitu paket Basic mencabut
/// beberapa menu, kartunya hilang tapi dua `SizedBox` pengapitnya tetap
/// tinggal — dan yang terlihat lubang selebar dua kali jarak biasa.
///
/// Pengujian jarak yang sudah ada membaca berkasnya sebagai teks dan
/// mencari dua `SizedBox` berurutan. Yang ini tidak ketemu begitu:
/// sumbernya benar, yang salah hasilnya setelah disaring. Jadi di sini
/// daftarnya benar-benar dibangun lalu jaraknya dihitung.
void main() {
  HubMenuTile kartu(String judul) => HubMenuTile(
        icon: Icons.circle,
        title: judul,
        subtitle: judul,
        color: Colors.blue,
        onTap: () {},
      );

  /// Membangun daftar dengan [dicabut] disembunyikan UAM.
  Future<List<Widget>> bangun(
    WidgetTester tester,
    List<String> judul,
    Set<String> dicabut,
  ) async {
    late List<Widget> hasil;
    await tester.pumpWidget(
      MaterialApp(
        home: AksesMenu(
          peta: {for (final d in dicabut) d: TingkatAkses.tidakAda},
          child: Builder(
            builder: (context) {
              hasil = tileBerjarak(context, [for (final j in judul) kartu(j)]);
              return Column(children: hasil);
            },
          ),
        ),
      ),
    );
    return hasil;
  }

  testWidgets('tanpa yang dicabut, jaraknya satu di antara tiap kartu',
      (tester) async {
    final hasil = await bangun(tester, ['A', 'B', 'C'], {});
    expect(hasil.whereType<HubMenuTile>().length, 3);
    expect(hasil.whereType<SizedBox>().length, 2);
  });

  // Inilah bentuk yang terlihat di layar Owner paket Basic: lubang
  // selebar dua kali jarak biasa, tepat di tempat menu yang dicabut.
  testWidgets('kartu yang dicabut tidak meninggalkan jarak', (tester) async {
    final hasil = await bangun(tester, ['A', 'B', 'C'], {'B'});
    expect(hasil.whereType<HubMenuTile>().length, 2,
        reason: 'kartu yang dicabut harus benar-benar hilang');
    expect(hasil.whereType<SizedBox>().length, 1,
        reason: 'dua kartu tersisa cuma butuh satu jarak — dua berarti '
            'SizedBox milik kartu yang hilang ikut tertinggal');
  });

  testWidgets('kartu pertama dan terakhir yang dicabut juga bersih',
      (tester) async {
    expect(
        (await bangun(tester, ['A', 'B', 'C'], {'A'}))
            .whereType<SizedBox>()
            .length,
        1);
    expect(
        (await bangun(tester, ['A', 'B', 'C'], {'C'}))
            .whereType<SizedBox>()
            .length,
        1);
  });

  testWidgets('satu kartu tersisa tidak punya jarak sama sekali',
      (tester) async {
    final hasil = await bangun(tester, ['A', 'B', 'C'], {'A', 'C'});
    expect(hasil.whereType<HubMenuTile>().length, 1);
    expect(hasil.whereType<SizedBox>(), isEmpty);
  });

  /// Beranda yang menyusun daftar kartunya SENDIRI tidak boleh menulis
  /// jaraknya dengan tangan.
  ///
  /// Itu rapi selama semua menunya muncul. Begitu paket Basic mencabut
  /// beberapa menu, kartunya hilang tapi dua SizedBox pengapitnya tetap
  /// tinggal, dan yang terlihat lubang selebar dua kali jarak biasa.
  ///
  /// Dulu baris ini menyebut beranda Owner. Owner kini menampilkan
  /// layar Kasir dan tidak merender daftar sama sekali — jadi menyebut
  /// namanya berarti penjaga yang menjaga subjek yang sudah tidak ada.
  /// Yang dijaga sekarang SIFATNYA: berkas mana pun yang menyusun
  /// daftarnya sendiri, siapa pun namanya nanti.
  test('beranda yang menyusun daftarnya sendiri menyerahkan jaraknya', () {
    final sendiri = Directory('lib/screens')
        .listSync()
        .whereType<File>()
        .where((f) => f.path.endsWith('_home_screen.dart'))
        .where((f) {
      final s = f.readAsStringSync();
      return s.contains('tileBerjarak(') || s.contains('pakaiKartu(');
    }).toList();

    expect(sendiri, isNotEmpty, reason: 'tidak ada beranda yang diperiksa');

    for (final f in sendiri) {
      final s = f.readAsStringSync();
      expect(s, isNot(contains('const SizedBox(height: 12),')),
          reason: '${f.path}: jarak yang ditulis tangan tertinggal saat '
              'menunya dicabut UAM, dan meninggalkan lubang');
    }
  });
}
