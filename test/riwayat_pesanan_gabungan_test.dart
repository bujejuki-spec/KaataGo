import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_app/models/customer_order.dart';
import 'package:pos_app/models/order_type.dart';
import 'package:pos_app/theme.dart';
import 'package:pos_app/widgets/daftar_riwayat_pesanan.dart';

/// Riwayat Pesanan menggantikan "Pesanan Masuk" + "Riwayat Kasir".
///
/// Keduanya menjawab pertanyaan yang sama — "pesanan nomor sekian itu
/// apa isinya?" — tapi masing-masing cuma menyimpan separuh jawabannya,
/// dan yang bertanya harus menebak lebih dulu di menu mana ia mencari.
void main() {
  CustomerOrder pesanan({
    String? meja,
    String? metode,
    String pelanggan = 'budi@example.com',
    String? nama,
  }) =>
      CustomerOrder(
        id: 'abcdef1234567890',
        restoId: 'r1',
        createdAt: DateTime(2026, 5, 1, 10, 30),
        total: 47000,
        paymentStatus: OrderPaymentStatus.paid,
        customerLabel: pelanggan,
        customerName: nama,
        source: OrderSource.kasir,
        orderType: OrderType.dineIn,
        tableNumber: meja,
        paymentMethod: metode,
        items: [
          CustomerOrderItem(
            productId: 'p1',
            productName: 'Kopi Susu',
            price: 22000,
            quantity: 2,
            notes: 'Less sugar',
          ),
        ],
      );

  group('satu baris menjawab pertanyaan yang lengkap', () {
    testWidgets('menyebut isi, jumlah, meja, pelanggan, dan metode bayar',
        (tester) async {
      await tester.pumpWidget(MaterialApp(
        theme: KaataTheme.light(),
        home: Scaffold(
          body: SingleChildScrollView(
            child: DaftarRiwayatPesanan(
              pesanan: [pesanan(meja: '4', metode: 'qris')],
              onKetuk: (_) {},
            ),
          ),
        ),
      ));
      await tester.pumpAndSettle();

      // Baris ringkasnya. Emailnya dipendekkan — lihat _siapa di
      // daftar_riwayat_pesanan.dart.
      expect(find.textContaining('budi'), findsOneWidget);
      expect(find.textContaining('budi@example.com'), findsNothing);
      expect(find.textContaining('Meja 4'), findsOneWidget);
      expect(find.textContaining('QRIS'), findsOneWidget);

      // Isinya ada di dalam barisnya — satu ketukan, bukan satu layar
      // lagi.
      await tester.tap(find.textContaining('budi'));
      await tester.pumpAndSettle();

      expect(find.text('Kopi Susu'), findsOneWidget);
      expect(find.text('2×'), findsOneWidget);
      expect(find.text('Less sugar'), findsOneWidget);

      // Dan struknya bisa dicetak ulang dari sini.
      expect(find.text('Cetak ulang struk'), findsOneWidget);
    });

    testWidgets('metode lama dan baru dibaca sebagai satu', (tester) async {
      // Baris lama menyimpan label tampilan ('QRIS'), yang baru
      // menyimpan kuncinya ('qris'). Dibaca mentah, satu hari bisa
      // menampilkan dua metode berbeda untuk uang yang sama.
      expect(labelMetodeBayar(pesanan(metode: 'QRIS')), 'QRIS Dinamis');
      expect(labelMetodeBayar(pesanan(metode: 'qris')), 'QRIS Dinamis');
      expect(labelMetodeBayar(pesanan(metode: 'qris_static')), 'QRIS Statis');
      expect(labelMetodeBayar(pesanan(metode: 'Transfer')), 'Transfer');
      expect(labelMetodeBayar(pesanan(metode: 'transfer')), 'Transfer');
      expect(labelMetodeBayar(pesanan(metode: null)), 'Belum dibayar');
    });
  });

  group('menunya benar-benar digabung', () {
    test('tidak ada hub yang masih menawarkan dua menu lama', () {
      for (final peran in ['owner', 'admin', 'kasir']) {
        final isi =
            File('lib/screens/${peran}_home_screen.dart').readAsStringSync();
        expect(isi, isNot(contains("title: 'Riwayat Kasir'")), reason: peran);
        expect(isi, isNot(contains("title: 'Pesanan Masuk'")), reason: peran);
        expect(isi, contains("title: 'Riwayat Pesanan'"), reason: peran);
      }
    });

    test('daftarnya satu, dipakai bersama', () {
      // Disalin ke dua layar, keduanya akan berbeda suatu saat: satu
      // mendapat kolom meja, satunya tidak — dan yang membacanya di
      // layar yang salah menyimpulkan datanya memang tidak ada.
      expect(
          File('lib/widgets/daftar_riwayat_pesanan.dart').existsSync(), isTrue);
      final layar =
          File('lib/screens/riwayat_pesanan_screen.dart').readAsStringSync();
      expect(layar, contains('DaftarRiwayatPesanan('));
    });
  });

  group('barisnya menyebut pelanggan, bukan kasirnya', () {
    // `customerLabel` berisi email AKUN KASIR untuk pesanan kasir —
    // bukan pelanggannya. Dipakai apa adanya, baris riwayat memakan
    // separuh lebarnya untuk memberitahu siapa yang mengetik,
    // sementara nama yang diketik kasir tidak tampil sama sekali.
    testWidgets('nama pelanggan menang atas email akun', (tester) async {
      await tester.pumpWidget(MaterialApp(
        theme: KaataTheme.light(),
        home: Scaffold(
          body: SingleChildScrollView(
            child: DaftarRiwayatPesanan(
              pesanan: [pesanan(meja: '4', metode: 'cash', nama: 'Udin')],
              onKetuk: (_) {},
            ),
          ),
        ),
      ));
      await tester.pumpAndSettle();

      expect(find.textContaining('Udin'), findsOneWidget);
      expect(find.textContaining('budi'), findsNothing);
    });

    testWidgets('email tidak pernah tampil utuh', (tester) async {
      await tester.pumpWidget(MaterialApp(
        theme: KaataTheme.light(),
        home: Scaffold(
          body: SingleChildScrollView(
            child: DaftarRiwayatPesanan(
              pesanan: [pesanan(metode: 'cash')],
              onKetuk: (_) {},
            ),
          ),
        ),
      ));
      await tester.pumpAndSettle();

      expect(find.textContaining('@'), findsNothing);
    });
  });
}
