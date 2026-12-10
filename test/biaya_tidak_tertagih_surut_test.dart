import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Menyalakan biaya layanan hari ini tidak menagih kemarin.
///
/// ── Kasusnya ────────────────────────────────────────────────────────
///
/// Resto berjualan hari ke-1 sampai ke-7 tanpa biaya layanan. Hari
/// ke-8 biayanya dinyalakan. Yang boleh muncul di tagihan hanya hari
/// ke-8 dan seterusnya; tujuh hari pertama tidak dihitung sama sekali.
///
/// Ini bukan kasus karangan. Kaata Teman Jajan berjualan sejak
/// Agustus dan biayanya baru dinyalakan 9 Desember: 71 pesanan tanpa
/// biaya, 2 dengan biaya.
///
/// ── Kenapa sekarang benar ───────────────────────────────────────────
///
/// Biayanya DIBEKUKAN di barisnya sendiri saat pesanan dibuat —
/// `before insert`, memakai setelan yang berlaku detik itu. Pesanan
/// hari ke-3 menyimpan angka nol selamanya, dan menyalakan biaya di
/// hari ke-8 tidak menyentuh baris yang sudah ada.
///
/// Kalau sebaliknya — dihitung saat tagihan dibentuk, dari setelan
/// yang berlaku SAAT ITU — tujuh hari pertama ikut tertagih, dan
/// merchant menerima tagihan atas masa ketika dia belum berlangganan
/// apa pun.
///
/// ── Dua kata yang bisa merusaknya ───────────────────────────────────
///
/// `or update` pada pemicunya: tiap pesanan lama yang disentuh ulang —
/// ditandai lunas, diubah statusnya — akan menghitung ulang biayanya
/// dengan setelan hari ini.
///
/// Pengisian ulang tanpa penjaga: satu `update orders set
/// app_fee_accrued = ...` tanpa `is null` menulis ulang seluruh
/// riwayat sekaligus.
///
/// Keduanya tidak akan terlihat sebagai galat. Yang terlihat adalah
/// tagihan yang jumlahnya naik, dan tidak ada yang tahu kenapa.
void main() {
  final berkas = Directory('supabase')
      .listSync()
      .whereType<File>()
      .where((f) => f.path.endsWith('.sql'))
      .toList();

  test('pemicunya hanya saat pesanan DIBUAT', () {
    var ditemukan = 0;

    for (final f in berkas) {
      final sql = f.readAsStringSync();
      for (final m
          in RegExp('create trigger trg_set_order_app_fee').allMatches(sql)) {
        ditemukan++;
        final titik = sql.indexOf(';', m.start);
        final isi = sql.substring(m.start, titik < 0 ? sql.length : titik);

        expect(isi, contains('before insert'),
            reason: '${f.path}: biayanya tidak lagi dibekukan saat '
                'pesanan dibuat');
        expect(isi.toLowerCase(), isNot(contains('update')),
            reason: '${f.path}: pemicunya ikut jalan saat pesanan '
                'DIUBAH. Tiap pesanan lama yang disentuh ulang akan '
                'menghitung ulang biayanya dengan setelan hari ini — '
                'jadi menyalakan biaya hari ini menagih kemarin');
      }
    }

    expect(ditemukan, greaterThan(0),
        reason: 'pemicunya tidak ada lagi di supabase/. Namanya '
            'berubah, dan penjaga ini tidak memeriksa apa pun');
  });

  test('pengisian ulang hanya menyentuh baris yang belum punya angka', () {
    final bolong = <String>[];

    for (final f in berkas) {
      final sql = f.readAsStringSync();
      for (final m in RegExp(r'update\s+orders\b', caseSensitive: false)
          .allMatches(sql)) {
        final titik = sql.indexOf(';', m.start);
        final isi = sql.substring(m.start, titik < 0 ? sql.length : titik);
        // Yang MENULISINYA, bukan yang cuma menyebutnya di `where`.
        //
        // Versi pertama tes ini menandai pembaruan yang membaca
        // app_fee_accrued untuk memilih baris — dan itu justru
        // pembaruan yang benar. Penjaga yang menuduh kode yang benar
        // akan dimatikan orang, lalu yang salah ikut lolos.
        if (!RegExp(r'set\s+app_fee_accrued\s*=').hasMatch(isi)) continue;

        // Penjaganya boleh salah satu: hanya yang belum punya angka,
        // atau hanya yang biayanya sudah pernah dipungut dari
        // pelanggan. Yang tidak boleh adalah tanpa keduanya.
        final dijaga = isi.contains('app_fee_accrued is null') ||
            isi.contains('app_fee_amount, 0) > 0');
        if (!dijaga) bolong.add(f.path);
      }
    }

    expect(bolong, isEmpty,
        reason: 'pengisian ulang ini menulis app_fee_accrued tanpa '
            'penjaga, jadi ia bisa mengarang biaya untuk pesanan yang '
            'tidak pernah punya — seluruh riwayat sebelum biayanya '
            'dinyalakan ikut tertagih:\n  ${bolong.join('\n  ')}');
  });

  test('penjumlahan tagihan melewati pesanan tanpa biaya', () {
    // Baris berangka nol tidak boleh ikut terbawa sebagai "belum
    // ditagih" — kalau ikut, ia akan ditandai milik tagihan hari ini
    // dan riwayat tujuh hari pertama kehilangan tanda "tidak pernah
    // ditagih" yang membedakannya.
    final f = File('supabase/akrual_ditandai_di_pesanan.sql');
    expect(f.existsSync(), isTrue);

    final sql = f.readAsStringSync();
    expect(sql, contains('coalesce(o.app_fee_accrued, 0) > 0'),
        reason: 'penjumlahannya ikut menghitung pesanan berangka nol');
  });
}
