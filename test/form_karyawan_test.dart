import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Formulir karyawan: bisa digulir, dan menukar merchant tidak ditolak.
///
/// Penjaga ini membaca kode sebagai teks — dialognya kelas privat yang
/// tidak bisa dibangun dari berkas tes, dan merakitnya butuh Supabase.
void main() {
  final kode =
      File('lib/screens/employee_management_screen.dart').readAsStringSync();
  final rapat = kode.replaceAll(RegExp(r'\s+'), ' ');

  group('isinya bisa digulir', () {
    test('judul dan isinya duduk dalam satu penggulir', () {
      // SingleChildScrollView di dalam `content` saja tidak cukup:
      // dialognya sendiri tetap tumbuh melebihi layar begitu
      // merchantnya ditambah beberapa baris. Judulnya tertimpa kolom
      // pertama, dan saklar Aktif terdorong ke luar layar — ada, tapi
      // tidak bisa dicapai siapa pun.
      expect(rapat, contains('scrollable: true,'));
    });

    test('lebarnya mengikuti layar, tidak dipaku', () {
      // Dipaku 380, di ponsel sempit dialognya meluber ke samping.
      expect(rapat, contains('MediaQuery.sizeOf(context).width - 128'));
      expect(rapat, contains('.clamp(240.0, 380.0)'));
    });
  });

  group('menukar merchant tidak ditolak sebagai duplikat', () {
    // Orang yang memegang Warung A dan Kopi B, lalu menghapus baris
    // Kopi B dan mengubah baris Warung A jadi Kopi B — satu-satunya
    // cara memindahkannya — dulu ditolak: baris Kopi B yang mau
    // dibuang masih memegang tempatnya saat baris Warung A diubah ke
    // sana.
    test('penempatan yang dicabut dibuang SEBELUM yang baru dipasang', () {
      // Penyamaannya pindah ke repositori sejak penempatan punya
      // tabelnya sendiri. Urutannya tetap yang menentukan: memasang
      // dulu berarti baris yang justru sedang menunggu dibuang masih
      // memegang tempatnya, dan perpindahannya ditolak sebagai
      // duplikat.
      final repo = File('lib/db/employee_repository.dart')
          .readAsStringSync()
          .replaceAll(RegExp(r'\s+'), ' ');
      final iCabut = repo.indexOf("if (restoIds.contains(e.key)) continue;");
      final iPasang = repo.indexOf("if (hidup.containsKey(resto)) continue;");
      expect(iCabut, greaterThan(-1), reason: 'gelung cabut tidak ditemukan');
      expect(iPasang, greaterThan(-1), reason: 'gelung pasang tidak ditemukan');
      expect(iCabut, lessThan(iPasang),
          reason: 'cabut harus lebih dulu, kalau tidak tukar merchant ditolak');
    });

    test('penghapusannya cuma penanda, jadi bisa dibatalkan', () {
      // Yang membuat urutan ini aman: barisnya tidak benar-benar
      // dibuang, dan keunikan email+merchant hanya berlaku untuk baris
      // yang hidup — jadi tempatnya langsung bebas.
      final repo = File('lib/db/employee_repository.dart').readAsStringSync();
      expect(repo.replaceAll(RegExp(r'\s+'), ' '),
          contains("update({'is_delete': 1}).eq('id', id)"));
      expect(
          File('supabase/resto_uuid_employee_resto.sql').readAsStringSync(),
          contains(
              'on employee_resto (employee_uuid, resto_uuid) where is_delete = 0'));
    });
  });

  test('galat duplikat tetap diterjemahkan', () {
    // Urutan baru menghapus sebab yang paling sering, bukan semuanya:
    // email yang memang sudah dipakai orang lain di merchant itu tetap
    // bentrok, dan yang mengalaminya butuh kalimat, bukan nama indeks.
    expect(rapat, contains('employees_email_resto_uidx'));
    expect(rapat, contains('sudah terdaftar di'));
  });
}
