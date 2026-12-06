import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Slug QR dibuat database, bukan kode aplikasi — dan slug lama tidak
/// pernah dihapus.
///
/// Dua hal yang dijaga di sini, keduanya gagal tanpa galat kalau
/// dilanggar:
///
/// 1. Merchant baru tanpa slug membuat QR mejanya memuat uuid lagi.
///    `restaurant_repository.save()` tidak menyentuh resto_id_lama
///    sama sekali, jadi yang mengisinya harus trigger.
///
/// 2. Slug warisan (`a`, `hh`, `220896`) adalah id resto di versi
///    sebelum uuid, dan stiker QR yang sudah tertempel memuatnya.
///    Menghapus atau mengubahnya mematikan stiker itu — tanpa galat,
///    cuma menu yang tidak muncul.
void main() {
  final sql = File('supabase/slug_qr_dari_nama.sql').readAsStringSync();
  final kode = sql
      .split('\n')
      .where((b) => !b.trimLeft().startsWith('--'))
      .join('\n');

  group('database yang mengisinya, bukan aplikasi', () {
    test('trigger saat merchant dibuat', () {
      expect(kode, contains('after insert on restaurants'));
    });

    test('trigger saat namanya diganti', () {
      expect(kode, contains('after update of name on restaurants'));
      expect(kode, contains('new.name is distinct from old.name'));
    });

    test('merchant yang sudah ada ikut diisi', () {
      expect(kode, contains('from restaurants order by id'));
    });

    test('aplikasi memang tidak mengisinya — jadi trigger wajib', () {
      // Kalau suatu hari save() ikut menulis slug, tes ini yang
      // memberi tahu bahwa ada dua sumber untuk satu hal.
      final repo = File('lib/db/restaurant_repository.dart').readAsStringSync();
      expect(repo, isNot(contains('resto_id_lama')));
      expect(repo, isNot(contains('resto_slug')));
    });
  });

  group('slug lama tetap hidup', () {
    test('tidak ada delete dari resto_id_lama', () {
      expect(kode.toLowerCase(), isNot(contains('delete from resto_id_lama')));
    });

    test('slug lama diturunkan, bukan ditimpa', () {
      // untuk_qr = false, bukan slug = <yang baru>.
      expect(kode, contains('set untuk_qr = false'));
      expect(kode, isNot(contains('set slug =')));
    });

    test('hanya satu slug QR per resto', () {
      // Dua kandidat berarti slugUntuk() memilih sembarang, dan QR dua
      // batch cetakan bisa berbeda tanpa ada yang mengubah apa pun.
      expect(kode, contains('on resto_id_lama (uuid_baru) where untuk_qr'));
    });
  });

  group('bentuk slugnya', () {
    test('spasi jadi -, dan bentrokan dapat akhiran angka', () {
      expect(kode, contains('_slug_dari_nama(p_nama)'));
      expect(kode, contains("v_dasar || '-' || v_n::text"));
    });

    test('nama yang tidak menghasilkan slug tidak jatuh ke uuid utuh', () {
      // uuid utuh di QR adalah hal yang seluruh pekerjaan ini hindari.
      expect(kode, contains("'resto-' || left(p_id::text, 8)"));
    });

    test('tidak mencuri slug milik resto lain', () {
      expect(kode, contains('uuid_baru is distinct from p_id'));
    });
  });

  test('pembacanya mendahulukan slug QR', () {
    // Tanpa urutan ini, QR baru bisa memuat `a` atau `220896` —
    // slugnya benar, tapi bukan yang dimaksud.
    final dart = File('lib/utils/tautan_meja.dart').readAsStringSync();
    expect(dart, contains("order('untuk_qr', ascending: false)"));
  });
}

