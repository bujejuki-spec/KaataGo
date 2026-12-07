import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pos_app/utils/table_qr_image.dart';

/// Ukuran kartu QR yang bisa diatur sendiri.
///
/// Yang dijaga di sini bukan tampilannya, tapi tiga hal yang kalau
/// rusak baru ketahuan setelah berlembar-lembar telanjur dicetak:
/// kartu lama tetap keluar sama, isinya tidak pernah melewati tepi
/// kertas, dan ukuran ngawur tidak sampai jadi PDF.
void main() {
  group('ukuran kartu QR', () {
    test('bawaannya tepat seperti sebelum isian ini ada', () {
      // Skala 1 berarti tidak ada satu pun angka di dalam kartunya yang
      // berubah. Kalau ini bergeser, semua kartu yang sudah dicetak
      // merchant tidak lagi sama dengan yang baru.
      expect(UkuranKartu.bawaan.skala, closeTo(1.0, 1e-9));
      expect(UkuranKartu.bawaan.lebarPt, closeTo(384, 0.001));
      expect(UkuranKartu.bawaan.tinggiPt, closeTo(512, 0.001));
    });

    test('sentimeter jadi titik PDF, bukan piksel', () {
      // 1 inci = 72 titik = 2,54 cm.
      expect(const UkuranKartu(2.54, 2.54).lebarPt, closeTo(72, 0.001));
    });

    test('isinya tidak pernah melewati tepi kertas', () {
      // Sisi tersempit yang menentukan skalanya. Kalau yang dipakai
      // lebarnya saja, kartu lebar-pendek (10x5) akan menggambar isi
      // setinggi 512*0,74 titik di kertas setinggi 142 titik.
      for (final u in const [
        UkuranKartu(10, 5),
        UkuranKartu(5, 30),
        UkuranKartu(30, 7),
        UkuranKartu(21, 15),
      ]) {
        expect(384 * u.skala, lessThanOrEqualTo(u.lebarPt + 0.001),
            reason: 'melebar di ${u.label}');
        expect(512 * u.skala, lessThanOrEqualTo(u.tinggiPt + 0.001),
            reason: 'meninggi di ${u.label}');
      }
    });

    test('kartu lebih tinggi tidak membuat QR-nya lebih besar', () {
      // Tinggi tambahan diserap kartu putih di tengah. QR yang ikut
      // melebar akan keluar dari lebar kertasnya.
      // Keduanya sudah selebar-lebarnya pada 10 cm: lebarnyalah yang
      // membatasi, bukan tingginya.
      const sempit = UkuranKartu(10, 14);
      const jangkung = UkuranKartu(10, 25);
      expect(jangkung.sisiQrCm, closeTo(sempit.sisiQrCm, 0.01));
    });

    test('ukuran di luar batas ditolak, bukan dibulatkan diam-diam', () {
      expect(const UkuranKartu(10, 15).sah, isTrue);
      expect(const UkuranKartu(0, 0).sah, isFalse);
      expect(const UkuranKartu(4, 15).sah, isFalse);
      expect(const UkuranKartu(10, 40).sah, isFalse);
      expect(const UkuranKartu(-10, -15).sah, isFalse);
    });

    test('QR yang mepet diberi tahu sebelum dicetak', () {
      expect(const UkuranKartu(5, 5).qrMepet, isTrue);
      expect(const UkuranKartu(10, 15).qrMepet, isFalse);
    });

    test('labelnya tanpa nol yang tidak berarti', () {
      expect(const UkuranKartu(10, 15).label, '10 × 15 cm');
      expect(UkuranKartu.teks(13.5), '13.5');
      expect(UkuranKartu.teks(7), '7');
    });

    test('kartu tanpa ukuran tetap sah dibuat', () {
      // Layar pembayaran QRIS membuat kartunya tanpa menyebut ukuran.
      const card = TableQrCard(restoName: 'M', table: '7', payload: 'x');
      expect(card.ukuran, UkuranKartu.bawaan);
    });

    test('ukurannya terbawa ke kartunya', () {
      const card = TableQrCard(
        restoName: 'M',
        table: '7',
        payload: 'x',
        ukuran: UkuranKartu(10, 15),
      );
      expect(card.ukuran.label, '10 × 15 cm');
    });
  });

  group('penjaga di kode', () {
    test('PDF-nya memakai ukuran kartunya, bukan angka tetap', () {
      final src = File('lib/utils/table_qr_image.dart').readAsStringSync();
      expect(src, contains('PdfPageFormat(ukuran.lebarPt, ukuran.tinggiPt'));
      // Ukuran tidak sah tidak boleh lolos sampai ke PdfPageFormat:
      // halaman 0x0 titik gagal dirasterkan, dan galatnya muncul
      // sebagai "gagal menyimpan" tanpa menyebut sebabnya.
      expect(src, contains('card.ukuran.sah ? card.ukuran : UkuranKartu.bawaan'));
    });

    test('layarnya mematikan tombol saat ukurannya belum sah', () {
      final src =
          File('lib/screens/table_qr_generator_screen.dart').readAsStringSync();
      expect(src, contains("_ukuranProblem == null ? _tables : const <String>[]"));
      // Koma harus diterima: papan ketik angka memberi koma.
      expect(src, contains("replaceAll(',', '.')"));
    });
  });
}
