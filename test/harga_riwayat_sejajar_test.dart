import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_app/models/customer_order.dart';
import 'package:pos_app/models/order_type.dart';
import 'package:pos_app/widgets/daftar_riwayat_pesanan.dart';

/// Harga di Riwayat Pesanan duduk di tengah kartunya.
///
/// Harganya ada di dalam `title`, jadi ia rata dengan BARIS JUDUL saja
/// — sementara yang terlihat orang adalah blok dua baris, judul berikut
/// subjudulnya. Hasilnya harganya tampak terlalu tinggi, tidak sejajar
/// dengan panah di sebelahnya yang memang terpusat ke seluruh kartu.
void main() {
  final pesanan = CustomerOrder(
    id: 'abcdef1234567890',
    restoId: 'r1',
    createdAt: DateTime(2026, 11, 30, 0, 35),
    total: 83250,
    paymentStatus: OrderPaymentStatus.paid,
    customerLabel: 'rujakboy134@gmail.com',
    source: OrderSource.kasir,
    orderType: OrderType.dineIn,
    tableNumber: '10',
    paymentMethod: 'Tunai',
    items: [
      CustomerOrderItem(
        productId: 'p1',
        productName: 'Kopi Susu',
        price: 22000,
        quantity: 2,
      ),
    ],
  );

  testWidgets('harganya sejajar dengan panah di sebelahnya', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: DaftarRiwayatPesanan(pesanan: [pesanan]),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    final harga = tester.getRect(find.text('Rp 83.250'));
    final panah = tester.getRect(find.byIcon(Icons.expand_more));

    // Panahnya terpusat ke seluruh kartu — itulah tengah yang benar.
    expect(harga.center.dy, closeTo(panah.center.dy, 2.0),
        reason: 'harga tidak sejajar dengan panahnya');
  });

  testWidgets('judulnya TIDAK ikut turun', (tester) async {
    // Diturunkan dengan Padding alih-alih Transform, tinggi barisnya
    // ikut bertambah dan judul di sebelah kiri turun mengejar tengah
    // yang baru — persis yang sedang diperbaiki, cuma pindah ke
    // sebelah.
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: DaftarRiwayatPesanan(pesanan: [pesanan]),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    final judul = tester.getRect(find.text('#ABCDEF12'));
    // Emailnya dipendekkan jadi bagian sebelum @ — lihat _siapa di
    // daftar_riwayat_pesanan.dart.
    final subjudul = tester.getRect(find.textContaining('rujakboy134'));

    // Judulnya tetap di atas subjudulnya, tidak bergeser ke tengah.
    expect(judul.bottom, lessThanOrEqualTo(subjudul.top + 1));
  });
}
