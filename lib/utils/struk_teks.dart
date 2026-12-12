import 'dart:convert';

import 'package:esc_pos_utils_plus/esc_pos_utils_plus.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:image/image.dart' as img;
import 'package:intl/intl.dart';

import '../models/receipt_data.dart';
import 'tax_calculator.dart';

/// Menyusun struk sebagai PERINTAH TEKS ESC/POS, bukan gambar.
///
/// ── Kenapa berubah dari gambar ke teks ───────────────────────────────
///
/// Versi pertama mengirim struk sebagai raster dari PNG yang sama dengan
/// yang tersimpan di galeri. Alasannya bagus — satu tata letak, cetakan
/// identik dengan layar — tapi hasilnya di kertas tidak terbaca enak.
///
/// Printer termal hanya bisa "panas" atau "tidak": tidak ada abu-abu.
/// Huruf 7–9 pt yang dirender jadi piksel lalu dipaksa jadi hitam-putih
/// kehilangan bagian tipis dari tiap goresnya, dan yang keluar adalah
/// angka yang pinggirannya gerigi. Sementara printernya sendiri punya
/// font bawaan yang dicetak langsung oleh perangkat kerasnya, setajam
/// yang bisa dihasilkan kepala cetaknya.
///
/// Jadi isinya sekarang teks, dan yang tetap gambar hanya yang memang
/// harus gambar: logo resto dan ikon KaataGo. Keduanya grafis, tidak ada
/// huruf kecil di dalamnya yang bisa rusak, dan dicetak satu kali di
/// kepala struk.
///
/// ── Ongkosnya, supaya tidak jadi kejutan ─────────────────────────────
///
/// Ini tata letak KEDUA, di samping tata letak PDF di
/// `receipt_image.dart`. Perubahan di satu sisi tidak otomatis ikut ke
/// sisi lain. Yang menahan keduanya tetap sejalan adalah keduanya
/// membaca [ReceiptData] yang sama: baris baru yang ditambahkan ke
/// modelnya akan terlihat kosong di sini, bukan salah — dan
/// `test/struk_teks_test.dart` menjaga setiap bidang [ReceiptData]
/// memang disebut di sini.
/// Satu baris cetak: teksnya dan bagaimana ia dicetak.
///
/// Dipisahkan dari perintah ESC/POS supaya tata letaknya bisa diperiksa
/// sebagai teks biasa. Begitu teks dan bita gambar sudah tercampur jadi
/// satu aliran bita, tidak ada lagi cara memeriksa panjang baris: data
/// raster logo terbaca sebagai ratusan karakter sampah yang tidak
/// mungkin dibedakan dari nama menu yang kepanjangan.
class BarisStruk {
  final String teks;
  final bool tengah;
  final bool tebal;

  /// Dicetak dua kali lebar, jadi lebar bacanya separuh kolom.
  /// Tinggi ganda — lebarnya tetap tunggal.
  ///
  /// Namanya tetap `besar` karena itu memang yang dimaksudkannya di
  /// struk: satu baris yang lebih tinggi dari yang lain. Yang berubah
  /// cuma lebarnya, yang dulu ikut digandakan dan memakan kertas tanpa
  /// menambah keterbacaan.
  final bool besar;

  const BarisStruk(this.teks,
      {this.tengah = false, this.tebal = false, this.besar = false});

  @override
  String toString() => teks;
}

class StrukTeks {
  StrukTeks._();

  /// Lebar kertas dalam karakter font bawaan printer.
  ///
  /// Angka ini bukan selera: 58 mm memuat 32 karakter dan 80 mm memuat
  /// 48. Salah hitung berarti kolom kanan terdorong ke baris berikutnya,
  /// dan seluruh struk berubah jadi daftar angka yang menggantung.
  static int kolom(int lebarMm) => lebarMm >= 80 ? 48 : 32;

  /// Titik cetak per baris, untuk menskalakan logo.
  static int titik(int lebarMm) => lebarMm >= 80 ? 576 : 384;

