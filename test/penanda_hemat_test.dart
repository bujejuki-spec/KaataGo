import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Penanda angka tidak boleh mengunduh isinya untuk menghitungnya.
///
/// ── Apa yang pernah terjadi ─────────────────────────────────────────
///
/// Penanda Kotak Masuk di konsol web memanggil `inboxFor` tiap 40
/// detik: seluruh `app_announcements` dengan semua kolom, ditambah
/// `inbox_states`, disaring di browser, dihitung jadi satu angka, dan
/// sisanya dibuang. 131 pengumuman x ~1 kB = ~139 kB sekali tanya,
/// 2.160 kali sehari = ~300 MB. Jatah egress gratis 5 GB sebulan.
///
/// Tetangganya, penanda Customer Service, memegang langganan realtime
/// ke SELURUH tabel `support_tickets` — tanpa saringan dan tanpa batas
/// — juga demi satu bilangan.
///
/// Keduanya tidak terlihat salah saat dibaca. Yang membuatnya mahal
/// bukan barisnya, melainkan bahwa ia berulang selama tab terbuka.
void main() {
  final menu = File('lib/screens/web_menu.dart').readAsStringSync();

  /// Kodenya saja — komentar memang menjelaskan bentuk lamanya.
  String kode(String isi) =>
      isi.replaceAll(RegExp(r'^\s*//.*$', multiLine: true), '');

  group('penanda dihitung di server', () {
    test('Kotak Masuk tidak memanggil inboxFor', () {
      expect(kode(menu), isNot(contains('inboxFor')));
      expect(kode(menu), contains('hitungBelumDibaca'));
    });

    test('Customer Service tidak mengalirkan seluruh tabel tiket', () {
      // `semua()` tetap boleh dipakai layar Customer Service sendiri —
      // di sana isinya memang ditampilkan. Yang tidak boleh, penanda
      // angkanya memegangnya.
      final i = kode(menu).indexOf('_supportBelumDibaca');
      expect(i, isNot(-1));
      final blok = kode(menu).substring(i, i + 300);
      expect(blok, isNot(contains('.semua()')));
      expect(blok, contains('hitungBelumDibaca'));
    });

    test('fungsinya ada di SQL, dengan nama yang dipanggil Dart', () {
      final sql =
          File('supabase/penanda_dihitung_di_server.sql').readAsStringSync();
      for (final f in [
        'hitung_inbox_belum_dibaca',
        'hitung_tiket_belum_dibaca',
      ]) {
        expect(sql, contains('create or replace function $f'), reason: f);
      }
      // Dipanggil dengan nama yang sama dari Dart — nama yang meleset
      // baru ketahuan saat penandanya diam di layar orang.
      final repoInbox =
          File('lib/db/announcement_repository.dart').readAsStringSync();
      final repoTiket =
          File('lib/db/support_repository.dart').readAsStringSync();
      expect(repoInbox, contains("rpc('hitung_inbox_belum_dibaca'"));
      expect(repoTiket, contains("rpc('hitung_tiket_belum_dibaca'"));
    });

    test('RLS tetap berlaku: security invoker, bukan definer', () {
      // Penghitung yang menembus RLS akan memberi tahu berapa pesan
      // belum dibaca di kotak masuk orang lain.
      // Komentar di berkas itu menyebut 'security invoker' juga —
      // di situlah alasannya dijelaskan — jadi yang dihitung kodenya.
      final sqlKode = File('supabase/penanda_dihitung_di_server.sql')
          .readAsStringSync()
          .replaceAll(RegExp(r'^\s*--.*$', multiLine: true), '');
      expect(sqlKode, isNot(contains('security definer')));
      expect('security invoker'.allMatches(sqlKode).length, 2);
    });
  });

  group('berhenti saat tab tersembunyi', () {
    test('penanda sidebar menunggu lewat TabTerlihat', () {
      expect(kode(menu), contains('TabTerlihat.instance.jedaLalu'));
      // Jeda polos berarti tab yang tersembunyi semalaman tetap
      // bertanya sampai pagi.
      final i = kode(menu).indexOf('_penandaBerkala');
      final blok = kode(menu).substring(i);
      expect(blok.substring(0, 400),
          isNot(contains('Future<void>.delayed')));
    });

    test('tombol bantuan ikut berhenti, dan tidak lagi tiap menit', () {
      final fab = kode(File('lib/widgets/support_fab.dart').readAsStringSync());
      expect(fab, contains('TabTerlihat.instance.terlihat'));
      expect(fab, isNot(contains('Timer.periodic(const Duration(minutes: 1)')));
    });
  });

  test('aturan "belum dibaca" di SQL sama dengan yang di Dart', () {
    // Dua tempat menghitung satu angka: fungsi SQL untuk penandanya,
    // dan SupportTicket.belumDibaca untuk layar Customer Service.
    // Keduanya harus setuju — penanda yang menyebut 3 di atas layar
    // yang menampilkan 2 lebih buruk daripada tidak ada penanda.
    //
    // Yang dijaga bentuk aturannya: dibandingkan kapan LAWAN BICARA
    // terakhir bicara terhadap kapan kita terakhir membaca. Sapaan
    // otomatis adalah pesan dari admin, jadi membandingkan "siapa yang
    // paling terakhir bicara" akan menganggap pengaduan yang baru
    // disapa mesin sudah terbaca manusia.
    final sql = File('supabase/penanda_dihitung_di_server.sql')
        .readAsStringSync()
        .replaceAll(RegExp(r'^\s*--.*$', multiLine: true), '');
    final dart = File('lib/models/support_ticket.dart').readAsStringSync();

    // Sisi admin: lawannya pelapor, yang dibaca admin.
    expect(sql, contains('t.last_reporter_at is not null'));
    expect(sql, contains('t.last_reporter_at > t.admin_read_at'));
    // Sisi pelapor: kebalikannya.
    expect(sql, contains('t.last_admin_at is not null'));
    expect(sql, contains('t.last_admin_at > t.reporter_read_at'));

    // Dan sisi Dart memang masih memakai empat kolom yang sama —
    // kalau salah satunya diganti, yang di SQL tidak ikut berubah.
    for (final kolom in [
      'lastReporterAt',
      'lastAdminAt',
      'adminReadAt',
      'reporterReadAt',
    ]) {
      expect(dart, contains(kolom), reason: kolom);
    }
  });

  test('satu pendetak dibagi semua penanda yang sama', () {
    // Angka yang sama dipasang dua kali: butir sidebar, dan kartunya
    // di Beranda. Sidebar konsol web tidak bisa disembunyikan, jadi
    // saat orangnya di Beranda keduanya hidup bersamaan — dan tanpa
    // berbagi, dua penanda berarti empat permintaan.
    //
    // Halaman itu juga yang paling sering ditinggal terbuka.
    expect(kode(menu), contains('class _PendetakPenanda'));
    expect(kode(menu), contains('StreamController<int>.broadcast'));
    // Kuncinya memuat email dan resto: tanpa itu, orang yang berbeda
    // berbagi satu angka, dan yang kedua melihat kotak masuk yang
    // pertama.
    expect(kode(menu), contains(r"'inbox:$email:${auth.restoId}'"));
    expect(kode(menu), contains(r"'tiket:${auth.user?.email}'"));
  });

  group('anti-kosong', () {
    test('berkasnya memang terbaca', () {
      expect(menu.length, greaterThan(10000));
      expect(kode(menu), contains('_inboxBelumDibaca'));
      expect(kode(menu), contains('_supportBelumDibaca'));
    });
  });
}
