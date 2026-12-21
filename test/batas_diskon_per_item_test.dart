import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pos_app/models/discount.dart';

/// Dua batas baru untuk diskon per item.
///
/// `maxQty` membatasi berapa unit yang dipotong di dalam SATU nota.
/// `maxQtyTotal` membatasi berapa unit yang dipotong SELURUHNYA.
/// Keduanya bisa dipakai bersamaan, dan yang berlaku selalu yang lebih
/// sempit.
void main() {
  tabKategoriTerpisah();
  // Kopi aren 25.000, diskon 100% supaya potongannya sama dengan dasar
  // yang dipotong — jadi angka yang diperiksa langsung menjawab "berapa
  // unit yang kebagian", tanpa perlu menghitung persen di kepala.
  String isi(String p) => File(p).readAsStringSync();

  const kopi = 'kopi-aren';
  const hargaSatuan = 25000;

  Discount promo({
    int maxQty = 0,
    int maxQtyTotal = 0,
    int terpakaiQty = 0,
  }) =>
      Discount(
        id: 'd1',
        restoId: 'r1',
        name: 'Promo Kopi Aren',
        basis: DiscountBasis.products,
        kind: DiscountKind.percent,
        value: 100,
        items: [DiscountItem(productId: kopi, qty: 1, maxQty: maxQty)],
        maxQtyTotal: maxQtyTotal,
        terpakaiQty: terpakaiQty,
        createdAt: DateTime(2026, 1, 1),
      );

  /// Keranjang berisi [dipesan] kopi aren.
  AppliedDiscount? pilih(Discount d, int dipesan) => bestDiscountFor(
        discounts: [d],
        total: hargaSatuan * dipesan,
        subtotalOf: (i) {
          // Meniru provider: jatahnya memotong dasarnya per unit.
          final kena = i.maxQty > 0 && dipesan > i.maxQty ? i.maxQty : dipesan;
          return hargaSatuan * kena;
        },
        qtyOf: (i) => dipesan,
        now: DateTime(2026, 6, 1),
      );

  group('batas per nota', () {
    test('tanpa batas, semua unitnya kebagian', () {
      expect(pilih(promo(), 2)?.amount, hargaSatuan * 2);
    });

    test('batas 1: dari 2 kopi, cuma 1 yang didiskon', () {
      // Inilah kasus yang diminta: "diskon untuk 1 kopi aren, di dalam
      // pesanan ada 2, cuma 1 yang diskon".
      expect(pilih(promo(maxQty: 1), 2)?.amount, hargaSatuan);
    });

    test('batas tidak menambah apa pun saat pesanannya lebih sedikit', () {
      expect(pilih(promo(maxQty: 5), 2)?.amount, hargaSatuan * 2);
    });
  });

  group('kuota unit seumur promo', () {
    test('masih ada jatah: dipotong seperti biasa', () {
      expect(pilih(promo(maxQtyTotal: 5, terpakaiQty: 0), 2)?.amount,
          hargaSatuan * 2);
    });

    test('jatahnya habis: promonya tidak muncul sama sekali', () {
      final d = promo(maxQtyTotal: 5, terpakaiQty: 5);
      expect(d.kuotaQtyHabis, isTrue);
      expect(d.isLive(DateTime(2026, 6, 1)), isFalse);
      expect(pilih(d, 2), isNull);
    });

    test('sisa jatah 1 memotong 1, meski pesanannya 3', () {
      // Tanpa penyempitan ini, nota terakhir sebuah promo memotong
      // lebih banyak daripada jatah yang tersisa — `isLive` hanya
      // menolak yang jatahnya HABIS, dan jatah yang tinggal satu belum
      // habis.
      expect(pilih(promo(maxQtyTotal: 5, terpakaiQty: 4), 3)?.amount,
          hargaSatuan);
    });

    test('yang berlaku selalu batas yang lebih sempit', () {
      // Kasus ketiga yang diminta: kuota total 5, tapi satu nota paling
      // banyak 2. Pesan 5 di satu nota → yang 3 harga normal.
      expect(pilih(promo(maxQty: 2, maxQtyTotal: 5), 5)?.amount,
          hargaSatuan * 2);

      // Dan saat sisanya tinggal 1, batas per nota 2 pun menyusut.
      expect(pilih(promo(maxQty: 2, maxQtyTotal: 5, terpakaiQty: 4), 5)?.amount,
          hargaSatuan);
    });
  });

  group('diskon per kategori', _kategori);

  test('kategori dan menunya sendiri tidak boleh berdampingan', () {
    // Seluruh aturan sebuah promo harus terpenuhi — itulah cara paket
    // dinyatakan. Jadi "Kopi Aren" yang dipilih sendiri DITAMBAH
    // kategori "Kopi" menghasilkan promo yang menuntut keduanya, dan
    // menu Kopi lain tidak kebagian potongan sama sekali — kebalikan
    // persis dari yang dimaksud orang yang memilih kategorinya.
    //
    // Penjaganya ada di layar, di dua arah sekaligus: memilih kategori
    // membuang menu yang tercakup, dan memilih menu melewati yang
    // kategorinya sudah dipilih.
    final layar = isi('lib/screens/discount_screen.dart');
    expect(layar, contains('kategoriDari[i.productId] == kategori'),
        reason: 'memilih kategori harus membuang menu yang tercakup');
    expect(layar, contains('kategoriDipilih.contains(kategoriDari[id])'),
        reason: 'memilih menu harus melewati yang kategorinya sudah dipilih');
  });

  test('view pemakaian memakai security_invoker', () {
    // Tanpa ini, view berjalan dengan hak PEMBUATNYA: RLS tabel di
    // bawahnya dilewati, dan siapa pun yang boleh membaca view ini
    // melihat hitungan seluruh merchant, bukan merchantnya sendiri.
    //
    // Seluruh view lain di proyek ini sudah memakainya. Yang ini
    // tertinggal sekali, dan yang menemukannya linter Supabase —
    // bukan tes.
    for (final berkas in [
      'supabase/batas_diskon_per_item.sql',
      'supabase/diskon_per_kategori.sql',
    ]) {
      final sql = File(berkas).readAsStringSync();
      if (!sql.contains('create view public.diskon_terpakai')) continue;
      expect(sql, contains('security_invoker = on'),
          reason: '\$berkas membuat diskon_terpakai tanpa security_invoker');
    }
  });

  group('kuota tidak hilang saat promo disunting', () {
    test('copyWith membawa kuotanya', () {
      // Sebelumnya tidak: `toMap` menulis kolomnya apa adanya, jadi
      // menyunting promo lalu menyimpannya menolkan kuotanya tanpa ada
      // yang memintanya.
      final asal = promo(maxQty: 2, maxQtyTotal: 5).copyWith(name: 'Diubah');
      expect(asal.maxQtyTotal, 5);
      expect(asal.quota, promo().quota);
    });

    test('batas per item ikut tersimpan dan terbaca ulang', () {
      const item = DiscountItem(productId: kopi, qty: 1, maxQty: 2);
      expect(DiscountItem.fromMap(item.toMap()).maxQty, 2);

      // Tanpa batas tidak ditulis sama sekali, supaya versi aplikasi
      // yang belum mengenalnya membacanya sebagai perilaku lamanya.
      expect(const DiscountItem(productId: kopi).toMap().containsKey('max_qty'),
          isFalse);
    });
  });
}

