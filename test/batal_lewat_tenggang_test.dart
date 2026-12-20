import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pos_app/models/customer_order.dart';

/// Membatalkan pesanan yang tenggang bayarnya sudah lewat.
///
/// Tugas terjadwal `expire-unpaid-cash-orders` yang seharusnya
/// menghanguskannya TIDAK terpasang di proyek ini — skema `cron` tidak
/// ikut berpindah saat database dipindahkan. Jadi komentar yang
/// berbunyi "tinggal menunggu giliran tugas terjadwal berikutnya"
/// menjanjikan giliran yang tidak pernah datang, dan kasir menatap
/// pesanan yang tidak bisa disingkirkan.
void main() {
  String isi(String p) => File(p).readAsStringSync();

  test('tenggang di aplikasi dan di SQL menyebut angka yang sama', () {
    // Dua kebenaran di sini berarti tombolnya terlihat boleh ditekan
    // tapi ditolak server, dan yang menekannya tidak punya cara tahu
    // kenapa.
    expect(CustomerOrder.paymentWindow, const Duration(minutes: 10));

    final sql = isi('supabase/batal_pesanan_lewat_tenggang.sql');
    expect(sql, contains("interval '10 minutes'"),
        reason: 'SQL-nya memakai tenggang yang berbeda dari layar kasir');
  });

  test('yang boleh membatalkan hanya kasir, admin, owner', () {
    final sql = isi('supabase/batal_pesanan_lewat_tenggang.sql');
    expect(sql, contains("array['owner', 'admin', 'kasir']"));
    // Chef tidak: ia tidak memegang uang, dan pesanan yang hilang dari
    // dapur tanpa sepengetahuan kasir adalah pesanan yang tetap ditagih.
    expect(sql.contains("'chef'"), isFalse);
  });

  test('stoknya dikembalikan saat dibatalkan', () {
    final sql = isi('supabase/batal_pesanan_lewat_tenggang.sql');
    expect(sql, contains('kembalikan_stok'),
        reason: 'membatalkan tanpa mengembalikan stok membuat barang di '
            'rak berhenti bisa dijual');
  });

  test('tombolnya muncul hanya sesudah tenggangnya lewat', () {
    final d = isi('lib/screens/pending_payment_screen.dart');
    expect(d, contains('order.paymentRemaining.isNegative'),
        reason: 'tombol batal yang selalu terlihat mengundang ketukan '
            'yang menghapus pesanan orang yang sedang ke kasir');
    expect(d, contains('batalkanLewatTenggang'));
  });
}
