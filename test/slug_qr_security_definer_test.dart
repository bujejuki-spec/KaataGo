import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Slug QR ditulis trigger, dan trigger itu harus `security definer`.
///
/// ── Yang terjadi ────────────────────────────────────────────────────
///
/// "Gagal menyimpan: Akun ini tidak punya akses ke data tersebut."
/// Muncul saat KaataGo Admin — peran tertinggi yang ada — membuat
/// merchant baru.
///
/// `resto_slug` menyalakan RLS dengan satu policy: `baca publik`,
/// SELECT saja. Tidak ada policy tulis untuk siapa pun. Yang mengisinya
/// adalah trigger `trg_slug_qr_insert` di `restaurants`, lewat
/// `_pasang_slug_qr` — dan fungsi itu berjalan dengan hak pemanggilnya.
/// Insert-nya ditolak, dan karena trigger AFTER INSERT ikut dalam
/// transaksi yang sama, pembuatan merchantnya ikut batal.
///
/// Bukan cuma slug-nya yang gagal: seluruh pembuatan merchant mustahil,
/// dan mengganti nama merchant juga — `trg_slug_qr_rename` memanggil
/// fungsi yang sama.
///
/// ── Kenapa bukan policy tulis ───────────────────────────────────────
///
/// Menambah policy tulis di `resto_slug` memberi setiap akun yang masuk
/// kemampuan menyisipkan slug. Slug menentukan QR meja mengarah ke
/// merchant mana, jadi akun yang bisa menulisnya bisa membelokkan
/// pesanan dari QR merchant lain ke miliknya.
///
/// Dengan `security definer`, tidak ada akun yang mendapat hak tulis
/// sama sekali. Satu-satunya jalan masuk tetap trigger itu, dan yang
/// ditulisnya dihitung sendiri dari nama restonya.
void main() {
  late List<(String, String)> berkas;

  setUpAll(() {
    berkas = Directory('supabase')
        .listSync()
        .whereType<File>()
        .where((f) => f.path.endsWith('.sql'))
        .map((f) => (f.path, f.readAsStringSync()))
        .toList();
  });

  /// Potongan dari `create or replace function <nama>` sampai `as $...$`.
  ///
  /// Hanya kepalanya: di situlah `security definer` dan `set
  /// search_path` berada, dan membaca badannya cuma menambah peluang
  /// kata yang sama muncul di tempat yang tidak berarti apa-apa.
  List<(String, String)> kepala(String nama) {
    final hasil = <(String, String)>[];
    for (final (jalur, isi) in berkas) {
      var dari = 0;
      while (true) {
        final i = isi.indexOf('create or replace function $nama', dari);
        if (i < 0) break;
        final buka = isi.indexOf(r'as $', i);
        hasil.add((jalur, isi.substring(i, buka < 0 ? isi.length : buka)));
        dari = i + 1;
      }
    }
    return hasil;
  }

  for (final nama in const ['_pasang_slug_qr', '_slug_qr_bebas']) {
    group(nama, () {
      test('setiap definisinya security definer', () {
        final semua = kepala(nama);
        expect(semua, isNotEmpty,
            reason: 'tidak ada berkas SQL yang mendefinisikan $nama');

        for (final (jalur, k) in semua) {
          expect(k, contains('security definer'),
              reason: '$jalur: $nama menulis ke resto_slug dengan hak '
                  'pemanggilnya. Tabel itu ber-RLS tanpa policy tulis, '
                  'jadi SELURUH pembuatan merchant gagal — dan '
                  'galatnya berbunyi seolah peran orangnya yang kurang');
        }
      });

      test('search_path-nya dikunci', () {
        for (final (jalur, k) in kepala(nama)) {
          expect(k, contains('set search_path to public'),
              reason: '$jalur: fungsi definer tanpa search_path terkunci '
                  'menjalankan nama tabel yang bisa dibelokkan '
                  'pemanggilnya, dengan hak pemiliknya');
        }
      });
    });
  }

  test('resto_slug tidak diberi policy tulis sebagai gantinya', () {
    for (final (jalur, isi) in berkas) {
      final kode = isi
          .split('\n')
          .where((l) => !l.trimLeft().startsWith('--'))
          .join('\n');
      if (!kode.contains('on resto_slug')) continue;

      for (final perintah in const [
        'for insert',
        'for update',
        'for delete',
        'for all',
      ]) {
        expect(kode.toLowerCase(), isNot(contains(perintah)),
            reason: '$jalur: policy tulis di resto_slug memberi setiap '
                'akun yang masuk kemampuan menyisipkan slug — dan slug '
                'menentukan QR meja mengarah ke merchant mana');
      }
    }
  });
}
