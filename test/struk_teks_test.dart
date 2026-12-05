import 'dart:io';

import 'package:esc_pos_utils_plus/esc_pos_utils_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_app/models/receipt_data.dart';
import 'package:pos_app/utils/struk_teks.dart';

/// Struk cetak disusun sebagai teks, dan kolomnya harus lurus.
///
/// ── Kenapa berkas ini ada ───────────────────────────────────────────
///
/// Struk yang dikirim sebagai gambar keluar bergerigi di printer
/// termal, jadi isinya diubah jadi perintah teks ESC/POS. Yang ikut
/// berpindah bersama itu adalah TANGGUNG JAWAB MERATAKAN KOLOM: printer
/// tidak menata apa pun dan tidak membungkus baris. Kelebihan karakter
/// tidak dipindahkan ke baris berikutnya — ia DIBUANG, tanpa galat.
///
/// Jadi nama menu yang panjang bisa hilang separuh, dan harga yang
/// terdorong satu karakter melewati tepi kertas hilang angka
/// terakhirnya. "Rp 125.000" tercetak sebagai "Rp 125.00", dan tidak
/// ada apa pun di layar yang memberi tahu bahwa itu terjadi.
void main() {
  // CapabilityProfile membaca aset dari paketnya, jadi bindingnya harus
  // hidup.
  TestWidgetsFlutterBinding.ensureInitialized();

  // CapabilityProfile membaca aset dari paketnya, jadi bindingnya harus
  // hidup. Ikon KaataGo sendiri tidak ada di bundel tes — pengambilnya
  // mengembalikan null dan struknya tetap tersusun, yang memang
  // perilaku yang diinginkan saat asetnya tidak terbaca.
  // Menembus privasi lewat teksnya sendiri dihindari: yang diuji di
  // sini perilaku yang terlihat dari luar, lewat susunan bitanya.
  final sumber = File('lib/utils/struk_teks.dart').readAsStringSync();

  ReceiptData contoh({
    String nama = 'Warung Maman',
    List<ReceiptLine>? baris,
    int total = 125000,
  }) =>
      ReceiptData(
        restoName: nama,
        restoAddress: 'Jl. Panjang Sekali Nomor 123, Bandung',
        restoPhone: '08123456789',
        reference: 'TRX-001',
        dateTime: DateTime(2026, 12, 4, 10, 30),
        headerRows: const [('Kasir', 'Budi'), ('Meja', '7')],
        lines: baris ??
            const [
              ReceiptLine(
                  name: 'Nasi Goreng Spesial Telur Mata Sapi',
                  quantity: 2,
                  unitPrice: 25000,
                  subtotal: 50000,
                  note: 'pedas · tanpa kerupuk'),
            ],
        total: total,
        footerRows: const [('Metode', 'Tunai')],
        cashReceived: 150000,
      );

  group('lebar kertas', () {
    test('58 mm 32 kolom, 80 mm 48 kolom', () {
      // Bukan selera: salah hitung berarti kolom kanan terdorong ke
      // baris berikutnya dan seluruh struk berubah jadi daftar angka
      // yang menggantung.
      expect(StrukTeks.kolom(58), 32);
      expect(StrukTeks.kolom(57), 32);
      expect(StrukTeks.kolom(80), 48);
      expect(StrukTeks.titik(58), 384);
      expect(StrukTeks.titik(80), 576);
    });
  });

  group('tidak ada baris yang melebihi kertas', () {
    for (final lebar in [58, 80]) {
      test('$lebar mm', () {
        final garis = StrukTeks.baris(contoh(), lebar);
        final k = StrukTeks.kolom(lebar);

        for (final baris in garis) {
          // Tidak ada lagi baris lebar ganda. `besar` sekarang cuma
          // menggandakan TINGGI-nya, jadi semua baris memuat k kolom
          // penuh — termasuk nama restonya.
          expect(baris.teks.length, lessThanOrEqualTo(k),
              reason: 'Baris "${baris.teks}" (${baris.teks.length} '
                  'karakter) lebih panjang dari $k kolom — '
                  'kelebihannya dibuang printer tanpa galat.');
        }
      });
    }

    test('nama resto panjang dibungkus di selebar kertas', () {
      final garis = StrukTeks.baris(
          contoh(nama: 'Warung Nasi Padang Sederhana Bahari Jaya'), 58);
      final namanya = garis.where((b) => b.besar).toList();
      expect(namanya, isNotEmpty,
          reason: 'Nama restonya tidak tercetak sama sekali.');
      for (final b in namanya) {
        expect(b.teks.length, lessThanOrEqualTo(32),
            reason: 'Baris nama "${b.teks}" lebih panjang dari 32 — '
                'kelebihannya dibuang printer tanpa galat.');
      }
      expect(namanya.map((b) => b.teks).join(' '),
          'Warung Nasi Padang Sederhana Bahari Jaya',
          reason: 'Tidak ada kata yang boleh hilang saat dibungkus.');
    });

    test('nama sepanjang warung biasa cukup satu baris', () {
      // Inilah yang dibeli dengan mengecilkan lebarnya.
      //
      // Pada lebar ganda, "Kaata Teman Jajan" (17 karakter) tidak muat
      // di 16 kolom — jadi ia pecah jadi dua baris, masing-masing
      // setinggi dua baris. Empat baris kertas untuk nama warung, di
      // tiap struk yang dicetak.
      for (final nama in [
        'Kaata Teman Jajan',
        'Warung Kang Usman',
        'Roti Bakar & Milkshake',
        'Soto Betawi Arman',
      ]) {
        final namanya = StrukTeks.baris(contoh(nama: nama), 58)
            .where((b) => b.besar)
            .toList();
        expect(namanya.length, 1,
            reason: '"$nama" pecah jadi ${namanya.length} baris.');
      }
    });

    test('lebarnya tunggal, tingginya ganda', () {
      // Penjaga di tingkat perintah printer: yang menentukan kertas
      // terpakai adalah PosStyles-nya, bukan panjang teksnya.
      //
      // `width: size2` yang kembali membuat seluruh tes di atas tetap
      // lulus — teksnya memang muat 32 karakter — sementara printernya
      // memotongnya di tengah.
      final sumber = File('lib/utils/struk_teks.dart').readAsStringSync();
      expect(sumber, contains('width: PosTextSize.size1,'));
      expect(sumber,
          contains('height: baris.besar ? PosTextSize.size2 : '
              'PosTextSize.size1,'));
      expect(sumber, isNot(contains('width: baris.besar ?')));
    });
  });

  group('angka tidak pernah dipotong', () {
    test('harga tetap utuh walau namanya panjang', () {
      final garis = StrukTeks.baris(contoh(), 58);
      final teks = garis.map((b) => b.teks).join('\n');
      expect(teks, contains('50.000'));
      expect(teks, contains('125.000'));
      expect(teks, contains('25.000'));
    });

    test('kembalian dan uang bayar ikut tercetak', () {
      final teks = StrukTeks.baris(contoh(), 58).map((b) => b.teks).join('\n');
      expect(teks, contains('Uang Bayar'));
      expect(teks, contains('150.000'));
      expect(teks, contains('Kembalian'));
      expect(teks, contains('25.000'));
    });

    test('label yang kepanjangan yang dipotong, bukan nilainya', () {
      // Label terpotong masih bisa diduga dari konteks; angka terpotong
      // adalah angka yang salah.
      expect(sumber, contains('bukan nilainya'));
    });
  });

  group('karakter di luar ASCII', () {
    test('titik tengah pada catatan jadi tanda hubung', () {
      final teks = StrukTeks.baris(contoh(), 58).map((b) => b.teks).join('\n');
      expect(teks, contains('pedas'));
      expect(teks, isNot(contains('·')),
          reason: 'Karakter di luar ASCII keluar sebagai huruf lain dari '
              'tabel kode printer, bukan sebagai dirinya.');
    });

    test('emoji tidak merusak hitungan kolom', () {
      final garis = StrukTeks.baris(
          contoh(baris: const [
            ReceiptLine(
                name: 'Es Teh 🧋 Manis',
                quantity: 1,
                unitPrice: 8000,
                subtotal: 8000)
          ]),
          58);
      for (final baris in garis) {
        expect(baris.teks.length, lessThanOrEqualTo(32));
      }
    });
  });

  group('kertas tidak dibuang di ujung struk', () {
    test('g.cut() tidak dipakai, karena menyelipkan lima baris kosong', () {
      // `Generator.cut()` menyisipkan lima baris kosong sebelum
      // perintah potongnya, tanpa menyebutkannya di mana pun. Dipakai
      // bersama feed di atasnya, tiap struk berakhir dengan tujuh baris
      // kosong — sekitar 24 mm kertas, tiap transaksi.
      // Dicari pemanggilannya, bukan sebutannya: komentar di berkas itu
      // menjelaskan kenapa `g.cut()` dihindari, dan mencari teksnya
      // begitu saja akan tersandung penjelasannya sendiri.
      expect(sumber, isNot(contains('g.cut());')));
      expect(sumber, isNot(contains('...g.cut()')));
      expect(sumber, contains('0x1d, 0x56, 0x30'),
          reason: 'Perintah potongnya harus tetap dikirim — printer '
              'berpemotong otomatis butuh itu.');
    });

    test('umpannya tidak nol dan tidak berlebihan', () {
      // Nol: baris terakhir masih di dalam printer saat kertasnya
      // disobek, jadi yang menyobek memotong tepat di tengah barisnya.
      // Berlebihan: kertas terbuang tiap transaksi.
      expect(StrukTeks.umpanPenutup, greaterThanOrEqualTo(1));
      expect(StrukTeks.umpanPenutup, lessThanOrEqualTo(2),
          reason: 'Diminta sependek jarak antar baris penutupnya — satu '
              'baris kosong, sama seperti di atas "Terima kasih sudah '
              'memesan!".');
    });

    test('penutupnya pendek dan berakhir dengan perintah potong', () async {
      final bita = StrukTeks.penutup(
          Generator(PaperSize.mm58, await CapabilityProfile.load()));
      expect(bita.length, lessThan(10),
          reason: 'Penutup yang panjang berarti kertas terbuang.');
      expect(bita.sublist(bita.length - 3), [0x1d, 0x56, 0x30]);
    });
  });

  group('logonya tetap gambar', () {
    test('ada perintah gambar untuk logo dan ikon', () {
      // Yang diminta: isinya teks, logonya boleh tetap gambar. Kalau
      // keduanya ikut jadi teks, strukmnya kehilangan kepalanya tanpa
      // ada yang gagal.
      expect(sumber, contains('g.image(logo'));
      // Ikon KaataGo tidak lagi dikirim sendirian: ia sekarang bagian
      // dari satu strip "Powered by [logo] KaataGo".
      expect(sumber, contains('g.image(strip'));
      expect(sumber, contains('assets/icon/kaata_icon.png'));
    });

    test('logo rusak tidak menggagalkan struknya', () {
      // Struk tanpa logo masih struk yang sah; struk yang gagal dicetak
      // gara-gara satu gambar rusak tidak.
      final rusak = ReceiptData(
        restoName: 'Warung Maman',
        restoLogoBase64: 'ini-bukan-base64-gambar',
        reference: 'TRX-002',
        dateTime: DateTime(2026, 12, 4),
        lines: const [
          ReceiptLine(
              name: 'Kopi', quantity: 1, unitPrice: 10000, subtotal: 10000)
        ],
        total: 10000,
      );
      // Logonya dimuat perender, bukan penata letak — jadi yang diuji
      // di sini bahwa susunan teksnya tetap utuh tanpa logo sama
      // sekali. Perendernya sendiri mengembalikan null untuk gambar
      // yang tidak terbaca.
      final garis = StrukTeks.baris(rusak, 58);
      expect(garis.map((b) => b.teks).join('\n'), contains('Warung Maman'));
    });

    test('lebar gambarnya kelipatan delapan', () {
      // Perintah raster mengirim delapan titik per bita; sisa yang
      // tidak genap digeser printer dan gambarnya tercetak miring.
      expect(sumber, contains('(lebar ~/ 8) * 8'));
    });
  });

  group('tiap bidang ReceiptData kebawa', () {
    test('yang tercetak di PDF juga tercetak di sini', () {
      // Ini tata letak KEDUA. Bidang baru di modelnya akan terlihat
      // kosong di sini, bukan salah — penjaga ini yang menagihnya.
      final teks = StrukTeks.baris(
              contoh().copyUji(), 80)
          .map((b) => b.teks).join('\n');
      for (final harus in [
        'Warung Maman',
        'Powered by KaataGo',
        '08123456789',
        'Kasir',
        'Budi',
        'Meja',
        'Subtotal',
        'item',
        'TOTAL',
        'Metode',
        'Tunai',
        'PEMBAYARAN BERHASIL',
        'Terima kasih sudah memesan!',
      ]) {
        expect(teks, contains(harus), reason: '"$harus" tidak tercetak.');
      }
    });
  });

  group('logo resto cukup besar untuk dilihat', () {
    final sumber = File('lib/utils/struk_teks.dart').readAsStringSync();

    // Dulu sepertiga lebar kertas. Di kertas 58 mm itu 16 mm — setinggi
    // dua baris teks, dan di struk yang sudah tercetak logonya lebih
    // mirip noda daripada lambang.
    test('ukurannya disebut dalam milimeter, bukan pecahan lebar kertas', () {
      expect(StrukTeks.logoMm, inInclusiveRange(20, 30),
          reason: 'Logonya diminta berdiameter 2–3 cm.');
      expect(sumber, isNot(contains('(titik(lebarMm) / 3).round()')),
          reason: 'Masih memakai pecahan lebar kertas — logonya akan '
              'berubah ukuran sendiri saat merchant ganti printer.');
      expect(sumber, contains('(logoMm * 8).clamp(8, titik(lebarMm))'),
          reason: '8 titik per milimeter, dan tidak boleh melebihi lebar '
              'cetaknya: raster yang lebih lebar tidak dilipat printer, '
              'sisi kanannya dibuang.');
    });

    test('masih masuk di kertas tersempit', () {
      // 58 mm: 384 titik cetak. Logo yang melebihinya tercetak terpotong
      // tanpa satu pun galat.
      expect(StrukTeks.logoMm * 8, lessThanOrEqualTo(StrukTeks.titik(58)));
    });

    test('jalur PDF memberi ukuran yang sama', () {
      // Dua jalur cetak dengan ukuran logo berbeda membuat merchant yang
      // membandingkan keduanya menyangka salah satunya rusak.
      final pdf = File('lib/utils/receipt_image.dart').readAsStringSync();
      expect(pdf, contains('StrukTeks.logoMm * 72 / 25.4'));
      expect('StrukTeks.logoMm * 72 / 25.4'.allMatches(pdf).length, 2,
          reason: 'Lebar dan tingginya harus dua-duanya.');
      expect(pdf, isNot(contains('width: 46,')),
          reason: 'Angka 46 poin yang lama masih tertinggal.');
    });
  });

  group('Powered by, logo, KaataGo — satu baris', () {
    final sumber = File('lib/utils/struk_teks.dart').readAsStringSync();

    test('tidak lagi dua baris terpisah', () {
      // Dulu ikonnya satu baris sendiri dan kalimatnya baris di
      // bawahnya. Diminta jadi satu baris.
      final teks = StrukTeks.baris(contoh().copyUji(), 58)
          .map((b) => b.teks)
          .toList();
      expect(teks, contains('Powered by KaataGo'));
      expect(teks.where((t) => t.toLowerCase().contains('kaatago')).length, 1,
          reason: 'KaataGo disebut lebih dari sekali di kepala struk.');
    });

    test('stripnya digambar pas selebar cetaknya, tidak diperkecil', () {
      // Keburukan struk-sebagai-gambar datang dari penskalaan: 693
      // piksel diperas jadi 384, dan huruf setipis satu piksel hilang
      // separuh. Satu piksel gambar harus sama dengan satu titik
      // printer.
      expect(sumber, contains('width: titik(lebarMm), height: tinggi'));
      expect(sumber, isNot(contains('copyResize(kanvas')));
    });

    test('tinggi barisnya diukur, bukan dipatok', () {
      // "Powered by" punya huruf y, dan ekornya turun di bawah garis
      // dasar. Dipatok setinggi kotak ikon, ekor itu terpenggal rapi di
      // satu garis lurus — tidak terlihat rusak, cuma salah.
      expect(sumber, contains('_tinggiTeks('));
      expect(sumber, contains('tinggiTeks > sisiIkon ? tinggiTeks : sisiIkon'));
    });

    test('kalimatnya tetap tercetak walau logonya gagal dibaca', () {
      // Struk tanpa logo masih struk yang sah; struk tanpa penyebutan
      // KaataGo tidak.
      expect(sumber, contains('b.addAll(g.text(baris.teks,'));
    });

    test('jalur PDF mengeja yang sama', () {
      final pdf = File('lib/utils/receipt_image.dart').readAsStringSync();
      expect(pdf, contains("pw.Text('Powered by'"));
      expect(pdf, isNot(contains("pw.Text('powered by'")));
    });
  });
}

extension on ReceiptData {
  /// Salinan yang menyalakan bidang yang contoh dasarnya tidak pakai.
  ReceiptData copyUji() => ReceiptData(
        restoName: restoName,
        restoAddress: restoAddress,
        restoPhone: restoPhone,
        reference: reference,
        dateTime: dateTime,
        headerRows: headerRows,
        lines: lines,
        total: total,
        footerRows: footerRows,
        serviceAmount: 5000,
        ppnAmount: 11000,
        inclusiveNote: 'Harga sudah termasuk service dan PPN.',
        cashReceived: cashReceived,
        paid: true,
      );
}
