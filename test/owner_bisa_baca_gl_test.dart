import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Peran yang punya layarnya harus punya izinnya.
///
/// ── Bug yang membuat berkas ini ada ──────────────────────────────────
///
/// "Nomor GL default dari semua resto kok hilang?"
///
/// Tidak hilang. Di database ada 344 baris, 17 merchant, masing-masing
/// 20 baris dan semuanya berkode. Yang hilang izin membacanya:
/// kebijakan `gl_accounts: finance/admin read` cuma menyebut admin dan
/// finance, sementara Mapping GL Account ADA di hub Owner dan di
/// katalog UAM peran owner.
///
/// Jadi Owner membuka layar yang memang disediakan untuknya lalu
/// melihat 20 kotak kosong. Tidak ada galat — SELECT yang tidak lolos
/// RLS bukan kesalahan, ia cuma mengembalikan nol baris.
///
/// Yang lebih buruk: Owner yang MENGISI kotak kosong itu lalu menekan
/// Simpan. INSERT dan UPDATE-nya juga melewatkan owner, jadi tulisannya
/// ditolak diam-diam, dan pembukuan merchant itu memakai pemetaan yang
/// tidak pernah ada.
///
/// Ini kedua kalinya pola yang sama: `orders: employees update` juga
/// melewatkan owner, dan owner Loadhauze tidak bisa menutup pesanannya
/// sendiri.
void main() {
  /// Tiap menu, dan tabel yang HARUS bisa dibaca peran pembukanya.
  ///
  /// Dipakai sebagai jembatan antara dua hal yang sebelumnya tidak
  /// pernah dibandingkan: siapa yang punya layarnya (katalog UAM) dan
  /// siapa yang boleh membaca datanya (kebijakan RLS).
  const jembatan = <String, List<String>>{
    'Mapping GL Account': ['gl_accounts', 'expense_gl_accounts'],
  };

  final katalog = File('lib/utils/katalog_menu.dart').readAsStringSync();

  /// Peran yang punya [menu] di katalog UAM-nya.
  List<String> peranPunya(String menu) {
    final hasil = <String>[];
    for (final r in const [
      'owner',
      'admin',
      'finance',
      'kasir',
      'chef',
      'waiters',
    ]) {
      final mulai = katalog.indexOf("  '$r': [");
      if (mulai < 0) continue;
      final blok = katalog.substring(mulai, katalog.indexOf('  ],', mulai));
      if (blok.contains("'$menu'")) hasil.add(r);
    }
    return hasil;
  }

  /// Seluruh SQL repo, disambung — kebijakan satu tabel bisa ditulis
  /// ulang di berkas lain, dan yang berlaku adalah yang terakhir
  /// dijalankan.
  final semuaSql = [
    for (final f in Directory('supabase').listSync())
      if (f is File && f.path.endsWith('.sql')) f.readAsStringSync(),
  ].join('\n');

  group('yang punya layarnya, punya izinnya', () {
    test('katalognya memang menyebut menunya', () {
      // Anti-kosong: menu yang berganti nama membuat seluruh tes di
      // bawah memeriksa daftar kosong dan lulus tanpa menjaga apa pun.
      for (final menu in jembatan.keys) {
        expect(peranPunya(menu), isNotEmpty,
            reason: '"$menu" tidak ada di katalog peran mana pun — '
                'jembatan di tes ini sudah tidak menunjuk apa-apa.');
      }
    });

    test('owner punya Mapping GL Account', () {
      expect(peranPunya('Mapping GL Account'), contains('owner'));
    });
  });

  group('kebijakan RLS-nya menyebut owner', () {
    for (final tabel in const ['gl_accounts', 'expense_gl_accounts']) {
      test(tabel, () {
        // Dibaca dari skrip perbaikannya, yang menjadi keadaan terakhir
        // yang berlaku di server.
        final patch =
            File('supabase/owner_bisa_baca_gl.sql').readAsStringSync();
        final blok = patch.substring(patch.indexOf('on $tabel'));
        expect(blok, contains("'owner'"),
            reason: 'Kebijakan $tabel tidak menyebut owner. Owner akan '
                'membuka Mapping GL Account dan melihat kotak kosong.');
      });
    }

    test('ketiga perintahnya, bukan cuma SELECT', () {
      // Dibuka bacanya saja, Owner melihat nomornya lalu tidak bisa
      // mengubahnya — dan penolakannya tidak muncul sebagai galat.
      final patch = File('supabase/owner_bisa_baca_gl.sql').readAsStringSync();
      for (final perintah in const [
        'for select',
        'for insert',
        'for update',
      ]) {
        final i = patch.indexOf('$perintah\n', patch.indexOf('gl_accounts'));
        expect(i, greaterThan(0), reason: '$perintah tidak ada di patch.');
      }
    });

    test('kasir tidak kehilangan bacaannya', () {
      // Kasir perlu membaca expense_gl_accounts untuk memilih akun saat
      // mencatat pengeluaran. Memperbaiki satu peran dengan menghapus
      // peran lain bukan perbaikan.
      final patch = File('supabase/owner_bisa_baca_gl.sql').readAsStringSync();
      final blok = patch
          .substring(patch.indexOf('expense_gl_accounts: finance/admin/kasir'));
      expect(blok, contains("'kasir'"));
    });

    test('hapus akun GL tidak dibuka untuk kasir', () {
      // Akun GL yang dihapus membuat pengeluaran lama kehilangan
      // tempatnya di pembukuan, dan itu bukan tindakan yang dikerjakan
      // di tengah jam sibuk.
      final patch = File('supabase/owner_bisa_baca_gl.sql').readAsStringSync();
      final blok = patch.substring(
          patch.indexOf('expense_gl_accounts: finance/admin delete'));
      final sampaiCommit = blok.substring(0, blok.indexOf('commit;'));
      expect(sampaiCommit, isNot(contains("'kasir'")));
    });
  });

  group('berkas sumbernya ikut diperbarui', () {
    test('finance.sql tidak lagi mengecualikan owner', () {
      // Dibiarkan lama, proyek Supabase berikutnya yang dibangun dari
      // berkas-berkas ini akan lahir dengan bug yang sama — dan kali
      // ini tanpa ada yang ingat pernah memperbaikinya.
      final s = File('supabase/finance.sql').readAsStringSync();
      final blok = s.substring(s.indexOf('"gl_accounts: finance/admin read"'),
          s.indexOf('"expenses: finance/admin read"'));
      expect("array['admin', 'finance']".allMatches(blok), isEmpty,
          reason: 'Masih ada kebijakan gl_accounts tanpa owner di '
              'finance.sql.');
    });

    test('set_tax_rates ikut menyebut owner', () {
      // Tarif PPN disetel dari layar yang sama. Tanpa ini, Owner yang
      // sekarang bisa MEMBACA layarnya tetap gagal saat menekan Simpan.
      final s = File('supabase/tax_rates_finance.sql').readAsStringSync();
      expect(s, contains("array['owner', 'finance', 'admin']"));
    });

    test('tidak ada berkas yang masih memasang versi tanpa owner', () {
      // Kebijakan satu tabel bisa ditulis ulang di berkas lain, dan
      // yang berlaku adalah yang terakhir dijalankan. Satu berkas yang
      // tertinggal akan mengembalikan bugnya tanpa ada yang menyentuh
      // perbaikannya.
      for (final pola in const [
        '"gl_accounts: finance/admin read" on gl_accounts',
        '"expense_gl_accounts: finance/admin insert" on expense_gl_accounts',
      ]) {
        var i = semuaSql.indexOf(pola);
        while (i >= 0) {
          final potongan = semuaSql.substring(i, i + 260);
          expect(potongan, contains("'owner'"),
              reason: 'Masih ada yang memasang "$pola" tanpa owner.');
          i = semuaSql.indexOf(pola, i + 1);
        }
      }
    });
  });
}
