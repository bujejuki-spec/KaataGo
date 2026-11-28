import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Cangkang menu dipakai semua peran pegawai, bukan owner saja.
///
/// Peran yang tertinggal akan punya dua perilaku untuk satu aplikasi:
/// sidebar di satu akun, daftar kartu polos di akun sebelahnya — dan
/// yang memakai keduanya mengira salah satunya rusak.
void main() {
  final akar = File('lib/screens/root_screen.dart').readAsStringSync();

  test('owner, admin, kasir, finance, dan HR dibungkus cangkang', () {
    expect(akar, contains('_ when auth.isOwner => CangkangMenu('));
    for (final peran in ['isAdmin', 'isKasir', 'isFinance', 'isHr']) {
      expect(akar, contains('_ when auth.$peran => _cangkang('), reason: peran);
    }
  });

  test('pelanggan dan dapur sengaja di luar', () {
    // Pelanggan: tampilannya memang dibiarkan seperti semula.
    // Dapur: layarnya satu antrean penuh yang dibaca dari seberang
    // ruangan, dan tidak ada menu kedua untuk dituju.
    expect(akar, contains('_ when auth.isChef => const ChefHomeScreen()'));
    expect(akar, contains('if (auth.isLoggedIn) return const CustomerHomeScreen()'));
  });

  test('tiap hub mendaftarkan kartunya ke cangkang', () {
    // Tanpa ini sidebarnya kosong: cangkang membaca kartu dari
    // berandanya, bukan dari daftar kedua yang ditulis terpisah.
    for (final peran in ['owner', 'admin', 'kasir', 'finance', 'hr']) {
      final isi =
          File('lib/screens/${peran}_home_screen.dart').readAsStringSync();
      // Owner memanggilnya langsung; peran lain lewat daftarkanKartu,
      // yang menyisipkan pendaftarannya di tempat daftarnya ditulis.
      expect(
        isi.contains('pakaiKartu(kartu)') ||
            isi.contains('daftarkanKartu(context, ['),
        isTrue,
        reason: peran,
      );
    }
  });

  test('Keluar dan Support dipegang cangkang, tidak diulang di hub', () {
    for (final peran in ['owner', 'admin', 'kasir', 'finance', 'hr']) {
      final isi =
          File('lib/screens/${peran}_home_screen.dart').readAsStringSync();
      // Kartu Keluar menangkap context beranda, yang mati begitu satu
      // menu dibuka — tombolnya lalu diam saja.
      expect(isi, isNot(contains("title: 'Keluar'")), reason: peran);
      // Tombol Support mengambang menutupi isi layar; ia kini satu
      // baris di dalam sidebar.
      expect(isi, isNot(contains('floatingActionButton: const SupportFab()')),
          reason: peran);
    }
  });
}
