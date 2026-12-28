import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pos_app/utils/nomor_pesanan_pendek.dart';

/// Dua hal kecil yang keduanya berakhir di percakapan antara pelanggan
/// dan kasir.
void main() {
  group('nomor meja', () {
    final layar =
        File('lib/screens/customer_cart_screen.dart').readAsStringSync();

    test('terkunci hanya kalau datang dari QR', () {
      expect(layar, contains('sesiMeja.enteredViaQr && sesiMeja.tableNumber'),
          reason: 'Syaratnya dulu cuma "nomornya sudah ada", jadi yang '
              'mengetik sendiri menemukan isiannya mati di pesanan '
              'kedua — lengkap dengan keterangan bahwa ia memindai QR '
              'yang tidak pernah ia pindai.');
    });

    test('nomor yang diketik ulang menggantikan yang lama', () {
      expect(layar, contains('session.enteredViaQr ? session.tableNumber'));
      expect(layar, contains('tableNumber != session.tableNumber'),
          reason: 'Tanpa ini, satu kesalahan ketik di pesanan pertama ikut '
              'ke semua pesanan berikutnya sampai sesinya berakhir.');
    });
  });

  group('nomor pesanan pendek', () {
    test('selalu delapan aksara, sama dengan sisi server', () {
      expect(nomorPesananPendek('afeada7f-1234-5678'), 'AFEADA7F');
      expect(panjangNomorPendek, 8);
    });

    test('id yang lebih pendek tidak membuatnya jatuh', () {
      expect(nomorPesananPendek('ab'), 'AB');
      expect(nomorPesananPendek(''), '');
    });

    test('tidak ada lagi yang memotong sendiri', () {
      // Layar "bayar di kasir" dulu menampilkan DELAPAN aksara sambil
      // menyuruh menyebutkannya ke kasir — yang layarnya menampilkan
      // enam. Dua orang berhadapan, membaca pesanan yang sama dengan
      // dua nomor berbeda.
      for (final p in const [
        'lib/screens/customer_cash_pending_screen.dart',
        'lib/screens/customer_qris_statis_screen.dart',
        'lib/screens/customer_qris_screen.dart',
        'lib/screens/customer_order_status_screen.dart',
        'lib/widgets/kitchen_checklist_dialog.dart',
        'lib/services/order_notifier.dart',
        'lib/utils/qris_image.dart',
      ]) {
        final t = File(p).readAsStringSync();
        expect(t, contains('nomorPesananPendek'), reason: p);
        expect(t.contains('substring(0, 8).toUpperCase()'), isFalse,
            reason: '$p masih memotong sendiri.');
        expect(t.contains('substring(0, 6).toUpperCase()'), isFalse,
            reason: '$p masih memotong sendiri.');
      }
    });
  });
}
