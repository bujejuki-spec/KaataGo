import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Owner boleh mengurus katalog dan profil merchantnya sendiri.
///
/// ── Yang terjadi ────────────────────────────────────────────────────
///
/// Sate Marwadi punya produk di HP pemiliknya dan NOL produk di
/// server. Pelanggan yang memindai QR-nya melihat menu kosong.
///
/// Kebijakan tulis produk berbunyi `is_resto_employee(resto_id,
/// array['admin','kasir'])`. Sate Marwadi hanya punya akun ber-role
/// `owner`, jadi tiap penyimpanan produk ditolak server.
///
/// Daftar peran itu tumbuh dari pembagian tugas HARIAN — admin
/// mengelola, kasir melayani — dan owner tidak pernah ikut ditulis
/// karena sehari-hari dia memang tidak mengetik menu. Sampai dia
/// merchant hari pertama yang belum punya siapa-siapa selain dirinya.
/// Merchant baru SELALU dalam keadaan itu, jadi yang paling terkena
/// justru yang paling tidak punya cara untuk tahu.
///
/// ── Kenapa tesnya membaca SEMUA berkas ──────────────────────────────
///
/// Memperbaiki kebijakannya di database saja tidak cukup. Enam berkas
/// SQL lain mendefinisikan kebijakan yang sama, dan `create policy`
/// yang didahului `drop policy if exists` MENGGANTI, bukan
/// menggabungkan. Menjalankan ulang salah satunya — demi alasan lain
/// yang sama sekali tidak berhubungan — akan menghapus `owner` lagi
/// tanpa sepatah kata, dan kegagalannya baru terasa berhari-hari
/// kemudian lewat pelanggan yang melihat menu kosong.
///
/// Itu pola yang sama dengan yang tercatat di TSD §15.9, dan di sini
/// akibatnya tidak terlihat sampai ada yang kehilangan pesanan.
void main() {
  /// Kebijakan yang mengurus KATALOG dan PROFIL merchant.
  ///
  /// Tabel keuangan sengaja tidak ada di sini — cash_deposits,
  /// expenses, petty_cash_entries, gateway_settlements — karena itu
  /// menyangkut uang dan pemisahan tugas, dan keputusannya terpisah.
  const wajibOwner = <String>[
    'products: employees insert',
    'products: employees update',
    'products: employees delete',
    'level_groups: admin write',
    'promo_banners: admin manage',
    'restaurants: admin or super_admin update',
    'announcements: resto admin general',
    'announcements: resto admin delete own',
  ];

  /// Badan sebuah `create policy`, dari namanya sampai titik koma yang
  /// menutupnya.
  String badan(String sql, int mulai) {
    final titik = sql.indexOf(';', mulai);
    return sql.substring(mulai, titik < 0 ? sql.length : titik);
  }

  test('tiap definisi kebijakan katalog menyebut owner', () {
    final bolong = <String>[];
    var ditemukan = 0;

    for (final f in Directory('supabase')
        .listSync()
        .whereType<File>()
        .where((f) => f.path.endsWith('.sql'))) {
      final sql = f.readAsStringSync();

      for (final nama in wajibOwner) {
        for (final m in RegExp('create policy "${RegExp.escape(nama)}"')
            .allMatches(sql)) {
          ditemukan++;
          final isi = badan(sql, m.start);
          // Kebijakan ini boleh tidak menyebut peran sama sekali kalau
          // ia memang tidak memakai is_resto_employee — yang dijaga
          // adalah daftar perannya, bukan keberadaannya.
          if (!isi.contains('is_resto_employee')) continue;
          if (!isi.contains("'owner'")) {
            bolong.add('${f.path} — $nama');
          }
        }
      }
    }

    expect(ditemukan, greaterThan(0),
        reason: 'tidak satu pun kebijakan ini ditemukan di supabase/. '
            'Namanya berubah, dan penjaga ini jadi tidak memeriksa '
            'apa pun.');

    expect(bolong, isEmpty,
        reason: 'kebijakan ini mengecualikan owner. Menjalankan ulang '
            'berkasnya akan membuat pemilik merchant tidak bisa '
            'menyimpan menunya sendiri — dan penolakannya tidak muncul '
            'di layar mana pun, cuma di debugPrint:\n  '
            '${bolong.join('\n  ')}');
  });

  test('perbaikannya punya berkasnya sendiri', () {
    // Tambalan yang cuma tersebar di berkas lama tidak bisa dijalankan
    // ulang sebagai satu kesatuan di proyek Supabase yang baru.
    final f = File('supabase/owner_boleh_mengurus_merchantnya.sql');
    expect(f.existsSync(), isTrue);

    final sql = f.readAsStringSync();
    for (final nama in wajibOwner) {
      expect(sql, contains('create policy "$nama"'),
          reason: '$nama tidak ikut diperbaiki di berkas utamanya');
    }

    // Buktinya ikut, bukan cuma perubahannya.
    expect(sql, contains('sisa_tanpa_owner'));
  });

  test('tabel keuangan tidak ikut terbawa', () {
    // Kalau suatu saat owner memang diberi akses ke tabel keuangan,
    // itu keputusan tersendiri yang harus ditulis sebagai keputusan —
    // bukan efek samping dari memperbaiki menu yang kosong.
    final sql = File('supabase/owner_boleh_mengurus_merchantnya.sql')
        .readAsStringSync();
    for (final tabel in const [
      'cash_deposits',
      'petty_cash_entries',
      'gateway_settlements',
    ]) {
      expect(sql, isNot(contains('on $tabel')),
          reason: '$tabel ikut diubah di berkas yang judulnya soal '
              'katalog merchant');
    }
  });
}
