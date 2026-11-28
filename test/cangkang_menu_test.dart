import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_app/models/menu_access.dart';
import 'package:pos_app/utils/akses_menu.dart';
import 'package:pos_app/widgets/badged_hub_tile.dart';
import 'package:pos_app/widgets/cangkang_menu.dart';
import 'package:pos_app/widgets/hub_group_tile.dart';
import 'package:pos_app/widgets/hub_menu_tile.dart';

/// Cangkang menu: rel ikon di layar lebar, drawer di ponsel.
///
/// Yang dijaga di sini perilakunya, bukan kodenya sebagai teks — dua
/// berkas yang sama-sama menyebut kata "sidebar" tidak membuktikan
/// sidebarnya muncul.
void main() {
  HubMenuTile kartu(String judul, {int lencana = 0}) => HubMenuTile(
        icon: Icons.point_of_sale,
        title: judul,
        subtitle: 'contoh',
        color: const Color(0xFF4F46E5),
        badgeCount: lencana,
        onTap: () {},
      );

  Widget bungkus(Widget anak, {required Size ukuran}) => MediaQuery(
        data: MediaQueryData(size: ukuran),
        child: MaterialApp(home: anak),
      );

  CangkangMenu cangkang(List<Widget> tiles) => CangkangMenu(
        tiles: tiles,
        namaOrang: 'Maman',
        labelPeran: 'Owner',
        beranda: (_) => const Scaffold(body: Text('ISI LAYAR')),
      );

  const lebar = Size(1280, 840);
  const ponsel = Size(390, 844);

  group('dua wujud, menurut lebar layar', () {
    testWidgets('layar lebar: rel ikon menetap di samping isi',
        (tester) async {
      await tester.pumpWidget(bungkus(
        cangkang([kartu('Kasir / Input Pesanan')]),
        ukuran: lebar,
      ));

      expect(find.text('ISI LAYAR'), findsOneWidget);
      // Rel membawa tombol buka menu, dan ikon menunya.
      expect(find.byTooltip('Buka menu'), findsOneWidget);
      expect(find.byTooltip('Kasir / Input Pesanan'), findsOneWidget);
      // Rel menetap berarti TIDAK ada drawer yang menimpa.
      expect(find.byType(Drawer), findsNothing);
    });

    testWidgets('ponsel: tidak ada rel, isinya selebar layar',
        (tester) async {
      await tester.pumpWidget(bungkus(
        cangkang([kartu('Kasir / Input Pesanan')]),
        ukuran: ponsel,
      ));

      // Rel 76px di layar 390px menyisakan 314px untuk isi: grid dua
      // kolom jatuh jadi satu kolom.
      expect(find.byTooltip('Buka menu'), findsNothing);
      expect(find.text('ISI LAYAR'), findsOneWidget);
    });

    testWidgets('ponsel: drawer bisa dibuka dan memuat menunya',
        (tester) async {
      await tester.pumpWidget(bungkus(
        cangkang([kartu('Pending Payment')]),
        ukuran: ponsel,
      ));

      final negara = tester.state<CangkangMenuState>(
          find.byType(CangkangMenu));
      negara.buka();
      await tester.pumpAndSettle();

      expect(find.byType(Drawer), findsOneWidget);
      expect(find.text('Pending Payment'), findsOneWidget);
    });
  });

  group('isinya dibaca dari kartu beranda, bukan daftar kedua', () {
    testWidgets('kartu yang ditambahkan ikut muncul di sidebar',
        (tester) async {
      // Inilah seluruh alasan cangkang ini membaca kartu: menu yang
      // ditambahkan di beranda tidak boleh perlu ditambahkan lagi di
      // sini, karena yang lupa menambahkannya tidak akan tahu.
      await tester.pumpWidget(bungkus(
        cangkang([kartu('Menu Baru Yang Belum Ada')]),
        ukuran: lebar,
      ));

      await tester.tap(find.byTooltip('Buka menu'));
      await tester.pumpAndSettle();

      expect(find.text('Menu Baru Yang Belum Ada'), findsOneWidget);
    });

    testWidgets('kelompok jadi baris yang bisa dibuka', (tester) async {
      await tester.pumpWidget(bungkus(
        cangkang([
          HubGroupTile(
            icon: Icons.account_balance_wallet_outlined,
            title: 'Keuangan',
            subtitle: 'contoh',
            color: const Color(0xFF6366F1),
            tiles: () => [kartu('Saldo Perusahaan'), kartu('Jurnal GL')],
          ),
        ]),
        ukuran: lebar,
      ));

      await tester.tap(find.byTooltip('Buka menu'));
      await tester.pumpAndSettle();

      // Tertutup: kelompoknya terlihat, isinya belum.
      expect(find.text('Keuangan'), findsOneWidget);
      expect(find.text('2'), findsOneWidget);
      expect(find.text('Saldo Perusahaan'), findsNothing);

      await tester.tap(find.text('Keuangan'));
      await tester.pumpAndSettle();

      expect(find.text('Saldo Perusahaan'), findsOneWidget);
      expect(find.text('Jurnal GL'), findsOneWidget);
    });

    testWidgets('menu yang aksesnya dicabut tidak muncul', (tester) async {
      // Yang tidak berhak tidak melihat menunya sama sekali — bukan
      // melihatnya lalu ditolak saat diketuk.
      await tester.pumpWidget(bungkus(
        ModeAkses(
          bolehUbah: true,
          child: AksesMenu(
            peta: const {
              'Kasir / Input Pesanan': TingkatAkses.ubah,
              'Jurnal GL': TingkatAkses.tidakAda,
            },
            child: cangkang([
              kartu('Kasir / Input Pesanan'),
              kartu('Jurnal GL'),
            ]),
          ),
        ),
        ukuran: lebar,
      ));

      await tester.tap(find.byTooltip('Buka menu'));
      await tester.pumpAndSettle();

      expect(find.text('Kasir / Input Pesanan'), findsOneWidget);
      expect(find.text('Jurnal GL'), findsNothing);
    });
  });

  group('penanda merah', () {
    testWidgets('angkanya tampil di rel dan di baris menunya',
        (tester) async {
      await tester.pumpWidget(bungkus(
        cangkang([kartu('Pending Payment', lencana: 3)]),
        ukuran: lebar,
      ));
      await tester.pumpAndSettle();

      expect(find.text('3'), findsOneWidget);
    });

    testWidgets('nol berarti tidak ada bulatan sama sekali',
        (tester) async {
      await tester.pumpWidget(bungkus(
        cangkang([kartu('Riwayat Kasir')]),
        ukuran: lebar,
      ));
      await tester.pumpAndSettle();

      expect(find.text('0'), findsNothing);
    });

    testWidgets('gagal menghitung tidak memunculkan galat di layar',
        (tester) async {
      // Beranda yang menyambut orang dengan pesan galat karena sebuah
      // penanda gagal dihitung jauh lebih buruk daripada penanda yang
      // tidak muncul.
      await tester.pumpWidget(bungkus(
        cangkang([
          BadgedHubTile(
            icon: Icons.pending_actions_outlined,
            title: 'Pending Payment',
            subtitle: 'contoh',
            color: const Color(0xFFF59E0B),
            loadCount: () => Future.error(Exception('server mati')),
            destination: () => const Scaffold(),
          ),
        ]),
        ukuran: lebar,
      ));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byTooltip('Pending Payment'), findsOneWidget);
    });
  });

  group('navigator bersarang', () {
    Widget cangkangBeranda({required VoidCallback? Function(BuildContext) aksi}) =>
        CangkangMenu(
          namaOrang: 'Maman',
          labelPeran: 'Owner',
          beranda: (ctx) {
            CangkangMenu.of(ctx)?.pakaiKartu([
              HubMenuTile(
                icon: Icons.receipt_long_outlined,
                title: 'Pesanan Masuk',
                subtitle: 'contoh',
                color: const Color(0xFF4F46E5),
                onTap: aksi(ctx) ?? () {},
              ),
            ]);
            return const Scaffold(body: Text('BERANDA'));
          },
        );

    VoidCallback dorong(BuildContext ctx) => () => Navigator.of(ctx).push(
          MaterialPageRoute(
            builder: (dalam) => Scaffold(
              body: Column(
                children: [
                  const Text('LAYAR FITUR'),
                  TextButton(
                    onPressed: () => Navigator.of(dalam).pop(),
                    child: const Text('Kembali'),
                  ),
                ],
              ),
            ),
          ),
        );

    testWidgets('kartu didaftarkan dari dalam, lalu muncul di rel',
        (tester) async {
      // Kartunya tidak dioper lewat parameter: ia dibangun di dalam
      // navigator bersarang supaya `onTap`-nya menemukan navigator itu.
      await tester.pumpWidget(bungkus(
        cangkangBeranda(aksi: (_) => null),
        ukuran: lebar,
      ));
      await tester.pumpAndSettle();

      expect(find.text('BERANDA'), findsOneWidget);
      expect(find.byTooltip('Pesanan Masuk'), findsOneWidget);
    });

    testWidgets('layar fitur muncul DI DALAM cangkang, rel tetap di tempatnya',
        (tester) async {
      await tester.pumpWidget(bungkus(
        cangkangBeranda(aksi: dorong),
        ukuran: lebar,
      ));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Pesanan Masuk'));
      await tester.pumpAndSettle();

      expect(find.text('LAYAR FITUR'), findsOneWidget);
      // Inilah seluruh gunanya navigator bersarang: cangkangnya tidak
      // ikut tertimpa.
      expect(find.byTooltip('Buka menu'), findsOneWidget);
      expect(find.byTooltip('Pesanan Masuk'), findsOneWidget);
      expect(find.text('BERANDA'), findsNothing);
    });

    testWidgets('pop di layar fitur kembali ke beranda, bukan keluar',
        (tester) async {
      // `Navigator.of` di dalam layar fitur harus menemukan navigator
      // BERSARANG. Kalau ia menemukan yang akar, pop-nya mencabut
      // seluruh cangkang — dan yang terlihat orang aplikasinya keluar.
      await tester.pumpWidget(bungkus(
        cangkangBeranda(aksi: dorong),
        ukuran: lebar,
      ));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Pesanan Masuk'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Kembali'));
      await tester.pumpAndSettle();

      expect(find.text('BERANDA'), findsOneWidget);
      expect(find.text('LAYAR FITUR'), findsNothing);
      expect(find.byTooltip('Buka menu'), findsOneWidget);
    });

    testWidgets('di ponsel pun layar fitur tidak menimpa cangkangnya',
        (tester) async {
      await tester.pumpWidget(bungkus(
        cangkangBeranda(aksi: dorong),
        ukuran: ponsel,
      ));
      await tester.pumpAndSettle();

      final negara =
          tester.state<CangkangMenuState>(find.byType(CangkangMenu));
      negara.buka();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pesanan Masuk'));
      await tester.pumpAndSettle();

      expect(find.text('LAYAR FITUR'), findsOneWidget);
      // Drawer-nya tertutup sendiri, tapi cangkangnya masih berdiri:
      // negaranya masih ada, dan drawernya masih bisa dibuka lagi.
      negara.buka();
      await tester.pumpAndSettle();
      expect(find.text('Pesanan Masuk'), findsOneWidget);
    });
  });

  group('penanda menu yang sedang terbuka', () {
    /// Warna ikon di rel untuk satu judul.
    Color warnaIkon(WidgetTester tester, String judul) {
      final ikon = tester.widget<Icon>(find.descendant(
        of: find.byTooltip(judul),
        matching: find.byType(Icon),
      ));
      return ikon.color!;
    }

    Widget cangkangDorong() => CangkangMenu(
          namaOrang: 'Maman',
          labelPeran: 'Owner',
          beranda: (ctx) {
            CangkangMenu.of(ctx)?.pakaiKartu([
              HubMenuTile(
                icon: Icons.receipt_long_outlined,
                title: 'Pesanan Masuk',
                subtitle: 'contoh',
                color: const Color(0xFF4F46E5),
                onTap: () => Navigator.of(ctx).push(
                  MaterialPageRoute(
                    builder: (dalam) => Scaffold(
                      body: TextButton(
                        onPressed: () => Navigator.of(dalam).pop(),
                        child: const Text('Kembali'),
                      ),
                    ),
                  ),
                ),
              ),
            ]);
            return const Scaffold(body: Text('BERANDA'));
          },
        );

    testWidgets('ikonnya jadi putih di atas pil saat menunya terbuka',
        (tester) async {
      // Warna saja bukan penanda: ikon tiap menu sudah berwarna-warni.
      // Yang membedakan ikon aktif BENTUKNYA — satu-satunya yang
      // berlatar pekat, dan ikonnya jadi putih.
      await tester.pumpWidget(bungkus(cangkangDorong(), ukuran: lebar));
      await tester.pumpAndSettle();

      expect(warnaIkon(tester, 'Pesanan Masuk'), const Color(0xFF4F46E5));

      await tester.tap(find.byTooltip('Pesanan Masuk'));
      await tester.pumpAndSettle();

      expect(warnaIkon(tester, 'Pesanan Masuk'), Colors.white);
    });

    testWidgets('penandanya padam begitu kembali ke beranda',
        (tester) async {
      // Penanda yang tertinggal menyala di layar beranda membuat orang
      // mengira ada menu yang masih terbuka.
      await tester.pumpWidget(bungkus(cangkangDorong(), ukuran: lebar));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Pesanan Masuk'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Kembali'));
      await tester.pumpAndSettle();

      expect(find.text('BERANDA'), findsOneWidget);
      expect(warnaIkon(tester, 'Pesanan Masuk'), const Color(0xFF4F46E5));
    });

    testWidgets('di beranda tidak ada satu pun yang bertanda',
        (tester) async {
      await tester.pumpWidget(bungkus(
        cangkang([kartu('Kasir / Input Pesanan'), kartu('Riwayat Kasir')]),
        ukuran: lebar,
      ));
      await tester.pumpAndSettle();

      expect(warnaIkon(tester, 'Kasir / Input Pesanan'),
          const Color(0xFF4F46E5));
      expect(warnaIkon(tester, 'Riwayat Kasir'), const Color(0xFF4F46E5));
    });
  });
}
