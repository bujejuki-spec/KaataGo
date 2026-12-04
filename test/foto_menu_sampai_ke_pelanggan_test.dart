import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Foto menu harus ikut diambil di jalur web.
///
/// ── Bug yang membuat berkas ini ada ──────────────────────────────────
///
/// Merchant mengganti tiga foto menu. Di aplikasinya sendiri fotonya
/// terpasang baik-baik saja. Di layar pelanggan, kosong.
///
/// Sebabnya satu `return` di `ProductProvider.load()`. Jalur tanpa
/// salinan lokal — `kIsWeb` — mengambil produknya lalu pulang, tanpa
/// pernah memanggil FotoMenuRepository. Dan jalur itu adalah MENU
/// PELANGGAN: stiker QR di meja membuka aplikasi web, jadi satu-satunya
/// orang yang benar-benar melihat menunya justru satu-satunya yang
/// tidak pernah mengambil fotonya.
///
/// Lama tidak terlihat karena pelanggan menggambarnya dari `photo_url`
/// di baris produk. Begitu foto pindah ke `product_photos`, form produk
/// mengosongkan `photo_url` dan `photo_base64` — itu benar, supaya
/// salinan kedua tidak ikut terkirim tiap kali barisnya berubah — dan
/// ketiga sumber di [FotoMenu] kosong serentak.
///
/// Dua perubahan yang masing-masing benar, dan yang menanggung
/// akibatnya pelanggan di meja yang tidak bisa melihat apa yang dia
/// pesan.
void main() {
  final provider =
      File('lib/providers/product_provider.dart').readAsStringSync();

  /// Isi `load()`, dari tanda tangannya sampai kurung penutupnya.
  String badanLoad() {
    final mulai = provider.indexOf('Future<void> load() async {');
    expect(mulai, greaterThan(0),
        reason: 'load() tidak ketemu lagi di ProductProvider — '
            'penjaga ini sudah tidak menjaga apa pun.');
    // Berhenti di awal anggota berikutnya.
    final akhir = provider.indexOf('\n  }', mulai);
    expect(akhir, greaterThan(mulai));
    return provider.substring(mulai, akhir);
  }

  test('jalur web ikut mengambil fotonya', () {
    final load = badanLoad();

    // Cabang tanpa salinan lokal harus memanggil pengambil fotonya
    // SEBELUM pulang. Diperiksa dari posisinya, bukan sekadar ada:
    // panggilan yang berada SESUDAH `return` tidak pernah dijalankan,
    // dan pemeriksaan "mengandung" akan tetap lulus.
    final cabang = load.indexOf('if (_tanpaSalinanLokal) {');
    expect(cabang, greaterThan(0),
        reason: 'Cabang web di load() tidak ketemu lagi.');

    final pulang = load.indexOf('return;', cabang);
    final ambilFoto = load.indexOf('_muatFoto()', cabang);

    expect(ambilFoto, greaterThan(0),
        reason: 'Jalur web tidak mengambil foto menu sama sekali. '
            'Pelanggan yang membuka QR di meja akan melihat menu tanpa '
            'satu pun gambar.');
    expect(ambilFoto, lessThan(pulang),
        reason: 'Pengambilan fotonya berada SESUDAH return — tidak '
            'pernah dijalankan.');
  });

  test('jalur aplikasi juga, dan lewat jalan yang sama', () {
    final load = badanLoad();
    // Dua jalur dengan dua cara mengambil foto berarti suatu hari yang
    // satu diperbaiki dan yang lain ketinggalan — persis cara bug ini
    // lahir.
    expect('_muatFoto()'.allMatches(load).length, 2,
        reason: 'Kedua jalur harus memakai pengambil foto yang sama.');
  });

  test('pengambil fotonya memang ada', () {
    // Anti-kosong: tanpa ini, metode yang diganti nama membuat kedua
    // tes di atas memeriksa teks yang tidak pernah ada.
    expect(provider, contains('Future<void> _muatFoto() async {'));
    expect(provider, contains('FotoMenuRepository().muat('));
  });

  group('foto tidak dicoba disimpan di tempat yang tidak ada', () {
    final repo = File('lib/db/foto_menu_repository.dart').readAsStringSync();

    test('simpanan lokal mati di web', () {
      // sqflite tidak ada di web. Dibiarkan, tiap foto memicu satu
      // pembukaan basis data yang pasti gagal — ditelan diam-diam, jadi
      // benar, tapi 30 kali tiap menu dimuat.
      expect(repo, contains('static bool get _mati => kIsWeb;'));
      expect('if (_mati)'.allMatches(repo).length, greaterThanOrEqualTo(3),
          reason: 'Tidak semua jalur simpanan lokal dijaga.');
    });
  });
}
