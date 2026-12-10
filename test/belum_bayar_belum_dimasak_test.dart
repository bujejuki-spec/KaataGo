import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Pesanan yang belum dibayar tidak boleh dikatakan sudah di dapur.
///
/// ── Yang tertulis sebelumnya ────────────────────────────────────────
///
/// Layar tunai dan layar QRIS statis sama-sama berbunyi:
///
///     Pesanan kamu sudah diteruskan ke dapur.
///
/// Itu tidak benar. Pesanan berpindah ke Diproses hanya saat
/// payment_status = 'paid' — lihat `_pesanan_lunas_langsung_disiapkan`.
/// Yang tunai dan yang baru mengunggah bukti masih 'waiting', dan
/// dapur belum menyentuhnya.
///
/// ── Kenapa ini lebih buruk daripada tidak memberi tahu ──────────────
///
/// Yang dibaca pelanggan adalah "makananku sedang dimasak". Jadi dia
/// duduk menunggu — dan tidak ada yang dimasak, karena kasir belum
/// menerima uangnya.
///
/// Kalimat itu bukan sekadar kurang: ia MENGHAPUS alasan untuk ke
/// kasir, yaitu satu-satunya hal yang harus dia lakukan supaya
/// pesanannya jadi. Yang menemukannya adalah orang yang sudah
/// menunggu dua puluh menit.
///
/// Dan kerugiannya dua arah: merchant mengira pesanannya hilang
/// sendiri, padahal pelanggannya sedang menunggu di meja.
void main() {
  /// Layar yang dilihat pelanggan SEBELUM pembayarannya dipastikan.
  const sebelumLunas = <String>[
    'lib/screens/customer_cash_pending_screen.dart',
    'lib/screens/customer_qris_statis_screen.dart',
  ];

  test('tidak ada yang mengaku sudah sampai dapur', () {
    final bohong = <String>[];

    for (final jalur in sebelumLunas) {
      final isi = File(jalur).readAsStringSync();
      // Baris komentar dibuang dulu: catatan yang MENJELASKAN
      // kesalahan lama justru harus boleh menyebut kalimatnya.
      final kode = isi
          .split('\n')
          .where((l) => !l.trimLeft().startsWith('//'))
          .join('\n');

      for (final aku in const [
        'sudah diteruskan ke dapur',
        'sedang dimasak',
        'sedang disiapkan',
      ]) {
        if (kode.contains(aku)) bohong.add('$jalur — "$aku"');
      }
    }

    expect(bohong, isEmpty,
        reason: 'layar ini dilihat SEBELUM pembayarannya dipastikan, '
            'dan pesanannya masih waiting. Mengatakan dapur sudah '
            'memegangnya membuat pelanggan duduk menunggu makanan '
            'yang tidak sedang dimasak:\n  ${bohong.join('\n  ')}');
  });

  test('keduanya menyebut bahwa dapur belum mulai', () {
    // Bukan cuma tidak berbohong — harus MENGATAKANNYA. Diam soal ini
    // meninggalkan pelanggan menebak, dan tebakan yang wajar adalah
    // "pesanan sudah masuk berarti sudah diproses".
    for (final jalur in sebelumLunas) {
      expect(File(jalur).readAsStringSync(),
          contains('Dapur belum mulai memasaknya'),
          reason: '$jalur tidak mengatakan bahwa dapur belum mulai');
    }
  });

  test('keduanya menyebut apa yang harus dilakukan', () {
    // Kabar buruk tanpa langkah berikutnya cuma membuat orang menekan
    // tombol yang sama berulang-ulang. Aturan yang sama dengan
    // pesan_galat.dart.
    for (final jalur in sebelumLunas) {
      final isi = File(jalur).readAsStringSync();
      expect(isi.contains('kasir'), isTrue,
          reason: '$jalur tidak menyebut kasir sama sekali');
    }
  });

  test('aturan servernya masih yang dirujuk kalimat itu', () {
    // Kalimatnya benar karena pemicunya begitu. Kalau suatu saat
    // pesanan belum lunas ikut masuk dapur, kalimat ini yang harus
    // berubah — dan tes ini yang mengingatkannya.
    final sql = Directory('supabase')
        .listSync()
        .whereType<File>()
        .where((f) => f.path.endsWith('.sql'))
        .map((f) => f.readAsStringSync())
        .join('\n');

    expect(sql, contains("payment_status = 'paid'"),
        reason: 'aturan "baru diproses setelah lunas" tidak ada lagi '
            'di SQL mana pun — kalimat di layar pelanggan jadi '
            'menjanjikan sesuatu yang tidak lagi dijaga server');
  });
}
