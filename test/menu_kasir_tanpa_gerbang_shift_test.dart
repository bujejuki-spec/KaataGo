import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Menu kasir tidak boleh digerbangi shift lagi.
///
/// ── Kenapa berkas ini ada ───────────────────────────────────────────
///
/// Beranda kasir dulu menyembunyikan Kasir/Input Pesanan, Pending
/// Payment, Status Pesanan, Riwayat dan Printer sampai ada shift
/// terbuka. Akibatnya, di merchant yang tidak memakai shift sama
/// sekali — dan saat dilaporkan, NOL shift terbuka di seluruh
/// database — kasir membuka aplikasinya dan tidak menemukan menu
/// untuk bekerja. UAM mengizinkan menunya, sidebar tidak
/// menampilkannya, dan tidak ada galat yang menjelaskan apa pun.
///
/// Lebih buruk lagi: Printer ikut tersembunyi, jadi printer tidak bisa
/// dipasangkan sebelum shift dibuka, sementara shift pertama justru
/// saat printer paling dibutuhkan.
///
/// Fiturnya sendiri tetap ada. Yang dibuang gerbangnya.
void main() {
  final layar =
      File('lib/screens/kasir_home_screen.dart').readAsStringSync();

  test('tidak ada lagi gerbang shift di daftar menunya', () {
    expect(layar, isNot(contains('_shiftSaya')),
        reason: 'Gerbang shift kembali. Kasir di merchant tanpa shift '
            'akan kehilangan seluruh menu kerjanya.');
  });

  test('menu kerjanya memang ada di layar ini', () {
    // Anti-kosong: tanpa ini, tes di atas tetap lulus di berkas yang
    // isinya sudah pindah ke tempat lain.
    for (final menu in [
      'Kasir / Input Pesanan',
      'Pending Payment',
      'Status Pesanan',
      'Riwayat Pesanan',
      'Printer',
    ]) {
      expect(layar, contains("title: '$menu'"),
          reason: '$menu tidak ada lagi di beranda kasir.');
    }
  });

  test('penanda shift mengambang masih disegarkan', () {
    // _periksaShift() dipertahankan bukan untuk menyembunyikan menu,
    // tapi karena ShiftBerjalanBanner di main.dart membaca hasilnya.
    // Dihapus bersama gerbangnya, penandanya diam-diam berhenti
    // mengabari shift yang masih terbuka.
    expect(layar, contains('ShiftBerjalan.instance.segarkan('));
    expect(layar, contains('ShiftBerjalan.instance.tandaiTutup('));
  });
}
