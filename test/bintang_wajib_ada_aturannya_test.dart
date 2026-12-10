import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pos_app/utils/field_rules.dart';

/// Medan yang berbintang harus punya aturan di belakangnya.
///
/// ── Yang terjadi ────────────────────────────────────────────────────
///
/// Medan Alamat di layar Buat Merchant Baru menampilkan bintang wajib
/// dan tetap bisa disimpan kosong. Bintangnya digambar `requiredLabel`,
/// aturannya ditegakkan `validator`, dan tidak ada apa pun yang
/// mengikat keduanya — jadi melupakan yang kedua tidak berbunyi.
///
/// Kegagalannya diam dua kali. Pertama saat disimpan: tidak ada galat,
/// tidak ada yang merah, merchantnya jadi. Kedua saat dicari: yang
/// menemukannya adalah orang yang membuka merchant itu di peta dan
/// mendapati alamatnya kosong, berminggu-minggu kemudian.
///
/// ── Kenapa dijaga dari sumbernya ────────────────────────────────────
///
/// Menguji tiap layar lewat widget test berarti membangun layar yang
/// butuh Supabase, lokasi, dan izin kamera. Yang ditanyakan di sini
/// jauh lebih sederhana daripada itu: apakah bintangnya punya
/// pasangan.
void main() {
  /// Medan berbintang yang sengaja TIDAK memakai `validator`, berikut
  /// alasannya.
  ///
  /// Daftar ini ada supaya pengecualian harus ditulis, bukan diam.
  /// Medan berbintang baru yang lupa aturannya akan gagal di sini, dan
  /// yang menambahkannya dipaksa memilih: pasang validator, atau
  /// tuliskan kenapa tidak.
  const dikecualikan = <String, String>{
    'Nomor Meja': 'Tombol Simpan mati selama daftarnya kosong '
        '(tables.isEmpty), jadi medannya tidak bisa dilewati',
    'Jumlah Meja': 'Sama — tombolnya mati, dan _bulkProblem '
        'menampilkan sebabnya di bawah medannya',
    'Kedaluwarsa': 'Bukan TextFormField melainkan pemilih tanggal; '
        '_terbitkan memeriksa _kedaluwarsa == null sebelum menyimpan',
  };

  test('tiap requiredLabel punya validator, atau pengecualian tertulis',
      () {
    final bolong = <String>[];

    for (final f in Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))) {
      final isi = f.readAsStringSync();

      for (final m
          in RegExp(r'''requiredLabel\(\s*(["'])(.*?)\1''').allMatches(isi)) {
        final label = m.group(2)!;
        if (dikecualikan.containsKey(label)) continue;

        // Batas medannya: dari pembuka widget terdekat sebelum
        // bintangnya, sampai pembuka widget berikutnya.
        final awal = isi.lastIndexOf('TextFormField(', m.start);
        if (awal < 0) continue;

        var akhir = isi.length;
        for (final pola in const [
          'TextFormField(',
          'DropdownButtonFormField',
        ]) {
          final n = isi.indexOf(pola, m.end);
          if (n >= 0 && n < akhir) akhir = n;
        }

        if (!isi.substring(awal, akhir).contains('validator:')) {
          bolong.add('${f.path}: "$label"');
        }
      }
    }

    expect(bolong, isEmpty,
        reason: 'medan ini menampilkan bintang wajib tanpa aturan di '
            'belakangnya, jadi ia bisa disimpan kosong tanpa satu pun '
            'galat:\n  ${bolong.join('\n  ')}');
  });

  group('aturan alamat', () {
    test('kosong ditolak', () {
      expect(validateAlamat(''), 'Alamat wajib diisi');
      expect(validateAlamat(null), 'Alamat wajib diisi');
      expect(validateAlamat('   '), 'Alamat wajib diisi',
          reason: 'spasi saja bukan alamat, dan itulah yang tersimpan '
              'kalau orangnya menekan spasi untuk melewati medannya');
    });

    test('alamat sungguhan diterima apa adanya', () {
      // Tidak ada daftar karakter yang diizinkan. Alamat membawa hal
      // yang tidak ada di nama — blok, RT/RW, patokan — dan menyaring
      // karakternya akan menolak alamat yang benar.
      expect(validateAlamat('Jl. Tawakal V No. 12A, RT 03/RW 08'), isNull);
      expect(validateAlamat('Ruko Blok C2 #7 (depan SPBU)'), isNull);
    });

    test('sepanjang paragraf ditolak', () {
      expect(validateAlamat('a' * (kAddressMaxLength + 1)),
          'Alamat maksimal $kAddressMaxLength karakter');
      expect(validateAlamat('a' * kAddressMaxLength), isNull);
    });
  });
}
