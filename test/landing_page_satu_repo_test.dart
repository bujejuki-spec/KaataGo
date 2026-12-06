import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pos_app/db/setelan_platform_repository.dart';
import 'package:pos_app/supabase_config.dart';

/// Landing page tinggal di repo ini, dilayani di `/landing-page`.
///
/// ── Kenapa digabung ────────────────────────────────────────────────
///
/// Dulu repo terpisah, dan terpisahnya itu yang jadi masalah: halaman
/// harga publiknya memanggil `rpc/paket_publik` dengan URL dan kunci
/// proyek Supabase LAMA sampai hari proyek itu dimatikan. Tidak ada
/// yang salah di repo ini, dan tidak ada tes di repo ini yang bisa
/// melihatnya.
///
/// Sekarang ia ikut dibangun bersama konsolnya: berkasnya di `web/`,
/// yang isinya disalin apa adanya oleh Flutter ke `build/web/`.
///
/// ── Yang TIDAK pindah ──────────────────────────────────────────────
///
/// Repo `KaataGo-LandingPage` tetap hidup, dan tidak boleh dihapus:
///
///   1. Alamat lamanya, `bujejuki-spec.github.io/KaataGo-LandingPage/`,
///      sudah beredar — ia nilai bawaan tombol "Situs KaataGo" di layar
///      Tentang, dan tersimpan di `setelan_platform` basis data.
///   2. APK-nya dirilis dari sana. Pembaruan di aplikasi yang sudah
///      terpasang mengunduh dari
///      `releases/latest/download/KaataGo.apk` — memindahkan rilisnya
///      berarti setiap APK yang sudah ada di tangan orang berhenti
///      bisa memperbarui diri.
void main() {
  final halaman = File('web/landing-page/index.html');

  group('halamannya ada dan utuh', () {
    test('ada di web/landing-page/', () {
      expect(halaman.existsSync(), isTrue);
      // Halaman sungguhan, bukan sisa berkas kosong.
      expect(halaman.readAsStringSync().length, greaterThan(50000));
    });

    test('berkas pendampingnya ikut', () {
      // downloads.json diambil dengan jalur RELATIF oleh halamannya —
      // tanpa ia, angka unduhan yang sudah dipanen hilang dan
      // hitungannya mundur ke angka rilis terakhir saja.
      expect(File('web/landing-page/downloads.json').existsSync(), isTrue);
      expect(File('web/landing-page/kaata-icon.png').existsSync(), isTrue);
    });
  });

  group('menunjuk proyek Supabase yang sama dengan aplikasinya', () {
    final isi = halaman.readAsStringSync();

    test('URL-nya sama', () {
      // Ini kegagalan yang sudah pernah terjadi, dan alasan halaman ini
      // digabung ke sini.
      expect(isi, contains(SupabaseConfig.url));
    });

    test('kuncinya sama', () {
      expect(isi, contains(SupabaseConfig.anonKey));
    });

    test('tidak ada kunci rahasia di halaman publik', () {
      for (final r in const ['service_role', 'sb_secret_', 'eyJ']) {
        expect(isi, isNot(contains(r)),
            reason: '$r tidak boleh di halaman yang dibuka siapa pun');
      }
    });
  });

  group('Vercel melayaninya sebagai berkas, bukan sebagai aplikasi', () {
    final vercel = File('vercel.json').readAsStringSync();
    final alur = File('.github/workflows/web.yml').readAsStringSync();

    test('vercel.json ikut disalin ke hasil build', () {
      // Vercel TIDAK membangun repo ini — ia tersambung ke repo situs
      // dan hanya menyajikan berkas yang didorong workflow. Jadi yang
      // dibacanya vercel.json di akar REPO SITUS.
      //
      // Tanpa langkah penyalinan ini, berkas di akar repo sumber tidak
      // pernah dibaca siapa pun: aturannya tertulis, dan tidak
      // berlaku. Itu keadaan yang sudah pernah terjadi, dan tidak ada
      // satu pun galat yang menyertainya.
      expect(alur, contains('cp vercel.json build/web/vercel.json'));
      expect(alur.indexOf('cp vercel.json'),
          lessThan(alur.indexOf('Dorong ke repo situs')),
          reason: 'disalin sesudah dorong berarti tidak pernah ikut '
              'terdorong');
    });

    test('tidak mengaku membangun apa pun di Vercel', () {
      // buildCommand dan outputDirectory pernah ada di sini, ditulis
      // dengan anggapan Vercel membangun repo ini. Ia tidak. Config
      // yang menjanjikan build yang tidak pernah berjalan membuat
      // orang menyetel Environment Variables yang tidak dibaca siapa
      // pun — dan menyimpulkan kodenya yang salah.
      expect(vercel, isNot(contains('buildCommand')));
      expect(vercel, isNot(contains('outputDirectory')));
      expect(File('tool/vercel_build.sh').existsSync(), isFalse);
    });

    test('aturan rewrite mengecualikan /landing-page', () {
      // Tanpa pengecualian ini, aturan SPA menelan /landing-page dan
      // yang terbuka aplikasi Flutter-nya — halaman penjualannya tidak
      // bisa dibuka sama sekali, dan tidak ada galat yang menyertainya.
      expect(vercel, contains('(?!landing-page)'));
    });

    test('tanpa garis miring di ujung: DIALIHKAN, bukan disajikan', () {
      // Pernah ditulis sebagai rewrite — /landing-page menjawab 200
      // dengan isi index.html, tanpa mengubah alamatnya. Halamannya
      // terbuka, tapi peramban masih merasa berada di /landing-page,
      // jadi setiap rujukan relatif di dalamnya dicari di AKAR:
      // kaata-icon.png jadi /kaata-icon.png, dan 404.
      //
      // Gagalnya sebagian, dan itu yang membuatnya mahal: halamannya
      // tampil rapi, cuma gambarnya hilang. GitHub Pages tidak kena
      // karena ia menjawab 301 ke /landing-page/ — jadi bedanya baru
      // terlihat di Vercel.
      final c = jsonDecode(vercel) as Map<String, dynamic>;
      final alih = (c['redirects'] as List)
          .cast<Map<String, dynamic>>()
          .firstWhere((r) => r['source'] == '/landing-page',
              orElse: () => <String, dynamic>{});
      expect(alih['destination'], '/landing-page/',
          reason: '/landing-page harus DIALIHKAN ke /landing-page/');

      final tulis = (c['rewrites'] as List).cast<Map<String, dynamic>>();
      expect(tulis.any((r) => r['source'] == '/landing-page'), isFalse,
          reason: 'rewrite untuk /landing-page membuat rujukan relatif '
              'di halamannya dicari di akar');
    });

    test('aturan yang menangkap semua tetap mengecualikan landing-page', () {
      // Kalau tidak, /landing-page/ ikut tertelan dan yang terbuka
      // aplikasi Flutter-nya.
      final c = jsonDecode(vercel) as Map<String, dynamic>;
      final semua = (c['rewrites'] as List).cast<Map<String, dynamic>>();
      // Yang terakhir aturan tangkap-semua; di depannya alias
      // /bo-merchant, yang memang harus didahulukan karena Vercel
      // memakai aturan pertama yang cocok.
      expect(semua.last['source'], contains('(?!landing-page)'));
      expect(semua.last['destination'], '/index.html');
      expect(semua.where((r) => r['source'].toString().contains('landing-page')),
          hasLength(1),
          reason: 'lebih dari satu aturan menyebut landing-page: yang '
              'kedua tidak akan pernah terbaca');
    });
  });

  /// `/bo-merchant` bukan pengaman. Bundelnya publik dan `/` membuka
  /// layar masuk yang sama; yang menjaga tetap RLS dan pemeriksaan
  /// peran. Ia hanya alamat yang dibagikan ke merchant — berguna untuk
  /// "jangan dipajang", bukan untuk "tidak bisa dimasuki".
  group('/bo-merchant: alias konsol, bukan pemindahan', () {
    final c =
        jsonDecode(File('vercel.json').readAsStringSync()) as Map<String, dynamic>;
    final tulis = (c['rewrites'] as List).cast<Map<String, dynamic>>();

    test('ada aturannya sendiri, bukan kebetulan', () {
      // Tanpa aturan ini /bo-merchant tetap jalan — tertangkap aturan
      // SPA yang mengirim tiap jalur tanpa titik ke index.html. Tapi
      // itu kebetulan: siapa pun yang memperketat aturan itu nanti
      // mematikan alamat yang sudah dibagikan ke merchant, dan tidak
      // ada satu pun tes yang gagal.
      expect(tulis.any((r) => r['source'] == '/bo-merchant'), isTrue);
      expect(tulis.any((r) => r['source'] == '/bo-merchant/(.*)'), isTrue);
    });

    test('akar dialihkan, TAPI tidak untuk pemindai QR', () {
      // Akar sekarang mengarah ke halaman penjualan. Yang membuatnya
      // aman cuma satu baris: syarat `missing` pada query `resto`.
      //
      // QR meja berisi /?resto=<id>&meja=<n>, dan query ikut terkirim
      // ke server. Tanpa syarat itu, setiap stiker yang sudah
      // tertempel membuka halaman penjualan — dan pelanggan yang
      // memindainya tidak punya cara tahu menu mejanya ada di mana.
      final alih = (c['redirects'] as List).cast<Map<String, dynamic>>();
      final akar = alih.firstWhere((r) => r['source'] == '/',
          orElse: () => <String, dynamic>{});
      expect(akar['destination'], '/landing-page/');
      final syarat = (akar['missing'] as List?)?.cast<Map<String, dynamic>>();
      expect(syarat, isNotNull,
          reason: 'tanpa `missing`, pengalihan akar menelan QR meja');
      expect(syarat!.any((m) => m['type'] == 'query' && m['key'] == 'resto'),
          isTrue);
    });

    test('pengalihan akar SEMENTARA, bukan permanen', () {
      // 301 di akar disimpan peramban dan tetap dijalankan meski
      // aturannya sudah dicabut. Mengembalikannya berarti meminta tiap
      // orang mengosongkan cache-nya sendiri — termasuk orang yang
      // tidak tahu apa itu.
      final alih = (c['redirects'] as List).cast<Map<String, dynamic>>();
      final akar = alih.firstWhere((r) => r['source'] == '/');
      expect(akar['permanent'], isFalse);
    });

    test('yang ikut pindah karena akar dialihkan', () {
      // Aplikasinya memakai strategi URL hash: tiap layar beralamat
      // /#/sesuatu, dan jalur yang sampai ke server selalu '/'. Jadi
      // pengalihan akar mengenai SEMUA pintu masuk aplikasi, bukan
      // cuma kunjungan polos. Dua di antaranya tidak terlihat sampai
      // dipakai.
      final sw = File('web/firebase-messaging-sw.js').readAsStringSync();
      expect(sw, contains("akar + 'bo-merchant'"),
          reason: 'ketukan notifikasi akan membuka halaman penjualan');

      final manifest =
          jsonDecode(File('web/manifest.json').readAsStringSync())
              as Map<String, dynamic>;
      expect(manifest['start_url'], '/bo-merchant',
          reason: 'PWA yang dipasang akan membuka halaman penjualan');
    });
  });

  group('alamat lamanya tetap dilayani', () {
    test('tombol Situs KaataGo mengikuti alamat web, tidak ditulis lagi', () {
      // Dua alamat yang harus setuju selamanya adalah dua alamat yang
      // salah satunya pasti tertinggal. Jadi ia diturunkan dari
      // kAlamatWeb: ganti WEB_BASE_URL, tautan ini ikut.
      final repo =
          File('lib/db/setelan_platform_repository.dart').readAsStringSync();
      expect(repo, contains(r"'${kAlamatWeb}landing-page/'"));
      expect(SetelanPlatformRepository.tautanSitusBawaan,
          endsWith('/landing-page/'));
      // Dan cadangannya harus lolos pemeriksaannya sendiri, kalau
      // tidak tombolnya rusak persis saat basis data tak terbaca.
      expect(
          SetelanPlatformRepository.tautanSah(
              SetelanPlatformRepository.tautanSitusBawaan),
          isTrue);
    });

    test('nilai di basis data punya skripnya sendiri', () {
      // Semaian aslinya `on conflict do nothing`, jadi baris yang
      // sudah ada tidak pernah berubah oleh semaian. Tanpa skrip ini,
      // kode diganti dan tombolnya tetap membuka alamat lama — karena
      // yang berlaku nilai di basis data.
      final sql =
          File('supabase/tautan_situs_ke_landing_page.sql').readAsStringSync();
      expect(sql, contains('on conflict (kunci) do update'));
      expect(sql, contains('/landing-page/'));
    });

    test('pembaruan APK tetap diunduh dari repo lama', () {
      // APK yang sudah terpasang mengunduh dari alamat ini. Mengubahnya
      // tidak mengubah aplikasi yang sudah ada di tangan orang — yang
      // berubah cuma tempat yang dicari oleh versi berikutnya.
      final layar = File('lib/screens/publish_announcement_screen.dart')
          .readAsStringSync();
      expect(layar,
          contains('KaataGo-LandingPage/releases/latest/download/KaataGo.apk'));
    });
  });
}