  /// Perintah lengkap satu struk, siap dikirim ke printer.
  ///
  /// Hanya perender: isinya ditentukan [baris], logonya oleh [_logoResto]
  /// dan [_barisKaataGo].
  static Future<List<int>> susun(ReceiptData data, int lebarMm) async {
    final kertas = lebarMm >= 80 ? PaperSize.mm80 : PaperSize.mm58;
    final g = Generator(kertas, await CapabilityProfile.load());
    final b = <int>[...g.reset()];

    final logo = await _logoResto(data, lebarMm);
    if (logo != null) {
      b.addAll(g.image(logo, align: PosAlign.center));
      b.addAll(g.feed(1));
    }

    for (final baris in baris(data, lebarMm)) {
      if (baris.teks == _penandaKaataGo) {
        final strip = await _barisKaataGo(lebarMm);
        if (strip != null) {
          b.addAll(g.image(strip, align: PosAlign.center));
        } else {
          // Ikonnya gagal dibaca. Kalimatnya tetap tercetak sebagai
          // teks biasa — struk tanpa logo masih struk yang sah,
          // struk tanpa penyebutan KaataGo tidak.
          b.addAll(g.text(baris.teks,
              styles: const PosStyles(align: PosAlign.center)));
        }
        continue;
      }
      if (baris.teks.isEmpty) {
        b.addAll(g.feed(1));
        continue;
      }
      b.addAll(g.text(baris.teks,
          styles: PosStyles(
            align: baris.tengah ? PosAlign.center : PosAlign.left,
            bold: baris.tebal,
            // Tinggi ganda, lebar TUNGGAL.
            //
            // Dulu keduanya ganda, dan nama restoran memakan ruang yang
            // tidak sebanding dengan gunanya: lebarnya cuma 16 karakter
            // di kertas 58 mm, jadi "Kaata Teman Jajan" pecah jadi dua
            // baris setinggi dua baris masing-masing — empat baris
            // kertas hanya untuk nama warung, di tiap struk.
            //
            // Lebar tunggal memuatnya 32 karakter, jadi satu baris, dan
            // tingginya yang tetap ganda membuatnya masih terbaca
            // sebagai kepala struk — bukan sekadar baris pertama.
            height: baris.besar ? PosTextSize.size2 : PosTextSize.size1,
            width: PosTextSize.size1,
          )));
    }

    b.addAll(penutup(g));
    return b;
  }

  /// Umpan secukupnya, lalu perintah potong.
  ///
  /// ── Kenapa tidak memakai `g.cut()` ───────────────────────────────
  ///
  /// `Generator.cut()` DIAM-DIAM menyisipkan lima baris kosong sebelum
  /// perintah potongnya. Ditambah `feed(2)` yang dulu ada di sini, tiap
  /// struk berakhir dengan tujuh baris kosong — sekitar 24 mm kertas,
  /// tiap transaksi. Di warung yang mencetak 200 struk sehari itu
  /// hampir lima meter kertas sebulan yang tidak memuat apa pun.
  ///
  /// Umpannya tidak bisa nol: baris terakhir struk berhenti tepat di
  /// kepala cetak, dan bilah sobek berada beberapa milimeter di
  /// atasnya. Tanpa umpan, "Terima kasih sudah memesan!" masih di dalam
  /// printer saat kertasnya disobek — dan yang menyobek memotong tepat
  /// di tengah barisnya.
  ///
  /// Satu baris, sama dengan jarak antara "PEMBAYARAN BERHASIL" dan
  /// "Terima kasih sudah memesan!" di atasnya — itu yang diminta
  /// sesudah melihat empat baris tercetak di kertas sungguhan.
  ///
  /// Yang harus diakui: satu baris ≈ 3 mm, dan jarak kepala cetak ke
  /// bilah sobek pada kebanyakan printer termal lebih jauh dari itu.
  /// Jadi di printer tanpa pemotong otomatis, baris terakhir bisa
  /// berhenti persis di bibir bilahnya dan ikut tersobek. Printer
  /// berpemotong otomatis tidak kena: `GS V 0` di bawah ini memajukan
  /// kertasnya sendiri sampai pisau sebelum memotong.
  static List<int> penutup(Generator g) => [
        ...g.feed(umpanPenutup),
        // GS V 0 — potong penuh. Printer tanpa pemotong mengabaikannya
        // tanpa berbuat apa-apa, jadi aman dikirim ke keduanya.
        0x1d, 0x56, 0x30,
      ];

