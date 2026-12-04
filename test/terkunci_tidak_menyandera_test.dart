import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Merchant yang terkunci tidak boleh menyandera merchant yang lunas.
///
/// Yang memegang dua merchant dan salah satunya terkunci dulu
/// terperangkap: layar kunci menggantikan SELURUH layar, jadi tidak ada
/// sidebar, tidak ada header, dan satu-satunya tombol yang tersisa
/// adalah Keluar. Masuk lagi pun mendarat di merchant yang sama, karena
/// pilihan terakhirnya tersimpan.
///
/// Penjaga ini membaca kode sebagai teks — ia menjaga bahwa jalan
/// keluarnya masih dipasang, bukan bahwa ia tergambar. Gerbangnya
/// menyentuh dua repositori saat dibangun, jadi menggambarnya di tes
/// butuh Supabase.
void main() {
  final gate = File('lib/widgets/billing_gate.dart').readAsStringSync();
  final rapat = gate.replaceAll(RegExp(r'\s+'), ' ');

  test('layar kuncinya membawa jalan keluarnya', () {
    // Satu layar sekarang, bukan dua.
    //
    // Dulu ada dua: tagihan belum lunas, dan paket belum dipilih atau
    // masa percobaannya habis. Yang kedua dibuang bersama alur
    // pengajuan paket — dengan billing per transaksi tidak ada lagi
    // paket yang bisa dipilih merchant, jadi layar yang menghadangnya
    // sampai memilih adalah pintu tertutup tanpa kunci yang cocok.
    //
    // Dihitung pemakaiannya saja — deklarasi kelasnya sendiri tidak
    // dihitung.
    expect(rapat.split('const _JalanKeluarMerchant(),').length - 1, 1,
        reason: 'Layar kunci tagihan harus tetap membawa jalan keluar. '
            'Tanpa itu, pemegang beberapa merchant tersandera di '
            'merchant yang menunggak.');
  });

  test('jalan keluarnya adalah pemindah merchant yang sesungguhnya', () {
    expect(rapat, contains('RestoSwitcher(diAtasGradien: false)'));
    // Hanya muncul untuk yang memang punya pilihan — bagi pemegang satu
    // merchant, tombol yang tidak menuju ke mana pun cuma menambah
    // harapan.
    expect(rapat, contains('if (!auth.hasMultipleRestos) return const SizedBox.shrink();'));
  });

  test('gerbangnya memeriksa lagi saat merchantnya berganti', () {
    // Memeriksa sekali di initState saja, berpindah ke merchant yang
    // lunas tetap menampilkan layar kunci milik merchant sebelumnya —
    // dan merchant yang menunggak terbuka lebar hanya karena yang
    // dibuka pertama kali tadi lunas.
    expect(rapat, contains('void didChangeDependencies()'));
    expect(rapat, contains('context.watch<AuthProvider>().restoId'));
    expect(rapat, contains('if (sekarang == _restoDiperiksa) return;'));
  });

  test('keadaan merchant sebelumnya dibuang sebelum memeriksa', () {
    // Dibiarkan, layar kunci merchant lama tetap tergambar selama
    // pemeriksaannya berjalan — dan yang melihatnya menyimpulkan
    // merchant barunya juga terkunci.
    final i = rapat.indexOf('if (sekarang == _restoDiperiksa) return;');
    final sisa = rapat.substring(i);
    expect(sisa, contains('_sudahMemeriksa = false;'));
    expect(sisa.indexOf('_sudahMemeriksa = false;'),
        lessThan(sisa.indexOf('_periksa()')));
  });

  test('pilihan merchant yang tersimpan disaring saat masuk', () {
    // Merchant yang dinonaktifkan Super Admin hilang dari daftar yang
    // dipegang. Pilihan terakhir yang menunjuk ke sana harus jatuh ke
    // merchant lain, bukan dipakai apa adanya.
    final auth = File('lib/providers/auth_provider.dart').readAsStringSync();
    expect(auth.replaceAll(RegExp(r'\s+'), ' '),
        contains('if (last != null && available.contains(last)) return last;'));
  });
}
