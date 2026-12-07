import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Kolom ID Akun Xendit di Info Merchant disembunyikan sementara.
///
/// Yang dijaga di sini bukan tersembunyinya — itu keputusan yang bisa
/// berubah kapan saja — melainkan satu hal yang ikut berubah bersamanya
/// dan mudah terlupakan saat kolomnya ditampilkan lagi.
void main() {
  final layar =
      File('lib/screens/restaurant_create_screen.dart').readAsStringSync();

  test('kolomnya digantung sakelar, bukan dihapus', () {
    // Dihapus, ia harus ditulis ulang dari nol saat Xendit dipakai lagi
    // — padahal ia sudah benar, lengkap dengan keterangan kenapa
    // tempatnya di sini dan bukan di Pengaturan Pembayaran.
    expect(layar, contains('bool get _kolomXenditTampil'));
    expect(layar, contains("labelText: 'ID Akun Xendit (opsional)'"));
    expect(layar, contains('if (_kolomXenditTampil) ...['));
  });

  test('menyimpan dimatikan selama kolomnya tersembunyi', () {
    // Ini inti tesnya.
    //
    // `_saveGatewayAccount` membaca kolom kosong sebagai perintah
    // MENGHAPUS sub-akun QRIS merchant. Nilainya diisi
    // `_loadGatewayAccount`, yang menelan kegagalannya supaya sisa
    // formulirnya tetap terbuka. Jadi satu gangguan jaringan
    // meninggalkan kolom kosong — dan kalau penyimpanannya tetap
    // berjalan, menekan Simpan untuk mengganti nomor telepon akan
    // menghapus sub-akun itu.
    //
    // Dengan kolomnya terlihat, setidaknya ada orang yang menyadari ia
    // kosong. Tersembunyi, tidak ada seorang pun.
    final simpan = layar.substring(
      layar.indexOf('Future<void> _saveGatewayAccount'),
    );
    final badan = simpan.substring(0, simpan.indexOf('\n  }'));
    expect(badan, contains('if (!_kolomXenditTampil) return;'));

    // Penjaganya harus mendahului penghapusannya, bukan menyusul.
    expect(
      badan.indexOf('if (!_kolomXenditTampil) return;'),
      lessThan(badan.indexOf('.delete()')),
    );
  });

  test('penjaga ini benar-benar membaca berkasnya', () {
    expect(layar.length, greaterThan(1000));
    expect(layar, contains('_gatewayAccountCtrl'));
  });
}