  /// Baris kosong di ujung struk. Lihat [penutup].
  static const umpanPenutup = 1;

  /// Penanda tempat ikon KaataGo disisipkan di antara baris teks.
  /// Penanda baris "Powered by [logo] KaataGo".
  ///
  /// Diganti satu gambar sempit saat dirender. Tetap disebut sebagai
  /// baris supaya [baris] tetap murni — penjaga yang membaca tata
  /// letaknya sebagai teks masih bisa melihat kalimat ini ada.
  static const _penandaKaataGo = 'Powered by KaataGo';

  /// Seluruh isi struk sebagai baris teks, sudah rata dan terbungkus.
  ///
  /// Tidak menyentuh printer dan tidak memuat aset, jadi bisa diperiksa
  /// apa adanya — dan satu-satunya hal yang bisa salah di sini adalah
  /// panjang baris, karena printer TIDAK membungkus sendiri: kelebihan
  /// karakter dibuang, bukan dipindahkan ke baris berikutnya.
  static List<BarisStruk> baris(ReceiptData data, int lebarMm) {
    final k = kolom(lebarMm);
    final uang = NumberFormat.decimalPattern('id_ID');
    final out = <BarisStruk>[];

    // ── Kepala: nama resto, ikon KaataGo, alamat ─────────────────────
    for (final b in _bungkus(_ascii(data.restoName), k)) {
      out.add(BarisStruk(b, tengah: true, tebal: true, besar: true));
    }
    out.add(const BarisStruk(_penandaKaataGo));

    final alamat = data.restoAddress?.trim();
    if (alamat != null && alamat.isNotEmpty) {
      for (final b in _bungkus(_ascii(alamat), k)) {
        out.add(BarisStruk(b, tengah: true));
      }
    }
    final telepon = data.restoPhone?.trim();
    if (telepon != null && telepon.isNotEmpty) {
      out.add(BarisStruk(_ascii(telepon), tengah: true));
    }

    // ── Keterangan pesanan ───────────────────────────────────────────
    out.add(BarisStruk('-' * k));
    for (final (label, nilai) in data.headerRows) {
      out.add(BarisStruk(_kiriKanan(_ascii(label), _ascii(nilai), k)));
    }

    // ── Isi pesanan ──────────────────────────────────────────────────
    out.add(BarisStruk('-' * k));
    for (final item in data.lines) {
      final harga = uang.format(item.subtotal);
      // Nama panjang dibungkus di kolom kiri; harganya tetap menempel di
      // baris pertama, karena itu baris yang dibaca orang saat
      // mencocokkan daftar dengan apa yang dia pesan.
      final nama = _bungkus(_ascii(item.name), k - harga.length - 1);
      out.add(BarisStruk(_kiriKanan(nama.first, harga, k)));
      for (final sisa in nama.skip(1)) {
        out.add(BarisStruk('  $sisa'));
      }

      final catatan = item.note?.trim();
      final rincian = '${item.quantity} x ${uang.format(item.unitPrice)}'
          '${catatan != null && catatan.isNotEmpty ? ' - ${_ascii(catatan)}' : ''}';
      for (final b in _bungkus(rincian, k - 2)) {
        out.add(BarisStruk('  $b'));
      }
    }

    // ── Hitungan ─────────────────────────────────────────────────────
    out.add(BarisStruk('-' * k));
    out.add(BarisStruk(_kiriKanan('Subtotal', uang.format(data.subtotal), k)));
    if ((data.discountAmount ?? 0) > 0) {
      out.add(BarisStruk(_kiriKanan(_ascii(data.discountLabel),
          '-${uang.format(data.discountAmount!)}', k)));
    }
    if ((data.serviceAmount ?? 0) > 0) {
      out.add(BarisStruk(_kiriKanan(
          _ascii(data.serviceLabel), uang.format(data.serviceAmount!), k)));
    }
    if ((data.ppnAmount ?? 0) > 0) {
      out.add(BarisStruk(
          _kiriKanan(_ascii(data.ppnLabel), uang.format(data.ppnAmount!), k)));
    }
    if ((data.appFeeAmount ?? 0) > 0) {
      out.add(BarisStruk(_kiriKanan(_ascii(TarifLayananAplikasi.label),
          uang.format(data.appFeeAmount!), k)));
    }
    // Pembulatan DI BAWAH pungutan, tepat sebelum TOTAL.
    //
    // Urutannya bukan selera: ia dihitung dari jumlah semua baris di
    // atasnya, jadi dicetak di tengah daftar ia terbaca seolah ikut
    // dikenai PPN. Angkanya sudah bertanda minus, jadi tidak ada tanda
    // yang perlu ditambahkan di sini — dan tidak boleh, karena "-
    // -100" adalah hal yang pernah tercetak di struk aplikasi lain.
    if ((data.roundingAmount ?? 0) != 0) {
      out.add(BarisStruk(_kiriKanan(
          ReceiptData.labelPembulatan, uang.format(data.roundingAmount!), k)));
    }
    out.add(BarisStruk('${data.itemCount} item'));

    out.add(BarisStruk('=' * k));
    out.add(BarisStruk(_kiriKanan('TOTAL', 'Rp ${uang.format(data.total)}', k),
        tebal: true));
    out.add(BarisStruk('=' * k));

    if (data.cashReceived != null) {
      out.add(BarisStruk(
          _kiriKanan('Uang Bayar', uang.format(data.cashReceived!), k)));
      out.add(
          BarisStruk(_kiriKanan('Kembalian', uang.format(data.changeDue!), k)));
    }

    // ── Penutup ──────────────────────────────────────────────────────
    if (data.footerRows.isNotEmpty) {
      out.add(BarisStruk('-' * k));
      for (final (label, nilai) in data.footerRows) {
        out.add(BarisStruk(_kiriKanan(_ascii(label), _ascii(nilai), k)));
      }
    }

    if (data.paid) {
      out.add(const BarisStruk(''));
      out.add(const BarisStruk('** PEMBAYARAN BERHASIL **',
          tengah: true, tebal: true));
    }

    final catatanPajak = data.inclusiveNote?.trim();
    if (catatanPajak != null && catatanPajak.isNotEmpty) {
      out.add(const BarisStruk(''));
      for (final b in _bungkus(_ascii(catatanPajak), k)) {
        out.add(BarisStruk(b, tengah: true));
      }
    }

    out.add(const BarisStruk(''));
    out.add(const BarisStruk('Terima kasih sudah memesan!', tengah: true));
    return out;
  }

