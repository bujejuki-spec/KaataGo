import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Menu pelanggan dimuat sekali, bukan dialirkan.
///
/// ── Kenapa diubah ───────────────────────────────────────────────────
///
/// Layar ini dulu membuka DUA langganan realtime — produk dan info
/// resto — jadi dua WebSocket per pelanggan yang memindai QR meja.
///
/// Yang menghentikannya bukan penghematan, tapi kegagalan. Layanan
/// realtime Supabase menolak sambungan, dan yang dilihat pelanggan
/// bukan menu yang agak basi:
///
///   Gagal memuat produk.
///   RealtimeSubscribeException(status: channelError, ...)
///
/// Seluruh menu hilang karena satu sambungan yang tidak pernah
/// dibutuhkan isinya. Pelanggan yang memindai QR di meja tidak punya
/// cara memperbaikinya, dan merchant-nya tidak tahu itu terjadi.
///
/// ── Kenapa aman tanpa realtime ──────────────────────────────────────
///
/// Yang berubah selama orang makan cuma stok, dan stok dijaga di
/// tempat yang benar: `ambil_stok` memeriksa dan mengambil dalam satu
/// perintah di server, jadi barang habis ditolak SAAT DIPESAN. Menu
/// yang terlambat satu menit tidak pernah membuat pesanan salah.
void main() {
  final layar =
      File('lib/screens/customer_home_screen.dart').readAsStringSync();
  final tanpaKomentar = layar
      .replaceAll(RegExp(r'^\s*///.*$', multiLine: true), '')
      .replaceAll(RegExp(r'^\s*//.*$', multiLine: true), '');

  group('tidak ada langganan realtime di layar pelanggan', () {
    test('produk tidak lagi lewat watchAll', () {
      expect(tanpaKomentar, isNot(contains('watchAll(')));
      expect(tanpaKomentar, contains('getAllOnce('));
    });

    test('info resto tidak lagi lewat watch', () {
      expect(tanpaKomentar, isNot(contains('_restoInfoRepo.watch(')));
      expect(tanpaKomentar, contains('_restoInfoRepo.getOnce('));
    });
  });

  group('penyegarannya tidak membebani dan tidak merusak', () {
    test('berhenti saat tabnya tidak terlihat', () {
      // Tab yang ditinggalkan terbuka seharian tidak boleh terus
      // meminta menu. Itu persis bentuk pemborosan yang sedang
      // dikurangi, cuma berganti rupa.
      expect(tanpaKomentar, contains('TabTerlihat.instance.jedaLalu('));
    });

    test('berhenti saat restonya berganti atau layarnya ditutup', () {
      expect(tanpaKomentar,
          contains('if (!mounted || _streamRestoId != restoId) return;'));
    });

    test('galat penyegaran tidak menghapus menu yang sudah tergambar', () {
      // Kalau galatnya diteruskan apa adanya, pelanggan yang sedang
      // memilih tiba-tiba melihat layar galat — padahal yang gagal
      // cuma satu penyegaran yang tidak dia minta.
      expect(tanpaKomentar, contains('if (_produk == null) setState('));
    });

    test('galat pemuatan PERTAMA tetap sampai ke layar', () {
      // Di situ memang belum ada apa pun untuk ditampilkan, dan diam
      // berarti layar kosong tanpa penjelasan.
      expect(layar, contains('Gagal memuat produk.'));
    });
  });

  group('urutan menu disebut tegas', () {
    test('getAllOnce mengurutkan berdasarkan nama', () {
      // Aliran realtime bawaannya menurun; sekali-ambil bawaannya
      // tidak berurut sama sekali. Menu yang acak terlihat seperti
      // kerusakan.
      final repo = File('lib/db/firestore_product_repository.dart')
          .readAsStringSync();
      final potong = repo.substring(repo.indexOf('getAllOnce'));
      expect(potong.substring(0, 400), contains("order('name'"));
    });
  });

  group('penyegarannya tidak lebih boros daripada yang digantikan', () {
    final repo =
        File('lib/db/firestore_product_repository.dart').readAsStringSync();

    test('yang disegarkan stok saja, bukan seluruh baris', () {
      // Memuat ulang seluruh menu tiap menit LEBIH BOROS daripada
      // aliran realtime yang digantikannya: aliran mengirim satu baris
      // saat ada yang berubah, pemuatan ulang mengirim semuanya tiap
      // menit — berubah atau tidak. 47 produk: 14 kB melawan 1,4 kB.
      expect(repo, contains("select('id, stock, out_of_stock')"));
      expect(repo, contains('stokTerkini('));
      final layar =
          File('lib/screens/customer_home_screen.dart').readAsStringSync();
      // Dari definisinya, bukan dari pemanggilnya — yang pertama
      // ditemukan `indexOf` justru baris pemanggilan.
      final blok =
          layar.substring(layar.indexOf('Stream<List<Product>> _aliranMenu'));
      expect(blok.substring(0, 1800), contains('stokTerkini(restoId)'));
      expect(blok.substring(0, 1800).split('getAllOnce(').length - 1, 1,
          reason: 'getAllOnce hanya untuk pemuatan pertama');
    });

    test('produk yang hilang dari jawaban stok tidak dibuang dari menu', () {
      // Jawaban yang tidak menyebut sebuah produk bukan pernyataan
      // bahwa produknya tidak ada.
      final layar =
          File('lib/screens/customer_home_screen.dart').readAsStringSync();
      expect(layar, contains('stok[p.id] == null'));
    });
  });

  group('foto menu disimpan di peramban', () {
    final foto = File('lib/db/foto_menu_repository.dart').readAsStringSync();

    test('cache lokalnya tidak lagi dimatikan di web', () {
      // Dulu dimatikan dengan anggapan tidak ada sqflite di web. Sejak
      // DatabaseHelper memasang databaseFactoryFfiWeb, anggapan itu
      // tidak benar — dan selama ia mati, tiap pelanggan yang memindai
      // QR mengunduh seluruh album lagi, sekitar 1,3 MB.
      expect(foto, contains('static bool get _mati => false;'));
      expect(foto, isNot(contains('_mati => kIsWeb')));
    });

    test('web memang punya penyimpanannya', () {
      final helper =
          File('lib/db/database_helper.dart').readAsStringSync();
      expect(helper, contains('databaseFactory = databaseFactoryFfiWeb'));
      expect(File('web/sqflite_sw.js').existsSync(), isTrue);
      expect(File('web/sqlite3.wasm').existsSync(), isTrue);
    });

    test('gagal menyimpan tidak pernah menggagalkan menunya', () {
      // Peramban boleh menolak: mode penyamaran, kuota penuh, data
      // dikosongkan. Yang terburuk boleh terjadi cuma satu unduhan
      // tambahan.
      expect(foto, contains('try {'));
      expect(foto, contains('catch'));
    });
  });
}
