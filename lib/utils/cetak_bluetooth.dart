import 'dart:typed_data';

import 'package:esc_pos_utils_plus/esc_pos_utils_plus.dart';
import 'package:image/image.dart' as img;
import 'package:print_bluetooth_thermal/print_bluetooth_thermal.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Mencetak struk ke printer termal Bluetooth.
///
/// ── Kenapa gambar, bukan teks ESC/POS ────────────────────────────────
///
/// Struknya sudah punya satu tata letak yang dipakai bersama layar dan
/// berkas PNG yang tersimpan ([ReceiptData] → `receipt_image.dart`).
/// Ditulis ulang sebagai perintah teks ESC/POS, ia jadi tata letak
/// KEDUA yang harus dijaga tetap sama — dan tiap perubahan di satu sisi
/// yang lupa diikutkan ke sisi lain menghasilkan struk cetak yang
/// berbeda dari struk di layar, tanpa ada yang menyadarinya sampai
/// pelanggan membandingkan keduanya.
///
/// Dengan mengirim gambarnya, yang keluar dari printer identik dengan
/// yang dilihat di layar dan yang tersimpan di galeri. Logo, kode QR,
/// dan rinciannya ikut apa adanya.
///
/// Ongkosnya nyata: gambar jauh lebih lambat dikirim daripada teks, dan
/// lebih boros panas. Untuk struk sepanjang satu nota itu masih
/// hitungan detik, dan ketepatan isinya lebih berharga daripada selisih
/// itu.
class CetakBluetooth {
  CetakBluetooth._();

  static const _kunciMac = 'printer_bt_mac';
  static const _kunciNama = 'printer_bt_nama';
  static const _kunciLebar = 'printer_bt_lebar_mm';

  /// Printer yang dipilih merchant, kalau ada.
  static Future<({String mac, String nama, int lebarMm})?> tersimpan() async {
    try {
      final p = await SharedPreferences.getInstance();
      final mac = p.getString(_kunciMac);
      if (mac == null || mac.isEmpty) return null;
      return (
        mac: mac,
        nama: p.getString(_kunciNama) ?? mac,
        lebarMm: p.getInt(_kunciLebar) ?? 58,
      );
    } catch (_) {
      return null;
    }
  }

