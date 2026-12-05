import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Foto menu tidak boleh ikut terbawa di daftar produk.
///
/// ── Ongkos yang diukur ───────────────────────────────────────────────
///
/// Satu muat daftar menu dengan kolom fotonya: 1,37 MB.
/// Tanpa kolom fotonya: 22,8 KB. Enam puluh kali lipat.
///
/// Dan itu dibayar ulang tiap kali kasir membuka layar, tiap pelanggan
/// memindai QR, dan tiap kali stok berubah — karena aliran realtime
/// mengirim ulang barisnya. Satu jam ramai bisa menghabiskan seperlima
/// kuota egress bulanan.
String _rapat(String p) =>
    File(p).readAsStringSync().replaceAll(RegExp(r'\s+'), ' ');

void main() {
  final repo = _rapat('lib/db/firestore_product_repository.dart');

  group('query produk menyebut kolomnya satu per satu', () {
    test('tidak ada select() telanjang di tabel products', () {
      // `.select()` berarti SEMUA kolom — termasuk photo_base64, yang
      // tidak dipakai menggambar apa pun karena fotonya sudah hidup di
      // product_photos.
      final telanjang = RegExp(r"from\('products'\) \.?select\(\)");
      expect(telanjang.hasMatch(repo), isFalse,
          reason: 'ada query produk yang meminta semua kolom');
    });

    test('daftar kolomnya tidak menyebut photo_base64', () {
      expect(repo, contains('_kolomProduk'));
      final i = repo.indexOf('const _kolomProduk');
      final daftar = repo.substring(i, repo.indexOf(';', i));
      expect(daftar, isNot(contains('photo_base64')));
      // Yang masih dibutuhkan harus tetap ada — daftar yang kehilangan
      // satu kolom tidak gagal, ia cuma membuat satu fitur diam-diam
      // kosong.
      for (final k in [
        'id',
        'resto_id',
        'name',
        'category',
        'price',
        'stock',
        'out_of_stock',
        'level_groups',
        'level_prices',
        'toppings',
        'badges',
      ]) {
        expect(daftar, contains(k), reason: k);
      }
    });
  });

  group('foto hanya diunduh saat berubah', () {
    final foto = _rapat('lib/db/foto_menu_repository.dart');

    test('penanda waktunya diminta lebih dulu, bukan fotonya', () {
      expect(foto, contains("select('product_id, updated_at')"));
    });

    test('hanya yang berubah yang diambil base64-nya', () {
      expect(foto, contains('inFilter(\'product_id\', perluDiambil)'));
      expect(foto, contains('lokal.updatedAt == waktu'));
    });

    test('tersimpan di perangkat, bukan cuma di memori', () {
      // Map statis mati tiap aplikasi ditutup — dan kasir membuka
      // aplikasinya puluhan kali sehari di perangkat yang sama.
      expect(foto, contains('class _Simpanan'));
      expect(foto, contains("db.query('foto_menu')"));
    });

    test('foto yang dihapus merchant ikut dibuang dari perangkat', () {
      // Dibiarkan, yang menghapus foto menunya tetap melihatnya di
      // perangkat yang pernah menyimpannya.
      // Bentuknya berubah sejak pembersihannya disaring per merchant —
      // lihat test/foto_menu_antar_merchant_test.dart. Yang dijaga di
      // sini tetap sama: ada yang dibuang, dan yang dibuang adalah yang
      // tidak lagi ada di server.
      expect(foto, contains('adaDiServer.contains(e.key)'));
      expect(foto, contains('_Simpanan.hapus(e.key)'));
    });

    test('kegagalan cache tidak menggagalkan pengambilan foto', () {
      // Cache rusak paling jauh berarti satu unduhan tambahan; galat
      // yang naik berarti menu tanpa gambar.
      final i = foto.indexOf('class _Simpanan');
      expect('catch (_)'.allMatches(foto.substring(i)).length,
          greaterThanOrEqualTo(3));
    });
  });

  test('tabel cache-nya benar-benar dibuat', () {
    final db = _rapat('lib/db/database_helper.dart');
    expect(db, contains('CREATE TABLE IF NOT EXISTS foto_menu'));
    // Dibuat di onCreate DAN onUpgrade: yang pertama untuk pemasangan
    // baru, yang kedua untuk perangkat yang sudah punya basis datanya.
    // Yang terlewat salah satunya membuat separuh pengguna tidak
    // kebagian cache-nya sama sekali.
    expect('CREATE TABLE IF NOT EXISTS foto_menu'.allMatches(db).length, 2);
    // Versinya harus LEBIH BESAR atau sama dengan 17, bukan sama
    // dengan 17.
    //
    // Dipaku ke satu angka, tiap penambahan kolom berikutnya
    // menggagalkan tes ini — bukan karena cache fotonya rusak, tapi
    // karena ada migrasi lain yang menyusul. Yang dijaga di sini
    // bahwa migrasi tabel cache-nya sudah terbit, bukan bahwa tidak
    // ada migrasi lain sesudahnya.
    final versi = int.parse(
        RegExp(r'version: (\d+)').firstMatch(db)!.group(1)!);
    expect(versi, greaterThanOrEqualTo(17));
    expect(db, contains('if (oldVersion < 17)'));
  });

  test('migrasinya memindahkan foto yang tertinggal', () {
    // 33 dari 47 produk masih menyimpan fotonya di baris produk, dan
    // selama ada yang mengandalkannya query tidak boleh berhenti
    // memintanya.
    final sql = File('supabase/foto_menu_pindah_tuntas.sql').readAsStringSync();
    expect(sql, contains('insert into product_photos'));
    expect(sql, contains('on conflict (product_id) do update'));
    // Tidak menimpa yang isinya sama — menimpanya mengubah updated_at,
    // dan tiap perangkat akan mengunduh ulang seluruhnya tanpa ada yang
    // berubah.
    expect(sql, contains('base64 is distinct from excluded.base64'));
  });
}
