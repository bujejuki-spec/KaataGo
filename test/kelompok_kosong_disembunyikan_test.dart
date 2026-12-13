import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_app/utils/menu_dimatikan.dart';
import 'package:pos_app/widgets/hub_group_tile.dart';
import 'package:pos_app/widgets/hub_menu_tile.dart';
import 'package:pos_app/widgets/tampak_menu.dart';

/// Kelompok yang di baliknya tidak ada apa-apa.
///
/// ── Apa yang terjadi ─────────────────────────────────────────────────
///
/// Kasir melihat "Keuangan  0" di laci menu — kelompok yang dibuka
/// hanya untuk menemukan kosong. Penyebabnya dua penggaris untuk satu
/// pertanyaan: [tileTerlihat] menyaring menu dengan DUA syarat,
/// `menuMerchantAktif` dan `bolehLihatMenu`, sementara
/// `HubGroupTile.terlihat` dulu hanya memeriksa yang kedua.
///
/// Keempat menu di [menuMerchantDimatikan] kebetulan seluruhnya isi
/// kelompok Keuangan, jadi kelompok itu kosong untuk SETIAP peran —
/// bukan cuma Kasir.
///
/// ── Kenapa dipasang, bukan dibaca ────────────────────────────────────
///
/// Yang menentukan bukan jumlah yang ditulis di kode melainkan jumlah
/// yang benar-benar tampil sesudah penyaringan. Tes yang membaca kode
/// akan selalu melihat isinya terisi.
void main() {
  HubMenuTile menu(String judul) => HubMenuTile(
        icon: Icons.circle,
        title: judul,
        subtitle: 'keterangan $judul',
        color: Colors.indigo,
        onTap: () {},
      );

  HubGroupTile grup(List<Widget> isi, {String judul = 'Keuangan'}) =>
      HubGroupTile(
        icon: Icons.folder,
        title: judul,
        subtitle: 'isi kelompoknya',
        color: Colors.indigo,
        tiles: () => isi,
      );

  Future<void> pasang(WidgetTester tester, Widget w) => tester.pumpWidget(
        MaterialApp(home: Scaffold(body: ListView(children: [w]))),
      );

  testWidgets('seluruh isinya dimatikan merchant: kelompoknya hilang',
      (tester) async {
    // Dua menu yang sungguhan dimatikan, bukan nama karangan.
    final mati = menuMerchantDimatikan.take(2).toList();
    expect(mati.length, 2,
        reason: 'Daftarnya dikosongkan? Tes ini jadi hampa.');

    await pasang(tester, grup([for (final m in mati) menu(m)]));

    expect(find.text('Keuangan'), findsNothing,
        reason: 'Pintu yang di baliknya tidak ada apa-apa tidak dipajang.');
    for (final m in mati) {
      expect(find.text(m), findsNothing);
    }
  });

  testWidgets('satu isinya masih hidup: kelompoknya tetap ada', (tester) async {
    final mati = menuMerchantDimatikan.first;
    await pasang(
        tester,
        grup([
          menu(mati),
          menu('Laporan Penjualan'),
          menu('Rekap Kas'),
        ]));

    expect(find.text('Keuangan'), findsOneWidget);
    expect(find.text(mati), findsNothing,
        reason: 'Kelompoknya tampil, tapi menu yang mati tetap mati.');
  });

  test('penggarisnya satu: tileTerlihat, bukan hak akses saja', () {
    // Dua penggaris untuk satu pertanyaan akan berselisih lagi setiap
    // kali salah satunya ditambah syarat. Yang dijaga di sini bukan
    // perilakunya — itu sudah dipasang di atas — tapi supaya
    // pemeriksaannya tidak diam-diam kembali memakai AksesMenu
    // langsung.
    final t = _baca('lib/widgets/hub_group_tile.dart');
    final badan = t.substring(t.indexOf('bool terlihat(BuildContext'));
    final tutup = badan.indexOf('\n  }');
    expect(badan.substring(0, tutup), contains('tileTerlihat'));
    expect(badan.substring(0, tutup).contains('AksesMenu.of'), isFalse,
        reason: 'Itu melewatkan menuMerchantAktif — persis bug Keuangan 0.');
  });

  test('laci menu tidak menggambar kelompok tanpa isi', () {
    final t = _baca('lib/widgets/cangkang_menu.dart');
    expect(t, contains('.where((g) => g.isi.isNotEmpty)'),
        reason: 'Angka 0 di sebelah nama bukan keterangan, cuma '
            'undangan ke jalan buntu.');
  });
}

String _baca(String p) => File(p).readAsStringSync();
