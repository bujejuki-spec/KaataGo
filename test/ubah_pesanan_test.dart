import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pos_app/models/customer_order.dart';
import 'package:pos_app/models/discount.dart';
import 'package:pos_app/models/order_type.dart';
import 'package:pos_app/models/product.dart';
import 'package:pos_app/utils/hitung_ulang_pesanan.dart';

/// Menghitung ulang pesanan yang boleh disunting kasir.
///
/// Pesanan yang isinya bisa berubah berhenti bisa dipercaya totalnya.
/// Menambah satu menu lalu memakai total lama berarti menerima uang yang
/// kurang; menguranginya berarti menagih yang tidak dipesan. Keduanya
/// tidak menimbulkan galat — angkanya cuma salah.
void main() {
  String isi(String p) => File(p).readAsStringSync();

  Product menu(String id, String nama, int harga,
          {bool ppnBebas = false,
          bool serviceBebas = false,
          String kategori = 'Kopi'}) =>
      Product(
        id: id,
        name: nama,
        price: harga,
        category: kategori,
        ppnExempt: ppnBebas,
        serviceExempt: serviceBebas,
      );

  CustomerOrderItem baris(String id, String nama, int harga, int qty) =>
      CustomerOrderItem(
          productId: id, productName: nama, price: harga, quantity: qty);

  final produk = {
    'p1': menu('p1', 'Kopi', 20000),
    'p2': menu('p2', 'Roti', 10000, ppnBebas: true, kategori: 'Snack'),
  };

  HitunganPesanan hitung(
    List<CustomerOrderItem> items, {
    double ppn = 10,
    double service = 5,
    OrderType jenis = OrderType.dineIn,
    int pembulatan = 0,
    List<Discount> diskon = const [],
    int voucher = 0,
  }) =>
      hitungUlangPesanan(
        items: items,
        produk: produk,
        orderType: jenis,
        ppnPercent: ppn,
        servicePercent: service,
        pembulatan: pembulatan,
        diskon: diskon,
        voucherAmount: voucher,
        now: DateTime(2026, 6, 1),
      );

  group('rincian ikut dihitung, bukan cuma total', () {
    test('dasar, service, dan PPN berubah saat isinya berubah', () {
      final satu = hitung([baris('p1', 'Kopi', 20000, 1)]);
      expect(satu.pajak.base, 20000);
      expect(satu.pajak.service, 1000); // 5% dari 20.000
      expect(satu.pajak.ppn, 2100); // 10% dari 21.000
      expect(satu.total, 23100);

      final dua = hitung([baris('p1', 'Kopi', 20000, 2)]);
      expect(dua.pajak.base, 40000);
      expect(dua.pajak.service, 2000);
      expect(dua.pajak.ppn, 4200);
      expect(dua.total, 46200);
    });

    test('pembebasan PPN per menu tetap dihormati', () {
      // Roti bebas PPN. Kalau hitung ulang mengabaikannya, tagihannya
      // naik diam-diam untuk menu yang memang tidak kena pajak.
      final h = hitung([baris('p2', 'Roti', 10000, 1)]);
      expect(h.pajak.ppn, 0);
      expect(h.pajak.service, 500);
    });

    test('take away tidak kena service', () {
      final h = hitung([baris('p1', 'Kopi', 20000, 1)],
          jenis: OrderType.takeAway);
      expect(h.pajak.service, 0);
    });

    test('menu yang sudah dihapus dari daftar tetap ditagih', () {
      // Barangnya telanjur dibuat dan disajikan. Tagihan yang menyusut
      // sendiri karena menunya dihapus dari katalog adalah kerugian yang
      // tidak pernah diputuskan siapa pun.
      final h = hitung([baris('hilang', 'Menu Lama', 15000, 1)]);
      expect(h.pajak.base, 15000);
    });

    test('voucher dikurangkan paling akhir', () {
      final h = hitung([baris('p1', 'Kopi', 20000, 1)], voucher: 5000);
      expect(h.voucher, 5000);
      expect(h.total, 23100 - 5000);
    });
  });

  group('promo ikut dihitung ulang', () {
    Discount promo({int maxQty = 0}) => Discount(
          id: 'd1',
          restoId: 'r1',
          name: 'Promo Kopi',
          basis: DiscountBasis.products,
          kind: DiscountKind.percent,
          value: 50,
          items: [DiscountItem(productId: 'p1', qty: 1, maxQty: maxQty)],
          createdAt: DateTime(2026, 1, 1),
        );

    test('potongan memotong subtotal sebelum pungutan', () {
      final h = hitung([baris('p1', 'Kopi', 20000, 1)], diskon: [promo()]);
      expect(h.diskon?.amount, 10000);
      // Service dan PPN dihitung dari 10.000, bukan dari 20.000.
      expect(h.pajak.service, 500);
      expect(h.pajak.ppn, 1050);
    });

    test('batas per nota ikut berlaku saat dihitung ulang', () {
      final h = hitung([baris('p1', 'Kopi', 20000, 3)],
          diskon: [promo(maxQty: 1)]);
      // Hanya satu unit yang kebagian: 50% dari 20.000.
      expect(h.diskon?.amount, 10000);
    });

    test('promo kategori mengenai menu di kategorinya', () {
      final d = Discount(
        id: 'd2',
        restoId: 'r1',
        name: 'Promo Snack',
        basis: DiscountBasis.products,
        kind: DiscountKind.percent,
        value: 10,
        items: const [DiscountItem(category: 'Snack', qty: 1)],
        createdAt: DateTime(2026, 1, 1),
      );
      final h = hitung([baris('p2', 'Roti', 10000, 2)], diskon: [d]);
      expect(h.diskon?.amount, 2000);
    });

    test('promo bersasaran topping dilewati, dan dikatakan', () {
      // Pilihan topping cuma tersimpan sebagai kalimat untuk dapur,
      // bukan sebagai data. Menebaknya berarti memberi atau menahan
      // potongan atas dasar yang tidak pernah diperiksa.
      final d = Discount(
        id: 'd3',
        restoId: 'r1',
        name: 'Topping Gratis',
        basis: DiscountBasis.products,
        kind: DiscountKind.percent,
        value: 100,
        items: const [
          DiscountItem(
            productId: 'p1',
            qty: 1,
            targets: [DiscountTarget.menuUtama()],
          ),
        ],
        createdAt: DateTime(2026, 1, 1),
      );
      final h = hitung([baris('p1', 'Kopi', 20000, 1)], diskon: [d]);
      expect(h.diskon, isNull);
      expect(h.promoTakTerhitung, ['Topping Gratis']);
    });
  });

  group('aturan yang dijaga di SQL', () {
    test('stok digeser sebagai selisih, bukan dilepas lalu diambil', () {
      final sql = isi('supabase/ubah_pesanan_tertunda.sql');
      expect(sql, contains('kembalikan_stok'));
      expect(sql, contains('ambil_stok'));
      // Yang dikembalikan harus lebih dulu, supaya penukaran yang
      // seimbang tidak ditolak oleh stok yang sebentar lagi longgar.
      expect(sql.indexOf('perform kembalikan_stok'),
          lessThan(sql.indexOf('perform ambil_stok')));
    });

    test('hanya kasir, admin, owner yang boleh mengubah', () {
      final sql = isi('supabase/ubah_pesanan_tertunda.sql');
      expect(sql, contains("array['owner', 'admin', 'kasir']"));
    });

    test('pesanan lunas dan pesanan kosong ditolak', () {
      final sql = isi('supabase/ubah_pesanan_tertunda.sql');
      expect(sql, contains("payment_status <> 'pending'"));
      expect(sql, contains('tidak boleh kosong'));
    });

    test('barisnya dikunci supaya dua kasir tidak saling menimpa', () {
      final sql = isi('supabase/ubah_pesanan_tertunda.sql');
      expect(sql, contains('for update'));
    });
  });
}
