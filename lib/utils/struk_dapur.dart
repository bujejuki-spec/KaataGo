import 'package:esc_pos_utils_plus/esc_pos_utils_plus.dart';

import 'struk_teks.dart';

/// Satu baris pesanan untuk dapur.
class BarisDapur {
  final String nama;
  final int jumlah;

  /// Level, topping, dan catatan bebas — sudah dirangkum jadi satu
  /// kalimat oleh `CartItem.noteSummary`, sama dengan yang dipakai struk
  /// dan detail pesanan.
  final String? catatan;

  const BarisDapur({required this.nama, required this.jumlah, this.catatan});
}

/// Apa yang harus dimasak, dan tidak satu angka rupiah pun.
///
/// ── Kenapa ini bukan struk ──────────────────────────────────────────
///
/// Struk dan tiket dapur menjawab dua pertanyaan yang berbeda. Struk
/// menjawab "berapa yang dibayar" — harga satuan, subtotal, pajak,
/// biaya layanan, metode bayar, kembalian. Tiket dapur menjawab "apa
/// yang harus dimasak" — nama menu, jumlahnya, levelnya, toppingnya,
/// catatannya.
///
/// Sebelum berkas ini ada, dapur dikirimi struk. Yang terjadi: juru
/// masak membaca dokumen yang 60% isinya angka uang, dan satu-satunya
/// kalimat yang dia butuhkan — "Level Pedas: Pedas · Topping: Keju ·
/// tanpa bawang" — dicetak dengan ukuran yang sama dengan baris PPN.
/// Di tengah jam sibuk yang terbaca cuma nama menunya, dan catatannya
/// terlewat.
///
/// Jadi di sini:
///
///   - Tidak ada harga, subtotal, pajak, biaya layanan, metode bayar,
///     kembalian, logo, maupun alamat. Semuanya tidak mengubah apa pun
///     yang dikerjakan dapur, dan semuanya memakan baris.
///   - Jumlahnya di depan nama, bukan di kanan. Yang dibaca pertama
///     adalah "2x", dan mata yang menyapu daftar menemukannya tanpa
///     menyeberangi kertas.
///   - Nama menu TINGGI GANDA. Ini satu-satunya yang harus terbaca dari
///     jarak satu meter, di dapur yang terangnya tidak diatur siapa
///     pun.
///   - Catatannya menjorok dan diberi tanda `>`, jadi ia tidak terbaca
///     sebagai menu kedua.
///
/// ── Yang sengaja TETAP ada ──────────────────────────────────────────
///
/// Nomor pesanan, tipe (Dine In / Take Away), nama pelanggan, dan jam.
/// Tiket tanpa nomor adalah makanan yang tidak bisa diantarkan ke
/// siapa pun, dan itu kegagalan yang baru terlihat sesudah masakannya
/// matang.
class StrukDapur {
  StrukDapur._();

  /// Satu-satunya pintu menambah baris.
  ///
  /// ── Kenapa tidak `out.add` langsung ──────────────────────────────
  ///
  /// Versi pertama memanggil `StrukTeks.ascii()` pada tiap potongan
  /// yang berasal dari data — nama menu, catatan, nama pelanggan — dan
  /// MELEWATKAN yang ditulis sebagai teks tetap di kodenya sendiri.
  /// Pemisah `·` di "Dine In · 10:13" termasuk yang terlewat, dan di
  /// kertas ia keluar sebagai "Dine In À 10:13": codepage printer
  /// termal tidak punya titik tengah, dan bita yang sama di sana
  /// berarti À.
  ///
  /// Dilipat di satu pintu, tidak ada lagi tempat yang bisa lupa. Teks
  /// tetap maupun teks dari data lewat jalan yang sama.
  static void _tambah(List<BarisStruk> out, String teks,
          {bool tengah = false, bool tebal = false, bool besar = false}) =>
      out.add(BarisStruk(StrukTeks.ascii(teks),
          tengah: tengah, tebal: tebal, besar: besar));

