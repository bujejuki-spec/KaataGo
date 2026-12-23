import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Kueri yang mengangkut kolom base64 yang tidak dipakainya.
///
/// `.select()` polos di PostgREST berarti SELECT * — seluruh kolom,
/// termasuk yang isinya gambar. Diukur di server:
///
///   restaurants.logo_base64        71 kB/baris  x 26 baris
///   app_announcements.image_base64 513 kB/baris x 4 dari 148 baris
///   settings.qris_static_base64    251 kB/baris
///
/// Daftar merchant: 420 kB jadi 10 kB. Kotak masuk: 2,15 MB jadi
/// 130 kB. Keduanya dibuka pelanggan yang baru mau memilih mau makan
/// di mana.
///
/// Yang dijaga di sini bukan hematnya, tapi supaya `.select()` polos
/// tidak diam-diam kembali ke berkas-berkas ini. Ia tidak pernah
/// memberi galat — cuma tagihan egress yang naik tanpa sebab yang
/// kelihatan.
void main() {
  const berkasWajibBerkolom = {
    'lib/db/restaurant_repository.dart': 'restaurants',
    'lib/db/announcement_repository.dart': 'app_announcements',
    'lib/providers/settings_provider.dart': 'settings',
    'lib/screens/settings_screen.dart': 'settings',
    'lib/screens/payment_info_screen.dart': 'settings',
    'lib/db/billing_repository.dart': 'billing_invoices',
  };

  group('tidak ada select() polos di kueri yang mahal', () {
    berkasWajibBerkolom.forEach((p, tabel) {
      test('$p ($tabel)', () {
        final t = File(p).readAsStringSync();
        final i = t.indexOf("from('$tabel')");
        expect(i, greaterThan(-1), reason: '$p tidak lagi membaca $tabel?');
        // Semua pembacaan tabel ini harus menyebut kolomnya.
        for (final m in RegExp('from.$tabel.').allMatches(t)) {
          final blok = t.substring(m.end, (m.end + 200).clamp(0, t.length));
          final adaSelect = blok.contains('.select(');
          if (!adaSelect) continue; // update/insert/delete
          expect(blok.contains('.select()'), isFalse,
              reason: 'Masih ada .select() polos atas $tabel di $p');
        }
      });
    });
  });

  test('daftar pengumuman tidak meminta image_base64', () {
    final t = File('lib/db/announcement_repository.dart').readAsStringSync();
    expect(t, contains('_kolomPengumuman'));
    // Yang dilarang MEMINTANYA, bukan menyebutnya: insert pengumuman
    // baru memang menuliskan gambarnya, dan itu benar.
    final kolom = RegExp(r"const _kolomPengumuman = ([\s\S]*?);")
        .firstMatch(t)!
        .group(1)!;
    expect(kolom.contains('image_base64'), isFalse,
        reason: 'Daftarnya cukup tahu has_image; isinya diambil '
            'GambarPengumumanRepository saat pengumumannya dibuka.');
    expect(t, contains('has_image'));
  });

  test('daftar resto tidak meminta logo_base64', () {
    final t = File('lib/db/restaurant_repository.dart').readAsStringSync();
    expect(t, contains('_kolomResto'));
    final kolom = RegExp(r"const _kolomResto = ([\s\S]*?);").firstMatch(t);
    expect(kolom, isNotNull);
    expect(kolom!.group(1)!.contains('logo_base64'), isFalse,
        reason: 'Logonya disisipkan _lengkapiLogo dari tabel resto_logo, '
            'jadi yang diangkut di sini akan ditimpa juga.');
  });

  test('gambar pengumuman punya ingatan sesi', () {
    // Tanpa ingatan, tiap kali daftarnya digulirkan gambarnya
    // ditanyakan ulang — memindahkan masalahnya dari besar jadi sering.
    final t =
        File('lib/db/gambar_pengumuman_repository.dart').readAsStringSync();
    expect(t, contains('static final Map<String, String?> _ingatan'));
    expect(t, contains('inFilter'),
        reason: 'Diambil borongan, bukan satu permintaan per gambar.');
  });

  test('daftar tagihan tidak meminta proof_base64', () {
    final t = File('lib/db/billing_repository.dart').readAsStringSync();
    // Komentar dibuang dulu: yang diperiksa kolom apa saja yang
    // DIMINTA, bukan kata-kata di sekitarnya. Sempat merah sekali
    // karena sebuah komentar di tengah deklarasinya menyebut
    // proof_base64 justru untuk menjelaskan kenapa ia tidak diminta.
    final kolom = RegExp(r"const _kolomTagihan = ([\s\S]*?);")
        .firstMatch(t)!
        .group(1)!
        .replaceAll(RegExp(r'//[^\n]*'), '');
    expect(kolom.contains('proof_base64'), isFalse,
        reason: '83 kB per baris x sampai 500 baris sekali buka.');
    expect(kolom, contains('has_proof'));
    // Nama restonya tetap ikut — layar lintas resto tanpa nama resto
    // adalah daftar yang tidak bisa dipakai.
    expect(t, contains('restaurants(name)'));
  });

  test('ingatan bukti dilupakan sesudah bukti baru dikirim', () {
    final t = File('lib/screens/billing_screen.dart').readAsStringSync();
    expect(t, contains('BuktiTagihanRepository.lupakan'),
        reason: 'Tanpa ini, Super Admin di perangkat yang sama masih '
            'melihat bukti yang lama.');
  });

  test('SQL kolom bentukannya tersedia untuk dijalankan', () {
    final sql =
        File('supabase/pengumuman_gambar_terpisah.sql').readAsStringSync();
    expect(sql, contains('add column if not exists has_image'));
    expect(sql, contains('generated always as'));
    expect(sql, contains('stored'),
        reason: 'Diisi aplikasi, nilainya bisa melenceng dari kolomnya.');

    final sqlBukti = File('supabase/bukti_tagihan_ditanya_saat_dilihat.sql')
        .readAsStringSync();
    expect(sqlBukti, contains('add column if not exists has_proof'));
    expect(sqlBukti, contains('generated always as'));
    expect(sqlBukti, contains('stored'));
  });
}
