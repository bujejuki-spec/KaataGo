import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Pembacaan `orders` tidak boleh terbuka untuk siapa saja lagi.
///
/// Kebijakan lamanya berbunyi `using (true)`, jadi siapa pun yang
/// memegang kunci anon — dan kunci itu ikut terkirim di dalam APK —
/// bisa membaca seluruh pesanan berikut nama pelanggan, isi, dan
/// totalnya. Terbukti: peran `anon` membaca 35 baris lintas merchant.
/// Sesudah diperbaiki: 1 baris, dan itu pun cuma sesi meja yang masih
/// berjalan.
void main() {
  String isi(String p) => File(p).readAsStringSync();

  final sql = isi('supabase/orders_baca_terbatas.sql');

  test('kebijakan terbuka itu dibuang', () {
    expect(sql, contains('drop policy if exists "orders: public read"'));
  });

  test('tiga jalan masuk dibuka terpisah, bukan satu yang longgar', () {
    // Karyawan: merchantnya sendiri.
    expect(sql, contains('is_resto_employee(resto_id'));
    // Pelanggan yang masuk: dicocokkan dengan email di JWT-nya.
    expect(sql, contains("auth.jwt() ->> 'email'"));
    // Tamu: hanya sesi meja yang MASIH aktif — riwayat tertutup.
    expect(sql, contains('s.active'));
  });

  test('tidak ada lagi using (true) untuk orders', () {
    // Penjaga yang sesungguhnya: berkas ini tidak boleh membuat
    // kebijakan SELECT yang menerima apa pun.
    final baris = sql.split('\n');
    for (var i = 0; i < baris.length; i++) {
      if (!baris[i].contains('for select using')) continue;
      final potongan = baris.skip(i).take(3).join(' ');
      expect(potongan.contains('using (true)'), isFalse,
          reason: 'baris ${i + 1} membuka SELECT untuk semua orang');
    }
  });

  test('email pelanggan tidak dicocokkan saat kolomnya kosong', () {
    // `customer_label` yang null akan cocok dengan JWT tanpa email
    // kalau keduanya sama-sama null — dan itu membuka pesanan tamu
    // kepada siapa pun yang tokennya tidak membawa email.
    expect(sql, contains('customer_label is not null'));
  });
}
