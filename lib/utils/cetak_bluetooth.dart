import 'package:esc_pos_utils_plus/esc_pos_utils_plus.dart';
import 'package:print_bluetooth_thermal/print_bluetooth_thermal.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/receipt_data.dart';
import 'struk_dapur.dart';
import 'struk_teks.dart';
import 'pesan_galat.dart';

/// Mencetak struk ke printer termal Bluetooth.
///
/// Kelas ini urusan SAMBUNGAN: menyimpan printer pilihan merchant,
/// menyambung ke sana, dan mengirim bita. Isi struknya disusun
/// [StrukTeks].
///
/// ── Kenapa teks, bukan gambar ────────────────────────────────────────
///
/// Versi pertama mengirim struk sebagai raster dari PNG yang sama dengan
/// yang tersimpan di galeri, supaya cetakannya identik dengan layar.
/// Di kertas hasilnya tidak terbaca enak: printer termal cuma bisa
/// "panas" atau "tidak", dan huruf 9 pt yang dipaksa jadi hitam-putih
/// kehilangan bagian tipis tiap goresnya — angkanya keluar bergerigi.
/// Font bawaan printer dicetak langsung oleh perangkat kerasnya, dan
/// itu setajam yang bisa dihasilkan kepala cetaknya.
///
/// Yang tetap dikirim sebagai gambar hanya logo resto dan ikon KaataGo:
/// keduanya grafis, tidak ada huruf kecil di dalamnya yang bisa rusak.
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

  /// Mencetak [data] ke printer yang tersimpan.
  ///
  /// Mengembalikan null kalau berhasil, atau kalimat alasannya kalau
  /// tidak — dikembalikan, bukan dilempar, supaya pemanggilnya bisa
  /// memilih jatuh kembali ke dialog cetak Android alih-alih
  /// menggagalkan seluruh alur pembayaran.
  static Future<String?> cetakStruk(ReceiptData data) async {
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
          await StrukTeks.susun(data, printer.lebarMm));
      return null;
    } catch (e) {
      return 'Gagal mengirim ke printer: ${pesanGalat(e)}';
    }
  }

  /// Mencetak tiket dapur ke printer yang tersimpan.
  ///
  /// Dipisah dari [cetakStruk], bukan dibuat sebagai bendera di
  /// dalamnya: isinya tidak berbagi satu baris pun, dan satu fungsi
  /// yang mencetak dua dokumen berbeda tergantung sebuah boolean adalah
  /// fungsi yang suatu hari mencetak harga ke dapur.
  static Future<String?> cetakDapur({
    required String? nomor,
    required String referensi,
    required String tipe,
    String? namaPelanggan,
    required DateTime waktu,
    required List<BarisDapur> item,
  }) async {
    final printer = await tersimpan();
    if (printer == null) return 'Belum ada printer yang dipilih.';

    if (!await PrintBluetoothThermal.bluetoothEnabled) {
      return 'Bluetooth sedang mati.';
    }
    if (!await pastikanTersambung(printer.mac)) {
      return 'Tidak bisa menyambung ke ${printer.nama}.';
    }

    try {
      await PrintBluetoothThermal.writeBytes(await StrukDapur.susun(
        nomor: nomor,
        referensi: referensi,
        tipe: tipe,
        namaPelanggan: namaPelanggan,
        waktu: waktu,
        item: item,
        lebarMm: printer.lebarMm,
      ));
      return null;
    } catch (e) {
      return 'Gagal mengirim ke printer: ${pesanGalat(e)}';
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
        ...StrukTeks.penutup(g),
      ]);
      return null;
    } catch (e) {
      return 'Gagal mengirim ke printer: ${pesanGalat(e)}';
    }
  }

}
