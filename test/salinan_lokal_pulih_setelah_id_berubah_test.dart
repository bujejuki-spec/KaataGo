import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Salinan lokal harus pulih sendiri saat id resto berubah bentuk.
///
/// ── Keadaan yang menyebabkannya ──────────────────────────────────────
///
/// Katalog kasir disimpan di SQLite perangkat, disaring menurut
/// `resto_id`. Sesudah id resto berubah dari slug jadi uuid, salinan di
/// perangkat masih memegang slug lama — jadi penyaringannya tidak
/// menemukan apa pun dan katalognya kosong.
///
/// Dan penarikan dari server tidak bisa memperbaikinya: id produknya
/// TIDAK berubah, jadi `insert` menabrak baris lama dan gagal. Tanpa
/// `replace`, perangkat itu terjebak selamanya — satu-satunya jalan
/// keluar memasang ulang aplikasinya.
///
/// Gagalnya diam: tidak ada galat di layar, cuma menu kosong yang
/// terlihat seperti merchant yang belum mengisi produknya.
void main() {
  const berkas = {
    'lib/db/product_repository.dart': 'produk',
    'lib/db/category_repository.dart': 'kategori',
  };

  berkas.forEach((f, nama) {
    group(nama, () {
      final kode = File(f).readAsStringSync().replaceAll(RegExp(r'\s+'), ' ');

      test('insert menimpa baris basi, bukan gagal', () {
        expect(kode, contains('conflictAlgorithm: ConflictAlgorithm.replace'));
      });

      test('resto_id ikut ditulis ulang', () {
        // Yang basi justru kolom itu. Ditimpa tanpa menyertakannya,
        // barisnya tetap menunjuk merchant yang sudah tidak ada.
        expect(kode, contains("'resto_id': restoId"));
      });
    });
  });

  test('penarikan dari server memang menyentuh keduanya', () {
    // Satu yang terlewat berarti menu pulih tapi kategorinya tidak —
    // dan daftar menu jadi satu tumpukan tanpa pengelompokan.
    final prov = File('lib/providers/product_provider.dart').readAsStringSync();
    expect(prov, contains('pullNewProductsFromFirestore'));
    final kat = File('lib/providers/category_provider.dart').readAsStringSync();
    expect(kat, contains('pullNewFromSupabase'));
  });
}
