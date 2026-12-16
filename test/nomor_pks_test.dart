import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pos_app/models/nomor_pks.dart';

/// Penomoran PKS (Perjanjian Kerja Sama).
///
/// ── Bentuknya ────────────────────────────────────────────────────────
///
///   0042/PKS-KTG/0137/2026
///
/// Dua counter. Yang pertama reset tiap tahun, yang kedua tidak pernah.
///
/// ── Yang paling mahal kalau salah ───────────────────────────────────
///
/// Dua PKS dengan nomor yang sama adalah dua dokumen hukum yang tidak
/// bisa dibedakan satu dari yang lain — dan itu baru ditemukan
/// belakangan, saat keduanya sudah ditandatangani. Jadi yang dijaga di
/// sini bukan tampilannya, tapi tiga hal yang membuat nomor kembar
/// mustahil:
///
///   1. nomornya dibuat SERVER, tidak pernah di aplikasi;
///   2. dikunci sebelum dihitung, dengan batasan unik sebagai jaring
///      kedua;
///   3. nomor yang batal tidak pernah dipakai ulang.
void main() {
  final sql = File('supabase/nomor_pks.sql').readAsStringSync();
  final repo = File('lib/db/nomor_pks_repository.dart').readAsStringSync();
  final layar =
      File('lib/screens/super_admin_pks_screen.dart').readAsStringSync();

  group('bentuk nomornya', () {
    test('disusun server, bukan di aplikasi', () {
      // Formatnya ada di SQL. Disusun di aplikasi, dua perangkat dengan
      // versi APK berbeda akan menerbitkan dua bentuk berbeda ke dalam
      // satu kolom.
      expect(sql, contains("lpad(v_urut::text, 4, '0') || '/PKS-KTG/'"));
      expect(sql, contains("lpad(v_global::text, 4, '0') || '/'"));
    });

    test('empat digit, bukan apa adanya', () {
      // '1/PKS-KTG/1/2026' bukan nomor yang diminta, dan nomor yang
      // panjangnya berubah-ubah tidak bisa diurutkan sebagai teks.
      expect(sql, contains("4, '0'"));
    });

    test('nomor urut dalam tahun dihitung per tahun', () {
      final i = sql.indexOf('coalesce(max(p.urut), 0) + 1');
      expect(i, greaterThan(0));
      expect(sql.substring(i, i + 160), contains('p.tahun = v_tahun'));
    });

    test('nomor urut global dihitung tanpa pembatas tahun', () {
      // Inilah yang membuat nomor dari dua tahun berbeda tidak bisa
      // tertukar meski segmen pertamanya sama.
      final i = sql.indexOf('coalesce(max(p.urut_global), 0) + 1');
      expect(i, greaterThan(0));
      expect(sql.substring(i, i + 120), isNot(contains('tahun')));
    });

    test('tahunnya waktu Jakarta, bukan UTC', () {
      // PKS yang terbit 1 Januari 07.00 WIB masih 31 Desember di UTC.
      // Dihitung dari UTC, nomor pertama tahun baru terbit dengan tahun
      // yang sudah lewat — dan karena segmen pertamanya ikut salah
      // reset, ia bentrok dengan nomor yang sudah dipakai Desember.
      final i = sql.indexOf('v_tahun :=');
      expect(i, greaterThan(0));
      expect(sql.substring(i, i + 140), contains("'Asia/Jakarta'"));
    });
  });

  group('nomor kembar dibuat mustahil', () {
    test('dikunci sebelum dihitung', () {
      final kunci = sql.indexOf('pg_advisory_xact_lock');
      final hitung = sql.indexOf('coalesce(max(p.urut), 0) + 1');
      expect(kunci, greaterThan(0));
      expect(kunci, lessThan(hitung),
          reason: 'Dihitung lebih dulu, dua admin yang menekan Terbitkan '
              'bersamaan membaca nomor terakhir yang sama.');
    });

    test('batasan uniknya ada sebagai jaring kedua', () {
      // Advisory lock membuat bentrokannya tidak terjadi; batasan unik
      // membuatnya tidak pernah TERSIMPAN kalau toh terjadi.
      expect(sql, contains('nomor text not null unique'));
      expect(sql, contains('urut_global integer not null unique'));
      expect(sql, contains('unique (tahun, urut)'));
    });

    test('aplikasinya tidak pernah menyusun nomor untuk disimpan', () {
      // Peragaan "nomor berikutnya" di layar memang menyusunnya, tapi
      // tidak pernah mengirimkannya: yang dikirim cuma resto_id dan
      // catatan.
      expect(repo, contains("'p_resto_id'"));
      expect(repo, isNot(contains("'p_nomor'")));
      expect(repo, contains("rpc('terbitkan_nomor_pks'"));
    });

    test('peragaan di layar tidak memanggil server', () {
      // Panggilan kedua untuk memperagakan nomor mudah dikira sudah
      // menerbitkannya.
      final i = layar.indexOf('String get _berikutnya');
      expect(i, greaterThan(0));
      final blok = layar.substring(i, layar.indexOf('\n  }', i));
      expect(blok, isNot(contains('await')));
      expect(blok, isNot(contains('_repo')));
    });
  });

  group('tidak ada nomor yang dipakai ulang', () {
    test('tidak ada hapus, cuma batal', () {
      expect(sql, contains('function batalkan_nomor_pks'));
      expect(sql, isNot(contains('delete from pks_numbers')));
      expect(layar, isNot(contains('Hapus')));
    });

    test('yang batal ikut dihitung saat menerbitkan berikutnya', () {
      // Dilewati, nomornya diterbitkan untuk kedua kali — padahal yang
      // pertama mungkin sudah tertulis di dokumen yang sudah dikirim.
      final i = sql.indexOf('coalesce(max(p.urut), 0) + 1');
      final blok = sql.substring(i, i + 160);
      expect(blok, isNot(contains('batal')));
    });

    test('peragaan di layar juga menghitung yang batal', () {
      final i = layar.indexOf('String get _berikutnya');
      final blok = layar.substring(i, layar.indexOf('\n  }', i));
      expect(blok, isNot(contains('batal')));
    });

    test('batal harus menyebut alasannya', () {
      expect(sql, contains('Alasan pembatalan harus diisi'));
      expect(sql, contains('pks_numbers_alasan_batal_check'));
    });

    test('membatalkan yang sudah batal ditolak, bukan ditimpa', () {
      // Tanpa ini, alasan pembatalan yang pertama tertimpa oleh yang
      // kedua dan jejaknya hilang.
      final i = sql.indexOf('update pks_numbers');
      expect(sql.substring(i, i + 300), contains('and batal = false'));
    });
  });

  group('siapa yang boleh', () {
    test('menerbitkan: KaataGo Admin saja', () {
      final i = sql.indexOf('function terbitkan_nomor_pks');
      expect(sql.substring(i, i + 800), contains('if not is_super_admin()'));
    });

    test('membatalkan: KaataGo Admin saja', () {
      final i = sql.indexOf('function batalkan_nomor_pks');
      expect(sql.substring(i, i + 600), contains('if not is_super_admin()'));
    });

    test('membaca: KaataGo Admin saja', () {
      // Dibuka ke merchant, satu merchant bisa membaca daftar seluruh
      // merchant lain berikut tanggal mereka bergabung.
      expect(sql, contains('create policy "pks_numbers: super admin"'));
      expect(sql, contains('for all using (is_super_admin())'));
    });

    test('anon tidak bisa memanggil fungsinya', () {
      expect(
          sql,
          contains('revoke all on function terbitkan_nomor_pks(uuid, text) '
              'from public, anon'));
      expect(
          sql,
          contains('revoke all on function batalkan_nomor_pks(uuid, text) '
              'from public, anon'));
    });

    test('menunya ada di beranda KaataGo Admin', () {
      final home =
          File('lib/screens/super_admin_home_screen.dart').readAsStringSync();
      expect(home, contains("title: 'Nomor PKS'"));
      expect(home, contains('SuperAdminPksScreen'));
    });
  });

  group('yang tersimpan', () {
    test('nama merchant disalin, bukan dibaca ulang', () {
      // Merchant bisa berganti nama; dokumen yang sudah ditandatangani
      // tidak. Dibaca ulang, daftar PKS lama perlahan menyebut nama
      // yang tidak pernah ada di dokumennya.
      expect(sql, contains('nama_merchant text not null'));
      expect(sql, contains('select r.name into v_nama'));
    });

    test('merchant yang masih punya PKS tidak bisa dihapus diam-diam', () {
      // `on delete restrict`, bukan cascade: baris PKS yang ikut hilang
      // berarti nomor yang pernah terbit tidak lagi tercatat di mana
      // pun — dan nomor berikutnya memakainya ulang.
      expect(sql, contains('references restaurants (id) on delete restrict'));
    });

    test('merchant yang tidak ada ditolak dengan nama, bukan galat kunci', () {
      final i = sql.indexOf('function terbitkan_nomor_pks');
      expect(sql.substring(i, i + 900), contains('Merchant tidak ditemukan'));
    });

    test('nomornya tersimpan utuh sebagai teks', () {
      // Disusun ulang tiap kali dibaca, nomor lama berubah bentuk saat
      // formatnya kelak disesuaikan — padahal yang tertulis di dokumen
      // tidak ikut berubah.
      expect(sql, contains('nomor text not null unique'));
    });
  });

  group('modelnya', () {
    test('terbaca dari baris database', () {
      final n = NomorPks.fromMap({
        'id': 'abc',
        'nomor': '0042/PKS-KTG/0137/2026',
        'urut': 42,
        'urut_global': 137,
        'tahun': 2026,
        'resto_id': 'resto-1',
        'nama_merchant': 'Kopi Maman',
        'catatan': '  ',
        'batal': false,
        'created_at': '2026-12-05T03:00:00Z',
      });
      expect(n.nomor, '0042/PKS-KTG/0137/2026');
      expect(n.urut, 42);
      expect(n.urutGlobal, 137);
      expect(n.namaMerchant, 'Kopi Maman');
      // Catatan yang cuma spasi sama dengan tidak ada catatan. Dibiarkan,
      // layarnya menampilkan baris kosong di bawah nama merchant.
      expect(n.catatan, isNull);
      expect(n.batal, isFalse);
    });

    test('yang batal membawa alasannya', () {
      final n = NomorPks.fromMap({
        'id': 'abc',
        'nomor': '0042/PKS-KTG/0137/2026',
        'urut': 42,
        'urut_global': 137,
        'tahun': 2026,
        'resto_id': 'resto-1',
        'nama_merchant': 'Kopi Maman',
        'batal': true,
        'alasan_batal': 'Salah merchant',
        'created_at': '2026-12-05T03:00:00Z',
        'dibatalkan_pada': '2026-12-05T04:00:00Z',
      });
      expect(n.batal, isTrue);
      expect(n.alasanBatal, 'Salah merchant');
      expect(n.dibatalkanPada, isNotNull);
    });

    test('merchant tanpa nama tetap punya sebutan', () {
      final n = NomorPks.fromMap({
        'id': 'abc',
        'nomor': '0001/PKS-KTG/0001/2026',
        'urut': 1,
        'urut_global': 1,
        'tahun': 2026,
        'resto_id': 'resto-1',
        'nama_merchant': '   ',
        'created_at': '2026-12-05T03:00:00Z',
      });
      expect(n.namaMerchant, '(tanpa nama)');
    });
  });

  group('skripnya', () {
    test('begin dan commit-nya seimbang', () {
      expect(RegExp(r'^begin;', multiLine: true).allMatches(sql).length,
          RegExp(r'^commit;', multiLine: true).allMatches(sql).length);
    });

    test('aman diulang', () {
      expect(sql, contains('create table if not exists pks_numbers'));
      expect(sql, contains('create or replace function terbitkan_nomor_pks'));
      expect(sql, contains('drop policy if exists'));
    });

    test('laporannya tidak menghabiskan nomor', () {
      // Laporan yang memanggil `terbitkan_nomor_pks()` untuk
      // memperagakan nomor berikutnya akan MENERBITKANNYA — dan nomor
      // itu terpakai untuk merchant yang tidak pernah dipilih siapa
      // pun.
      final laporan = sql.substring(sql.lastIndexOf('-- 4. Laporan'));
      expect(laporan, isNot(contains('terbitkan_nomor_pks(')));
      expect(laporan, contains('cuma peragaan'));
    });
  });
}
