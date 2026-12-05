import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pos_app/utils/struk_dapur.dart';
import 'package:pos_app/utils/struk_teks.dart';

/// Tiket dapur: apa yang harus dimasak, dan tidak satu angka rupiah pun.
///
/// ── Kenapa ini bukan struk ───────────────────────────────────────────
///
/// Sebelumnya dapur dikirimi struk. Juru masak membaca dokumen yang
/// sebagian besar isinya angka uang, dan satu-satunya kalimat yang dia
/// butuhkan — "Level Pedas: Pedas · Topping: Keju · tanpa bawang" —
/// dicetak dengan ukuran yang sama dengan baris PPN.
///
/// Di tengah jam sibuk yang terbaca cuma nama menunya. Catatannya
/// terlewat, dan yang menanggungnya pelanggan yang menerima ayam geprek
/// pedas padahal minta tidak pedas.
void main() {
  List<String> teks({String? catatan, int jumlah = 1}) => StrukDapur.baris(
        nomor: '#012',
        referensi: '#A1B2C3D4',
        tipe: 'Dine In',
        namaPelanggan: 'Budi',
        waktu: DateTime(2026, 12, 5, 19, 7),
        item: [
          BarisDapur(nama: 'Ayam Geprek', jumlah: jumlah, catatan: catatan),
        ],
        lebarMm: 58,
      ).map((b) => b.teks).toList();

  group('tidak ada uang di kertas dapur', () {
    test('tidak ada angka rupiah, pajak, atau kembalian', () {
      final semua = teks(catatan: 'Level Pedas: Pedas').join('\n');
      for (final dilarang in [
        'Rp',
        'PPN',
        'Subtotal',
        'TOTAL',
        'Biaya Layanan',
        'Kembali',
        'Tunai',
        'QRIS',
      ]) {
        expect(semua, isNot(contains(dilarang)),
            reason: 'Tiket dapur memuat "$dilarang". Tidak satu pun dari '
                'itu mengubah apa yang dikerjakan dapur, dan semuanya '
                'memakan baris.');
      }
    });

    test('tidak ada logo maupun penanda KaataGo', () {
      // Jalur raster tidak dipakai sama sekali di sini: tiket dapur
      // dicetak puluhan kali sehari, dan gambar membuat tiap cetakan
      // menunggu beberapa detik.
      final sumber = File('lib/utils/struk_dapur.dart').readAsStringSync();
      expect(sumber, isNot(contains('g.image(')));
      expect(sumber, isNot(contains('Powered by')));
    });
  });

  group('yang harus dimasak terbaca', () {
    test('jumlahnya di depan nama', () {
      // Yang dibaca pertama adalah "2x", dan mata yang menyapu daftar
      // menemukannya tanpa menyeberangi kertas.
      expect(teks(jumlah: 2), contains('2x Ayam Geprek'));
    });

    test('nama menu tinggi ganda', () {
      final garis = StrukDapur.baris(
        nomor: '#012',
        referensi: '#A1B2C3D4',
        tipe: 'Dine In',
        waktu: DateTime(2026, 12, 5, 19, 7),
        item: const [BarisDapur(nama: 'Ayam Geprek', jumlah: 1)],
        lebarMm: 58,
      );
      final menu = garis.where((b) => b.teks.contains('Ayam Geprek'));
      expect(menu, isNotEmpty);
      for (final b in menu) {
        expect(b.besar, isTrue,
            reason: 'Nama menu harus terbaca dari jarak satu meter, di '
                'dapur yang terangnya tidak diatur siapa pun.');
      }
    });

    test('level, topping, dan catatan dipecah per baris', () {
      // Tiga keterangan yang berderet dalam satu baris panjang terbaca
      // sebagai satu kalimat, dan yang di tengah hilang.
      final t = teks(
          catatan: 'Level Pedas: Pedas · Topping: Keju, Telur · tanpa bawang');
      expect(t, contains('  > Level Pedas: Pedas'));
      expect(t, contains('  > Topping: Keju, Telur'));
      expect(t, contains('  > tanpa bawang'));
    });

    test('catatannya ditandai, jadi tidak terbaca sebagai menu kedua', () {
      final t = teks(catatan: 'tanpa bawang');
      final catatan = t.firstWhere((b) => b.contains('tanpa bawang'));
      expect(catatan.trimLeft(), startsWith('>'));
      expect(catatan, startsWith('  '),
          reason: 'Catatan yang rata kiri sejajar dengan nama menu.');
    });

    test('tanpa catatan tidak meninggalkan baris bertanda kosong', () {
      final t = teks();
      expect(t.where((b) => b.trim() == '>'), isEmpty);
    });
  });

  group('tiketnya bisa diantarkan ke orangnya', () {
    test('nomor pesanan dicetak besar', () {
      final garis = StrukDapur.baris(
        nomor: '#012',
        referensi: '#A1B2C3D4',
        tipe: 'Dine In',
        waktu: DateTime(2026, 12, 5, 19, 7),
        item: const [BarisDapur(nama: 'Mie', jumlah: 1)],
        lebarMm: 58,
      );
      final nomor = garis.firstWhere((b) => b.teks == '#012');
      expect(nomor.besar, isTrue);
      expect(nomor.tengah, isTrue);
    });

    test('tanpa nomor, referensinya yang dipakai', () {
      // Tiket tanpa penanda apa pun adalah makanan yang tidak bisa
      // diantarkan ke siapa pun — kegagalan yang baru terlihat sesudah
      // masakannya matang.
      final t = StrukDapur.baris(
        nomor: null,
        referensi: '#A1B2C3D4',
        tipe: 'Take Away',
        waktu: DateTime(2026, 12, 5, 19, 7),
        item: const [BarisDapur(nama: 'Mie', jumlah: 1)],
        lebarMm: 58,
      ).map((b) => b.teks);
      expect(t, contains('#A1B2C3D4'));
    });

    test('tipe, jam, dan nama pelanggan ikut', () {
      final t = teks();
      expect(t, contains('Dine In - 19:07'));
      expect(t, contains('Budi'));
    });

    test('jumlah porsi dirangkum di bawah', () {
      // Juru masak yang menghitung sendiri barisnya akan salah pada
      // tiket yang catatannya panjang.
      final t = StrukDapur.baris(
        nomor: '#012',
        referensi: '#A',
        tipe: 'Dine In',
        waktu: DateTime(2026, 12, 5, 19, 7),
        item: const [
          BarisDapur(nama: 'Mie', jumlah: 2),
          BarisDapur(nama: 'Es Teh', jumlah: 3),
        ],
        lebarMm: 58,
      ).map((b) => b.teks);
      expect(t, contains('Total 5 porsi - 2 menu'));
    });
  });

  group('kolomnya tidak melebihi kertas', () {
    for (final lebar in [58, 80]) {
      test('$lebar mm', () {
        final garis = StrukDapur.baris(
          nomor: '#012',
          referensi: '#A1B2C3D4',
          tipe: 'Dine In',
          namaPelanggan: 'Pelanggan Dengan Nama Yang Panjang Sekali Sekali',
          waktu: DateTime(2026, 12, 5, 19, 7),
          item: const [
            BarisDapur(
                nama: 'Nasi Goreng Spesial Kampung Telur Mata Sapi Pedas',
                jumlah: 12,
                catatan: 'Level Pedas: Pedas Banget Sekali · Topping: Keju, '
                    'Telur, Sosis, Kornet · jangan pakai bawang goreng sama '
                    'sekali ya mas'),
          ],
          lebarMm: lebar,
        );
        final k = lebar >= 80 ? 48 : 32;
        for (final b in garis) {
          expect(b.teks.length, lessThanOrEqualTo(k),
              reason: 'Baris "${b.teks}" (${b.teks.length}) lebih panjang '
                  'dari $k kolom — kelebihannya dibuang printer tanpa '
                  'galat.');
        }
      });
    }

    test('lebarnya tunggal, sama dengan struk', () {
      final sumber = File('lib/utils/struk_dapur.dart').readAsStringSync();
      expect(sumber, contains('width: PosTextSize.size1,'));
      expect(sumber, isNot(contains('width: baris.besar ?')));
    });
  });

  group('dua tombol di layar pembayaran berhasil', () {
    final layar = File('lib/screens/receipt_screen.dart').readAsStringSync();

    test('tombolnya terpisah', () {
      // Yang mencetak keduanya sekaligus membuang satu lembar kertas
      // per pesanan yang tidak dimasak siapa pun — minuman kemasan,
      // rokok, pesanan yang sudah disiapkan.
      expect(layar, contains("label: const Text('Struk')"));
      expect(layar, contains("label: const Text('Dapur')"));
      expect(layar, contains('onPressed: _printing ? null : _print'));
      expect(layar,
          contains('onPressed: _printingDapur ? null : _printDapur'));
    });

    test('tiket dapurnya dibangun dari transaksi, bukan dari ReceiptData', () {
      // ReceiptData sudah dibentuk untuk pertanyaan "berapa yang
      // dibayar". Membangun tiket dapur dari situ berarti ikut membawa
      // pajak, biaya layanan, dan kembalian ke kertas yang tidak
      // memerlukannya.
      final fungsi = layar.substring(layar.indexOf('Future<void> _printDapur'),
          layar.indexOf('Widget build(BuildContext context)'));
      expect(fungsi, contains('widget.transaction'));
      expect(fungsi, isNot(contains('_data')));
      expect(fungsi, contains('catatan: i.notes'));
    });

    test('keduanya punya penandanya sendiri saat sedang mencetak', () {
      // Satu bendera untuk dua tombol membuat tombol yang tidak ditekan
      // ikut mati, dan kasir menyangka cetakan keduanya gagal.
      expect(layar, contains('bool _printing = false;'));
      expect(layar, contains('bool _printingDapur = false;'));
    });
  });

  group('tidak ada huruf yang tidak dipunyai printernya', () {
    /// Bug yang membuat grup ini ada.
    ///
    /// Pemisah di "Dine In · 10:13" keluar di kertas sebagai
    /// "Dine In À 10:13". Codepage printer termal tidak punya titik
    /// tengah, dan bita yang sama di sana berarti À.
    ///
    /// Sebabnya bukan `StrukTeks.ascii` — ia memang memetakan `·` jadi
    /// `-`. Sebabnya pemisah itu ditulis sebagai teks TETAP di kode,
    /// di luar potongan yang di-ascii-kan. Yang dilipat cuma yang
    /// datang dari data; yang ditulis sendiri dilewati.
    void semuaAscii(List<BarisStruk> garis) {
      for (final b in garis) {
        for (final r in b.teks.runes) {
          expect(r, lessThan(127),
              reason: 'Baris "${b.teks}" memuat '
                  '"${String.fromCharCode(r)}" (U+${r.toRadixString(16)}), '
                  'yang tidak ada di codepage printer termal — di kertas '
                  'ia keluar sebagai huruf lain.');
        }
      }
    }

    test('baris tetapnya bersih', () {
      semuaAscii(StrukDapur.baris(
        nomor: '#012',
        referensi: '#A1',
        tipe: 'Dine In',
        namaPelanggan: 'Budi',
        waktu: DateTime(2026, 12, 5, 19, 7),
        item: const [BarisDapur(nama: 'Mie', jumlah: 1)],
        lebarMm: 58,
      ));
    });

    test('data yang kotor ikut dibersihkan', () {
      // Nama menu dan catatan sering dibawa dari tempelan — tanda
      // kutip miring, en dash, dan titik tengah ikut masuk tanpa
      // disengaja siapa pun.
      semuaAscii(StrukDapur.baris(
        nomor: null,
        referensi: '#A1',
        tipe: 'Take Away',
        namaPelanggan: 'Budi “Si Bos”',
        waktu: DateTime(2026, 12, 5, 19, 7),
        item: const [
          BarisDapur(
              nama: 'Kopi Susu — Gula Aren',
              jumlah: 2,
              catatan: 'Level Es: Normal · jangan terlalu manis… ya'),
        ],
        lebarMm: 80,
      ));
    });

    test('semua baris lewat satu pintu', () {
      // Dilipat di satu pintu, tidak ada lagi tempat yang bisa lupa.
      // `out.add` yang dipanggil langsung adalah tempat bug ini lahir.
      final s = File('lib/utils/struk_dapur.dart').readAsStringSync();
      final fungsi = s.substring(s.indexOf('static List<BarisStruk> baris({'),
          s.indexOf('/// Perintah lengkap satu tiket dapur'));
      // Satu-satunya out.add yang dibolehkan: baris kosong, yang tidak
      // punya huruf untuk dirusak.
      final langsung = RegExp(r'out\.add\(').allMatches(fungsi).length;
      expect(langsung, 1,
          reason: 'Ada $langsung pemanggilan out.add langsung di baris() — '
              'pakai _tambah(), yang melipat teksnya ke ASCII.');
      expect(fungsi, contains("out.add(const BarisStruk(''))"));
    });
  });
}
