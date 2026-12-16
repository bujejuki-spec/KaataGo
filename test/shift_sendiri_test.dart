import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Shift kasir: siapa yang boleh menutup, dan apa yang terbuka sebelum
/// shiftnya dibuka.
void main() {
  final sql = File('supabase/tutup_shift_sendiri.sql').readAsStringSync();
  final layar =
      File('lib/screens/cashier_shift_screen.dart').readAsStringSync();
  final repo = File('lib/db/cashier_shift_repository.dart').readAsStringSync();

  group('yang membuka, itu yang menutup', () {
    // Menutup shift berarti menghitung uang laci dan menandatangani
    // selisihnya — dan selisih itu tercatat atas nama kasirnya, lalu
    // jadi tagihan atas namanya kalau kurang. Atasan yang menutup shift
    // orang lain membuat tagihan atas nama orang yang tidak ada di sana
    // saat uangnya dihitung.
    test('atasan pun tidak bisa menutup shift orang lain', () {
      expect(
          sql,
          contains(
              "lower(v_email) <> lower(coalesce(v_shift.employee_email, ''))"));
      final blok =
          sql.substring(sql.indexOf('create or replace function close_shift'));
      expect(blok, isNot(contains("array['owner', 'finance', 'admin']")));
    });

    test('pesannya menyebut siapa yang bisa menutupnya', () {
      expect(sql, contains('Hanya dia yang bisa menutupnya'));
    });

    test('tombol tutupnya hilang untuk shift orang lain', () {
      expect(layar, contains('_shiftMilikSaya'));
      expect(layar, contains('(s != null && !_shiftMilikSaya)'));
    });

    // Tanpa kalimat ini, Owner yang membuka layar ini mengira tombolnya
    // hilang karena rusak.
    test('alasannya dikatakan, bukan cuma tombolnya hilang', () {
      expect(layar, contains('yang bisa menutup shift ini'));
    });
  });

  group('riwayatnya sehari, bukan seluruhnya', () {
    test('tanggalnya wajib disebut saat meminta', () {
      expect(repo, contains('required DateTime tanggal'));
      expect(repo, contains("gte('opened_at'"));
      expect(repo, contains("lt('opened_at'"));
    });

    // Shift yang ditutup jam sebelas malam tercatat hari itu juga,
    // bukan besok.
    test('batas harinya WIB, bukan UTC', () {
      expect(repo, contains('const Duration(hours: 7)'));
    });

    test('layarnya mulai dari hari ini dan punya pemilih tanggal', () {
      expect(layar, contains('_tanggalRiwayat = DateTime.now()'));
      expect(layar, contains('showDatePicker'));
      expect(layar, contains('Kembali ke hari ini'));
    });
  });

  // Grup 'beranda kasir menunggu shift dibuka' DIBUANG.
  //
  // Ia mengawal gerbang yang menyembunyikan menu kasir sampai ada shift
  // terbuka — dan gerbang itu sendiri yang jadi masalahnya: di seluruh
  // database tidak ada satu pun shift terbuka, jadi tidak ada satu pun
  // kasir yang melihat menunya. Penggantinya
  // `test/menu_kasir_tanpa_gerbang_shift_test.dart`, yang justru
  // melarang gerbangnya kembali.
  //
  // Yang masih dijaga dari grup lama: pil mengambangnya tetap
  // menjelaskan kenapa shift perlu dibuka.
  group('pil shift mengambang', () {
    test('alasannya dijelaskan di pilnya', () {
      final pil =
          File('lib/widgets/shift_berjalan_banner.dart').readAsStringSync();
      expect(pil, contains('Buka shift dulu'));
    });
  });
}
