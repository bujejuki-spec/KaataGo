import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pos_app/models/menu_access.dart';

/// Menu apa saja yang DIBELI tiap paket langganan.
///
/// UAM menjawab "siapa boleh apa di merchant ini" — keputusan tentang
/// orang. Ini menjawab "paket ini dapat apa" — keputusan tentang
/// produk, sama untuk setiap merchant yang membelinya.
void main() {
  group('yang berlaku yang paling membatasi', () {
    test('paket yang menutup menang atas peran yang membuka', () {
      // Owner yang bisa menembus batas paketnya membuat paket berhenti
      // berarti.
      expect(TingkatAkses.ubah.palingSempit(TingkatAkses.tidakAda),
          TingkatAkses.tidakAda);
      expect(TingkatAkses.ubah.palingSempit(TingkatAkses.lihat),
          TingkatAkses.lihat);
    });

    test('peran yang menutup menang atas paket yang membuka', () {
      // Premium membuka Jurnal GL untuk merchant itu, tapi kasirnya
      // tetap tidak melihatnya kalau KaataGo Admin menutupnya.
      expect(TingkatAkses.tidakAda.palingSempit(TingkatAkses.ubah),
          TingkatAkses.tidakAda);
      expect(TingkatAkses.lihat.palingSempit(TingkatAkses.ubah),
          TingkatAkses.lihat);
    });

    test('dua-duanya penuh tetap penuh', () {
      expect(TingkatAkses.ubah.palingSempit(TingkatAkses.ubah),
          TingkatAkses.ubah);
    });
  });

  group('penggabungannya di AuthProvider', () {
    final auth = File('lib/providers/auth_provider.dart').readAsStringSync();

    test('membaca keduanya, bukan salah satunya', () {
      expect(auth, contains('MenuAccessRepository().untukPeran('));
      expect(auth, contains('PaketMenuAccessRepository().untukPaket('));
      expect(auth, contains('.palingSempit('));
    });

    test('paket percobaan dinilai dari paket yang dicobanya', () {
      // Itu memang paket yang sedang ia pakai.
      expect(auth, contains('keadaan.paket ?? keadaan.trialPaket'));
    });

    test('gagal membaca paket TIDAK menutup segalanya', () {
      // Merchant yang kehilangan seluruh menunya karena satu query
      // gagal jauh lebih buruk daripada merchant yang sesaat melihat
      // menu yang belum dibelinya.
      final blok = auth.substring(
          auth.indexOf('Future<Map<String, TingkatAkses>> _aksesPaket('));
      expect(blok.substring(0, blok.indexOf('\n  }')),
          contains('return const {};'));
    });
  });

  group('yang belum diatur tidak mencabut apa pun', () {
    test('tabel kosong berarti paket mendapat semuanya', () {
      final repo =
          File('lib/db/paket_menu_access_repository.dart').readAsStringSync();
      // Tingkat penuh MENGHAPUS barisnya — tabel yang isinya hanya
      // pembatasan bisa dibaca sebagai daftar apa yang tidak dibeli.
      expect(repo, contains('if (tingkat == TingkatAkses.ubah)'));
      expect(repo, contains('.delete()'));
    });

    test('SQL-nya memakai kunci dan tingkat yang sama dengan UAM', () {
      final sql = File('supabase/uam_paket.sql').readAsStringSync();
      expect(sql, contains('create table if not exists paket_menu_access'));
      expect(sql, contains("check (level in ('none', 'view', 'edit'))"));
      expect(sql, contains("check (paket in ('basic', 'premium'))"));
      // Ditulis KaataGo Admin saja: merchant yang bisa mengatur isi
      // paketnya sendiri berarti tidak membeli apa pun.
      expect(sql, contains('using (is_super_admin()) with check (is_super_admin())'));
    });
  });

  test('layarnya terdaftar di aplikasi dan konsol web', () {
    final hub =
        File('lib/screens/super_admin_home_screen.dart').readAsStringSync();
    expect(hub, contains("title: 'Akses Menu per Paket'"));
    final web = File('lib/screens/web_menu.dart').readAsStringSync();
    expect(web, contains("judul: 'Akses Menu per Paket'"));
    expect(web, contains('layar: SuperAdminUamPaketScreen.new'));
  });
}