  // ── Penata baris ───────────────────────────────────────────────────

  /// Label di kiri, nilai menempel di kanan, diisi spasi di antaranya.
  ///
  /// Kalau keduanya tidak muat satu baris, labelnya yang dipotong —
  /// bukan nilainya. Label yang terpotong masih bisa diduga dari
  /// konteks; angka yang terpotong adalah angka yang salah.
  static String _kiriKanan(String kiri, String kanan, int kolom) {
    if (kanan.isEmpty) {
      return kiri.length <= kolom ? kiri : kiri.substring(0, kolom);
    }
    final ruang = kolom - kanan.length - 1;
    if (ruang < 1) return kanan.padLeft(kolom);
    final label = kiri.length > ruang ? kiri.substring(0, ruang) : kiri;
    return label + ' ' * (kolom - label.length - kanan.length) + kanan;
  }

  /// Memotong teks per kata supaya tiap baris tidak melebihi [lebar].
  ///
  /// Printer tidak membungkus sendiri: kelebihannya dibuang, tidak
  /// dipindahkan ke baris berikutnya. Jadi nama menu panjang yang
  /// dikirim apa adanya hilang separuh, dan tidak ada galat apa pun.
  static List<String> bungkus(String teks, int lebar) => _bungkus(teks, lebar);

  static String ascii(String teks) => _ascii(teks);

  static List<String> _bungkus(String teks, int lebar) {
    if (lebar < 4) return [teks];
    final hasil = <String>[];
    var baris = '';
    for (final kata in teks.split(RegExp(r'\s+'))) {
      if (kata.isEmpty) continue;
      if (baris.isEmpty) {
        baris = kata;
      } else if (baris.length + 1 + kata.length <= lebar) {
        baris = '$baris $kata';
      } else {
        hasil.add(baris);
        baris = kata;
      }
      // Satu kata yang sendirinya lebih panjang dari kertas.
      while (baris.length > lebar) {
        hasil.add(baris.substring(0, lebar));
        baris = baris.substring(lebar);
      }
    }
    if (baris.isNotEmpty) hasil.add(baris);
    return hasil.isEmpty ? [''] : hasil;
  }

