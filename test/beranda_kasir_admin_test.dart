import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Beranda Kasir dan Admin sama dengan Owner: layar Kasir, berikut
/// sidebar.
///
/// Menunya sudah ada di sidebar, jadi satu halaman penuh kartu yang
/// mengulang sidebar cuma satu ketukan tambahan sebelum pekerjaan
/// sebenarnya.
void main() {
  test('ketiganya mendarat di layar Kasir', () {
    for (final peran in ['owner', 'kasir', 'admin']) {
      final isi =
          File('lib/screens/${peran}_home_screen.dart').readAsStringSync();
      expect(isi, contains('return const PosHomeScreen();'), reason: peran);
      expect(isi, contains('pakaiKartu(kartu)'), reason: peran);
      // Hub lamanya tidak lagi digambar — kalau masih, orangnya
      // mendapat dua beranda yang berbeda tergantung jalan masuknya.
      expect(isi, isNot(contains('HubMenuLayout(')), reason: peran);
      expect(isi, isNot(contains('HubHeader(')), reason: peran);
    }
  });

  test('tiga tombol header ikut pindah ke sidebar', () {
    // Berandanya kini layar Kasir, yang tidak punya header hub. Tanpa
    // dipindahkan, admin dua cabang kehilangan satu-satunya cara
    // berpindah merchant — dan tidak ada tempat lain mengganti tema.
    final akar = File('lib/screens/root_screen.dart').readAsStringSync();
    final cangkang =
        akar.substring(akar.indexOf('CangkangMenu _cangkang('));
    final badan = cangkang.substring(0, cangkang.indexOf('Widget? _homeForRole'));
    expect(badan, contains('RestoSwitcher(diAtasGradien: false)'));
    expect(badan, contains('ThemeToggle()'));
    // Lencana paket dulu ikut di sini. Ia dicabut: penagihannya per
    // transaksi sekarang, jadi "Basic" di kepala beranda menamai
    // sesuatu yang tidak lagi menentukan apa yang dibayar merchant.
    expect(badan, isNot(contains('LencanaPaketAktif')));
  });

  test('Finance dan HR tidak ikut — berandanya tetap daftar menu', () {
    for (final peran in ['finance', 'hr']) {
      final isi =
          File('lib/screens/${peran}_home_screen.dart').readAsStringSync();
      expect(isi, isNot(contains('return const PosHomeScreen();')),
          reason: peran);
    }
  });
}
