import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Pesanan kasir tidak melahirkan penilaian.
///
/// ── Bug yang membuat berkas ini ada ──────────────────────────────────
///
/// "Review penilaian resto itu ada kalau ada customer login yang order;
///  kalau di-order lewat kasir tidak perlu ditampilkan."
///
/// `cart_provider.checkout` menyimpan email KASIRNYA di
/// `customer_label` — labelnya memang perlu ada, ia yang menandai akun
/// mana yang merekam penjualan itu. Tapi dua aturan membaca kolom itu
/// sebagai "orang yang memesan" dan tidak pernah bertanya pesanannya
/// datang dari mana:
///
///   1. `queue_review_prompts()` mengirim "Gimana pesanan kamu di
///      <resto>?" ke kasir untuk tiap penjualan yang dia sendiri input;
///   2. kebijakan `product_reviews: own write` memberi kasir hak
///      menilai menu atas nama pesanan tamu yang dia layani.
///
/// Yang kedua bukan cuma gangguan tampilan — bintangnya ikut terhitung
/// di `product_stats()`, jadi rata-rata yang dipajang ke pelanggan bisa
/// digerakkan dari balik meja kasir.
void main() {
  final patch =
      File('supabase/penilaian_hanya_pesanan_pelanggan.sql').readAsStringSync();

  /// Seluruh SQL repo — kebijakan satu tabel bisa ditulis ulang di
  /// berkas lain, dan yang berlaku adalah yang terakhir dijalankan.
  final semuaSql = [
    for (final f in Directory('supabase').listSync())
      if (f is File &&
          f.path.endsWith('.sql') &&
          !f.path.endsWith('JALANKAN-INI.sql') &&
          !f.path.endsWith('DDL-AIVEN.sql'))
        f.readAsStringSync(),
  ].join('\n');

  group('ajakan menilai', () {
    test('hanya untuk pesanan pelanggan', () {
      expect(patch, contains("ord.source = 'customer'"));
    });

    test('syarat lamanya tidak ikut hilang', () {
      // Fungsinya ditulis ulang utuh dengan `create or replace`, bukan
      // ditambal. Satu baris yang lupa disalin berarti ajakan yang
      // datang esok hari, atau yang datang dua kali.
      for (final syarat in const [
        "payment_status = 'paid'",
        "created_at < now() - interval '1 hour'",
        "created_at > now() - interval '3 hours'",
        'from customers c where c.email = ord.customer_label',
        'from merchant_reviews mr',
        'from review_prompts p where p.order_id = ord.id',
        'on conflict (order_id) do nothing',
      ]) {
        expect(patch, contains(syarat),
            reason: 'Syarat "$syarat" hilang saat fungsinya ditulis ulang.');
      }
    });

    test('tetap tertutup untuk authenticated', () {
      // Penjadwal yang bisa dipanggil dari HP berarti siapa pun bisa
      // membanjiri notifikasi orang lain.
      expect(
          patch,
          contains('revoke all on function queue_review_prompts() from '
              'public, anon, authenticated'));
    });

    test('berkas sumbernya ikut diperbarui', () {
      // Dibiarkan lama, proyek Supabase berikutnya yang dibangun dari
      // berkas-berkas ini lahir dengan bug yang sama.
      final s = File('supabase/review_prompt.sql').readAsStringSync();
      expect(s, contains("ord.source = 'customer'"));
    });
  });

  group('hak menilai menu', () {
    test('pesanan kasir tidak memberi hak', () {
      final blok = patch.substring(patch.indexOf('product_reviews: own write'));
      expect(blok, contains("o.source = 'customer'"));
    });

    test('penyempitan "pesanan itu miliknya" tidak ikut hilang', () {
      // Kebijakannya ditulis ulang utuh. Tanpa salah satu baris ini,
      // satu pesanan lunas berisi nasi goreng cukup untuk menulis
      // penilaian sebanyak-banyaknya atas nama pesanan lain mana pun.
      final blok = patch.substring(patch.indexOf('product_reviews: own write'));
      for (final syarat in const [
        "customer_email = auth.jwt() ->> 'email'",
        "o.customer_label = auth.jwt() ->> 'email'",
        "o.payment_status = 'paid'",
        "jsonb_build_object('productId', product_reviews.product_id)",
        'o.id = product_reviews.order_id',
      ]) {
        expect(blok, contains(syarat),
            reason: 'Syarat "$syarat" hilang saat kebijakannya ditulis '
                'ulang.');
      }
    });

    test('tidak ada berkas yang masih memasang versi tanpa source', () {
      // Yang berlaku adalah yang terakhir dijalankan. Satu berkas yang
      // tertinggal mengembalikan bugnya tanpa ada yang menyentuh
      // perbaikannya.
      const pola = 'create policy "product_reviews: own write"';
      var i = semuaSql.indexOf(pola);
      var ketemu = 0;
      while (i >= 0) {
        ketemu++;
        final potongan = semuaSql.substring(i, i + 900);
        final sampaiTutup = potongan.substring(
            0, potongan.contains(');') ? potongan.indexOf(');') : null);
        expect(sampaiTutup, contains("o.source = 'customer'"),
            reason: 'Masih ada yang memasang kebijakan penilaian menu '
                'tanpa menyebut source.');
        i = semuaSql.indexOf(pola, i + 1);
      }
      // Anti-kosong: nama kebijakan yang berganti membuat loop di atas
      // tidak memeriksa apa pun dan lulus.
      expect(ketemu, greaterThan(0),
          reason: 'Kebijakan "product_reviews: own write" tidak ditemukan '
              'di berkas SQL mana pun — tes ini sudah tidak menjaga '
              'apa-apa.');
    });
  });

  group('tombolnya di aplikasi', () {
    final riwayat =
        File('lib/screens/customer_history_screen.dart').readAsStringSync();

    test('tidak ditawarkan pada pesanan kasir', () {
      expect(riwayat, contains('order.source == OrderSource.customer'));
    });

    test('masih di tombol yang sama, bukan di tempat lain', () {
      // Yang dijaga: syaratnya menempel pada tombol ajakan menilai,
      // bukan kebetulan ada di layar yang sama.
      final i = riwayat.indexOf('Boleh bantu rating pesanannya yaa');
      expect(i, greaterThan(0));
      // Syaratnya ditulis sebelum tombolnya, dalam blok `if` yang sama.
      final sebelum = riwayat.substring(0, i);
      final j = sebelum.lastIndexOf('order.source == OrderSource.customer');
      expect(j, greaterThan(0));
      expect(i - j, lessThan(600),
          reason: 'Syarat source-nya terlalu jauh dari tombolnya — '
              'mungkin ia menjaga sesuatu yang lain.');
    });

    test('label kasir di pesanan kasir memang email kasirnya', () {
      // Sebab bugnya, dijaga supaya tidak diam-diam berubah lalu
      // membuat perbaikan di atas tampak tidak perlu.
      final cart = File('lib/providers/cart_provider.dart').readAsStringSync();
      expect(cart, contains("customerLabel: cashierLabel ?? 'Kasir'"));
      expect(cart, contains('source: OrderSource.kasir'));
    });
  });
}
