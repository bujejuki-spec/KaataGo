import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_app/utils/impor_menu.dart';
import 'package:pos_app/utils/xlsx_ringkas.dart';

/// Impor menu borongan: satu ZIP berisi Excel dan folder fotonya.
///
/// ── Kenapa ZIP, bukan foto di dalam sel Excel ────────────────────────
///
/// Gambar yang ditempel di dalam sel Excel TIDAK terikat ke barisnya. Ia
/// mengapung di atas lembarnya pada koordinat, dan satu baris yang
/// disisipkan menggeser semua barisnya sementara gambarnya tetap di
/// tempat. Hasilnya foto ayam geprek terpasang di es teh — dan itu tidak
/// terlihat sebagai galat, cuma sebagai menu yang fotonya tertukar, yang
/// baru ditemukan oleh pelanggan.
void main() {
  /// ZIP berisi satu lembar dan foto-foto yang disebut.
  Uint8List zip(List<List<String>> tabel,
      {Map<String, List<int>> foto = const {},
      String namaLembar = 'menu.xlsx',
      String? csv}) {
    final a = Archive();
    if (csv != null) {
      final b = utf8.encode(csv);
      a.addFile(ArchiveFile('menu.csv', b.length, b));
    } else {
      final b = XlsxRingkas.tulis(tabel);
      a.addFile(ArchiveFile(namaLembar, b.length, b));
    }
    for (final e in foto.entries) {
      a.addFile(ArchiveFile(e.key, e.value.length, e.value));
    }
    return Uint8List.fromList(ZipEncoder().encode(a));
  }

  const judul = ImporMenu.kolom;

  List<String> baris({
    String nama = 'Ayam Geprek',
    String kategori = 'Makanan',
    String harga = '25000',
    String stok = '',
    String deskripsi = '',
    String level = '',
    String topping = '',
    String maks = '',
    String bebasPpn = '',
    String bebasService = '',
    String foto = '',
  }) =>
      [
        nama,
        kategori,
        harga,
        stok,
        deskripsi,
        level,
        topping,
        maks,
        bebasPpn,
        bebasService,
        foto,
      ];

  group('xlsx yang kita tulis, bisa kita baca lagi', () {
    test('bolak-balik tanpa kehilangan isi', () {
      // Templat yang kita bagikan dan berkas yang kita baca melewati
      // kode yang sama. Kalau yang satu salah, keduanya salah — dan itu
      // justru lebih baik daripada satu arah yang benar dan satu yang
      // tidak.
      final asli = [
        ['nama', 'harga'],
        ['Ayam Geprek', '25000'],
        ['Es Teh', '8000'],
      ];
      expect(XlsxRingkas.baca(XlsxRingkas.tulis(asli)), asli);
    });

    test('nama yang memuat & tidak merusak berkasnya', () {
      // "Roti Bakar & Milkshake" adalah nama merchant yang sungguhan
      // ada. XML yang tidak di-escape membuat Excel menolak membuka
      // seluruh berkasnya — bukan satu sel yang salah, tapi templat
      // yang sama sekali tidak bisa dibuka.
      final hasil = XlsxRingkas.baca(XlsxRingkas.tulis([
        ['nama'],
        ['Roti Bakar & Milkshake'],
        ['Soto <Spesial>'],
      ]));
      expect(hasil[1].first, 'Roti Bakar & Milkshake');
      expect(hasil[2].first, 'Soto <Spesial>');
    });

    test('sel kosong tetap memegang posisinya', () {
      // Baris yang menyusut saat satu selnya kosong membuat kolom harga
      // terbaca sebagai kolom kategori — dan merchant berjualan dengan
      // harga yang salah.
      final hasil = XlsxRingkas.baca(XlsxRingkas.tulis([
        ['a', 'b', 'c'],
        ['1', '', '3'],
      ]));
      expect(hasil[1], ['1', '', '3']);
    });

    test('kolom di luar Z terbaca', () {
      final lebar = [for (var i = 0; i < 30; i++) 'k$i'];
      expect(XlsxRingkas.baca(XlsxRingkas.tulis([lebar])).first, lebar);
    });
  });

  group('templatnya bisa dipakai', () {
    test('templat yang diisi langsung terbaca', () {
      final t = XlsxRingkas.baca(ImporMenu.templat());
      expect(t.first, judul);
      // Baris contohnya harus lolos pembacaan, bukan cuma terlihat
      // benar: merchant yang meniru barisnya persis harus berhasil.
      final hasil = ImporMenu.baca(zip([t.first, t[1]]));
      expect(hasil.bermasalah, isEmpty,
          reason: 'Baris contoh di templat sendiri ditolak pembacanya: '
              '${hasil.bermasalah.map((b) => b.galat).toList()}');
      expect(hasil.sah.first.nama, 'Ayam Geprek');
      expect(hasil.sah.first.harga, 25000);
    });

    test('keterangan di bawahnya tidak jadi menu palsu', () {
      // Templat memuat blok "CARA MENGISI" di bawah barisnya. Terbaca
      // sebagai data, merchant yang langsung menyimpan templat kosong
      // akan menambahkan menu bernama "nama", "kategori", "harga".
      final t = XlsxRingkas.baca(ImporMenu.templat());
      final hasil = ImporMenu.baca(zip(t));
      for (final b in hasil.sah) {
        expect(b.harga, greaterThan(0),
            reason: 'Baris keterangan "${b.nama}" terbaca sebagai menu.');
      }
    });
  });

  group('kolom yang wajib', () {
    test('tanpa nama atau harga, barisnya dilewati dengan sebabnya', () {
      final hasil = ImporMenu.baca(zip([
        judul,
        baris(nama: ''),
        baris(nama: 'Es Teh', harga: ''),
        baris(),
      ]));
      expect(hasil.sah.length, 1);
      expect(hasil.bermasalah.length, 2);
      expect(hasil.bermasalah.first.galat.first, contains('nama'));
      expect(hasil.bermasalah[1].galat.first, contains('harga'));
    });

    test('nomor barisnya seperti yang dilihat merchant', () {
      // "baris 7" harus menunjuk baris 7 yang dia lihat di layarnya,
      // bukan indeks internal yang cuma berarti bagi yang menulis
      // kodenya.
      final hasil = ImporMenu.baca(zip([
        judul,
        baris(),
        baris(nama: ''),
      ]));
      expect(hasil.bermasalah.single.nomor, 3);
    });

    test('baris kosong dilewati tanpa jadi galat', () {
      // Excel menyimpan ratusan baris kosong di bawah data kalau pernah
      // disentuh, dan laporan berisi 400 "nama wajib diisi" membuat
      // galat sungguhannya tidak terbaca.
      final hasil = ImporMenu.baca(zip([
        judul,
        baris(),
        ['', '', '', '', '', '', '', '', '', '', ''],
        ['', '', '', '', '', '', '', '', '', '', ''],
      ]));
      expect(hasil.sah.length, 1);
      expect(hasil.bermasalah, isEmpty);
    });

    test('judul yang diganti ditolak sebagai berkas, bukan per baris', () {
      final hasil = ImporMenu.baca(zip([
        ['produk', 'golongan', 'tarif'],
        ['Ayam', 'Makanan', '25000'],
      ]));
      expect(hasil.gagalTotal, contains('nama'));
      expect(hasil.baris, isEmpty);
    });

    test('nama ganda ditandai, bukan disimpan dua kali diam-diam', () {
      final hasil = ImporMenu.baca(zip([judul, baris(), baris()]));
      expect(hasil.sah, isEmpty);
      expect(hasil.bermasalah.length, 2);
      for (final b in hasil.bermasalah) {
        expect(b.galat.last, contains('lebih dari sekali'));
      }
    });
  });

  group('harga yang diformat Excel', () {
    test('titik, koma, dan Rp dibersihkan', () {
      // Excel dan Google Sheets memformat angka begitu selnya dijadikan
      // mata uang, dan merchant yang rapi JUSTRU yang berkasnya ditolak
      // kalau formatnya tidak dibersihkan.
      for (final teks in [
        '25000',
        '25.000',
        'Rp 25.000',
        'Rp25.000',
        '25000,00',
        '25000.00',
        ' 25.000 ',
      ]) {
        final hasil = ImporMenu.baca(zip([judul, baris(harga: teks)]));
        expect(hasil.sah.single.harga, 25000,
            reason: 'Harga "$teks" terbaca ${hasil.sah.single.harga}.');
      }
    });

    test('yang benar-benar bukan angka ditolak', () {
      final hasil = ImporMenu.baca(zip([judul, baris(harga: 'nego')]));
      expect(hasil.bermasalah.single.galat.first, contains('bukan angka'));
    });

    test('harga minus ditolak', () {
      final hasil = ImporMenu.baca(zip([judul, baris(harga: '-5000')]));
      expect(hasil.bermasalah.single.galat.first, contains('minus'));
    });
  });

  group('level dan topping', () {
    test('grup level beserta tambahan harganya', () {
      final hasil = ImporMenu.baca(zip([
        judul,
        baris(
            level: 'Level Pedas: Tidak Pedas, Pedas, Pedas Banget+2000; '
                'Ukuran: Reguler, Jumbo+5000'),
      ]));
      final b = hasil.sah.single;
      expect(b.levelGroups, ['Level Pedas', 'Ukuran']);
      expect(b.levelPrices['Level Pedas'], {'Pedas Banget': 2000});
      expect(b.levelPrices['Ukuran'], {'Jumbo': 5000});
    });

    test('pilihan tanpa tambahan harga tidak menitipkan nol', () {
      // Nol untuk semuanya membuat baris produknya membawa peta yang
      // tidak mengubah apa pun, dan ikut terkirim tiap kali barisnya
      // berubah.
      final hasil = ImporMenu.baca(
          zip([judul, baris(level: 'Level Pedas: Tidak Pedas, Pedas')]));
      expect(hasil.sah.single.levelPrices, isEmpty);
      expect(hasil.sah.single.levelGroups, ['Level Pedas']);
    });

    test('level tanpa titik dua disebutkan sebagai galat berformat', () {
      final hasil =
          ImporMenu.baca(zip([judul, baris(level: 'Pedas, Tidak Pedas')]));
      expect(hasil.bermasalah.single.galat.first, contains('titik dua'));
    });

    test('topping bernama dan berharga', () {
      final hasil =
          ImporMenu.baca(zip([judul, baris(topping: 'Keju:5000, Telur:4000')]));
      final t = hasil.sah.single.toppings;
      expect(t.map((e) => e.name), ['Keju', 'Telur']);
      expect(t.map((e) => e.price), [5000, 4000]);
    });

    test('topping tanpa harga diterima sebagai gratis', () {
      // Topping gratis memang ada — sambal, kerupuk, es batu.
      final hasil =
          ImporMenu.baca(zip([judul, baris(topping: 'Sambal, Keju:5000')]));
      expect(hasil.sah.single.toppings.first.name, 'Sambal');
      expect(hasil.sah.single.toppings.first.price, 0);
    });

    test('ya/tidak dibaca longgar', () {
      for (final ya in ['ya', 'Ya', 'YA', 'iya', 'y', 'true', '1']) {
        final hasil = ImporMenu.baca(zip([judul, baris(bebasPpn: ya)]));
        expect(hasil.sah.single.ppnExempt, isTrue, reason: '"$ya" tidak ya');
      }
      for (final tidak in ['', 'tidak', 'no', '0', 'n']) {
        final hasil = ImporMenu.baca(zip([judul, baris(bebasPpn: tidak)]));
        expect(hasil.sah.single.ppnExempt, isFalse,
            reason: '"$tidak" terbaca ya');
      }
    });
  });

  group('fotonya', () {
    test('dicocokkan dari nama berkasnya', () {
      final hasil = ImporMenu.baca(zip(
        [judul, baris(foto: 'ayam-geprek.jpg')],
        foto: {'foto/ayam-geprek.jpg': List.filled(100, 7)},
      ));
      expect(hasil.sah.single.fotoBita, isNotNull);
      expect(hasil.sah.single.fotoBita!.length, 100);
    });

    test('beda huruf besar-kecil dan foldernya tidak menggagalkan', () {
      // Merchant menulis "Ayam.JPG" di Excel dan menyimpan berkasnya
      // sebagai "ayam.jpg"; menuntut keduanya sama persis berarti
      // menolak pekerjaan yang sudah benar.
      final hasil = ImporMenu.baca(zip(
        [judul, baris(foto: 'FOTO/Ayam-Geprek.JPG')],
        foto: {'foto/ayam-geprek.jpg': List.filled(10, 1)},
      ));
      expect(hasil.sah.single.fotoBita, isNotNull);
    });

    test('foto yang tidak ketemu jadi peringatan, bukan galat', () {
      // Menu tanpa gambar tetap bisa dijual.
      final hasil = ImporMenu.baca(zip([judul, baris(foto: 'tidak-ada.jpg')]));
      expect(hasil.sah.length, 1);
      expect(hasil.sah.single.fotonyaTidakKetemu, isTrue);
    });

    test('foto yang tidak dipakai dilaporkan', () {
      // Foto yang namanya salah ketik satu huruf akan muncul di sini,
      // dan tanpa daftar ini merchant cuma melihat menunya tidak
      // bergambar tanpa tahu sebabnya.
      final hasil = ImporMenu.baca(zip(
        [judul, baris(foto: 'ayam.jpg')],
        foto: {
          'foto/ayam.jpg': [1],
          'foto/es-teh.jpg': [2],
        },
      ));
      expect(hasil.fotoTakTerpakai, ['es-teh.jpg']);
    });

    test('foto di atas 2 MB ditolak dengan ukurannya disebut', () {
      // Fotonya disimpan sebagai base64 di dalam baris produknya, jadi
      // ukurannya ikut terkirim tiap kali menu dimuat. Foto 8 MB dari
      // kamera ponsel akan membuat daftar menu 30 item berbobot ratusan
      // megabita.
      final hasil = ImporMenu.baca(zip(
        [judul, baris(foto: 'besar.jpg')],
        foto: {'foto/besar.jpg': List.filled(ImporMenu.maksFotoBita + 1, 9)},
      ));
      expect(hasil.bermasalah.single.galat.first, contains('terlalu besar'));
      expect(hasil.bermasalah.single.galat.first, contains('2 MB'));
    });

    test('berkas bukan gambar di ZIP tidak dianggap foto', () {
      final hasil = ImporMenu.baca(zip(
        [judul, baris()],
        foto: {
          'catatan.txt': [1],
          '__MACOSX/._menu.xlsx': [2]
        },
      ));
      expect(hasil.fotoTakTerpakai, isEmpty);
    });
  });

  group('bentuk ZIP yang sungguhan dibuat orang', () {
    test('Excel di dalam subfolder tetap ketemu', () {
      // Yang me-zip sebuah FOLDER di Windows mendapat ZIP berisi
      // "Menu Saya/menu.xlsx", bukan "menu.xlsx". Dipatok di akar,
      // berkas yang isinya benar ditolak sebagai "Excel tidak
      // ditemukan" — dan merchant tidak punya cara menduga bahwa
      // masalahnya cara dia menekan Compress.
      final hasil = ImporMenu.baca(
          zip([judul, baris()], namaLembar: 'Menu Saya/menu.xlsx'));
      expect(hasil.gagalTotal, isNull);
      expect(hasil.sah.length, 1);
    });

    test('CSV diterima juga', () {
      final hasil = ImporMenu.baca(
          zip(const [], csv: '${judul.join(',')}\nAyam Geprek,Makanan,25000'));
      expect(hasil.sah.single.harga, 25000);
    });

    test('koma di dalam deskripsi tidak menggeser kolom', () {
      // Deskripsi menu memuat koma lebih sering daripada tidak, dan
      // pembaca yang cuma memecah pada koma akan menggeser seluruh
      // kolom di sebelah kanannya — termasuk harga.
      final hasil = ImporMenu.baca(zip(const [],
          csv: 'nama,kategori,harga,deskripsi\n'
              'Ayam,Makanan,25000,"Ayam goreng, sambal, lalapan"'));
      expect(hasil.sah.single.harga, 25000);
      expect(hasil.sah.single.deskripsi, 'Ayam goreng, sambal, lalapan');
    });

    test('CSV bertitik koma dipakai Excel versi Indonesia', () {
      final hasil = ImporMenu.baca(
          zip(const [], csv: 'nama;kategori;harga\nAyam;Makanan;25000'));
      expect(hasil.sah.single.harga, 25000);
    });

    test('pemisah CSV dibaca dari judulnya, bukan diterima keduanya', () {
      // Diterima keduanya sekaligus, kolom `level` — yang memang
      // memisahkan grupnya dengan titik koma — akan pecah jadi
      // beberapa kolom, dan seluruh kolom di sebelah kanannya bergeser.
      final hasil = ImporMenu.baca(zip(const [],
          csv: 'nama,kategori,harga,level,foto\n'
              'Ayam,Makanan,25000,"Pedas: Ya, Tidak; Ukuran: S, L",a.jpg'));
      final b = hasil.sah.single;
      expect(b.harga, 25000);
      expect(b.levelGroups, ['Pedas', 'Ukuran']);
      expect(b.namaFoto, 'a.jpg');
    });

    test('berkas yang bukan ZIP ditolak dengan kalimat yang bisa dikerjakan',
        () {
      final hasil =
          ImporMenu.baca(Uint8List.fromList(utf8.encode('bukan zip')));
      expect(hasil.gagalTotal, contains('ZIP'));
      expect(hasil.baris, isEmpty);
    });

    test('ZIP tanpa lembar data ditolak, dan disebut apa yang kurang', () {
      final a = Archive()..addFile(ArchiveFile('foto/a.jpg', 1, [1]));
      final hasil = ImporMenu.baca(Uint8List.fromList(ZipEncoder().encode(a)));
      expect(hasil.gagalTotal, contains('.xlsx'));
    });

    test('lembar yang cuma berisi judul disebut apa adanya', () {
      final hasil = ImporMenu.baca(zip([judul]));
      expect(hasil.gagalTotal, contains('belum ada menu'));
    });
  });

  group('yang dijaga di luar pembacanya', () {
    test('fotonya tidak ditempel di baris produk', () {
      // Fotonya hidup di `product_photos`, disimpan terpisah sesudah
      // produknya ada. Salinan kedua di baris produk akan ikut terkirim
      // tiap kali barisnya berubah — persis masalah yang dulu membuat
      // foto menu hilang dari layar pelanggan.
      final s = File('lib/utils/impor_menu.dart').readAsStringSync();
      expect(s, isNot(contains('photoBase64: b.')));
      expect(s, contains('photoBase64 TIDAK diisi'));
    });

    test('menyimpan 200 menu tidak memuat ulang katalog 200 kali', () {
      final s = File('lib/providers/product_provider.dart').readAsStringSync();
      final fungsi = s.substring(s.indexOf('simpanBorongan'));
      final akhir = fungsi.indexOf('\n  /// Menandai produk habis');
      final badan = fungsi.substring(0, akhir > 0 ? akhir : fungsi.length);
      expect('await load();'.allMatches(badan).length, 1,
          reason: 'load() dipanggil di dalam loop-nya — impor 200 menu akan '
              'mengambil seluruh katalog beserta fotonya 200 kali.');
    });

    test('baris yang gagal tidak membatalkan sisanya', () {
      // Merchant yang 198 menunya berhasil lebih baik daripada merchant
      // yang harus mengulang semuanya karena dua baris bermasalah.
      final s = File('lib/providers/product_provider.dart').readAsStringSync();
      expect(s, contains('gagal.add('));
      expect(s, contains('berhasil++;'));
    });

    test('impor untuk merchant lain tidak menulis ke salinan lokal', () {
      // Salinan lokal itu milik perangkat merchantnya. Ditulis ke sini
      // juga, katalog merchant lain menumpuk di perangkat KaataGo Admin.
      final s = File('lib/providers/product_provider.dart').readAsStringSync();
      expect(s, contains('final hanyaServer = untukResto != null;'));
      expect(s, contains('if (_tanpaSalinanLokal || hanyaServer) {'));
    });

    test('tersedia di dua tempat', () {
      expect(File('lib/screens/owner_home_screen.dart').readAsStringSync(),
          contains("title: 'Impor Menu'"));
      final admin = File('lib/screens/restaurant_manage_list_screen.dart')
          .readAsStringSync();
      expect(admin, contains("value: 'impor'"));
      expect(admin, contains('restoId: resto.id,'));
    });

    test('laporannya dilihat sebelum ada yang disimpan', () {
      // Impor menulis 200 baris sekaligus. Yang langsung menyimpan
      // tanpa memperlihatkan apa yang akan disimpan membuat merchant
      // menemukan harga yang salah dari pelanggan yang sudah membayar —
      // dan 200 baris yang salah tidak bisa dibatalkan dengan satu
      // tombol.
      final s = File('lib/screens/impor_menu_screen.dart').readAsStringSync();
      final pilih = s.substring(s.indexOf('Future<void> _pilihBerkas'),
          s.indexOf('Future<void> _simpan'));
      expect(pilih, isNot(contains('simpanBorongan')));
      expect(s, contains('_Laporan(hasil: hasil)'));
      expect(s, contains('Simpan menu?'));
    });
  });
}
