import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Layar pelanggan punya jalan keluar yang terlihat.
///
/// ── Yang dilaporkan ──────────────────────────────────────────────────
///
/// Untuk keluar dari layar pelanggan, pegawai harus menarik dari ujung
/// paling luar layar sampai sidebar muncul.
///
/// ── Sebabnya ─────────────────────────────────────────────────────────
///
/// Layar ini sengaja immersive: bilah sistem disembunyikan supaya jam
/// dan notifikasi pemiliknya tidak terlihat pelanggan. Tapi bersama
/// bilah itu hilang pula tombol kembalinya, dan satu-satunya jalan
/// keluar jadi gestur yang harus ditemukan lebih dulu untuk bisa
/// dipakai.
///
/// Dijaga sebagai pembacaan berkas, bukan tes widget: layar ini
/// menuntut AuthProvider, aliran realtime, dan repositori merchant
/// sebelum satu piksel pun tergambar. Yang perlu dijaga cuma bahwa
/// jalan keluarnya tidak hilang lagi saat layarnya ditata ulang.
void main() {
  final sumber =
      File('lib/screens/customer_display_screen.dart').readAsStringSync();
  // Komentar dibuang dulu: berkas ini menjelaskan alasannya panjang
  // lebar, dan prosa yang menyebut "Icons.close" bukan tombol.
  final kode = sumber
      .split('\n')
      .where((b) => !b.trimLeft().startsWith('//'))
      .join('\n');

  test('ada tombol tutupnya', () {
    expect(kode, contains('Icons.close'),
        reason: 'tidak ada tombol tutup di layar pelanggan');
    expect(kode, contains('Tutup layar pelanggan'),
        reason: 'tombolnya tanpa tooltip — tidak terbaca pembaca layar');
  });

  test('tombolnya benar-benar keluar dari layarnya', () {
    expect(kode, contains('maybePop()'),
        reason: 'tombolnya tidak menutup apa pun');
  });

  test('layarnya masih immersive, dan dipulihkan saat ditutup', () {
    // Tombolnya menambah jalan keluar, bukan menggantikan alasan
    // layarnya penuh.
    expect(kode, contains('SystemUiMode.immersiveSticky'));
    // Tanpa ini, menutup layar pelanggan meninggalkan seluruh aplikasi
    // tanpa bilah sistem.
    expect(kode, contains('SystemUiMode.edgeToEdge'));
  });
}
