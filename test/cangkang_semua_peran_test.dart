import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Cangkang menu dipakai Owner, Admin, dan Kasir.
///
/// Peran yang tertinggal akan punya dua perilaku untuk satu aplikasi:
/// sidebar di satu akun, daftar kartu polos di akun sebelahnya — dan
/// yang memakai keduanya mengira salah satunya rusak.
/// Teks kode tanpa pengaruh perapian baris.
String rapat(String s) => s.replaceAll(RegExp(r'\s+'), ' ');

void main() {
  final akar = File('lib/screens/root_screen.dart').readAsStringSync();

  test('owner, admin, dan kasir dibungkus cangkang', () {
    expect(rapat(akar), contains('_ when auth.isOwner => CangkangMenu('));
    for (final peran in ['isAdmin', 'isKasir']) {
      expect(rapat(akar), contains('_ when auth.$peran => _cangkang('), reason: peran);
    }
  });

  test('finance, HR, dan dapur tetap bentuk lama', () {
    // Ketiganya membuka sedikit menu dan jarang berpindah di tengah
    // pekerjaan — cangkang menambah satu lapisan untuk perpindahan yang
    // memang tidak terjadi.
    expect(rapat(akar), contains('_ when auth.isFinance => const FinanceHomeScreen()'));
    expect(rapat(akar), contains('_ when auth.isHr => const HrHomeScreen()'));
    expect(rapat(akar), contains('_ when auth.isChef => const ChefHomeScreen()'));
  });

  test('pelanggan dan dapur sengaja di luar', () {
    // Pelanggan: tampilannya memang dibiarkan seperti semula.
    // Dapur: layarnya satu antrean penuh yang dibaca dari seberang
    // ruangan, dan tidak ada menu kedua untuk dituju.
    expect(rapat(akar), contains('_ when auth.isChef => const ChefHomeScreen()'));
    expect(rapat(akar), contains('if (auth.isLoggedIn) return const CustomerHomeScreen()'));
  });

  test('tiap hub mendaftarkan kartunya ke cangkang', () {
    // Tanpa ini sidebarnya kosong: cangkang membaca kartu dari
    // berandanya, bukan dari daftar kedua yang ditulis terpisah.
    for (final peran in ['owner', 'admin', 'kasir']) {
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
    for (final peran in ['owner', 'admin', 'kasir']) {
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
