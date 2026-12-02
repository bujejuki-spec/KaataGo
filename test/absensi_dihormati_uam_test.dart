import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Menu yang dimatikan di UAM harus benar-benar hilang.
///
/// ── Bug yang membuat berkas ini ada ──────────────────────────────────
///
/// Absensi dihapus dari layar UAM, dan di layar Waiters ia tetap
/// berdiri. Sebabnya bukan pada UAM-nya: peran lain membuka Absensi
/// lewat [HubMenuTile], yang memagari dirinya sendiri dengan
/// `bolehLihatMenu`. Waiters satu-satunya yang memakai tombol mentah —
/// dan tombol mentah tidak tahu apa-apa soal UAM.
///
/// Yang mengalaminya tidak melihat galat apa pun. Dia melihat menu yang
/// sudah dihapus tetap ada, lalu menyimpulkan penguncinya rusak — dan
/// berhenti memercayai seluruh layar UAM.
///
/// ── Kenapa dibaca sebagai teks ───────────────────────────────────────
///
/// Layar Waiters adalah satu antrean penuh yang butuh Supabase dan
/// belasan provider untuk berdiri, jadi membangunnya di sini berarti
/// memalsukan separuh aplikasi. Yang dijaga justru hal yang terlihat
/// dari teksnya: apakah pintunya dipagari sama sekali.
///
/// Penjaga yang membaca teks punya satu cara gagal yang buruk — ia diam
/// saja saat yang dicarinya tidak ada lagi, lalu lolos tanpa menjaga apa
/// pun. Karena itu jumlah berkasnya ikut diperiksa di bawah: nama kelas
/// yang berganti membuat tes ini GAGAL, bukan lulus diam-diam.
void main() {
  final layar = Directory('lib/screens')
      .listSync()
      .whereType<File>()
      .where((f) => f.path.endsWith('.dart'))
      .toList();

  // Berkas yang membuka layar absensi dari dalamnya.
  final pintu = <String, String>{
    for (final f in layar)
      if (f.readAsStringSync().contains('AbsensiScreen()'))
        f.uri.pathSegments.last: f.readAsStringSync(),
  };

  test('pintu absensi masih ketemu', () {
    // Anti-kosong. Tanpa ini, `AbsensiScreen` yang diganti nama membuat
    // `pintu` kosong dan seluruh tes di bawah lolos tanpa memeriksa apa
    // pun — penjaga yang sudah mati tapi lampunya masih hijau.
    expect(pintu, isNotEmpty,
        reason: 'Tidak ada satu pun layar yang membuka AbsensiScreen. '
            'Kelasnya berganti nama? Perbarui penjaga ini.');
    expect(pintu.length, greaterThanOrEqualTo(6),
        reason: 'Pintu absensi jauh lebih sedikit dari yang diketahui '
            '(${pintu.keys.toList()}). Ada yang hilang, atau penjaganya '
            'yang sudah tidak cocok lagi.');
  });

  group('tiap pintu absensi dipagari UAM', () {
    // HubMenuTile memagari dirinya sendiri lewat judulnya, jadi berkas
    // yang memakainya sudah aman tanpa menyebut bolehLihatMenu.
    for (final nama in [
      'finance_home_screen.dart',
      'hr_home_screen.dart',
      'kasir_home_screen.dart',
      'owner_home_screen.dart',
      'admin_home_screen.dart',
    ]) {
      test('$nama lewat HubMenuTile', () {
        final isi = pintu[nama];
        expect(isi, isNotNull, reason: '$nama tidak lagi membuka Absensi?');
        expect(isi, contains('HubMenuTile('));
      });
    }

    test('chef_home_screen.dart memeriksa izinnya sendiri', () {
      // Yang ini TIDAK memakai HubMenuTile — layarnya berupa tab, bukan
      // daftar kartu — jadi ia harus menyebut pagarnya sendiri.
      final isi = pintu['chef_home_screen.dart'];
      expect(isi, isNotNull);
      expect(isi, contains("bolehLihatMenu(context, 'Absensi')"),
          reason: 'Absensi di layar Waiters tidak dipagari UAM lagi — '
              'mematikannya di layar UAM tidak akan berpengaruh.');
    });
  });

  group('nama orang yang sedang masuk kebagian ruang', () {
    // AppBar memberi judulnya SISA ruang sesudah leading dan actions.
    // Lima ikon berjajar menyisakan sekitar 60px di layar 360dp, dan
    // nama "Wira Pratama" tinggal satu huruf dengan elipsis.
    //
    // Nama itu bukan hiasan: satu perangkat dipakai bergantian
    // sepanjang hari, dan nama di bilah atas satu-satunya cara
    // memastikan pesanan yang diproses tercatat atas orang yang benar.
    final chef = File('lib/screens/chef_home_screen.dart').readAsStringSync();

    test('ikon di bilah atas Waiters tidak lebih dari tiga', () {
      // Dihitung dari blok `actions:` saja — IconButton di bagian lain
      // berkas ini (kartu pesanan, misalnya) tidak memakan ruang judul.
      final mulai = chef.indexOf('actions: [');
      expect(mulai, greaterThan(0), reason: 'Blok actions tidak ketemu lagi.');
      final blok = chef.substring(mulai, chef.indexOf('\n        ),', mulai));

      final jumlah = RegExp(r'IconButton\(|InboxIconButton\(\)|_MenuLain\(')
          .allMatches(blok)
          .length;
      expect(jumlah, lessThanOrEqualTo(3),
          reason: 'Ada $jumlah tombol di bilah atas Waiters. Lebih dari '
              'tiga menelan nama orang yang sedang masuk — ciutkan yang '
              'jarang ditekan ke _MenuLain.');
    });

    test('namanya berhenti dengan elipsis, bukan terpotong', () {
      // Sesudah ruangnya cukup pun, nama yang sangat panjang tetap
      // harus berhenti rapi. Tanpa ini ia terpotong di tengah huruf.
      expect(chef, contains('overflow: TextOverflow.ellipsis'));
    });
  });
}