  static List<BarisStruk> baris({
    required String? nomor,
    required String referensi,
    required String tipe,
    String? namaPelanggan,
    required DateTime waktu,
    required List<BarisDapur> item,
    required int lebarMm,
  }) {
    final k = StrukTeks.kolom(lebarMm);
    final out = <BarisStruk>[];

    _tambah(out, 'PESANAN DAPUR', tengah: true, tebal: true);
    _tambah(out, '-' * k);

    // Nomor pesanan dicetak besar: inilah yang dipanggil saat
    // makanannya siap.
    if (nomor != null && nomor.isNotEmpty) {
      _tambah(out, nomor, tengah: true, tebal: true, besar: true);
    } else {
      _tambah(out, referensi, tengah: true, tebal: true);
    }

    final jam = '${waktu.hour.toString().padLeft(2, '0')}'
        ':${waktu.minute.toString().padLeft(2, '0')}';
    _tambah(out, '$tipe - $jam', tengah: true);

    final pelanggan = namaPelanggan?.trim();
    if (pelanggan != null && pelanggan.isNotEmpty) {
      for (final b in StrukTeks.bungkus(StrukTeks.ascii(pelanggan), k)) {
        _tambah(out, b, tengah: true);
      }
    }

    _tambah(out, '=' * k);

    for (final it in item) {
      // "2x Ayam Geprek" — jumlahnya ikut tinggi ganda bersama namanya,
      // karena jumlah yang terbaca setengah ukuran namanya adalah cara
      // satu porsi jadi dua.
      final judul = '${it.jumlah}x ${StrukTeks.ascii(it.nama)}';
      for (final b in StrukTeks.bungkus(judul, k)) {
        _tambah(out, b, tebal: true, besar: true);
      }

      final catatan = it.catatan?.trim();
      if (catatan != null && catatan.isNotEmpty) {
        // Pemisah `·` dari noteSummary dipecah jadi baris sendiri.
        // Tiga keterangan yang berderet dalam satu baris panjang
        // terbaca sebagai satu kalimat, dan yang di tengah hilang.
        for (final bagian in catatan.split('·')) {
          final isi = bagian.trim();
          if (isi.isEmpty) continue;
          for (final b in StrukTeks.bungkus(
              '> ${StrukTeks.ascii(isi)}', k - 2)) {
            _tambah(out, '  $b');
          }
        }
      }
      out.add(const BarisStruk(''));
    }

    _tambah(out, '-' * k);
    final porsi = item.fold<int>(0, (a, b) => a + b.jumlah);
    _tambah(out, 'Total $porsi porsi - ${item.length} menu', tengah: true);
    return out;
  }

  /// Perintah lengkap satu tiket dapur, siap dikirim ke printer.
  ///
  /// Tidak ada logo dan tidak ada gambar sama sekali, jadi tidak perlu
  /// `async` seperti [StrukTeks.susun].
  static Future<List<int>> susun({
    required String? nomor,
    required String referensi,
    required String tipe,
    String? namaPelanggan,
    required DateTime waktu,
    required List<BarisDapur> item,
    required int lebarMm,
  }) async {
    final kertas = lebarMm >= 80 ? PaperSize.mm80 : PaperSize.mm58;
    final g = Generator(kertas, await CapabilityProfile.load());
    final b = <int>[...g.reset()];

    for (final baris in baris(
      nomor: nomor,
      referensi: referensi,
      tipe: tipe,
      namaPelanggan: namaPelanggan,
      waktu: waktu,
      item: item,
      lebarMm: lebarMm,
    )) {
      if (baris.teks.isEmpty) {
        b.addAll(g.feed(1));
        continue;
      }
      b.addAll(g.text(baris.teks,
          styles: PosStyles(
            align: baris.tengah ? PosAlign.center : PosAlign.left,
            bold: baris.tebal,
            // Lebar tunggal, sama dengan struk — rinciannya di
            // [StrukTeks.susun].
            height: baris.besar ? PosTextSize.size2 : PosTextSize.size1,
            width: PosTextSize.size1,
          )));
    }

    b.addAll(StrukTeks.penutup(g));
    return b;
  }
}
