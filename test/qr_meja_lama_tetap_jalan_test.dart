import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pos_app/utils/tautan_meja.dart';

/// Stiker QR meja yang sudah tercetak harus tetap bisa dipakai.
///
/// Isinya menyimpan id resto LAMA — slug seperti `kopi-mamen`. Sejak
/// id resto jadi uuid, slug itu tidak menunjuk merchant mana pun, dan
/// gagalnya diam: halamannya tetap terbuka, menunya saja yang kosong.
/// Yang memindainya tidak punya cara tahu apa yang salah.
String _rapat(String p) =>
    File(p).readAsStringSync().replaceAll(RegExp(r'\s+'), ' ');

void main() {
  group('mengenali bentuk uuid', () {
    test('uuid dikenali apa adanya', () {
      expect(PetaRestoLama.sudahUuid('3f2a1b4c-5d6e-7f80-9a1b-2c3d4e5f6071'),
          isTrue);
    });

    test('slug lama bukan uuid', () {
      for (final slug in ['kopi-mamen', 'kaatago', 'kaata-dimsum']) {
        expect(PetaRestoLama.sudahUuid(slug), isFalse, reason: slug);
      }
    });

    test('yang mirip tapi bukan ditolak', () {
      // Panjang salah, atau memuat huruf di luar heksadesimal. Dianggap
      // uuid, slugnya tidak pernah diterjemahkan — dan mejanya dibuka
      // untuk merchant yang tidak ada.
      for (final palsu in [
        '3f2a1b4c-5d6e-7f80-9a1b-2c3d4e5f607',
        'zzzzzzzz-5d6e-7f80-9a1b-2c3d4e5f6071',
        '3f2a1b4c5d6e7f809a1b2c3d4e5f6071',
      ]) {
        expect(PetaRestoLama.sudahUuid(palsu), isFalse, reason: palsu);
      }
    });
  });

  group('penguraian QR tidak berubah', () {
    test('bentuk tautan', () {
      final m = bacaTautanMeja('https://contoh.app/?resto=kopi-mamen&meja=6');
      expect(m?.restoId, 'kopi-mamen');
      expect(m?.meja, '6');
    });

    test('bentuk lama RESTO:…|TABLE:… tetap diterima', () {
      // Stiker paling tua memakai bentuk ini. Menolaknya berarti
      // membuat meja yang tadinya bisa dipakai jadi tidak bisa.
      final m = bacaTautanMeja('RESTO:kopi-mamen|TABLE:6');
      expect(m?.restoId, 'kopi-mamen');
      expect(m?.meja, '6');
    });
  });

  group('kedua jalur QR menerjemahkan slugnya', () {
    // Satu yang terlewat berarti separuh pelanggan mendarat di menu
    // kosong — dan yang mana tergantung mereka memindai dengan kamera
    // bawaan HP atau dari dalam aplikasi.
    test('jalur web (kamera bawaan HP)', () {
      final s = _rapat('lib/screens/root_screen.dart');
      expect(s, contains('PetaRestoLama.terjemahkan(meja.restoId)'));
      expect(s, contains('session.setTable(restoId, meja.meja)'));
      expect(s, isNot(contains('session.setTable(meja.restoId')));
    });

    test('jalur pemindai di dalam aplikasi', () {
      final s = _rapat('lib/screens/scan_table_screen.dart');
      expect(s, contains('PetaRestoLama.terjemahkan(meja.restoId)'));
      expect(s, contains('sesi.setTable(restoId, meja.meja)'));
    });

    test('slug tak dikenal dikatakan, bukan dibiarkan kosong', () {
      final s = _rapat('lib/screens/scan_table_screen.dart');
      expect(s, contains('Minta merchant mencetak ulang QR mejanya'));
    });
  });

  test('gagal jaringan tidak dianggap slug tak dikenal', () {
    // Mengembalikan null saat jaringan gagal berarti memastikan
    // kegagalan di sini, padahal alur berikutnya mungkin masih bisa.
    final s = _rapat('lib/utils/tautan_meja.dart');
    expect(s, contains('} catch (_) { return id; }'));
  });

  test('petanya boleh dibaca tanpa login', () {
    // Yang memindai stiker itu pelanggan yang belum login — sering
    // belum memasang aplikasinya sama sekali.
    final sql = File('supabase/peta_slug_qr_publik.sql').readAsStringSync();
    expect(sql, contains('for select using (true)'));
    // Menulisnya tetap tertutup: peta yang bisa ditulis siapa saja
    // berarti siapa saja bisa mengalihkan QR merchant lain.
    expect(sql, isNot(contains('for all')));
    expect(sql, isNot(contains('for insert')));
  });
}
