import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pos_app/utils/field_rules.dart';

/// Medan yang berbintang harus punya aturan di belakangnya.
///
/// ── Yang terjadi ────────────────────────────────────────────────────
///
/// Medan Alamat di Buat Merchant Baru menampilkan bintang wajib dan
/// tetap bisa disimpan kosong. Bintangnya digambar `requiredLabel`,
/// aturannya ditegakkan `validator`, dan tidak ada apa pun yang
/// mengikat keduanya — jadi melupakan yang kedua tidak berbunyi.
///
/// Kegagalannya diam dua kali. Pertama saat disimpan: tidak ada galat,
/// tidak ada yang merah, merchantnya jadi. Kedua saat dicari: yang
/// menemukannya adalah orang yang membuka merchant itu di peta dan
/// mendapati alamatnya kosong, berminggu-minggu kemudian.
///
/// ── Kenapa daftar pengecualiannya panjang ───────────────────────────
///
/// `validator` cuma ada di `TextFormField` dan `DropdownButtonFormField`
/// yang hidup di dalam `Form`. Bintang juga dipakai di `TextField`
/// biasa dan di dialog — dan di sana aturannya ditegakkan cara lain:
/// tombol yang dimatikan, atau pemeriksaan di penyimpannya.
///
/// Keduanya sah. Yang tidak sah adalah bintang tanpa penjagaan apa pun,
/// dan satu-satunya cara membedakannya dari yang dijaga cara lain
/// adalah menuliskannya. Versi pertama tes ini hanya melihat
/// `TextFormField`, jadi Kategori — sebuah dropdown — tidak pernah
/// diperiksanya.
void main() {
  /// Medan berbintang yang sengaja tanpa `validator`, berikut cara ia
  /// dijaga. Kuncinya berkas + label: "Nomor Meja" ada di tiga layar
  /// dan dijaga berbeda-beda di tiap layar.
  const dijagaCaraLain = <String, String>{
    'screens/category_management_screen.dart::Nama Kategori':
        'dialognya mengembalikan null saat kosong, jadi tidak ada '
            'kategori yang dibuat',
    'screens/employee_management_screen.dart::Role':
        'dropdown yang selalu punya nilai terpilih; onChanged jatuh '
            'kembali ke nilai lama saat null',
    'screens/finance_gl_mapping_screen.dart::Kode GL Account':
        'simpannya berhenti kalau kode atau namanya kosong',
    'screens/finance_gl_mapping_screen.dart::Nama GL Account':
        'sama — keduanya diperiksa bersamaan',
    'screens/level_management_screen.dart::Nama Kelompok':
        '_submit menolaknya dan menyebutkan sebabnya',
    'screens/level_management_screen.dart::Pilihan':
        '_submit menuntut minimal dua pilihan terisi',
    'screens/scan_table_screen.dart::Merchant ID':
        '_enterManually memeriksa keduanya sebelum berpindah layar',
    'screens/scan_table_screen.dart::Nomor Meja': 'sama',
    'screens/super_admin_billing_screen.dart::Alasan':
        'onConfirm berhenti kalau alasannya kosong',
    'screens/table_qr_generator_screen.dart::Nomor Meja':
        'tombolnya mati selama daftar mejanya kosong',
    'screens/table_qr_generator_screen.dart::Jumlah Meja':
        'sama, dan _bulkProblem menyebutkan sebabnya di bawah medannya',
    'screens/voucher_screen.dart::Kedaluwarsa':
        'pemilih tanggal, bukan medan teks; _terbitkan memeriksa null',
    'widgets/cash_payment_dialog.dart::Uang Diterima':
        'tombolnya mati sampai uangnya cukup menutup tagihan',
  };

  /// Semua widget yang bisa membawa `requiredLabel`.
  ///
  /// `TextField` ikut DI SINI, bukan dikecualikan: ia tidak punya
  /// `validator`, dan justru karena itu ia harus muncul di daftar
  /// pengecualian dengan alasannya — bukan lolos diam-diam karena
  /// jenisnya.
  const pembuka = <String>[
    'TextFormField(',
    'DropdownButtonFormField',
    'InputDecorator(',
    'FormField(',
    'TextField(',
  ];

  test('tiap requiredLabel punya validator, atau pengecualian tertulis',
      () {
    final bolong = <String>[];

    for (final f in Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))) {
      final isi = f.readAsStringSync();
      final jalur = f.path.replaceFirst('lib/', '');

      for (final m
          in RegExp(r'''requiredLabel\(\s*(["'])(.*?)\1''').allMatches(isi)) {
        if (dijagaCaraLain.containsKey('$jalur::${m.group(2)}')) continue;

        // Batas medannya: pembuka widget terdekat SEBELUM bintangnya,
        // sampai pembuka berikutnya sesudahnya.
        var awal = -1;
        for (final p in pembuka) {
          final n = isi.lastIndexOf(p, m.start);
          if (n > awal) awal = n;
        }
        if (awal < 0) continue;

        var akhir = isi.length;
        for (final p in pembuka) {
          final n = isi.indexOf(p, m.end);
          if (n >= 0 && n < akhir) akhir = n;
        }

        if (!isi.substring(awal, akhir).contains('validator:')) {
          bolong.add('$jalur::${m.group(2)}');
        }
      }
    }

    expect(bolong, isEmpty,
        reason: 'medan ini berbintang tanpa validator. Kalau ia dijaga '
            'cara lain — tombol yang dimatikan, pemeriksaan di '
            'penyimpannya — tuliskan di dijagaCaraLain berikut '
            'alasannya, supaya yang berikutnya tahu itu disengaja:\n  '
            '${bolong.join('\n  ')}');
  });

  test('pengecualiannya tidak basi', () {
    // Pengecualian yang medannya sudah hilang atau sudah diberi
    // validator akan tetap mendiamkan medan BARU bernama sama di
    // berkas itu. Daftar yang tidak pernah menyusut lama-lama jadi
    // daftar yang mendiamkan semuanya.
    final basi = <String>[];

    for (final kunci in dijagaCaraLain.keys) {
      final bagian = kunci.split('::');
      final f = File('lib/${bagian[0]}');
      if (!f.existsSync()) {
        basi.add('$kunci — berkasnya tidak ada lagi');
        continue;
      }
      if (!f.readAsStringSync().contains("requiredLabel('${bagian[1]}'")) {
        basi.add('$kunci — medannya tidak berbintang lagi');
      }
    }

    expect(basi, isEmpty, reason: basi.join('\n  '));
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
