import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_app/models/menu_access.dart';
import 'package:pos_app/utils/akses_menu.dart';
import 'package:pos_app/widgets/badged_hub_tile.dart';
import 'package:pos_app/widgets/cangkang_menu.dart';
import 'package:pos_app/widgets/hub_group_tile.dart';
import 'package:pos_app/widgets/hub_menu_tile.dart';
import 'package:pos_app/widgets/tombol_menu_cangkang.dart';

/// Cangkang menu: sidebar penuh yang masuk dari SAMPING.
///
/// Cangkangnya tidak menggambar bilah atas sendiri — tiap layar sudah
/// punya AppBar-nya, lengkap dengan nama, peran, dan email. Yang
/// ditambahkan cangkang cuma satu: jalan membuka menunya, sebuah tombol
/// mengambang di kiri-bawah.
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

  /// Beranda tiruan dengan AppBar — seperti layar sungguhan.
  ///
  /// Pembukanya duduk di slot `leading` AppBar tiap layar, jadi beranda
  /// tanpa AppBar berarti tidak ada jalan ke menunya sama sekali.
  Widget layar(String teks) => Scaffold(
        appBar: AppBar(
          leading: const TombolMenuCangkang(),
          title: const Text('Judul Layar'),
        ),
        body: Text(teks),
      );

  CangkangMenu cangkang(List<Widget> tiles) => CangkangMenu(
        tiles: tiles,
        namaOrang: 'Maman',
        labelPeran: 'Owner',
        beranda: (_) => layar('ISI LAYAR'),
      );

  /// Menunya ada di dalam drawer, jadi hampir setiap tes harus
  /// membukanya dulu — persis seperti orang yang memakainya.
  Future<void> bukaMenu(WidgetTester tester) async {
    await tester.tap(find.byTooltip('Buka menu'));
    await tester.pumpAndSettle();
  }

  const lebar = Size(1280, 840);
  const ponsel = Size(390, 844);

  group('satu bentuk, sidebar dari samping', () {
    for (final (nama, ukuran) in [('layar lebar', lebar), ('ponsel', ponsel)]) {
      testWidgets('$nama: isinya selebar layar sampai menunya dibuka',
          (tester) async {
        await tester.pumpWidget(bungkus(
          cangkang([kartu('Kasir / Input Pesanan')]),
          ukuran: ukuran,
        ));
        await tester.pumpAndSettle();

        expect(find.text('ISI LAYAR'), findsOneWidget);
        // Sebelum dibuka, menunya tidak memakan sepetak pun lebar.
        expect(find.text('Kasir / Input Pesanan'), findsNothing);
        final isi = tester.getRect(find.text('ISI LAYAR'));
        expect(isi.left, lessThan(ukuran.width / 2));

        // Dan ada yang bisa membukanya. Tanpa ini drawer-nya cuma bisa
        // dibuka dengan usapan tepi layar — tidak terlihat siapa pun,
        // jadi sama saja dengan tidak ada menu.
        await bukaMenu(tester);
        expect(find.byType(Drawer), findsOneWidget);
        expect(find.text('Kasir / Input Pesanan'), findsOneWidget);
      });
    }

    testWidgets('kelompoknya ikut masuk sidebar', (tester) async {
      await tester.pumpWidget(bungkus(
        cangkang([
          HubGroupTile(
            icon: Icons.account_balance_wallet_outlined,
            title: 'Keuangan',
            subtitle: 'contoh',
            color: const Color(0xFF6366F1),
            tiles: () => [kartu('Jurnal GL')],
          ),
        ]),
        ukuran: ponsel,
      ));
      await tester.pumpAndSettle();

      final negara =
          tester.state<CangkangMenuState>(find.byType(CangkangMenu));
      negara.buka();
      await tester.pumpAndSettle();

      expect(find.text('Keuangan'), findsOneWidget);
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
      await tester.pumpAndSettle();
      await bukaMenu(tester);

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
            tiles: () => [kartu('Mapping GL Account'), kartu('Jurnal GL')],
          ),
        ]),
        ukuran: lebar,
      ));
      await bukaMenu(tester);

      // Tertutup: kelompoknya terlihat, isinya belum.
      expect(find.text('Keuangan'), findsOneWidget);
      expect(find.text('2'), findsOneWidget);
      expect(find.text('Mapping GL Account'), findsNothing);

      await tester.tap(find.text('Keuangan'));
      await tester.pumpAndSettle();

      expect(find.text('Mapping GL Account'), findsOneWidget);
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
      await tester.pumpAndSettle();
      await bukaMenu(tester);

      expect(find.text('Kasir / Input Pesanan'), findsOneWidget);
      expect(find.text('Jurnal GL'), findsNothing);
    });
  });

  group('penanda merah', () {
    testWidgets('angkanya tampil di baris menunya',
        (tester) async {
      await tester.pumpWidget(bungkus(
        cangkang([kartu('Pending Payment', lencana: 3)]),
        ukuran: lebar,
      ));
      await tester.pumpAndSettle();
      await bukaMenu(tester);

      expect(find.text('3'), findsOneWidget);
    });

    testWidgets('nol berarti tidak ada bulatan sama sekali',
        (tester) async {
      await tester.pumpWidget(bungkus(
        cangkang([kartu('Riwayat Kasir')]),
        ukuran: lebar,
      ));
      await tester.pumpAndSettle();
      await bukaMenu(tester);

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
      await bukaMenu(tester);

      expect(tester.takeException(), isNull);
      expect(find.text('Pending Payment'), findsOneWidget);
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
            return layar('BERANDA');
          },
        );

    VoidCallback dorong(BuildContext ctx) => () => Navigator.of(ctx).push(
          MaterialPageRoute(
            builder: (dalam) => Scaffold(
              appBar: AppBar(
                leading: const TombolMenuCangkang(),
                title: const Text('Layar Fitur'),
              ),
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

    testWidgets('kartu didaftarkan dari dalam, lalu muncul di sidebar',
        (tester) async {
      // Kartunya tidak dioper lewat parameter: ia dibangun di dalam
      // navigator bersarang supaya `onTap`-nya menemukan navigator itu.
      await tester.pumpWidget(bungkus(
        cangkangBeranda(aksi: (_) => null),
        ukuran: lebar,
      ));
      await tester.pumpAndSettle();

      expect(find.text('BERANDA'), findsOneWidget);
      await bukaMenu(tester);
      expect(find.text('Pesanan Masuk'), findsOneWidget);
    });

    testWidgets('layar fitur muncul DI DALAM cangkang, menunya tetap ada',
        (tester) async {
      await tester.pumpWidget(bungkus(
        cangkangBeranda(aksi: dorong),
        ukuran: lebar,
      ));
      await tester.pumpAndSettle();

      await bukaMenu(tester);
      await tester.tap(find.text('Pesanan Masuk'));
      await tester.pumpAndSettle();

      expect(find.text('LAYAR FITUR'), findsOneWidget);
      // Inilah seluruh gunanya navigator bersarang: cangkangnya tidak
      // ikut tertimpa. Layar ini DIDORONG di atas beranda, jadi yang
      // benar di kiri-atasnya panah kembali — bukan tombol menu.
      expect(find.byType(CangkangMenu), findsOneWidget);
      expect(find.byType(BackButton), findsOneWidget);
      expect(find.byTooltip('Buka menu'), findsNothing);
      // Berandanya masih di bawahnya, cuma tertutup.
      tester.state<CangkangMenuState>(find.byType(CangkangMenu)).buka();
      await tester.pumpAndSettle();
      expect(find.text('Pesanan Masuk'), findsOneWidget);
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

      await bukaMenu(tester);
      await tester.tap(find.text('Pesanan Masuk'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Kembali'));
      await tester.pumpAndSettle();

      expect(find.text('BERANDA'), findsOneWidget);
      expect(find.text('LAYAR FITUR'), findsNothing);
      // Kembali ke beranda berarti tidak ada lagi yang bisa ditutup,
      // jadi kiri-atasnya kembali jadi tombol menu.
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
    /// Apakah baris menu berjudul ini sedang ditandai.
    ///
    /// Di sidebar penandanya bukan warna ikon — barisnya tidak punya
    /// ikon, cuma titik berwarna milik menunya sendiri. Yang menandai
    /// menu aktif: judulnya ditebalkan dan diwarnai warna merek.
    bool bertanda(WidgetTester tester, String judul) {
      final teks = tester.widget<Text>(find.text(judul));
      return teks.style?.fontWeight == FontWeight.bold &&
          teks.style?.color != null;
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
            return layar('BERANDA');
          },
        );

    testWidgets('judulnya ditandai saat menunya terbuka', (tester) async {
      await tester.pumpWidget(bungkus(cangkangDorong(), ukuran: lebar));
      await tester.pumpAndSettle();
      await bukaMenu(tester);

      expect(bertanda(tester, 'Pesanan Masuk'), isFalse);

      await tester.tap(find.text('Pesanan Masuk'));
      await tester.pumpAndSettle();
      // Layar fiturnya DIDORONG di atas beranda, jadi kiri-atasnya kini
      // panah kembali. Menunya dibuka lewat cangkangnya sendiri.
      tester.state<CangkangMenuState>(find.byType(CangkangMenu)).buka();
      await tester.pumpAndSettle();

      expect(bertanda(tester, 'Pesanan Masuk'), isTrue);
    });

    testWidgets('penandanya padam begitu kembali ke beranda',
        (tester) async {
      // Penanda yang tertinggal menyala di layar beranda membuat orang
      // mengira ada menu yang masih terbuka.
      await tester.pumpWidget(bungkus(cangkangDorong(), ukuran: lebar));
      await tester.pumpAndSettle();

      await bukaMenu(tester);
      await tester.tap(find.text('Pesanan Masuk'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Kembali'));
      await tester.pumpAndSettle();

      expect(find.text('BERANDA'), findsOneWidget);
      await bukaMenu(tester);
      expect(bertanda(tester, 'Pesanan Masuk'), isFalse);
    });

    testWidgets('di beranda tidak ada satu pun yang bertanda',
        (tester) async {
      await tester.pumpWidget(bungkus(
        cangkang([kartu('Kasir / Input Pesanan'), kartu('Riwayat Kasir')]),
        ukuran: lebar,
      ));
      await tester.pumpAndSettle();
      await bukaMenu(tester);

      expect(bertanda(tester, 'Kasir / Input Pesanan'), isFalse);
      expect(bertanda(tester, 'Riwayat Kasir'), isFalse);
    });
  });

  group('teks di sidebar punya Material di atasnya', () {
    // Sidebarnya berdiri DI LUAR Scaffold isi — Scaffold itu ada di
    // dalam navigator bersarang. Teks tanpa Material di atasnya tidak
    // mewarisi gaya teks tema, dan Flutter menggambarnya MERAH.
    //
    // Tiga belas tes sebelumnya melewatkannya seluruhnya: semuanya
    // memeriksa teksnya ADA, tidak satu pun memeriksa bagaimana ia
    // digambar. Yang menemukannya tangkapan layar dari peramban.
    testWidgets('nama orang di kepala sidebar', (tester) async {
      await tester.pumpWidget(bungkus(
        cangkang([kartu('Kasir / Input Pesanan')]),
        ukuran: lebar,
      ));
      await tester.tap(find.byTooltip('Buka menu'));
      await tester.pumpAndSettle();

      expect(
        find.ancestor(of: find.text('Maman'), matching: find.byType(Material)),
        findsAtLeastNWidgets(1),
      );
    });

    testWidgets('judul menu di sidebar', (tester) async {
      await tester.pumpWidget(bungkus(
        cangkang([kartu('Riwayat Kasir')]),
        ukuran: lebar,
      ));
      await tester.pumpAndSettle();
      await bukaMenu(tester);

      expect(
        find.ancestor(
          of: find.text('Riwayat Kasir'),
          matching: find.byType(Material),
        ),
        findsAtLeastNWidgets(1),
      );
    });
  });

  group('kartu berpenanda ikut masuk navigator bersarang', () {
    // BadgedHubTile didorong oleh CANGKANG, bukan oleh onTap kartunya.
    // Kalau cangkang memakai Navigator.of(context) miliknya sendiri, ia
    // menemukan navigator AKAR — sidebar berdiri di luar yang bersarang
    // — dan layarnya menimpa seluruh cangkang.
    //
    // Yang terlihat mitra: Kasir dibuka, sidebar tetap; Pending Payment
    // dibuka, sidebar hilang. Dua perilaku untuk satu ketukan.
    //
    // Delapan belas tes sebelumnya melewatkannya: tidak satu pun
    // membuka BadgedHubTile lalu memeriksa cangkangnya masih ada.
    CangkangMenu berpenanda() => CangkangMenu(
          namaOrang: 'Maman',
          labelPeran: 'Owner',
          beranda: (ctx) {
            CangkangMenu.of(ctx)?.pakaiKartu([
              BadgedHubTile(
                icon: Icons.pending_actions_outlined,
                title: 'Pending Payment',
                subtitle: 'contoh',
                color: const Color(0xFFF59E0B),
                loadCount: () async => 3,
                destination: () => layar('LAYAR PENDING'),
              ),
            ]);
            return layar('BERANDA');
          },
        );

    testWidgets('cangkangnya tetap berdiri saat layarnya dibuka',
        (tester) async {
      await tester.pumpWidget(bungkus(berpenanda(), ukuran: lebar));
      await tester.pumpAndSettle();
      await bukaMenu(tester);

      await tester.tap(find.text('Pending Payment'));
      await tester.pumpAndSettle();

      expect(find.text('LAYAR PENDING'), findsOneWidget);
      expect(find.byTooltip('Buka menu'), findsOneWidget);
      await bukaMenu(tester);
      expect(find.text('Pending Payment'), findsOneWidget);
    });

    testWidgets('di ponsel drawernya menutup sendiri sesudah diketuk',
        (tester) async {
      // Drawer menimpa isi. Membiarkannya terbuka di atas layar yang
      // baru berarti orangnya harus menutup sesuatu yang tidak dia buka.
      await tester.pumpWidget(bungkus(berpenanda(), ukuran: ponsel));
      await tester.pumpAndSettle();

      tester.state<CangkangMenuState>(find.byType(CangkangMenu)).buka();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pending Payment'));
      await tester.pumpAndSettle();

      expect(find.text('LAYAR PENDING'), findsOneWidget);
      expect(find.byType(Drawer), findsNothing);
    });
  });

  group('menu mengganti isi, bukan menumpuk', () {
    // Sidebar sudah jadi jalan berpindah menu, jadi panah kembali di
    // tiap layar cuma mubazir. Ia muncul semata karena ada rute lain di
    // bawahnya — tanpa itu, AppBar tiap layar tidak menggambarnya, dan
    // tidak satu pun dari 35 layar perlu diubah.
    CangkangMenu dgnTujuan() => CangkangMenu(
          namaOrang: 'Maman',
          labelPeran: 'Owner',
          beranda: (ctx) {
            CangkangMenu.of(ctx)?.pakaiKartu([
              HubMenuTile(
                icon: Icons.receipt_long_outlined,
                title: 'Pesanan Masuk',
                subtitle: 'contoh',
                color: const Color(0xFF4F46E5),
                onTap: () {},
                destination: () => layar('ISI MENU'),
              ),
            ]);
            return layar('BERANDA KASIR');
          },
        );

    testWidgets('layar menu tidak punya panah kembali', (tester) async {
      await tester.pumpWidget(bungkus(dgnTujuan(), ukuran: lebar));
      await tester.pumpAndSettle();

      await bukaMenu(tester);
      await tester.tap(find.text('Pesanan Masuk'));
      await tester.pumpAndSettle();

      expect(find.text('ISI MENU'), findsOneWidget);
      expect(find.byType(BackButton), findsNothing);
      // Berandanya memang diganti, bukan tertutup di bawahnya.
      expect(find.text('BERANDA KASIR'), findsNothing);
      // Dan cangkangnya tetap berdiri.
      expect(find.byTooltip('Buka menu'), findsOneWidget);
    });

    testWidgets('tombol kembali pulang ke beranda, bukan keluar',
        (tester) async {
      // Isi menu MENGGANTI beranda, jadi tanpa penanganan khusus
      // menekan kembali di menu pertama langsung menutup aplikasinya —
      // padahal yang terlihat orang cuma satu layar di dalam cangkang.
      await tester.pumpWidget(bungkus(dgnTujuan(), ukuran: lebar));
      await tester.pumpAndSettle();

      await bukaMenu(tester);
      await tester.tap(find.text('Pesanan Masuk'));
      await tester.pumpAndSettle();

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(find.text('BERANDA KASIR'), findsOneWidget);
      expect(find.text('ISI MENU'), findsNothing);
    });

    testWidgets('penandanya padam saat pulang ke beranda', (tester) async {
      await tester.pumpWidget(bungkus(dgnTujuan(), ukuran: lebar));
      await tester.pumpAndSettle();

      await bukaMenu(tester);
      await tester.tap(find.text('Pesanan Masuk'));
      await tester.pumpAndSettle();

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      await bukaMenu(tester);
      final teks = tester.widget<Text>(find.text('Pesanan Masuk'));
      expect(teks.style?.fontWeight, isNot(FontWeight.bold),
          reason: 'Penanda yang tertinggal menyala membuat orang mengira '
              'ada menu yang masih terbuka.');
    });
  });

  group('menunya bisa dibuka, bukan cuma ada', () {
    // Panel tanpa tombol pembuka sama saja dengan tidak ada menu. Tes
    // lebar ponsel yang lama memeriksa drawer-nya ADA, bukan ada yang
    // bisa membukanya, dan build pertama keluar tanpa jalan ke menu
    // selain usapan tepi layar yang tidak terlihat siapa pun.
    testWidgets('ada tombol yang membuka panel menunya', (tester) async {
      await tester.pumpWidget(bungkus(
        CangkangMenu(
          namaOrang: 'Maman',
          labelPeran: 'Owner',
          keluar: (_) {},
          beranda: (ctx) {
            CangkangMenu.of(ctx)?.pakaiKartu([
              HubGroupTile(
                icon: Icons.account_balance_wallet_outlined,
                title: 'Keuangan',
                subtitle: 'contoh',
                color: const Color(0xFF6366F1),
                tiles: () => [kartu('Jurnal GL')],
              ),
            ]);
            return layar('BERANDA KASIR');
          },
        ),
        ukuran: ponsel,
      ));
      await tester.pumpAndSettle();

      // Isi panel memang belum terlihat sebelum dibuka.
      expect(find.text('Keuangan'), findsNothing);
      expect(find.text('Keluar'), findsNothing);

      final tombol = find.byTooltip('Buka menu');
      expect(tombol, findsOneWidget);

      await tester.tap(tombol);
      await tester.pumpAndSettle();
      expect(find.text('Keuangan'), findsOneWidget);
      expect(find.text('Keluar'), findsOneWidget);
    });

    testWidgets('tombolnya menggeser judul, bukan menutupinya',
        (tester) async {
      // Inilah alasan ia duduk DI DALAM AppBar, bukan ditumpuk di
      // atasnya: slot `leading` menggeser judulnya ke kanan, persis
      // seperti panah kembali yang dulu ada di sana. Tombol yang
      // ditumpuk cuma menutupi huruf pertama judulnya.
      await tester.pumpWidget(bungkus(
        CangkangMenu(
          namaOrang: 'Maman',
          labelPeran: 'Owner',
          beranda: (_) => Scaffold(
            appBar: AppBar(
              leading: const TombolMenuCangkang(),
              title: const Text('Kaata Jajan'),
            ),
            body: const SizedBox.shrink(),
          ),
        ),
        ukuran: ponsel,
      ));
      await tester.pumpAndSettle();

      final judul = tester.getRect(find.text('Kaata Jajan'));
      final tombol = tester.getRect(find.byTooltip('Buka menu'));
      expect(tombol.overlaps(judul), isFalse,
          reason: 'Tombol menu menimpa judul AppBar: $tombol vs $judul');
      expect(tombol.left, lessThan(judul.left),
          reason: 'Tombolnya harus di KIRI judulnya.');
    });
  });

  testWidgets('KaataGo Support ada di dalam panel menu, bukan mengambang',
      (tester) async {
    // Dulu tombol mengambang. Di layar kasir yang penuh ia menutupi
    // menu yang hendak diketuk — dan di cabang ponsel ia sempat tidak
    // dipasang sama sekali, jadi tidak ada jalan mengadu dari HP.
    await tester.pumpWidget(bungkus(
      CangkangMenu(
        namaOrang: 'Maman',
        labelPeran: 'Owner',
        menuSupport: const Icon(Icons.headset_mic, key: Key('support')),
        beranda: (_) => layar('BERANDA'),
      ),
      ukuran: ponsel,
    ));
    await tester.pumpAndSettle();

    // Tidak mengambang di atas isi: sebelum menunya dibuka, ia tidak
    // menutupi apa pun.
    expect(find.byKey(const Key('support')), findsNothing);

    await tester.tap(find.byTooltip('Buka menu'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('support')), findsOneWidget);
  });

  testWidgets('Keluar tetap bekerja sesudah satu menu dibuka',
      (tester) async {
    // Inti bugnya: `pushAndRemoveUntil` membuang rute beranda, jadi
    // context yang ditangkap kartu beranda MATI. Kartu Keluar lalu
    // berhenti di `context.mounted` — tanpa galat, tanpa dialog. Yang
    // terlihat orang: tombol keluar yang diam saja.
    var keluar = 0;
    await tester.pumpWidget(bungkus(
      CangkangMenu(
        namaOrang: 'Maman',
        labelPeran: 'Owner',
        keluar: (_) => keluar++,
        beranda: (ctx) {
          CangkangMenu.of(ctx)?.pakaiKartu([
            HubMenuTile(
              icon: Icons.receipt_long_outlined,
              title: 'Pesanan Masuk',
              subtitle: 'x',
              color: const Color(0xFF4F46E5),
              onTap: () {},
              destination: () => layar('ISI'),
            ),
          ]);
          return layar('BERANDA');
        },
      ),
      ukuran: ponsel,
    ));
    await tester.pumpAndSettle();

    // Buka satu menu dulu — persis yang dilakukan orang.
    await tester.tap(find.byTooltip('Buka menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pesanan Masuk'));
    await tester.pumpAndSettle();
    expect(find.text('ISI'), findsOneWidget);

    await tester.tap(find.byTooltip('Buka menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Keluar'));
    await tester.pumpAndSettle();

    expect(keluar, 1,
        reason: 'Keluar diam saja sesudah berpindah menu — persis bug '
            'yang membuatnya memakai context beranda yang sudah mati.');
  });

  testWidgets('tombol kembali di beranda menutup aplikasi, bukan menghitamkan layar',
      (tester) async {
    // `Navigator.pop` di beranda mencabut satu-satunya rute navigator
    // akar, dan yang tersisa Navigator kosong — digambar HITAM. Yang
    // terlihat orang: menekan kembali di layar kasir mengubah
    // aplikasinya jadi layar hitam yang tidak bisa diapa-apakan.
    final diminta = <MethodCall>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        diminta.add(call);
        return null;
      },
    );
    addTearDown(() => tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null));

    await tester.pumpWidget(bungkus(
      cangkang([kartu('Kasir / Input Pesanan')]),
      ukuran: ponsel,
    ));
    await tester.pumpAndSettle();

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    // Berandanya masih tergambar — bukan layar hitam.
    expect(find.text('ISI LAYAR'), findsOneWidget);
    // Dan yang diminta: sistem menutup aplikasinya.
    expect(
      diminta.map((c) => c.method),
      contains('SystemNavigator.pop'),
      reason: 'Tanpa ini rute terakhir dicabut dan layarnya jadi hitam.',
    );
  });
}
