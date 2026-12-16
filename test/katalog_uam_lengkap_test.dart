import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pos_app/utils/katalog_menu.dart';

/// Katalog UAM harus menyebutkan setiap menu yang benar-benar ada.
///
/// ── Bagaimana ia membusuk ────────────────────────────────────────────
///
/// Katalognya ditulis tangan, terpisah dari menu yang sebenarnya
/// dirender. Menu baru yang lupa didaftarkan di sini tidak menimbulkan
/// galat apa pun — ia cuma tidak pernah muncul di layar UAM, dan
/// KaataGo Admin yang mencarinya menyimpulkan menu itu memang tidak
/// bisa dibatasi.
///
/// Itu sudah terjadi: Riwayat Pesanan, Total Saldo, Transfer Saldo
/// Cash, Pengeluaran, dan Pengaturan semuanya lahir tanpa pernah masuk
/// katalog — sementara Pesanan Masuk dan Riwayat Kasir tetap tinggal di
/// sini berbulan-bulan sesudah menunya digabung.
void main() {
  /// Judul kartu menu per peran, dibaca dari hub masing-masing.
  ///
  /// `(?<!sub)` penting: `subtitle: '...'` mengandung `title: '` sebagai
  /// potongan, dan tanpa itu seluruh keterangan menu ikut terbaca
  /// sebagai judul.
  Map<String, Set<String>> judulDiHub() {
    final hasil = <String, Set<String>>{};
    for (final peran in ['owner', 'admin', 'kasir', 'finance', 'hr']) {
      final isi =
          File('lib/screens/${peran}_home_screen.dart').readAsStringSync();
      for (final m in RegExp(r"(?<!sub)title: '([^']+)'").allMatches(isi)) {
        hasil.putIfAbsent(peran, () => {}).add(m.group(1)!);
      }
    }
    return hasil;
  }

  /// Judul kelompok, yang memang tidak diatur UAM.
  ///
  /// Kelompok menyembunyikan dirinya sendiri begitu seluruh isinya
  /// tersembunyi — mengaturnya terpisah berarti pintu yang tertutup di
  /// atas isi yang masih terbuka.
  const kelompok = {
    'Keuangan',
    'Penjualan',
    'Pengelolaan',
    'Report',
    'Pembukuan',
    'Pemasukan & Saldo',
  };

  /// Bukan pekerjaan, jadi tidak pantas dibatasi. Menutup jalan keluar
  /// dari akun bukan pembatasan melainkan jebakan.
  const bukanPekerjaan = {'Keluar', 'Tampilan'};

  test('tiap menu di hub ada di katalog perannya', () {
    final hub = judulDiHub();
    final kurang = <String>[];
    for (final e in hub.entries) {
      final daftar = katalogMenu[e.key] ?? const <String>[];
      for (final judul in e.value) {
        if (kelompok.contains(judul) || bukanPekerjaan.contains(judul)) {
          continue;
        }
        if (!daftar.contains(judul)) kurang.add('${e.key}: $judul');
      }
    }
    expect(kurang, isEmpty,
        reason: 'Menu ini tidak akan pernah muncul di layar UAM: $kurang');
  });

  test('tidak ada menu hantu yang sudah tidak dirender di mana pun', () {
    // Menu yang sudah dihapus tapi tetap di katalog mengundang KaataGo
    // Admin membatasi sesuatu yang tidak ada — lalu bertanya kenapa
    // pembatasannya tidak terlihat.
    final hub = judulDiHub();
    final semuaHub = {for (final s in hub.values) ...s};
    final web = File('lib/screens/web_menu.dart').readAsStringSync();
    final semuaWeb = RegExp(r"judul: '([^']+)'")
        .allMatches(web)
        .map((m) => m.group(1)!)
        .toSet();

    final hantu = <String>[];
    for (final daftar in katalogMenu.values) {
      for (final judul in daftar) {
        if (!semuaHub.contains(judul) && !semuaWeb.contains(judul)) {
          hantu.add(judul);
        }
      }
    }
    expect(hantu.toSet(), isEmpty,
        reason: 'Ada di katalog UAM, tapi menunya tidak ada lagi: '
            '${hantu.toSet()}');
  });

  test('layar UAM paket memakai gabungan katalog yang sama', () {
    // Dua daftar menu yang ditulis terpisah akan berbeda suatu saat,
    // dan yang membedakannya tidak berbunyi.
    final layar = File('lib/screens/super_admin_uam_paket_screen.dart')
        .readAsStringSync();
    expect(layar, contains('for (final daftar in katalogMenu.values)'));
  });
}
