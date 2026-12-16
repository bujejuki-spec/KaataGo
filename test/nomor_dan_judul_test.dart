import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Tanpa komentar barisnya.
///
/// Penjaga di bawah memeriksa apa yang dilakukan kode. Komentar yang
/// menjelaskan sebuah keputusan menyebut kata-kata yang justru dilarang
/// — dan penjaga yang tersandung kalimat penjelas mengundang satu jalan
/// keluar yang salah: menghapus kalimatnya.
String _kode(String sumber, String awalan) => sumber
    .split('\n')
    .where((b) => !b.trimLeft().startsWith(awalan))
    .join('\n');

void main() {
  group('nomor tagihan', () {
    final sql = File('supabase/nomor_tagihan_merchant.sql').readAsStringSync();
    final kode = _kode(sql, '--');

    test('nomornya tidak memuat nama merchant', () {
      // Nama merchant tidak ikut, dan itu keputusan sadar: ia membuat
      // panjang nomor bergantung pada nama yang bisa berubah kapan
      // saja, sementara nomor ini masuk langsung ke order_id Midtrans
      // yang dibatasi 50 karakter.
      expect(kode, isNot(contains('_slug_merchant(name)')));
      expect(kode, contains("'INV-Periode-'"));
    });

    test('nomornya tetap unik antar merchant', () {
      // Tanpa penanda merchant, INV-Periode-November-2026 diperebutkan
      // ketujuh belas merchant yang ditagih bulan yang sama: id-nya
      // primary key, dan sekaligus order_id Midtrans yang harus unik di
      // seluruh akun selamanya.
      //
      // Empat digit terakhir uuid merchant tetap sama tiap bulan, jadi
      // nomor satu merchant berderet rapi sepanjang tahun. Akhiran -2
      // menurut urutan loop generator tidak punya sifat itu.
      expect(kode, contains('right(p_resto_id::text, 4)'));
    });

    test('panjangnya tidak bergantung apa pun yang bisa berubah', () {
      // 'INV-Periode-' 12 + 'September' 9 + '-2026' 5 + '-' + 4 = 31,
      // selalu. Plus '.2' untuk permintaan VA kedua = 33 dari batas 50.
      const bulan = [
        'Januari',
        'Februari',
        'Maret',
        'April',
        'Mei',
        'Juni',
        'Juli',
        'Agustus',
        'September',
        'Oktober',
        'November',
        'Desember',
      ];
      for (final b in bulan) {
        final nomor = 'INV-Periode-$b-2026-c81b';
        expect(nomor.length, lessThanOrEqualTo(48),
            reason: 'nomor bulan $b terlalu panjang untuk order_id Midtrans');
        expect(RegExp(r'^[A-Za-z0-9._~-]+$').hasMatch(nomor), isTrue,
            reason: 'nomor bulan $b memuat karakter yang ditolak Midtrans');
      }
    });

    test('nama bulan tidak bergantung lc_time server', () {
      // to_char(d, 'TMMonth') mengikuti lc_time. Di Supabase itu bukan
      // id_ID, jadi yang keluar "December" — dan kalau lc_time diubah,
      // nomor tagihan berganti bahasa di tengah tahun tanpa ada yang
      // mengubah kode apa pun.
      expect(kode, contains("'Desember'"));
      expect(kode, contains("'Januari'"));
      expect(kode, isNot(contains('TMMonth')));
    });

    test('bulannya dari periode, bukan dari hari penerbitannya', () {
      // Tagihan terbit tanggal 1 untuk periode bulan SEBELUMNYA. Nomor
      // bertuliskan bulan terbitnya menyebut bulan yang isinya belum
      // ditagih.
      expect(kode, contains('_nomor_tagihan(b.resto_id, v_mulai)'));
      expect(kode, contains('_nama_bulan_id(p_period_start)'));
    });

    test('nomor yang bertabrakan diberi akhiran, tidak digagalkan', () {
      // "Kopi Maman" dan "Kopi, Maman" memberi slug yang sama. Tanpa
      // pengulangan ini, yang kedua gagal insert dengan galat kunci
      // ganda — dan tagihannya tidak terbit sama sekali bulan itu.
      expect(kode, contains('while exists'));
      expect(kode, contains('billing_invoices where id = v_calon'));
    });

    test('nomor yang sudah ada tidak ditulis ulang', () {
      // id-nya dirujuk gl_journal_entries.reference_id dan order_id di
      // Midtrans. Menamai ulang meninggalkan baris jurnal yang menunjuk
      // nomor yang tidak ada lagi.
      expect(kode, isNot(contains('update billing_invoices')));
      expect(kode, isNot(contains('set id =')));
    });

    test('generator ditukar dari definisi yang berjalan', () {
      // Menyalin seluruh fungsinya ke berkas ini membuat dua versi
      // bersaing, dan yang dijalankan terakhir menang.
      expect(kode, contains('pg_get_functiondef'));
      expect(
          kode,
          isNot(contains('create or replace function '
              'generate_billing_invoices')));
    });
  });

  group('judul pengumuman rilis', () {
    final sh = File('tool/umumkan.sh').readAsStringSync();
    final kode = _kode(sh, '#');

    test('judulnya satu bentuk, versinya ikut rilisnya', () {
      expect(
          kode, contains(r'JUDUL="Pembaruan KaataGo ${VERSI} sudah tersedia"'));
    });

    test('baris pertama naskah tidak lagi jadi judul', () {
      // Hasilnya judul seperti "Pembaruan 3.24.4 — saldo non-tunai yang
      // hilang, dan kartu QR yang tidak lagi polos": terpotong di
      // tengah di kotak masuk dan di notifikasi, dan yang terbaca
      // merchant cuma separuh kalimat yang berhenti tanpa sebab.
      expect(kode, isNot(contains(r'JUDUL=$(head -1')));
    });

    test('naskahnya tidak ada yang hilang', () {
      // Baris pertama dulu dipotong jadi judul. Sekarang judulnya dibuat
      // sendiri, jadi baris itu harus tetap ikut sebagai isi — di situ
      // biasanya tertulis pokok pembaruannya.
      expect(kode, isNot(contains('tail -n +2')));
      expect(kode, contains(r"""ISI=$(sed '/./,$!d' "$NASKAH")"""));
    });
  });

  group('label menu dipisah dari kunci aksesnya', () {
    test('kunci Tagihan Langganan tidak diganti', () {
      // Kunci itu tersimpan sebagai baris di menu_access untuk tiap
      // merchant dan tiap peran. Menggantinya tidak menampilkan galat
      // apa pun — menunya cuma HILANG untuk setiap merchant yang hak
      // aksesnya pernah disetel menunjuk nama lama.
      final katalog = File('lib/utils/katalog_menu.dart').readAsStringSync();
      expect(katalog, contains("'Tagihan Langganan'"));

      final hub = File('lib/widgets/hub_menu_tile.dart').readAsStringSync();
      expect(hub, contains('bolehLihatMenu(context, title)'));
      expect(hub, contains('Text(label ?? title,'));
    });

    test('yang terlihat sudah Biaya Layanan Aplikasi', () {
      for (final p in [
        'lib/screens/owner_home_screen.dart',
        'lib/screens/finance_home_screen.dart',
        'lib/screens/web_menu.dart',
      ]) {
        expect(File(p).readAsStringSync(),
            contains("label: 'Biaya Layanan Aplikasi'"),
            reason: '$p belum memakai label barunya');
      }
    });

    test('label ikut terbawa saat menu disalin untuk kelompoknya', () {
      // Tertinggal di sana, labelnya hilang hanya untuk menu yang
      // kebetulan membuka kelompok baru — satu menu bernama lama di
      // tengah daftar yang sudah berganti nama.
      final web = File('lib/screens/web_menu.dart').readAsStringSync();
      final salin = web.substring(web.indexOf('hasil.add(tertunda == null'));
      expect(salin.substring(0, 500), contains('label: m.label,'));
    });
  });
}
