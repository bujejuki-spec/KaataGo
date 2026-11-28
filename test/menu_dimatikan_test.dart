import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_app/utils/menu_dimatikan.dart';
import 'package:pos_app/widgets/hub_menu_tile.dart';
import 'package:pos_app/widgets/tampak_menu.dart';

/// Empat menu merchant dimatikan sementara; semuanya pindah ke Total
/// Saldo.
void main() {
  testWidgets('menu yang dimatikan tidak muncul di hub mana pun',
      (tester) async {
    final kartu = [
      for (final judul in [...menuMerchantDimatikan, 'Total Saldo'])
        HubMenuTile(
          icon: Icons.wallet,
          title: judul,
          subtitle: 'contoh',
          color: const Color(0xFF4F46E5),
          onTap: () {},
        ),
    ];

    late List<Widget> tampak;
    await tester.pumpWidget(MaterialApp(
      home: Builder(builder: (context) {
        tampak = tileTampak(context, kartu);
        return const SizedBox.shrink();
      }),
    ));

    expect(tampak.length, 1);
    expect((tampak.single as HubMenuTile).title, 'Total Saldo');
  });

  test('dimatikan lewat satu daftar, bukan dengan menghapus entrinya', () {
    // Entrinya tetap berdiri di enam berkas. Menghapusnya lalu
    // memasangnya kembali nanti berarti enam belas kesempatan salah,
    // dua kali, untuk sesuatu yang memang disebut sementara.
    for (final f in [
      'owner_home_screen',
      'admin_home_screen',
      'kasir_home_screen',
      'finance_home_screen',
    ]) {
      final isi = File('lib/screens/$f.dart').readAsStringSync();
      expect(isi, contains("title: 'Saldo & Pengeluaran'"), reason: f);
    }
  });

  test('pembukuan KaataGo sendiri tidak ikut dimatikan', () {
    // Namanya kebetulan sama, tapi uangnya milik platform.
    final web = File('lib/screens/web_menu.dart').readAsStringSync();
    final potong = web.substring(web.indexOf('List<MenuWeb> menuWebUntuk'));
    final badan = potong.substring(0, potong.indexOf('\n}'));
    expect(badan, contains('if (auth.isSuperAdmin) return _superAdmin;'));
    expect(badan, isNot(contains('merchant(_superAdmin)')));
  });

  test('tidak ada objek basis data yang dibuang', () {
    // "Sementara" berarti bisa dikembalikan. Tabel yang di-drop membawa
    // serta isinya: riwayat setoran, pengeluaran, dan jurnalnya.
    for (final f in [
      'supabase/saldo_perusahaan.sql',
    ]) {
      expect(File(f).existsSync(), isTrue, reason: f);
    }
  });
}
