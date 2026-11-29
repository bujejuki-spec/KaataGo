import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pos_app/models/employee.dart';

/// Jejak waktu dan hapus yang bisa dibatalkan di tabel employees.
String _rapat(String s) => s.replaceAll(RegExp(r'\s+'), ' ');
String _kode(String path) {
  final isi = File(path).readAsStringSync();
  // Komentar dibuang dulu. Tanpa ini, penjaga bisa lolos hanya karena
  // kalimat yang dicarinya kebetulan ditulis di komentar.
  final tanpa = isi
      .split('\n')
      .where((l) => !l.trimLeft().startsWith('//') && !l.trimLeft().startsWith('--'))
      .join('\n');
  return _rapat(tanpa);
}

void main() {
  group('model membaca keempat kolomnya', () {
    final e = Employee.fromMap({
      'id': 'x',
      'email': 'budi@contoh.id',
      'name': 'Budi',
      'role': 'kasir',
      'resto_id': 'r1',
      'created_date': '2026-01-05T03:00:00Z',
      'updated_date': '2026-11-20T03:00:00Z',
      'last_login': '2026-11-28T03:00:00Z',
      'is_delete': 0,
    });

    test('tanggalnya terbaca sebagai waktu, bukan teks', () {
      expect(e.createdDate, isA<DateTime>());
      expect(e.createdDate!.toUtc().year, 2026);
      expect(e.lastLogin!.toUtc().day, 28);
      expect(e.updatedDate!.toUtc().month, 11);
    });

    test('is_delete 0 berarti masih ada', () => expect(e.isDeleted, isFalse));

    test('is_delete 1 berarti terhapus', () {
      final d = Employee.fromMap({
        'email': 'a@b.c',
        'role': 'kasir',
        'resto_id': 'r1',
        'is_delete': 1,
      });
      expect(d.isDeleted, isTrue);
    });

    test('baris lama tanpa kolomnya dianggap HIDUP, bukan terhapus', () {
      // Baris dari sebelum migrasinya jalan tidak punya is_delete.
      // Dibaca sebagai terhapus, seluruh karyawan yang terdaftar
      // sebelum pembaruan ini akan hilang dari layar sekaligus.
      final lama = Employee.fromMap(
          {'email': 'a@b.c', 'role': 'kasir', 'resto_id': 'r1'});
      expect(lama.isDeleted, isFalse);
      expect(lama.createdDate, isNull);
      expect(lama.lastLogin, isNull);
    });
  });

  group('toMap tidak mengirim waktu buatan perangkat', () {
    // Jam ponsel kasir bisa mundur dua hari. Dikirim dari sini,
    // "terakhir diubah" akan tertulis di belakang perubahan yang sudah
    // tersimpan — dan created_date bisa tertimpa seluruhnya oleh satu
    // UPDATE yang membawa seluruh baris.
    final map = Employee(
      email: 'a@b.c',
      name: 'A',
      role: 'kasir',
      restoId: 'r1',
      createdDate: DateTime(2020),
      lastLogin: DateTime(2020),
    ).toMap();

    test('created_date tidak dikirim', () =>
        expect(map.containsKey('created_date'), isFalse));
    test('updated_date tidak dikirim', () =>
        expect(map.containsKey('updated_date'), isFalse));
    test('last_login tidak dikirim', () =>
        expect(map.containsKey('last_login'), isFalse));
    test('is_delete dikirim sebagai angka 0/1, bukan boolean', () {
      expect(map['is_delete'], 0);
      expect(
          Employee(
                  email: 'a@b.c',
                  name: 'A',
                  role: 'kasir',
                  restoId: 'r1',
                  isDeleted: true)
              .toMap()['is_delete'],
          1);
    });
  });

  group('hapus hanya menandai', () {
    final repo = _kode('lib/db/employee_repository.dart');

    test('tidak ada DELETE sungguhan ke employees', () {
      expect(repo, isNot(contains(".delete().eq('id'")));
      expect(repo, contains("update({'is_delete': 1}).eq('id', id)"));
    });

    test('ada jalan kembalinya', () {
      expect(repo, contains("update({'is_delete': 0})"));
      expect(repo, contains('Future<void> kembalikan('));
    });

    test('daftar yang hidup menyaring penandanya', () {
      // Dua daftar: semua karyawan, dan per merchant. Yang terlewat
      // akan menampilkan orang yang sudah dihapus seolah masih bekerja.
      expect(repo.split("eq('is_delete', 0)").length - 1,
          greaterThanOrEqualTo(2));
    });
  });

  test('yang dihapus tidak bisa ikut masuk', () {
    // Tanpa saringan ini, penghapusan hanya menyembunyikan orangnya
    // dari yang menghapusnya — aksesnya sendiri tetap hidup.
    expect(_kode('lib/providers/auth_provider.dart'),
        contains("eq('email', email) .eq('is_delete', 0)"));
  });

  test('jam masuk dicap sesudah semua pintu lolos', () {
    final auth = _kode('lib/providers/auth_provider.dart');
    expect(auth, contains('capMasuk(email)'));
    // Dicap sebelum pemeriksaannya, upaya masuk yang DITOLAK akan
    // tercatat sebagai "terakhir masuk". Ketiga pintunya — akun
    // terblokir, bukan karyawan, dan karyawan yang masuk lewat pintu
    // Customer — semuanya harus sudah terlewati.
    final iCap = auth.indexOf('capMasuk(email)');
    for (final pintu in [
      'found.blockedReason != null',
      'intent == LoginIntent.employee && !found.isEmployee',
      'intent == LoginIntent.customer && found.isEmployee',
    ]) {
      expect(auth.indexOf(pintu), lessThan(iCap), reason: pintu);
    }
  });

  test('layarnya menawarkan pembatalan, bukan sekadar menandai', () {
    // Penandaan tanpa satu pun layar yang bisa membukanya lagi sama
    // saja dengan hapus permanen, hanya lebih sulit dijelaskan.
    final layar = _kode('lib/screens/employee_management_screen.dart');
    expect(layar, contains('Batalkan'));
    expect(layar, contains('kembalikan('));
  });

  test('layarnya menyebut kapan terakhir masuk', () {
    final layar = _kode('lib/screens/employee_management_screen.dart');
    expect(layar, contains('belum pernah masuk'));
    expect(layar, contains('e.lastLogin'));
  });

  group('migrasinya', () {
    final sql = _kode('supabase/employee_jejak_audit.sql');

    test('menambah keempat kolomnya, dan bisa diulang', () {
      for (final k in [
        'created_date',
        'updated_date',
        'last_login',
        'is_delete'
      ]) {
        expect(sql, contains('add column if not exists $k'));
      }
    });

    test('updated_date diisi trigger, bukan aplikasi', () {
      expect(sql, contains('before update on employees'));
      expect(sql, contains('new.updated_date := now()'));
    });

    test('created_date dijaga trigger dari tertimpa', () {
      expect(sql, contains('new.created_date := old.created_date'));
    });

    test('keunikan email+resto hanya untuk baris yang hidup', () {
      // Berlaku untuk semuanya, mendaftarkan kembali orang yang pernah
      // dihapus ditolak sebagai duplikat — oleh baris yang tidak
      // terlihat di layar mana pun.
      expect(sql, contains('where is_delete = 0'));
      expect(sql, contains('drop index if exists employees_email_resto_uidx'));
    });

    test('is_delete dibatasi 0 atau 1', () {
      expect(sql, contains('check (is_delete in (0, 1))'));
    });
  });
}
