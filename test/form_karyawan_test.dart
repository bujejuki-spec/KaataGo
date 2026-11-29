import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Formulir karyawan: isinya bisa digulir, dan galat duplikat terbaca.
///
/// Penjaga ini membaca kode sebagai teks — dialognya kelas privat yang
/// tidak bisa dibangun dari berkas tes, dan merakitnya butuh Supabase.
void main() {
  final rapat = File('lib/screens/employee_management_screen.dart')
      .readAsStringSync()
      .replaceAll(RegExp(r'\s+'), ' ');

  test('judul dan isinya duduk dalam satu penggulir', () {
    // SingleChildScrollView di dalam `content` saja tidak cukup:
    // dialognya sendiri tetap tumbuh melebihi layar begitu merchantnya
    // ditambah beberapa baris. Judulnya tertimpa kolom pertama, dan
    // saklar Aktif terdorong ke luar layar — ada, tapi tidak bisa
    // dicapai siapa pun.
    expect(rapat, contains('scrollable: true,'));
  });

  test('lebarnya mengikuti layar, tidak dipaku', () {
    // Dipaku 380, di ponsel sempit dialognya meluber ke samping.
    expect(rapat, contains('MediaQuery.sizeOf(context).width - 128'));
    expect(rapat, contains('.clamp(240.0, 380.0)'));
  });

  test('baris yang dihapus dibuang SEBELUM yang lain disimpan', () {
    // Orang yang memegang Warung A dan Kopi B, lalu menghapus baris
    // Kopi B dan mengubah baris Warung A jadi Kopi B — satu-satunya
    // cara memindahkannya — dulu ditolak sebagai duplikat: baris Kopi B
    // yang mau dibuang masih memegang tempatnya saat baris Warung A
    // diubah ke sana.
    final iHapus = rapat.indexOf('for (final id in _idAwal)');
    final iSimpan =
        rapat.indexOf('for (final b in disimpan) { await _repo.upsert(');
    expect(iHapus, greaterThan(-1), reason: 'gelung hapus tidak ditemukan');
    expect(iSimpan, greaterThan(-1), reason: 'gelung simpan tidak ditemukan');
    expect(iHapus, lessThan(iSimpan),
        reason: 'hapus harus lebih dulu, kalau tidak tukar merchant ditolak');
  });

  test('galat duplikat diterjemahkan jadi kalimat', () {
    // Yang muncul sebelum ini PostgrestException mentah beserta nama
    // indeksnya — benar secara teknis, dan tidak memberi tahu siapa pun
    // apa yang harus dilakukan.
    expect(rapat, contains('employees_email_resto_uidx'));
    expect(rapat, contains('sudah terdaftar di'));
  });
}
