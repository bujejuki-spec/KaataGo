import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Menu apa saja yang DIBELI tiap paket langganan.
///
/// UAM menjawab "siapa boleh apa di merchant ini" — keputusan tentang
/// orang. Ini menjawab "paket ini dapat apa" — keputusan tentang
/// produk, sama untuk setiap merchant yang membelinya.
void main() {
  group('paket adalah NILAI AWAL, bukan batas atas', () {
    final auth = File('lib/providers/auth_provider.dart').readAsStringSync();
    final semai = File('lib/utils/semai_uam_paket.dart').readAsStringSync();

    test('yang berlaku UAM per merchant, titik', () {
      // Penggabungan "yang paling membatasi" sempat dipasang lalu
      // dibuang: dengan itu, pengecualian yang sudah disetel KaataGo
      // Admin di layar UAM diam-diam tidak berlaku — dan yang
      // menyetelnya melihat setelannya tersimpan lalu tetap tidak
      // terjadi apa-apa.
      expect(auth, contains('MenuAccessRepository().untukPeran('));
      expect(auth, isNot(contains('.palingSempit(')));
      expect(auth, isNot(contains('PaketMenuAccessRepository()')));
    });

    test('nilainya disemai saat merchantnya DIBUAT, sekali', () {
      final buat =
          File('lib/screens/restaurant_create_screen.dart').readAsStringSync();
      expect(buat, contains('SemaiUamPaket().semai('));
      // Menyemai ulang pada tiap penyuntingan akan mengembalikan
      // pengecualian yang sudah disetel ke nilai paketnya.
      expect(buat, contains('if (!_isEditing) {'));
    });

    test('gagal menyemai tidak membatalkan pembuatan merchantnya', () {
      // Restonya sudah jadi, dan akses yang belum tersemai tinggal
      // ditekan sekali dari layar UAM.
      final buat =
          File('lib/screens/restaurant_create_screen.dart').readAsStringSync();
      final blok = buat.substring(buat.indexOf('SemaiUamPaket().semai('));
      expect(blok.substring(0, blok.indexOf('\n      }')),
          contains('} catch (_) {'));
    });

    test('penyemaian tidak menimpa yang sudah disetel', () {
      // Penyemaian yang menimpa akan menghapus setiap pengecualian
      // yang pernah dibuat seseorang.
      expect(semai, contains('bool timpa = false'));
      expect(semai, contains("if (!timpa && sudahAda.contains('\$peran|\$menu')) continue;"));
    });

    test('hanya menu yang memang milik peran itu yang disemai', () {
      // Katalognya tinggal di aplikasi; menyalinnya ke SQL berarti dua
      // daftar yang akan berbeda, lalu peran mendapat baris untuk menu
      // yang tidak pernah dimilikinya.
      expect(semai, contains('for (final peran in katalogMenu.keys)'));
      expect(semai, contains("for (final menu in katalogMenu[peran]!)"));
    });

    test('paket yang berubah diterapkan dengan sadar, dari layar UAM', () {
      final layar =
          File('lib/screens/super_admin_uam_screen.dart').readAsStringSync();
      expect(layar, contains("tooltip: 'Isi dari paket'"));
      expect(layar, contains('SemaiUamPaket().semai('));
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
