import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_app/widgets/hub_group_tile.dart';
import 'package:pos_app/widgets/hub_menu_tile.dart';

/// Hub dengan belasan menu memaksa orang membaca seluruh daftar tiap
/// kali, karena tidak ada yang menandai di mana satu urusan berakhir.
/// Menumpuknya jadi beberapa pintu membuat halaman awalnya bisa dibaca
/// sekali lihat — asal tidak ada yang hilang di dalam pintunya.
void main() {
  // Turun satu di kasir, finance, dan super_admin sejak menu "Tampilan"
  // pindah ke tiga tombol di headernya. Admin dan owner tidak berubah:
  // keduanya mengaturnya lewat layar Pengaturan sendiri.
  //
  // Lalu naik lagi oleh Absensi: satu menu untuk semua peran, ditambah
  // "Absensi Karyawan" bagi yang membaca rekapnya (admin, finance,
  // owner) dan "Payroll" bagi yang menyetel gajinya (finance, owner).
  //
  // Super Admin naik satu oleh "Pengajuan Langganan", lalu satu lagi
  // oleh "Tautan Situs KaataGo" — alamat situs yang dulu ditulis mati di
  // dalam APK dan kini disetel dari aplikasi.
  //
  // Angkanya memang ditulis tangan, dan itu disengaja. Yang dijaga tes
  // ini justru menu yang JATUH tanpa suara saat dipindahkan ke dalam
  // kelompok — dan menghitungnya dari berkas yang sama yang diperiksa
  // berarti tidak menjaga apa pun. Jadi tiap penambahan menu memang
  // harus lewat sini, satu baris, dengan alasannya.
  // Kasir naik satu oleh "Status Pesanan": dialah yang menyatakan
  // sebuah pesanan mulai disiapkan, jadi dia juga yang paling sering
  // ditanya pelanggan sudah sampai mana.
  const jumlahMenu = {
    // Satu kartu lebih sedikit di tiap peran: "Keluar" tidak lagi jadi
    // kartu beranda. Ia pindah ke kaki sidebar cangkang, karena sebagai
    // kartu ia menangkap context beranda — yang mati begitu satu menu
    // dibuka, dan membuat tombol keluarnya diam saja.
    // 12: tambah "Printer". Kasirlah yang berdiri di depan printernya,
    // jadi dia juga yang memasangkannya kembali kalau tersambungnya
    // lepas di tengah jam sibuk.
    //
    // 15/20/23: Pemasukan, Total Saldo, dan Pengeluaran ditambahkan ke
    // Kasir, Admin, dan Keuangan (Keuangan sudah punya Pemasukan, jadi
    // dua). Sebelumnya ketiganya cuma ada di hub Owner.
    // Absensi/payroll, empat menu kas yang sudah lama dimatikan,
    // lalu rumpun GL merchant. Pembukuan KaataGo sendiri tidak
    // ikut — itu di daftar Super Admin.
    'kasir': 12,
    // 18, bukan 19: "Pesanan Masuk" dan "Riwayat Kasir" jadi satu
    // menu "Riwayat Pesanan".
    // Admin dan owner tidak berubah oleh "Printer": menunya dipasang
    // di hub Pengaturan, bukan sebagai kartu di beranda — sejajar
    // dengan QR Meja dan Info Pembayaran yang juga disetel sekali lalu
    // ditinggalkan.
    // Absensi/payroll, empat menu kas yang sudah lama dimatikan,
    // lalu rumpun GL merchant. Pembukuan KaataGo sendiri tidak
    // ikut — itu di daftar Super Admin.
    'admin': 15,
    // Finance tetap bentuk lama, jadi kartu Keluar-nya masih di sana.
    // Absensi/payroll, empat menu kas yang sudah lama dimatikan,
    // lalu rumpun GL merchant. Pembukuan KaataGo sendiri tidak
    // ikut — itu di daftar Super Admin.
    'finance': 11,
    // 14: pernah 15 — tambah 'Akses Menu per Paket', lalu "Printer"
    // (KaataGo Admin ikut memegangnya supaya bisa menuntun merchant
    // yang printernya tidak menyahut tanpa harus menebak isi
    // layarnya), lalu DIKURANGI 'Pengajuan Langganan'.
    //
    // Pengajuan Langganan dibuang karena tidak ada lagi yang diajukan
    // merchant: paket dan tarif Biaya Layanan Aplikasi disetel KaataGo
    // Admin lewat Billing Merchant. Antrean yang tidak pernah terisi
    // lagi cuma menyisakan satu kartu berpenanda nol yang harus
    // dilewati tiap kali.
    //
    // 16: tambah 'Nomor PKS'. Penomoran Perjanjian Kerja Sama dulu
    // diurus di luar aplikasi, dan nomor yang dibuat di luar tidak
    // punya satu pun tempat yang tahu nomor terakhirnya — jadi dua
    // perjanjian bisa terbit dengan nomor yang sama tanpa ada yang
    // menyadarinya sampai keduanya ditandatangani.
    // 15: 'Akses Menu per Paket' dibuang bersama paket langganan.
    'super_admin': 15,
    // Keluar tidak lagi jadi kartu: ia pindah ke kaki sidebar
    // cangkang, karena sebagai kartu ia menangkap context beranda —
    // yang mati begitu satu menu dibuka, dan membuat tombol keluarnya
    // diam saja. Lalu "Pesanan Masuk" + "Riwayat Kasir" jadi satu
    // "Riwayat Pesanan", dan "Pengeluaran" masuk sebagai menu baru.
    // Absensi/payroll, empat menu kas yang sudah lama dimatikan,
    // lalu rumpun GL merchant. Pembukuan KaataGo sendiri tidak
    // ikut — itu di daftar Super Admin.
    'owner': 22,
  };

  String isi(String peran) =>
      File('lib/screens/${peran}_home_screen.dart').readAsStringSync();

  group('menu bertumpuk di balik kelompoknya', () {
    for (final e in jumlahMenu.entries) {
      test('${e.key} memakai kelompok', () {
        expect(isi(e.key), contains('HubGroupTile('),
            reason: '${e.key} masih satu daftar panjang');
      });

      test('${e.key} tidak kehilangan menu saat ditumpuk', () {
        // Memindahkan menu ke dalam pintu adalah tempat paling mudah
        // menjatuhkan salah satunya tanpa suara — dan yang hilang tidak
        // menimbulkan galat apa pun, cuma menu yang tidak ada lagi.
        final jumlah = RegExp(r'^ +(HubMenuTile|BadgedHubTile|const InboxTile)',
                multiLine: true)
            .allMatches(isi(e.key))
            .length;
        expect(jumlah, e.value, reason: e.key);
      });
    }
  });

  group('yang berdiri sendiri tetap di halaman awal', () {
    test('Kotak Masuk tidak ditumpuk di dalam kelompok mana pun', () {
      // Isinya bukan satu urusan dengan menu lain — ia kabar yang datang
      // sendiri, dan penanda belum dibacanya kehilangan gunanya begitu
      // harus dicari dua ketukan ke dalam.
      for (final peran in jumlahMenu.keys) {
        final teks = isi(peran);
        if (!teks.contains('InboxTile()')) continue;
        final posisi = teks.indexOf('InboxTile()');
        final sebelum = teks.substring(0, posisi);
        // Kalau ia berada di dalam `tiles: () => [` sebuah kelompok,
        // kurung itu belum tertutup di titik ini.
        final buka = 'tiles: () => ['.allMatches(sebelum).length;
        // Rentang indentasinya lebar, dan sengaja.
        //
        // Dulu ia dipatok 18-20 spasi persis. Begitu daftar kartunya
        // diangkat keluar jadi variabel, seluruh isinya ter-dedent dan
        // penjaga ini melapor setiap menu sebagai tertumpuk — padahal
        // tidak ada satu pun yang pindah. Indentasi bukan jangkar yang
        // sah; yang dijaga penutupnya ada, bukan di kolom berapa.
        final tutup =
            RegExp(r'^ {4,24}\],$', multiLine: true).allMatches(sebelum).length;
        expect(buka, lessThanOrEqualTo(tutup), reason: peran);
      }
    });

    test('Shift Kasir tidak ditumpuk di dalam kelompok mana pun', () {
      // Dibuka dua kali sehari pada dua saat tersibuk: awal shift ketika
      // antrean mulai, dan akhir shift ketika sudah ingin pulang. Pernah
      // ditaruh di dalam grup Keuangan, dan yang pertama mencarinya tidak
      // menemukannya sama sekali.
      for (final peran in ['kasir', 'admin', 'owner', 'finance']) {
        final teks = isi(peran);
        final posisi = teks.indexOf("title: 'Shift Kasir'");
        expect(posisi, greaterThan(0), reason: '$peran tanpa Shift Kasir');
        final sebelum = teks.substring(0, posisi);
        // Kelompok pertama belum dibuka sama sekali di titik ini.
        expect('tiles: () => ['.allMatches(sebelum), isEmpty, reason: peran);
      }
    });

    test('Kasir, Pending Payment, dan Status Pesanan di depan', () {
      // Owner yang memegang warungnya sendiri membuka dua hal ini
      // sepanjang hari: menerima pesanan, dan melunasi yang menunggu
      // bayar. Keduanya pernah di dalam grup Penjualan, bersama empat
      // menu yang dibuka sekali-sekali — jadi yang paling sering
      // dipakai justru yang paling dalam.
      final teks = isi('owner');
      for (final judul in [
        "'Kasir / Input Pesanan'",
        "'Pending Payment'",
        "'Status Pesanan'",
      ]) {
        final posisi = teks.indexOf('title: $judul');
        expect(posisi, greaterThan(0), reason: 'owner tanpa $judul');
        // Kelompok pertama belum dibuka sama sekali di titik ini.
        expect('tiles: () => ['.allMatches(teks.substring(0, posisi)), isEmpty,
            reason: '$judul masih di dalam kelompok');
      }
    });

    test('grup Penjualan tidak lagi memakai penanda Pending Payment', () {
      // Penandanya dulu hitungan Pending Payment, dan menu itu sekarang
      // di depan dengan penandanya sendiri. Dibiarkan di grupnya, ia
      // jadi angka merah yang menyuruh membuka grup yang isinya tidak
      // ada apa-apa untuk dikerjakan.
      final teks = isi('owner');
      final mulai = teks.indexOf("title: 'Penjualan'");
      expect(mulai, greaterThan(0));
      final blok = teks.substring(mulai, teks.indexOf('tiles: () => [', mulai));
      expect(blok, isNot(contains('loadCount')));
    });

    test('Keluar selalu berdiri sendiri', () {
      for (final peran in jumlahMenu.keys) {
        // Peran yang dibungkus cangkang tidak punya kartu Keluar lagi —
        // cangkangnya yang memegangnya, di kaki sidebar. Diperiksa di
        // tempat barunya, bukan dituntut kembali ke tempat yang
        // membuatnya rusak.
        if (!['super_admin', 'finance'].contains(peran)) continue;
        final teks = isi(peran);
        final posisi = teks.indexOf("title: 'Keluar'");
        expect(posisi, greaterThan(0), reason: peran);
        final sesudahKelompokTerakhir =
            teks.lastIndexOf('HubGroupTile(') < posisi;
        expect(sesudahKelompokTerakhir, isTrue, reason: peran);
      }

      // Dan untuk owner: ada, di cangkangnya, berdiri sendiri di kaki
      // sidebar — bukan satu baris di antara menu lain.
      final cangkang =
          File('lib/widgets/cangkang_menu.dart').readAsStringSync();
      expect(cangkang, contains('_kakiKeluar'));
      final akar = File('lib/screens/root_screen.dart').readAsStringSync();
      expect(akar, contains('keluar: _keluarAkun'));
    });

    test('Pengaturan tidak ditumpuk', () {
      for (final peran in ['admin', 'owner']) {
        final teks = isi(peran);
        final posisi = teks.indexOf("title: 'Pengaturan'");
        if (posisi < 0) continue;
        expect(teks.lastIndexOf('HubGroupTile(') < posisi, isTrue,
            reason: peran);
      }
    });
  });

  group('penanda ikut naik ke halaman awal', () {
    test('kelompok berisi pengajuan menghitung penandanya', () {
      // Menyembunyikan menu di balik pintu juga menyembunyikan titik
      // merahnya — dan titik merah itu satu-satunya cara orang tahu ada
      // yang menunggu keputusannya tanpa membuka apa pun.
      for (final peran in ['kasir', 'admin', 'finance', 'owner']) {
        expect(isi(peran), contains('_penandaKeuangan(restoId)'),
            reason: peran);
      }
    });

    test('penandanya menjumlahkan petty cash dan setoran', () {
      final teks = isi('kasir');
      expect(teks, contains('PettyCashRepository().pendingCount(restoId)'));
      expect(teks, contains('CashDepositRepository().pendingCount(restoId)'));
    });
  });

  group('kartu kelompok', () {
    testWidgets('menyebut isinya, bukan cuma judulnya', (tester) async {
      // Pintu yang isinya harus ditebak akan dibuka satu per satu sampai
      // ketemu.
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: HubGroupTile(
            icon: Icons.point_of_sale_outlined,
            title: 'Penjualan',
            subtitle: 'Input pesanan, pending payment, riwayat',
            color: const Color(0xFF10B981),
            tiles: () => const [Text('isi')],
          ),
        ),
      ));
      await tester.pumpAndSettle();

      expect(find.text('Penjualan'), findsOneWidget);
      expect(
          find.text('Input pesanan, pending payment, riwayat'), findsOneWidget);
    });

    testWidgets('diketuk membuka halaman berisi menunya', (tester) async {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: HubGroupTile(
            icon: Icons.tune,
            title: 'Pengelolaan',
            subtitle: 'Produk dan diskon',
            color: const Color(0xFF8B5CF6),
            tiles: () => const [Text('menu di dalam')],
          ),
        ),
      ));
      await tester.pumpAndSettle();

      expect(find.text('menu di dalam'), findsNothing);
      await tester.tap(find.text('Pengelolaan'));
      await tester.pumpAndSettle();
      expect(find.text('menu di dalam'), findsOneWidget);
    });

    testWidgets('layarnya baru dibangun saat pintunya dibuka', (tester) async {
      // Yang mahal adalah LAYAR di balik tiap menu, bukan daftar
      // kartunya.
      //
      // Dulu tes ini menuntut `tiles` tidak dipanggil sama sekali
      // sebelum pintunya diketuk, dan alasannya ditulis "membayar biaya
      // layar yang mungkin tidak pernah dilihat". Tapi `tiles` tidak
      // pernah membangun layar: layarnya ada di dalam closure `onTap`,
      // dan yang dibangun cuma beberapa objek kartu yang tidak satu pun
      // ter-mount.
      //
      // Sejak kelompok berisi satu menu membubarkan dirinya, daftarnya
      // memang harus dihitung lebih dulu — tidak ada cara tahu berapa
      // yang tersisa tanpa melihatnya. Jadi yang dijaga sekarang hal
      // yang benar-benar mahal, dan itu tetap malas.
      var layarDibangun = 0;
      var daftarDibangun = 0;

      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: HubGroupTile(
            icon: Icons.tune,
            title: 'Keuangan',
            subtitle: 'Saldo dan setoran',
            color: const Color(0xFF6366F1),
            tiles: () {
              daftarDibangun++;
              return [
                HubMenuTile(
                  icon: Icons.circle,
                  title: 'Saldo',
                  subtitle: 'uang perusahaan',
                  color: Colors.indigo,
                  onTap: () => layarDibangun++,
                ),
                HubMenuTile(
                  icon: Icons.circle,
                  title: 'Setoran',
                  subtitle: 'setor ke bank',
                  color: Colors.indigo,
                  onTap: () => layarDibangun++,
                ),
              ];
            },
          ),
        ),
      ));
      await tester.pumpAndSettle();

      // Daftarnya boleh dihitung, tapi tidak boleh dihitung berkali-kali
      // dalam satu gambar.
      expect(daftarDibangun, 1);
      // Dan tidak satu pun isinya ter-mount sebelum pintunya dibuka.
      expect(find.text('Saldo'), findsNothing);
      expect(layarDibangun, 0);

      await tester.tap(find.text('Keuangan'));
      await tester.pumpAndSettle();
      expect(find.text('Saldo'), findsOneWidget);
      expect(layarDibangun, 0,
          reason: 'Layar baru boleh dibangun saat '
              'menunya sendiri diketuk, bukan saat kelompoknya dibuka.');
    });

    testWidgets('tanpa penanda tetap kartu biasa', (tester) async {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: HubGroupTile(
            icon: Icons.tune,
            title: 'Pengelolaan',
            subtitle: 'Produk',
            color: const Color(0xFF8B5CF6),
            tiles: () => const [Text('x')],
          ),
        ),
      ));
      await tester.pumpAndSettle();
      expect(find.byType(HubMenuTile), findsOneWidget);
    });
  });
}
