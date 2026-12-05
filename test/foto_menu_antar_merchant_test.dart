import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Foto menu merchant A tidak boleh dihapus karena merchant B dibuka.
///
/// ── Yang dilaporkan ──────────────────────────────────────────────────
///
/// "Gambar ini kok tiba-tiba hilang, di 3 menu ini." Tiga menu yang
/// fotonya ADA di server — baris `product_photos` berisi JPEG 80-an KB —
/// tapi di aplikasi tampil kotak kosong. Menu keempat di layar yang sama
/// tetap bergambar, dan bedanya cuma satu: yang itu memakai `photo_url`
/// lama, yang tidak lewat simpanan ini sama sekali.
///
/// ── Rantainya ────────────────────────────────────────────────────────
///
/// 1. Buka merchant A → fotonya diambil, `_sudahMuat` berisi A.
/// 2. Pindah ke merchant B → `penanda` cuma memuat foto B. Langkah
///    pembersihan berjalan atas SELURUH simpanan lokal, jadi foto A
///    dianggap "sudah tidak ada di server" dan dihapus — dari perangkat
///    dan dari ingatan.
/// 3. Kembali ke A → `_sudahMuat` masih berisi A, jadi `muat()` pulang
///    lebih awal. Tidak ada yang diambil, dan tidak ada yang tersisa.
///
/// Menunya kosong sampai aplikasinya dimatikan, tanpa satu pun galat.
/// Yang melihatnya cuma merchant dengan lebih dari satu cabang, dan
/// fotonya kembali sendiri begitu aplikasi dibuka ulang — gejala yang
/// hampir mustahil dilaporkan dengan tepat.
void main() {
  final repo = File('lib/db/foto_menu_repository.dart').readAsStringSync();
  final db = File('lib/db/database_helper.dart').readAsStringSync();

  group('pembersihan hanya menyentuh merchant yang sedang dibuka', () {
    test('penghapusan disaring pemiliknya', () {
      expect(repo, contains('if (e.value.restoId != restoId) continue;'),
          reason: 'Pembersihan masih berjalan atas seluruh simpanan — '
              'foto merchant lain ikut terhapus.');
    });

    test('pemiliknya ikut dicatat saat menulis', () {
      // Tanpa ini penyaringan di atas tidak punya apa pun untuk
      // disaring: semua baris akan ber-restoId null selamanya.
      expect(repo, contains('restoId: restoId)'));
      expect(repo, contains("'resto_id': restoId,"));
      expect(repo, contains("restoId: r['resto_id'] as String?"));
    });

    test('baris lama tanpa pemilik tidak dihapus', () {
      // null berarti "belum diketahui punya siapa". Dihapus, pemutakhiran
      // aplikasi sendiri yang mengosongkan menu orang.
      //
      // Dijaga lewat perbandingan di atas: null != restoId, jadi
      // `continue` — barisnya dilewati, bukan dihapus.
      expect(repo, isNot(contains('e.value.restoId == null')),
          reason: 'Jangan diperlakukan khusus — null sudah aman karena '
              'tidak pernah sama dengan restoId mana pun.');
    });
  });

  group('skema lokal', () {
    test('kolom pemiliknya ada, di pemasangan baru maupun lama', () {
      expect(db, contains('resto_id TEXT'));
      expect(db, contains("ALTER TABLE foto_menu ADD COLUMN resto_id TEXT"));
    });

    test('versinya naik, kalau tidak upgrade-nya tidak pernah jalan', () {
      final versi = int.parse(
          RegExp(r'version: (\d+)').firstMatch(db)!.group(1)!);
      expect(versi, greaterThanOrEqualTo(19));
      expect(db, contains('if (oldVersion < 19) {'));
    });
  });

  group('kegagalannya meninggalkan jejak', () {
    test('foto yang gagal dimuat dicatat, bukan hilang diam-diam', () {
      // Menu tanpa gambar karena gagal memuat terlihat PERSIS sama
      // dengan menu yang memang belum diberi foto.
      final provider =
          File('lib/providers/product_provider.dart').readAsStringSync();
      expect(provider, contains('foto menu gagal dimuat'));
    });
  });
}