  /// Menurunkan teks ke ASCII yang pasti ada di font bawaan printer.
  ///
  /// Font printer termal memakai tabel kode lama. Karakter di luar ASCII
  /// tidak dicetak sebagai dirinya: ia keluar sebagai huruf lain dari
  /// tabel itu. Jadi "Teh Manis · 2 gelas" bisa tercetak sebagai "Teh
  /// Manis ú 2 gelas", dan yang membacanya mengira datanya rusak.
  static String _ascii(String teks) {
    const ganti = {
      '·': '-',
      '•': '-',
      '–': '-',
      '—': '-',
      '−': '-',
      '‘': "'",
      '’': "'",
      '“': '"',
      '”': '"',
      '…': '...',
      ' ': ' ',
      '×': 'x',
      '₹': 'Rp',
      '°': 'o',
    };
    final sb = StringBuffer();
    // Dibaca per rune, bukan per code unit: emoji di nama menu memakai
    // dua code unit, dan dipecah di tengah ia jadi dua '?' sekaligus
    // merusak hitungan panjang baris yang dipakai untuk meratakan harga.
    for (final rune in teks.runes) {
      final ch = String.fromCharCode(rune);
      final diganti = ganti[ch];
      if (diganti != null) {
        sb.write(diganti);
      } else if (rune >= 32 && rune < 127) {
        sb.write(ch);
      } else {
        sb.write('?');
      }
    }
    return sb.toString();
  }

  // ── Dua gambar yang tetap gambar ───────────────────────────────────

  /// Sisi logo resto di kertas, dalam milimeter.
  ///
  /// Dulu sepertiga lebar kertas, yang di kertas 58 mm jatuh jadi 16 mm —
  /// seukuran dua baris teks, dan di struk yang sudah tercetak logonya
  /// lebih mirip noda daripada lambang.
  ///
  /// Disebut dalam milimeter, bukan sebagai pecahan lebar kertas, supaya
  /// logonya sebesar itu juga di kertas 80 mm. Pecahan lebar membuat satu
  /// merchant yang ganti printer melihat logonya ikut berubah ukuran
  /// tanpa dia mengubah apa pun.
  static const logoMm = 25;

  /// Logo resto, [logoMm] milimeter dan di tengah.
  ///
  /// Dikembalikan null kalau restonya tidak punya logo atau logonya
  /// tidak terbaca — struk tanpa logo masih struk yang sah, sementara
  /// struk yang gagal dicetak gara-gara satu gambar rusak tidak.
  static Future<img.Image?> _logoResto(ReceiptData data, int lebarMm) async {
    final b64 = data.restoLogoBase64;
    if (b64 == null || b64.isEmpty) return null;
    try {
      // 8 titik per milimeter, dan tidak boleh melebihi lebar cetaknya:
      // raster yang lebih lebar dari kertasnya tidak dilipat printer,
      // sisi kanannya dibuang.
      final lebar = (logoMm * 8).clamp(8, titik(lebarMm));
      return _siapCetak(img.decodeImage(base64Decode(b64)), lebar);
    } catch (_) {
      return null;
    }
  }

