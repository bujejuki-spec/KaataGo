import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Owner boleh memperbarui pesanan restonya sendiri.
///
/// ── Yang dilaporkan ──────────────────────────────────────────────────
///
/// Pesanan di tab "Diproses" tidak bisa diselesaikan. Tombol "Tandai
/// Pesanan Selesai" ditekan, tidak ada reaksi apa pun, pesanannya tetap
/// di sana — sudah ribuan menit.
///
/// ── Sebabnya ─────────────────────────────────────────────────────────
///
/// Kebijakan "orders: employees update" menyebut admin, kasir, dan chef.
/// Owner tidak ada di situ, dan `is_resto_employee` mencocokkan perannya
/// persis — jadi UPDATE dari owner tidak mengenai satu baris pun.
///
/// PostgREST tidak menganggap itu kesalahan: baris yang tidak lolos
/// kebijakan bukan galat, ia cuma tidak ikut terpilih. Jawabannya 200,
/// aplikasinya menerima sukses, dan satu-satunya tanda bahwa tidak
/// terjadi apa-apa adalah pesanan yang masih di tempatnya.
///
/// Merchant yang karyawannya CUMA owner karena itu tidak punya seorang
/// pun yang bisa menutup pesanannya.
void main() {
  final hardening = File('supabase/rls_hardening.sql').readAsStringSync();
  final tambalan =
      File('supabase/owner_bisa_menutup_pesanan.sql').readAsStringSync();

  /// Isi kebijakan update pesanan di sebuah berkas SQL.
  String kebijakanUpdate(String sql) {
    final i = sql.indexOf('create policy "orders: employees update"');
    expect(i, greaterThan(0),
        reason: 'Kebijakannya tidak ketemu lagi — penjaga ini sudah '
            'tidak menjaga apa pun.');
    return sql.substring(i, sql.indexOf(';', i));
  }

  group('owner ada di daftar perannya', () {
    test('di berkas tambalannya', () {
      expect(kebijakanUpdate(tambalan), contains("'owner'"));
    });

    test('di berkas yang membentuk kebijakannya dari awal', () {
      // Kalau cuma tambalannya yang diperbaiki, proyek yang dibangun
      // ulang dari nol akan lahir dengan bug yang sama persis.
      expect(kebijakanUpdate(hardening), contains("'owner'"));
    });

    test('ketiga peran lama tetap ada', () {
      // Perbaikan yang diam-diam mencabut akses kasir akan terlihat
      // sebagai bug yang jauh lebih besar daripada yang diperbaikinya.
      for (final peran in ["'admin'", "'kasir'", "'chef'"]) {
        expect(kebijakanUpdate(hardening), contains(peran));
        expect(kebijakanUpdate(tambalan), contains(peran));
      }
    });

    test('using DAN with check, bukan salah satu', () {
      // `using` memilih baris mana yang boleh disentuh; `with check`
      // memeriksa hasilnya. Hanya salah satu berarti owner bisa memilih
      // barisnya lalu ditolak saat menyimpan — persis gejala yang sama.
      final k = kebijakanUpdate(tambalan);
      expect(k, contains('using ('));
      expect(k, contains('with check ('));
      expect("'owner'".allMatches(k).length, 2);
    });
  });

  group('yang sengaja TIDAK ikut dilonggarkan', () {
    test('menghapus pesanan tetap admin saja', () {
      // Menutup pesanan dan menghapusnya adalah dua hal berbeda, dan
      // tidak ada yang melaporkan owner butuh yang kedua. Pelonggaran
      // yang tidak diminta bukan perbaikan.
      expect(
          hardening, contains('''create policy "orders: admin delete" on orders
  for delete using (is_resto_employee(resto_id, array['admin']));'''));
      // Disebut di komentar tambalannya — sebagai hal yang sengaja
      // dibiarkan — tapi tidak boleh disentuh perintahnya.
      expect(tambalan, isNot(contains('create policy "orders: admin delete"')));
      expect(tambalan,
          isNot(contains('drop policy if exists "orders: admin delete"')));
    });

    test('pesanan menggantung tidak ditutup oleh skripnya', () {
      // Menutupnya dari skrip berarti menyatakan pesanan selesai tanpa
      // ada yang pernah memastikan makanannya keluar — dan yang
      // membaca itu nanti adalah laporan penjualan.
      expect(tambalan, isNot(contains("set kitchen_status")));
      expect(tambalan, isNot(contains('update orders')));
    });
  });

  group('kegagalannya tidak bisa terlihat dari aplikasi', () {
    test('layarnya memang sudah menampilkan galat kalau ada', () {
      // Penting untuk tidak salah menyalahkan sisi aplikasi: toast-nya
      // ada, dan memang tidak pernah muncul — karena tidak ada galat
      // yang dilempar sama sekali.
      final chef = File('lib/screens/chef_home_screen.dart').readAsStringSync();
      expect(chef, contains('Gagal menyimpan: '));
      expect(chef, contains('_repo.updateChecklist('));
    });
  });
}