/// Diskon yang menyasar kategori, bukan menu satu per satu.
void _kategori() {
  test('aturan kategori tersimpan dan terbaca ulang', () {
    const item = DiscountItem(category: 'Kopi', qty: 1, maxQty: 2);
    final ulang = DiscountItem.fromMap(item.toMap());
    expect(ulang.perKategori, isTrue);
    expect(ulang.category, 'Kopi');
    expect(ulang.maxQty, 2);
  });

  test('aturan per menu tidak mengaku berkategori', () {
    const item = DiscountItem(productId: 'p1');
    expect(item.perKategori, isFalse);
    expect(item.toMap().containsKey('category'), isFalse);
  });

  test('productIds tidak memuat aturan kategori', () {
    // Kolom `product_ids` berarti "menu ini persis". Id kosong milik
    // aturan kategori yang bocor ke sana membuat promo tampak menyasar
    // menu yang tidak ada.
    final d = Discount(
      id: 'd1',
      restoId: 'r1',
      name: 'Campuran',
      basis: DiscountBasis.products,
      kind: DiscountKind.percent,
      value: 10,
      items: const [
        DiscountItem(productId: 'p1'),
        DiscountItem(category: 'Snack'),
      ],
      createdAt: DateTime(2026, 1, 1),
    );
    expect(d.productIds, ['p1']);
    expect(d.categories, ['Snack']);
  });

  test('kategori kosong dianggap bukan kategori', () {
    // Baris lama menulis product_id tanpa category; string kosong yang
    // terbaca sebagai kategori akan mencocokkan menu tanpa kategori.
    final ulang = DiscountItem.fromMap(
        {'product_id': 'p1', 'category': '   ', 'qty': 1});
    expect(ulang.perKategori, isFalse);
    expect(ulang.productId, 'p1');
  });
}

/// Menu dan kategori dipisah jadi tab sendiri.
///
/// Dulu keduanya hidup di satu tab: daftar menu di atas, chip kategori
/// di bawahnya. Memilih kategori saat sudah ada menu terpilih tidak
/// memperluas promonya — ia membuat PAKET, karena seluruh aturan harus
/// terpenuhi sekaligus. Hampir tidak ada yang bermaksud begitu, dan
/// gejalanya diam: promonya tersimpan, terlihat aktif, dan tidak pernah
/// keluar untuk menu yang seharusnya kena.
void tabKategoriTerpisah() {
  group('tab kategori terpisah', () {
    final sumber = File('lib/screens/discount_screen.dart').readAsStringSync();

    test('ada tiga pilihan sasaran, bukan dua', () {
      expect(sumber, contains('enum _Sasaran { menu, kategori, minBelanja }'));
      expect(sumber, contains("ButtonSegment(\n                              value: _Sasaran.kategori"),
          reason: 'Kategori harus jadi tab sendiri di "Berlaku Untuk"');
    });

    test('pindah tab membuang aturan tab yang ditinggalkan', () {
      // Tanpa ini aturan menu yang tertinggal tersimpan diam-diam
      // bersama aturan kategori, dan promonya jadi paket lagi — persis
      // bug yang pemisahan tab ini dimaksudkan untuk menutup.
      expect(sumber, contains('void _gantiSasaran(_Sasaran s)'));
      expect(sumber,
          contains('_items.removeWhere((i) => i.perKategori);'),
          reason: 'pindah ke tab Menu harus membuang aturan kategori');
      expect(sumber,
          contains('_items.removeWhere((i) => !i.perKategori);'),
          reason: 'pindah ke tab Kategori harus membuang aturan menu');
    });

    test('menu yang kebagian ditampilkan, bukan dibiarkan ditebak', () {
      expect(sumber, contains('menu kebagian potongan ini:'),
          reason: 'kategori cuma sebuah nama; isinya harus terlihat');
      expect(sumber,
          contains("dipilih.any((i) => i.category == p.category.trim())"),
          reason: 'daftarnya dihitung dari katalog, bukan dari ingatan');
    });
  });
}
