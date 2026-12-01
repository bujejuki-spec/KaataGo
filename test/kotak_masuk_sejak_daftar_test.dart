import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pos_app/db/announcement_repository.dart';

/// Yang baru mendaftar tidak mewarisi kabar lama.
///
/// Kotak masuk yang isinya sudah basi sejak detik pertama — versi yang
/// sudah lama terpasang, promo yang sudah lewat, gangguan yang sudah
/// selesai sebelum dia mengenal aplikasi ini — adalah kotak masuk yang
/// tidak pernah dibuka lagi.
Map<String, dynamic> umum(String iso) =>
    {'id': iso, 'created_at': iso};

void main() {
  final daftar = DateTime.utc(2026, 11, 30, 10);

  final rows = [
    umum('2026-11-30T12:00:00Z'), // sesudah daftar
    umum('2026-11-30T10:00:00Z'), // tepat saat daftar
    umum('2026-11-29T23:59:00Z'), // sebelum daftar
    umum('2026-01-01T00:00:00Z'), // jauh sebelum daftar
  ];

  test('kabar sebelum dia punya akun tidak masuk', () {
    final hasil = saringSejakDaftar(rows, daftar);
    expect(hasil.map((r) => r['id']), [
      '2026-11-30T12:00:00Z',
      '2026-11-30T10:00:00Z',
    ]);
  });

  test('yang terbit tepat saat dia mendaftar tetap masuk', () {
    // Batasnya inklusif. Pengumuman yang terbit di detik yang sama
    // dengan pendaftarannya lebih mungkin menyambutnya daripada
    // mendahuluinya — dan membuangnya berarti kabar selamat datang
    // yang tidak pernah sampai.
    final hasil = saringSejakDaftar([umum('2026-11-30T10:00:00Z')], daftar);
    expect(hasil, hasLength(1));
  });

  test('akun lama tetap melihat seluruh riwayatnya', () {
    // Penyaringan ini tidak boleh mengosongkan kotak masuk orang yang
    // sudah lama memakai aplikasinya.
    final lama = DateTime.utc(2025, 1, 1);
    expect(saringSejakDaftar(rows, lama), hasLength(rows.length));
  });

  test('tamu tidak disaring sama sekali', () {
    // Sebagian besar pelanggan resto memang tidak login. Menyaring
    // mereka berarti mengosongkan kotak masuk setiap orang yang tidak
    // punya akun.
    expect(saringSejakDaftar(rows, null), hasLength(rows.length));
  });

  test('baris tanpa waktu terbit tetap terlihat', () {
    // Menyembunyikannya diam-diam lebih buruk daripada menampilkan
    // satu kabar lama: yang hilang tidak akan pernah dicari.
    final hasil = saringSejakDaftar([
      {'id': 'kosong'},
      {'id': 'ngawur', 'created_at': 'bukan tanggal'},
    ], daftar);
    expect(hasil, hasLength(2));
  });

  test('zona waktu tidak menggeser batasnya', () {
    // created_at dari Postgres datang dalam UTC; waktu daftar yang
    // dibaca sebagai waktu lokal akan menggeser batasnya tujuh jam di
    // WIB — cukup untuk menelan pengumuman sepagi itu.
    expect(waktuTerbit({'created_at': '2026-11-30T10:00:00Z'})!.isUtc, isTrue);
    expect(
      waktuTerbit({'created_at': '2026-11-30T17:00:00+07:00'}),
      DateTime.utc(2026, 11, 30, 10),
    );
  });

  group('ketiga pintunya memakai saringan yang sama', () {
    final kode = File('lib/db/announcement_repository.dart')
        .readAsStringSync()
        .replaceAll(RegExp(r'\s+'), ' ');

    test('kotak masuk karyawan, pelanggan, dan kabar versi terbaru', () {
      // Satu pintu yang terlewat sudah cukup: lencana merah di ikon
      // kotak masuk dihitung dari daftar yang sama.
      expect(kode.split('_sejakDaftar(').length - 1, greaterThanOrEqualTo(4));
    });

    test('batasnya jejak PALING AWAL, bukan umur akun saja', () {
      // Umur akun saja runtuh saat pindah proyek Supabase: akun
      // sengaja tidak ikut dipindahkan, jadi semua orang terhitung
      // dibuat hari pindah — dan seluruh pengumuman yang lebih tua
      // tersaring habis, termasuk pengumuman tentang perpindahan itu
      // sendiri.
      expect(kode, contains('currentUser'));
      expect(kode, contains("from('employees') .select('created_date')"));
      expect(kode, contains("from('orders') .select('created_at')"));
      expect(kode, contains('a.isBefore(b) ? a : b'));
    });

    test('jejak yang gagal dibaca tidak mengosongkan kotak masuk', () {
      // Jejak yang tidak terbaca paling jauh berarti satu kabar lama
      // ikut tampil; galat yang naik mengosongkan seluruhnya.
      final i = kode.indexOf('Future<DateTime?> _sejakDikenal()');
      expect('catch (_) {}'.allMatches(kode.substring(i, i + 1600)).length,
          greaterThanOrEqualTo(2));
    });
  });
}
