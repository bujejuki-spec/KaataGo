import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pos_app/utils/pesan_galat.dart';

/// Kalimat yang ditulis untuk dibaca kasir harus sampai ke kasir.
///
/// ── Kejadian yang membuat berkas ini ada ────────────────────────────
///
/// Kasir mengubah pesanan pelanggan, menekan simpan, dan membaca
/// "Gagal menyimpan perubahan: Terjadi gangguan sesaat. Coba lagi
/// sebentar lagi." Ia mencoba lagi. Ditolak persis sama.
///
/// Yang sebenarnya dikatakan server: "Pesanan ini sudah cancelled.
/// Isinya tidak bisa diubah lagi." — kalimat yang menjawab seluruh
/// kebingungannya, dibuang oleh penyaring galat satu baris sebelum
/// sampai ke layar.
///
/// Dua layar bahkan menulis komentar bahwa kalimat SQL itulah yang
/// perlu dibaca orangnya, lalu memanggil pesanGalat yang membuangnya.
String _postgrest(String pesan, String kode) =>
    'PostgrestException(message: $pesan, code: $kode, details: Bad Request, '
    'hint: null)';

void main() {
  group('P0001 diloloskan', () {
    test('pesanan yang sudah dibatalkan menyebutkan sebabnya', () {
      expect(
        pesanAturan(_postgrest(
            'Pesanan ini sudah cancelled. Isinya tidak bisa diubah lagi.',
            'P0001')),
        'Pesanan ini sudah cancelled. Isinya tidak bisa diubah lagi.',
      );
    });

    test('penolakan izin dari SQL kita sendiri ikut lolos', () {
      expect(
        pesanAturan(_postgrest(
            'Hanya kasir, admin, atau owner merchant ini yang bisa '
            'mengubahnya.',
            'P0001')),
        contains('Hanya kasir'),
      );
    });

    test('pesanan kosong', () {
      expect(
        pesanAturan(_postgrest(
            'Pesanan tidak boleh kosong. Batalkan pesanannya kalau memang '
            'batal.',
            'P0001')),
        startsWith('Pesanan tidak boleh kosong'),
      );
    });
  });

  group('selain P0001 tetap disaring', () {
    // Kalimat 42501 dikarang Postgres dan menyebut nama tabel. Itu
    // peta skema, bukan kalimat untuk kasir.
    test('permission denied 42501 TIDAK lolos', () {
      expect(pesanAturan(_postgrest('permission denied for table employees',
          '42501')), isNull);
    });

    test('duplicate key 23505 TIDAK lolos', () {
      expect(
          pesanAturan(_postgrest(
              'duplicate key value violates unique constraint '
              '"level_groups_resto_id_name_key"',
              '23505')),
          isNull);
    });

    test('galat realtime TIDAK lolos', () {
      expect(
          pesanAturan('RealtimeSubscribeException(status: channelError, '
              'details: table: orders, filters: [{"resto_id", "eq", '
              '"f0ba76a8-28cd-404d-b714-43713205c81b"}])'),
          isNull);
    });

    test('null dan teks biasa', () {
      expect(pesanAturan(null), isNull);
      expect(pesanAturan('galat berupa teks biasa'), isNull);
      expect(pesanAturan(42), isNull);
    });

    // Isi galat diatur pihak lain: yang bentuknya tidak kita kenali
    // dibuang, bukan ditebak.
    test('P0001 yang membawa jejak galat dibuang', () {
      expect(
          pesanAturan(_postgrest(
              'StateError(kolom rahasia_internal tidak ada)', 'P0001')),
          isNull);
    });

    test('P0001 yang kepanjangan dibuang', () {
      expect(pesanAturan(_postgrest('x' * 250, 'P0001')), isNull);
    });
  });

  group('layar memakainya', () {
    test('checkout menyimpan perubahan memakai pesanAturan', () {
      final kode = File('lib/screens/checkout_screen.dart').readAsStringSync();
      expect(kode, contains('pesanAturan(e) ?? pesanGalat(e)'));
    });

    // Komentarnya sudah lama berbunyi "kalimatnya datang dari SQL dan
    // sudah ditulis untuk dibaca orangnya" — sekarang kodenya setuju.
    test('pending payment memakai pesanAturan', () {
      final kode =
          File('lib/screens/pending_payment_screen.dart').readAsStringSync();
      expect(kode, contains('pesanAturan(e) ?? pesanGalat(e)'));
    });
  });
}
