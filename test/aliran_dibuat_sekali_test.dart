import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Langganan realtime dibuat SEKALI, bukan di dalam build().
///
/// `watch*()` mengembalikan stream baru tiap kali dipanggil. Dipanggil
/// dari build, tiap pembangunan ulang membuat StreamBuilder memutus
/// langganan lama dan menyambung yang baru — kembali ke cuplikan awal.
///
/// Yang terlihat: daftar kasir baru segar saat widget-nya kebetulan
/// dibangun ulang. Menutup satu pesanan meninggalkan antrean yang
/// terlihat kosong padahal masih berisi, dan baru muncul sesudah
/// pindah tab bolak-balik.
///
/// Dan tiap langganan yang dilahirkan ulang membakar kuota koneksi
/// realtime Supabase tanpa ada yang bertambah.
void main() {
  const berkas = [
    'lib/screens/chef_home_screen.dart',
    'lib/screens/employee_orders_screen.dart',
    'lib/screens/customer_order_status_screen.dart',
    'lib/screens/pending_payment_screen.dart',
  ];

  test('stream tidak dipanggil langsung di argumen StreamBuilder', () {
    final pelanggar = <String>[];

    for (final p in berkas) {
      for (final baris in File(p).readAsLinesSync()) {
        final b = baris.trim();
        if (!b.startsWith('stream:')) continue;
        // Yang dilarang: memanggil watch* tepat di argumennya. Yang
        // diizinkan: menyerahkannya ke pembantu yang menyimpannya.
        // `_aliran ??= repo.watch...` menyimpannya, jadi ia sah.
        if (b.contains('??=')) continue;
        if (RegExp(r'stream:.*\.watch[A-Z]').hasMatch(b)) {
          pelanggar.add('$p: $b');
        }
      }
    }

    expect(pelanggar, isEmpty,
        reason: 'buat stream-nya sekali, simpan, lalu pakai di build');
  });

  test('tiap layar menyimpan langganannya', () {
    for (final p in berkas) {
      final isi = File(p).readAsStringSync();
      expect(isi, contains('_aliran'),
          reason: '$p harus menyimpan stream-nya');
    }
  });

  test('langganannya dibuat ulang saat sumbernya berganti', () {
    // Disimpan tanpa kunci, berpindah resto akan terus menampilkan
    // pesanan resto sebelumnya.
    for (final p in const [
      'lib/screens/chef_home_screen.dart',
      'lib/screens/employee_orders_screen.dart',
    ]) {
      expect(File(p).readAsStringSync(), contains('_restoAliran'), reason: p);
    }
  });
}
