import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Gambar tidak boleh duduk di tabel yang dialirkan realtime.
///
/// ── Aturannya, dan kenapa ia tidak terlihat saat dilanggar ─────────
///
/// `.stream()` Supabase selalu mengirim BARIS UTUH dan tidak bisa
/// memilih kolom. Satu kolom gambar di tabel yang dialirkan berarti
/// gambar itu terkirim ulang tiap kali baris itu berubah, ke setiap
/// perangkat yang mendengarkan, dan sekali lagi penuh tiap kali sebuah
/// koneksi tersambung ulang.
///
/// Tidak ada yang error. Layarnya tetap benar. Yang berubah cuma
/// tagihan, sebulan kemudian.
///
/// Repo ini sudah pernah menyimpulkan itu — lihat gambar_base64.sql,
/// bagian "kenapa foto menu punya TABELNYA SENDIRI". Kesimpulannya
/// hanya diterapkan pada foto menu; empat kolom gambar lain tertinggal
/// di tabel yang dialirkan, dan salah satunya 82 kB rata-rata di tabel
/// yang dialirkan ke pelanggan.
///
/// Berkas ini menjaga yang sudah dipindah, dan mencatat yang belum.
void main() {
  group('QRIS statis sudah keluar dari settings', () {
    test('ada tabelnya sendiri, dengan RLS', () {
      final sql = File('supabase/qris_statis_keluar_dari_settings.sql')
          .readAsStringSync();
      expect(sql, contains('create table if not exists qris_statis_foto'));
      expect(sql, contains('enable row level security'));
      // Ditulis hanya oleh resto yang bersangkutan: QRIS yang tertukar
      // berarti uang pelanggan masuk ke rekening orang lain.
      expect(sql,
          contains("is_resto_employee(resto_id, array['owner', 'admin'])"));
      // Dibaca siapa pun: pelanggan yang memindai QR meja tidak login.
      expect(sql, contains('for select using (true)'));
    });

    test('pengosongan kolom lama terpisah, dan berpengaman', () {
      // Memindahkan saja belum menghemat apa pun — Postgres tetap
      // mengirim kolom lamanya. Tapi mengosongkannya sebelum aplikasi
      // baru terpasang berarti pelanggan melihat kotak putih di layar
      // pembayaran.
      final sql = File('supabase/qris_statis_kosongkan_kolom_lama.sql')
          .readAsStringSync();
      expect(sql, contains('JANGAN dijalankan sebelum'));
      // Menolak jalan kalau tabel barunya belum berisi: tanpa ini,
      // menjalankannya duluan menghapus satu-satunya salinan QRIS tiap
      // merchant.
      expect(sql, contains('raise exception'));
      expect(sql, contains('from qris_statis_foto'));
    });

    test('aplikasi membacanya dari tabel itu, lewat satu pintu', () {
      final repo = File('lib/db/metode_bayar_repository.dart')
          .readAsStringSync()
          .replaceAll(RegExp(r'^\s*//.*$', multiLine: true), '');
      // Disisipkan di repositori, bukan diambil sendiri-sendiri oleh
      // enam layar yang memakainya — satu layar yang ketinggalan
      // berarti satu tempat yang QR-nya kosong.
      expect(repo, contains('_lengkapiGambar'));
      expect(repo, contains('QrisStatisRepository()'));
      expect(File('lib/db/qris_statis_repository.dart').existsSync(), isTrue);
    });

    test('layar QRIS pelanggan tidak lagi mengalirkan baris settings', () {
      final layar = File('lib/screens/customer_qris_screen.dart')
          .readAsStringSync()
          .replaceAll(RegExp(r'^\s*//.*$', multiLine: true), '');
      // Yang dipakainya cuma nama merchant dan ID QRIS — dua teks
      // pendek — tapi alirannya membawa baris utuh selama layar
      // pembayaran terbuka.
      expect(layar, isNot(contains("from('settings')\n            .stream")));
      expect(layar, contains("select('merchant_name, qris_id')"));
    });
  });

  group('logo merchant sudah keluar dari restaurants', () {
    test('ada tabelnya sendiri, dengan RLS yang sama ketatnya', () {
      final sql = File('supabase/logo_resto_keluar_dari_restaurants.sql')
          .readAsStringSync();
      expect(sql, contains('create table if not exists resto_logo'));
      expect(sql, contains('enable row level security'));
      expect(sql,
          contains("is_resto_employee(resto_id, array['owner', 'admin'])"));
      // Daftar resto adalah hal pertama yang dilihat pelanggan baru,
      // sebelum ia login.
      expect(sql, contains('for select using (true)'));
    });

    test('diambil borongan untuk daftar, bukan satu per satu', () {
      // Daftar resto butuh belasan logo sekaligus. Satu per satu
      // berarti belasan permintaan berurutan tiap kali layarnya
      // dibuka — memindahkan masalahnya dari besar jadi banyak, dan
      // hasilnya lebih lambat daripada sebelum dipindah.
      final repo = File('lib/db/logo_resto_repository.dart')
          .readAsStringSync()
          .replaceAll(RegExp(r'^\s*//.*$', multiLine: true), '');
      expect(repo, contains("inFilter('resto_id'"));
      final resto = File('lib/db/restaurant_repository.dart')
          .readAsStringSync()
          .replaceAll(RegExp(r'^\s*//.*$', multiLine: true), '');
      expect(resto, contains('_lengkapiLogoBanyak'));
      // Dua jalan masuk daftar resto, keduanya harus lewat yang
      // borongan: getAll untuk super admin, getAllActive untuk
      // pelanggan.
      expect('_lengkapiLogoBanyak('.allMatches(resto).length,
          greaterThanOrEqualTo(3));
    });

    test('pengosongan kolom lama terpisah, dan berpengaman', () {
      final sql = File('supabase/logo_resto_kosongkan_kolom_lama.sql')
          .readAsStringSync();
      expect(sql, contains('JANGAN dijalankan sebelum'));
      expect(sql, contains('raise exception'));
    });

    test('salinan sebagiannya tidak mungkin', () {
      // denganLogo, bukan copyWith umum: satu-satunya kolom yang
      // pernah datang dari tempat lain adalah logonya. copyWith
      // dua puluh parameter mengundang penyalinan setengah, dan baris
      // resto yang disalin setengah menimpa data sungguhan saat
      // disimpan.
      final model = File('lib/models/restaurant.dart').readAsStringSync();
      expect(model, contains('Restaurant denganLogo('));
      expect(model, isNot(contains('Restaurant copyWith(')));
    });
  });

  group('bukti bayar sudah keluar dari orders', () {
    final sql =
        File('supabase/bukti_bayar_keluar_dari_orders.sql').readAsStringSync();

    test('ada tabelnya sendiri', () {
      expect(sql, contains('create table if not exists bukti_bayar_pesanan'));
      expect(sql, contains('enable row level security'));
    });

    test('tidak ada kebijakan menulis — hanya lewat fungsinya', () {
      // Tabel yang bisa ditulis langsung berarti siapa pun yang punya
      // id pesanan bisa menempelkan gambar apa pun sebagai bukti
      // bayar, lalu mengambil pesanannya.
      expect(sql, isNot(contains('for all using')));
      expect(sql, isNot(contains('for insert')));
      expect(sql, contains('grant select on bukti_bayar_pesanan'));
      expect(
          sql,
          isNot(contains('grant insert, update, delete on '
              'bukti_bayar_pesanan')));
    });

    test('syaratnya tetap diperiksa di satu tempat', () {
      // Pemeriksaan yang ditiru di kebijakan tabel adalah tempat kedua
      // yang harus setuju selamanya.
      expect(sql, contains('tidak dibayar lewat QRIS Statis'));
      expect(sql, contains('sudah selesai pembayarannya'));
      expect(sql, contains('security definer'));
    });

    test('penanda ringan tetap ikut mengalir', () {
      // Kasir perlu tahu pesanan mana yang sudah berbukti tanpa
      // membukanya satu per satu — tapi yang ikut mengalir cuma satu
      // boolean, bukan gambarnya.
      expect(sql, contains('add column if not exists ada_bukti_bayar'));
      final model = File('lib/models/customer_order.dart').readAsStringSync();
      expect(model, contains('final bool adaBuktiBayar'));
      final layar = File('lib/screens/pending_payment_screen.dart')
          .readAsStringSync()
          .replaceAll(RegExp(r'^\s*//.*$', multiLine: true), '');
      expect(layar, contains('order.adaBuktiBayar'));
      // Gambarnya diambil saat dialognya dibuka.
      expect(layar, contains('BuktiBayarRepository().gambar('));
    });

    test('baris lama tetap dikenali walau belum ditandai', () {
      final model = File('lib/models/customer_order.dart').readAsStringSync();
      // Penanda yang null pada baris lama tidak boleh berarti "tidak
      // ada bukti" — buktinya ada, cuma kolomnya belum terisi.
      expect(model, contains("(data['ada_bukti_bayar'] as bool?) ??"));
    });
  });

  group('bukti setoran sudah keluar dari cash_deposits', () {
    final sql = File('supabase/bukti_setoran_keluar_dari_cash_deposits.sql')
        .readAsStringSync();

    test('ada tabelnya sendiri, dengan RLS', () {
      expect(sql, contains('create table if not exists bukti_setoran'));
      expect(sql, contains('enable row level security'));
      // Hak bacanya ditanyakan ke barisnya di cash_deposits, bukan
      // ditiru dengan daftar peran kedua yang harus setuju selamanya.
      expect(sql, contains('from cash_deposits d where d.id'));
      // Tidak ada kebijakan menulis: yang mengisi hanya pemicunya.
      expect(sql, isNot(contains('for insert with check')));
      expect(sql, isNot(contains('for update using')));
    });

    test('dua penanda ikut mengalir, gambarnya tidak', () {
      expect(sql, contains('add column if not exists ada_bukti boolean'));
      expect(
          sql, contains('add column if not exists ada_bukti_terima boolean'));
    });

    test('yang mencerminkan pemicunya, bukan tiap pemanggilnya', () {
      // Yang menulis dua kolom ini ada tiga: create() dari Dart dan dua
      // versi terima_pickup. Menitipkannya pada pemanggil berarti tiga
      // tempat yang harus ingat menulis ke dua tempat — dan yang
      // keempat, yang belum ditulis, tidak akan ingat.
      expect(sql, contains('after insert or update on cash_deposits'));
      expect(sql, contains('before insert or update on cash_deposits'));
      expect(sql, contains('on conflict (deposit_id) do update'));
      // coalesce pada pembaruan: menerima pickup hanya mengisi bukti
      // terima, dan tidak boleh menghapus bukti setorannya.
      expect(sql,
          contains('base64 = coalesce(excluded.base64, bukti_setoran.base64)'));
    });

    test('penandanya tidak mundur saat kolom lamanya dikosongkan', () {
      // Pemicunya tetap jalan sesudah pengosongan. Kalau ia menghitung
      // ulang dari kolomnya saja, satu UPDATE apa pun sesudah itu
      // membuat semua bukti terlihat tidak ada.
      expect(sql, contains("or coalesce(new.ada_bukti, false)"));
      expect(sql, contains("or coalesce(new.ada_bukti_terima, false)"));
    });

    test('pengosongan kolom lama terpisah, dan berpengaman', () {
      final kosong = File('supabase/bukti_setoran_kosongkan_kolom_lama.sql')
          .readAsStringSync();
      expect(kosong, contains('JANGAN DIJALANKAN SEKARANG'));
      expect(kosong, contains('raise exception'));
      expect(kosong, contains('from bukti_setoran'));
    });

    test('aplikasi membacanya dari tabel itu', () {
      expect(File('lib/db/bukti_setoran_repository.dart').existsSync(), isTrue);
      for (final berkas in const [
        'lib/screens/cash_deposit_screen.dart',
        'lib/screens/terima_pickup_screen.dart',
      ]) {
        final layar = File(berkas)
            .readAsStringSync()
            .replaceAll(RegExp(r'^\s*//.*$', multiLine: true), '');
        expect(layar, contains('BuktiSetoranRepository()'),
            reason: '$berkas masih menampilkan gambar dari barisnya');
      }
    });

    test('baris lama tetap dikenali walau belum ditandai', () {
      final model = File('lib/models/cash_deposit.dart').readAsStringSync();
      expect(model, contains("(map['ada_bukti'] as bool?) ??"));
      expect(model, contains("(map['ada_bukti_terima'] as bool?) ??"));
      // hasProof dibaca dari penandanya dulu — kalau ia tetap membaca
      // kolomnya saja, tombol "lihat bukti" hilang begitu kolomnya
      // dikosongkan.
      expect(model, contains('adaBukti || (proofBase64'));
    });
  });

  group('tidak ada lagi kolom gambar di tabel yang dialirkan', () {
    // Daftar "yang belum dipindah" pernah ada di sini, dan sekarang
    // kosong — empat kolomnya sudah keluar. Yang menggantikannya
    // penjaga arah sebaliknya: kolom gambar BARU di tabel yang
    // dialirkan harus gagal di sini, bukan ditemukan di tagihan.
    test('empat kolom gambar punya tabelnya masing-masing', () {
      for (final tabel in const [
        'qris_statis_foto',
        'resto_logo',
        'bukti_bayar_pesanan',
        'bukti_setoran',
      ]) {
        final sql = Directory('supabase')
            .listSync()
            .whereType<File>()
            .where((f) => f.path.endsWith('.sql'))
            .map((f) => f.readAsStringSync())
            .join('\n');
        expect(sql, contains('create table if not exists $tabel'),
            reason: '$tabel hilang — kolomnya kembali ke tabel yang dialirkan');
      }
    });

    test('tiap pengosongan kolom lama punya berkasnya sendiri', () {
      // Empat perpindahan, empat pengosongan tertunda. Yang tidak
      // punya berkasnya berarti kolomnya pindah tapi tidak pernah
      // dikosongkan — dan egressnya tidak pernah turun.
      for (final berkas in const [
        'supabase/qris_statis_kosongkan_kolom_lama.sql',
        'supabase/logo_resto_kosongkan_kolom_lama.sql',
        'supabase/bukti_bayar_kosongkan_kolom_lama.sql',
        'supabase/bukti_setoran_kosongkan_kolom_lama.sql',
      ]) {
        expect(File(berkas).existsSync(), isTrue, reason: '$berkas tidak ada');
      }
    });
  });
}