  static Future<void> simpan({
    required String mac,
    required String nama,
    required int lebarMm,
  }) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_kunciMac, mac);
    await p.setString(_kunciNama, nama);
    await p.setInt(_kunciLebar, lebarMm);
  }

  static Future<void> lupakan() async {
    final p = await SharedPreferences.getInstance();
    await p.remove(_kunciMac);
    await p.remove(_kunciNama);
    await p.remove(_kunciLebar);
  }

  /// Memastikan tersambung ke [mac], menyambungkan kalau belum.
  ///
  /// Sambungan yang sudah ada dipakai ulang: menyambung ulang pada
  /// printer yang sudah tersambung membuatnya diam beberapa detik, dan
  /// kasir yang menekan Cetak dua kali mengira cetakannya gagal.
  static Future<bool> pastikanTersambung(String mac) async {
    try {
      if (await PrintBluetoothThermal.connectionStatus) return true;
      return await PrintBluetoothThermal.connect(macPrinterAddress: mac);
    } catch (_) {
      return false;
    }
  }

  /// Mengirim [png] ke printer yang tersimpan.
  ///
  /// Mengembalikan null kalau berhasil, atau kalimat alasannya kalau
  /// tidak — dikembalikan, bukan dilempar, supaya pemanggilnya bisa
  /// memilih jatuh kembali ke dialog cetak Android alih-alih
  /// menggagalkan seluruh alur pembayaran.
  static Future<String?> cetakPng(Uint8List png) async {
    final printer = await tersimpan();
    if (printer == null) return 'Belum ada printer yang dipilih.';

    if (!await PrintBluetoothThermal.bluetoothEnabled) {
      return 'Bluetooth sedang mati.';
    }
    if (!await pastikanTersambung(printer.mac)) {
      return 'Tidak bisa menyambung ke ${printer.nama}.';
    }

    try {
      await PrintBluetoothThermal.writeBytes(
          await _rasterDari(png, printer.lebarMm));
      return null;
    } catch (e) {
      return 'Gagal mengirim ke printer: $e';
    }
  }

  /// Mencetak struk uji pendek.
  ///
  /// Teks, bukan gambar — tujuannya membuktikan sambungannya hidup dan
  /// lebar kertasnya benar, dan itu justru paling jelas terlihat dari
  /// garis pembatas yang memenuhi kertas. Kalau garisnya terpotong atau
  /// berhenti di tengah, lebar kertasnya salah pilih.
  static Future<String?> cetakUji() async {
    final printer = await tersimpan();
    if (printer == null) return 'Belum ada printer yang dipilih.';
    if (!await PrintBluetoothThermal.bluetoothEnabled) {
      return 'Bluetooth sedang mati.';
    }
    if (!await pastikanTersambung(printer.mac)) {
      return 'Tidak bisa menyambung ke ${printer.nama}.';
    }

    try {
      final kertas =
          printer.lebarMm >= 80 ? PaperSize.mm80 : PaperSize.mm58;
      final g = Generator(kertas, await CapabilityProfile.load());
      final lebarKolom = kertas == PaperSize.mm80 ? 48 : 32;

      await PrintBluetoothThermal.writeBytes([
        ...g.text('KaataGo',
            styles: const PosStyles(
                align: PosAlign.center,
                height: PosTextSize.size2,
                width: PosTextSize.size2)),
        ...g.text('Struk Uji',
            styles: const PosStyles(align: PosAlign.center)),
        ...g.text('-' * lebarKolom),
        ...g.text(printer.nama),
        ...g.text('Kertas ${printer.lebarMm} mm'),
        ...g.text('-' * lebarKolom),
        ...g.text('Kalau garis di atas memenuhi kertas,'),
        ...g.text('lebar kertasnya sudah benar.'),
        ...g.feed(2),
        ...g.cut(),
      ]);
      return null;
    } catch (e) {
      return 'Gagal mengirim ke printer: $e';
    }
  }

  /// Mengubah PNG struk jadi perintah raster ESC/POS.
  static Future<List<int>> _rasterDari(Uint8List png, int lebarMm) async {
    final kertas = lebarMm >= 80 ? PaperSize.mm80 : PaperSize.mm58;
    final generator = Generator(kertas, await CapabilityProfile.load());

    final asli = img.decodeImage(png);
    if (asli == null) throw StateError('Gambar struk tidak terbaca.');

    // Lebarnya disamakan dengan titik cetak printernya.
    //
    // Dikirim apa adanya, gambar selebar 1200 piksel dipotong printer
    // di titik ke-384 — dan yang tercetak cuma sepertiga kiri struknya,
    // tanpa satu pun galat. Yang melihatnya mengira printernya rusak.
    final titik = kertas == PaperSize.mm80 ? 576 : 384;
    final diubah = asli.width == titik
        ? asli
        : img.copyResize(asli,
            width: titik, interpolation: img.Interpolation.average);

    // Hitam-putih tegas, bukan abu-abu.
    //
    // Printer termal hanya bisa "panas" atau "tidak" — tidak ada nilai
    // di antaranya. Abu-abu yang tidak diubah jadi bintik-bintik acak
    // yang membuat teks kecil tidak terbaca.
    final hitamPutih = img.grayscale(diubah);
    img.contrast(hitamPutih, contrast: 140);

    return [
      ...generator.image(hitamPutih),
      // Memberi kertas sebelum dipotong: baris terakhir struk berhenti
      // tepat di kepala cetak, dan tanpa umpan ini ia tersembunyi di
      // dalam printer sampai cetakan berikutnya mendorongnya keluar.
      ...generator.feed(2),
      ...generator.cut(),
    ];
  }
}