  /// Satu baris: "Powered by", logo kecil, "KaataGo".
  ///
  /// ── Kenapa baris ini gambar, sementara sisanya teks ───────────────
  ///
  /// ESC/POS tidak bisa menaruh raster dan teks di baris yang sama:
  /// perintah gambar selalu memakai barisnya sendiri. Jadi logo di
  /// tengah kalimat cuma mungkin kalau seluruh kalimatnya ikut jadi
  /// gambar.
  ///
  /// Yang membuatnya tetap tajam: strip ini digambar PAS selebar
  /// cetaknya dan tidak pernah diperkecil. Keburukan struk-sebagai-
  /// gambar dulu datang dari penskalaan — 693 piksel diperas jadi 384,
  /// dan huruf setipis satu piksel hilang separuh. Di sini satu piksel
  /// gambar sama dengan satu titik printer.
  ///
  /// Tingginya 24, sama dengan tinggi huruf font A printer (12×24
  /// titik), supaya barisnya tidak terlihat lebih besar atau lebih
  /// kecil daripada baris di atas dan di bawahnya.
  static Future<img.Image?> _barisKaataGo(int lebarMm) async {
    try {
      final data = await rootBundle.load('assets/icon/kaata_icon.png');
      final ikonAsli = img.decodeImage(data.buffer.asUint8List());
      if (ikonAsli == null) return null;

      final font = img.arial24;
      const sisiIkon = 24;
      const jarak = 6;
      const kiri = 'Powered by';
      const kanan = 'KaataGo';

      final lebarKiri = _lebarTeks(kiri, font);
      final lebarKanan = _lebarTeks(kanan, font);
      final total = lebarKiri + jarak + sisiIkon + jarak + lebarKanan;

      // Tingginya diukur, bukan dipatok 24.
      //
      // "Powered by" punya huruf y, dan ekornya turun di bawah garis
      // dasar. Kanvas setinggi kotak ikon memotong ekor itu — hurufnya
      // tetap terbaca, jadi tidak ada yang terlihat rusak, cuma
      // terpenggal rapi di satu garis lurus di seluruh barisnya.
      final tinggiTeks = _tinggiTeks('$kiri$kanan', font);
      final tinggi = tinggiTeks > sisiIkon ? tinggiTeks : sisiIkon;

      final kanvas =
          img.Image(width: titik(lebarMm), height: tinggi, numChannels: 3)
            ..clear(img.ColorRgb8(255, 255, 255));

      var x = ((kanvas.width - total) / 2).round();
      if (x < 0) x = 0;
      final yTeks = ((tinggi - tinggiTeks) / 2).round();
      final yIkon = ((tinggi - sisiIkon) / 2).round();

      img.drawString(kanvas, kiri,
          font: font, x: x, y: yTeks, color: img.ColorRgb8(0, 0, 0));
      x += lebarKiri + jarak;

      final ikon = img.copyResize(ikonAsli,
          width: sisiIkon,
          height: sisiIkon,
          interpolation: img.Interpolation.average);
      img.compositeImage(kanvas, ikon, dstX: x, dstY: yIkon);
      x += sisiIkon + jarak;

      img.drawString(kanvas, kanan,
          font: font, x: x, y: yTeks, color: img.ColorRgb8(0, 0, 0));

      final hitamPutih = img.grayscale(kanvas);
      img.contrast(hitamPutih, contrast: 140);
      return hitamPutih;
    } catch (_) {
      return null;
    }
  }

  /// Lebar sebuah teks dalam font bitmap, dalam piksel.
  ///
  /// Dihitung sendiri karena `drawString` hanya bisa memusatkan teks
  /// pada SELURUH kanvas. Yang dibutuhkan di sini memusatkan tiga
  /// potong sekaligus — teks, logo, teks — sebagai satu kelompok.
  /// Tinggi sebuah teks dalam font bitmap, ekor huruf ikut terhitung.
  static int _tinggiTeks(String teks, img.BitmapFont font) {
    var h = 0;
    for (final c in teks.codeUnits) {
      final ch = font.characters[c];
      if (ch == null) continue;
      final bawah = ch.height + ch.yOffset;
      if (bawah > h) h = bawah;
    }
    return h;
  }

  static int _lebarTeks(String teks, img.BitmapFont font) {
    var w = 0;
    for (final c in teks.codeUnits) {
      final ch = font.characters[c];
      if (ch != null) w += ch.xAdvance;
    }
    return w;
  }

  /// Menskalakan dan menegaskan gambar supaya layak dicetak termal.
  static img.Image? _siapCetak(img.Image? asli, int lebar) {
    if (asli == null) return null;
    // Lebar kelipatan 8: perintah raster ESC/POS mengirim delapan titik
    // per bita, dan sisa yang tidak genap digeser printer sehingga
    // gambarnya tercetak miring menurun.
    final target = (lebar ~/ 8) * 8;
    final diubah = asli.width == target
        ? asli
        : img.copyResize(asli,
            width: target, interpolation: img.Interpolation.average);
    final hitamPutih = img.grayscale(diubah);
    img.contrast(hitamPutih, contrast: 140);
    return hitamPutih;
  }
}
