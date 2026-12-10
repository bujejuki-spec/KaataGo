import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Akrual dan tagihan harus memakai SATU definisi.
///
/// ── Yang terjadi ────────────────────────────────────────────────────
///
/// Merchant bertransaksi dua kali, layarnya menunjukkan Berjalan
/// Rp 5.000, lalu "Terbitkan Tagihan" menjawab nol. Setelan tanggal
/// yang disetel admin ikut hilang tanpa penjelasan.
///
/// Sebabnya dua jendela tanggal yang berbeda soal hari ini:
///
///   berjalan  [tanggal tagih bulan ini .. HARI INI]   inklusif
///   tagihan   [hari ini - 1 bulan .. HARI INI - 1]    eksklusif
///
/// Pada tanggal tagih keduanya tidak pernah bisa sama. Dan karena
/// keduanya dihitung dari aritmetika tanggal tagih — bukan dari apa
/// yang sudah benar-benar ditagihkan — tanggal tagih yang diubah di
/// tengah periode menggeser jendelanya, jadi hari-hari di antara
/// posisi lama dan baru bisa terlewat atau terhitung dua kali.
///
/// Perbaikannya berhenti memakai tanggal: tiap pesanan diberi penanda
/// tagihan mana yang sudah menagihnya.
///
/// ── Kenapa dijaga dari berkas SQL ───────────────────────────────────
///
/// Aturannya hidup di Postgres, bukan di Dart, jadi tidak ada yang
/// bisa dipanggil dari tes. Yang bisa dijaga: bentuk berkas yang
/// dijalankan ke server. Itu jauh dari sempurna — ia tidak tahu apa
/// yang benar-benar terpasang — tapi ia menangkap satu hal yang nyata
/// terjadi berulang di repo ini: definisi yang ditulis ulang di
/// berkas berikutnya lalu kehilangan satu aturan tanpa ada yang
/// berbunyi.
void main() {
  /// Setiap definisi, bukan yang terbaru saja.
  ///
  /// Dulu tes ini memilih satu berkas — yang terpanjang — dan
  /// memeriksanya. Itu salah dengan cara yang tidak berbunyi: begitu
  /// migrasi berikutnya menulis ulang fungsinya di berkas lain, yang
  /// diperiksa adalah definisi lama, dan tesnya lulus tanpa menyentuh
  /// yang berlaku di server.
  ///
  /// Setiap berkas yang mendefinisikannya harus memenuhi aturannya.
  /// Yang mana yang terakhir dijalankan tidak bisa diketahui dari
  /// repo, jadi satu-satunya penjagaan yang jujur adalah menuntut
  /// semuanya benar.
  late List<(String, String)> definisi;

  /// Isi berkas tanpa baris komentar.
  ///
  /// Penjelasan di atas tiap fungsi menyebut persis pola-pola yang
  /// dilarang. Tanpa membuangnya, penjaga ini lulus oleh komentarnya
  /// sendiri — dan penjaga yang lulus karena penjelasannya tidak
  /// menjaga apa pun.
  String tanpaKomentar(String t) => t
      .split('\n')
      .where((l) => !l.trimLeft().startsWith('--'))
      .join('\n');

  /// Badan satu fungsi, apa pun bentuk kutipan dolarnya.
  ///
  /// Berkas-berkas di repo ini memakai `$function$`, `$$`, dan `$fn$`
  /// bergantian. Memotong dengan satu bentuk yang dihafal membuat
  /// berkas bentuk lain terbaca badan kosong — dan badan kosong lulus
  /// pemeriksaan "tidak memuat pola terlarang" tanpa memuat apa pun.
  String badan(String kode, String nama) {
    final i = kode.indexOf('create or replace function $nama');
    if (i < 0) return '';
    final sisa = kode.substring(i);
    final buka = RegExp(r'as\s+(\$[a-z_]*\$)').firstMatch(sisa);
    if (buka == null) return sisa;
    final tag = buka.group(1)!;
    final tutup = sisa.indexOf(tag, buka.end);
    return tutup < 0 ? sisa : sisa.substring(0, tutup);
  }

  /// Definisi yang termasuk era penanda, dikenali dari isinya.
  ///
  /// Dua cara memilih "yang berlaku" sudah terbukti salah di repo
  /// ini, dan keduanya gagal dengan diam:
  ///
  ///   nama berkas  Dihafal tes, jadi begitu migrasi berikutnya
  ///                ditulis, yang diperiksa adalah berkas lama —
  ///                lulus tanpa menyentuh yang berlaku.
  ///   terpanjang   Definisi lama `resto_billing_state` 2153 aksara,
  ///                penggantinya 1846. Panjang bukan ukuran baru.
  ///
  /// Yang dipakai sekarang: eranya, dikenali dari penanda di dalam
  /// badannya sendiri. Berkas era jendela-tanggal dikecualikan dengan
  /// sendirinya — itu riwayat, dan menuntutnya benar berarti menuntut
  /// riwayat ditulis ulang. Berkas era penanda, berapa pun jumlahnya
  /// dan apa pun namanya, harus memenuhi SELURUH aturannya.
  ///
  /// Batasnya jujur: ini menjaga penulisan berkasnya, bukan apa yang
  /// terpasang di server. Bahaya menjalankan ULANG migrasi lama hal
  /// operasional, dan tercatat di TSD §15.9.
  List<(String, String)> eraPenanda(String nama, String penanda) {
    final kandidat = definisi
        .map((e) => (e.$1, badan(e.$2, nama)))
        .where((e) => e.$2.contains(penanda))
        .toList();
    expect(kandidat, isNotEmpty,
        reason: 'tidak ada berkas SQL yang mendefinisikan $nama '
            'dengan $penanda — penagihannya kembali ke era '
            'jendela tanggal');
    return kandidat;
  }

  setUpAll(() {
    definisi = Directory('supabase')
        .listSync()
        .whereType<File>()
        .where((f) => f.path.endsWith('.sql'))
        .map((f) => (f.path, tanpaKomentar(f.readAsStringSync())))
        .toList();
    expect(definisi, isNotEmpty);
  });

  group('satu definisi untuk dua angka', () {
    test('berjalan memakai app_fee_belum_ditagih, bukan jendela tanggal',
        () {
      for (final (nama, isi) in
          eraPenanda('resto_billing_state', 'app_fee_belum_ditagih')) {
        expect(isi, contains('app_fee_belum_ditagih'), reason: nama);
        expect(isi, isNot(contains('app_fee_terkumpul')),
            reason: '$nama: berjalan kembali dihitung dari rentang '
                'tanggal; itulah yang membuatnya berselisih dengan '
                'tagihan');
        expect(isi, isNot(contains('_billing_day_in_month')),
            reason: '$nama: jendelanya kembali bergantung pada tanggal '
                'tagih, jadi mengubah tanggal tagih menggeser apa '
                'yang ditagih');
      }
    });

    test('penerbitan memakai fungsi yang sama dengan layar', () {
      for (final (nama, isi) in eraPenanda(
          'generate_billing_invoices', 'app_fee_invoice_id')) {
        expect(isi, contains('app_fee_belum_ditagih'),
            reason: '$nama: penerbitan menghitung sendiri; dua '
                'perhitungan untuk satu angka akan berselisih');
        // `app_fee_terkumpul`, BUKAN `interval '1 month'`.
        //
        // Larangan sebelumnya menolak frasa itu di mana pun, dan itu
        // salah sasaran: penerbitan yang dilonggarkan memakainya
        // untuk mencari kemunculan tanggal tagih bulan lalu — urusan
        // KAPAN, bukan APA. Yang menandakan kemunduran adalah akrual
        // yang kembali dihitung dari rentang tanggal.
        expect(isi, isNot(contains('app_fee_terkumpul(')),
            reason: '\$nama: jumlahnya kembali dihitung dari rentang '
                'tanggal, bukan dari pesanan yang belum bertanda — '
                'itulah yang membuatnya berselisih dengan angka yang '
                'dilihat merchant');
      }
    });
  });

  group('pesanan tidak tertagih dua kali, dan tidak terlewat', () {
    test('penandanya dipasang di transaksi yang sama dengan tagihannya',
        () {
      for (final (nama, isi) in eraPenanda(
          'generate_billing_invoices', 'app_fee_invoice_id')) {
        final tandai = isi.indexOf('app_fee_invoice_id = v_id');
        final hitung = isi.indexOf('app_fee_belum_ditagih');

        expect(tandai, greaterThan(-1),
            reason: '$nama: tagihan terbit tanpa menandai pesanannya — '
                'bulan depan pesanan yang sama ditagih lagi, dan yang '
                'menemukannya merchant yang membayar dua kali');
        expect(tandai, greaterThan(hitung), reason: nama);
      }
    });

    test('hanya pesanan tanpa penanda yang ditandai', () {
      for (final (nama, isi) in eraPenanda(
          'generate_billing_invoices', 'app_fee_invoice_id')) {
        expect(isi, contains('app_fee_invoice_id is null'),
            reason: '$nama: tanpa saringan itu, pesanan yang sudah '
                'tertagih dipindahkan ke tagihan baru');
      }
    });

    test('nomor tagihan dikosongkan tiap putaran', () {
      for (final (nama, isi) in eraPenanda(
          'generate_billing_invoices', 'app_fee_invoice_id')) {
        expect(isi, contains('v_id := null;'),
            reason: '$nama: nilai merchant sebelumnya terbawa, jadi '
                'saat insert-nya bentrok pesanan merchant ini '
                'ditandai dengan nomor tagihan merchant lain');
      }
    });

    test('menghapus tagihan melepaskan pesanannya', () {
      final pemasang = definisi
          .where((e) => e.$2.contains('app_fee_invoice_id text'))
          .toList();
      expect(pemasang, isNotEmpty);
      for (final (nama, isi) in pemasang) {
        expect(isi, contains('on delete set null'),
            reason: '$nama: cascade akan menghapus pesanannya, dan '
                'tanpa aksi apa pun penandanya menunjuk tagihan yang '
                'tidak ada — pesanannya tidak akan pernah bisa '
                'ditagih lagi');
      }
    });
  });

  group('tidak menerbitkan tagihan harian', () {
    /// Melonggarkan syaratnya ke "pada atau sesudah tanggal tagih"
    /// tanpa penjaga periode berarti setiap hari sesudahnya ikut
    /// menerbitkan: hari ke-10 menagih transaksi hari ke-10, hari
    /// ke-11 menagih transaksi hari ke-11.
    ///
    /// Penanda di pesanan tidak menolongnya — tiap hari memang ada
    /// akrual baru yang belum tertagih, jadi tiap hari ada yang bisa
    /// ditagihkan. Yang menahannya harus pengetahuan bahwa periode
    /// ini sudah diurus.
    test('yang melonggarkan tanggalnya harus menjaga periodenya', () {
      for (final (nama, isi) in eraPenanda(
          'generate_billing_invoices', 'app_fee_invoice_id')) {
        // Definisi yang masih menuntut tanggalnya cocok persis tidak
        // butuh penjaga periode: syaratnya sendiri sudah menjaganya.
        if (isi.contains('billing_day <> v_hari')) continue;
        expect(isi, contains('last_generated_on'),
            reason: '$nama: syarat tanggalnya dilonggarkan tanpa '
                'penjaga periode, jadi merchant menerima tagihan '
                'setiap hari sesudah tanggal tagihnya');
      }
    });

    test('periodenya dicatat walau tidak ada yang terbit', () {
      for (final (nama, isi) in eraPenanda(
          'generate_billing_invoices', 'app_fee_invoice_id')) {
        if (!isi.contains('last_generated_on')) continue;
        final catat = isi.indexOf('set last_generated_on = v_ini');
        final terbit = isi.indexOf('v_terbit := true;');
        expect(catat, greaterThan(-1), reason: nama);
        expect(catat, greaterThan(terbit),
            reason: '$nama: pencatatannya harus di luar cabang yang '
                'menerbitkan. Kalau hanya dicatat saat terbit, '
                'merchant yang tidak punya transaksi pada tanggal '
                'tagihnya akan ditagih di hari berikutnya yang ada '
                'transaksinya — tagihan di tanggal yang tidak pernah '
                'disepakati');
      }
    });
  });

  group('satu-satunya tagihan yang terbit adalah biaya layanan', () {
    /// Menyetujui paket dulu menuliskan satu baris billing_invoices
    /// ber-id `<resto>-<YYYYMM>-langganan`, lunas, sebesar harga
    /// paket, berperiode satu bulan ke depan.
    ///
    /// Ia bukan tagihan: uangnya sudah masuk, dan yang dibutuhkan cuma
    /// catatan pendapatannya. Merchant yang melihatnya di daftar
    /// Tagihan tidak punya cara tahu ia tidak perlu dibayar.
    ///
    /// Dijaga atas SELURUH berkas, bukan yang terbaru saja. Perilaku
    /// itu hidup di tiga berkas sekaligus — berkas asalnya, berkas
    /// perbaikannya, dan bundel proyek baru — jadi menjalankan ulang
    /// salah satunya memulihkannya tanpa satu pun galat.
    test('tidak ada berkas SQL yang menerbitkan tagihan langganan', () {
      final pelanggar = Directory('supabase')
          .listSync()
          .whereType<File>()
          .where((f) => f.path.endsWith('.sql'))
          .where((f) => f
              .readAsStringSync()
              .split('\n')
              .where((l) => !l.trimLeft().startsWith('--'))
              .join('\n')
              .contains("|| '-langganan'"))
          .map((f) => f.path)
          .toList();

      expect(pelanggar, isEmpty,
          reason: 'berkas ini masih menerbitkan tagihan langganan; '
              'menjalankannya memulihkan baris yang bukan tagihan ke '
              'daftar Tagihan merchant');
    });

    test('pendapatan paket tetap punya jurnalnya', () {
      final kandidat = Directory('supabase')
          .listSync()
          .whereType<File>()
          .where((f) => f.path.endsWith('.sql'))
          .map((f) => f.readAsStringSync())
          // Yang MENDEFINISIKANNYA, bukan yang cuma menyebutnya.
          // Berkas hak akses memberi `grant execute` atas namanya
          // tanpa menyentuh isinya.
          .where((t) => t.contains(
              'create or replace function putuskan_langganan'))
          .toList();

      expect(kandidat, isNotEmpty);
      for (final t in kandidat) {
        expect(t, contains("'paket', p_request_id::text"),
            reason: 'tagihannya dihapus tanpa penggantinya. Baris itu '
                'yang memicu log_billing_journal, jadi tanpa jurnal '
                'langsung pendapatan paket hilang dari buku KaataGo — '
                'dan uang yang masuk tanpa jurnal tidak ketemu siapa '
                'pun sampai ada yang menghitung ulang seluruh setoran');
      }
    });
  });

  group('satu baris buruk tidak menghentikan penagihan', () {
    test('backfill mengecualikan langganan lama dan tagihan uji', () {
      final backfill = definisi
          .where((e) => e.$2.contains('set app_fee_invoice_id = i.id'))
          .toList();
      expect(backfill, isNotEmpty,
          reason: 'tidak ada berkas yang mem-backfill penandanya');

      for (final (nama, isi) in backfill) {
        expect(isi, contains("not like '%-langganan'"),
            reason: '$nama: tagihan langganan bulanan menagih harga '
                'paket, bukan biaya per transaksi, dan periodenya '
                'menjangkau ke depan — menghitungnya sebagai '
                'sudah-menagih membuat biaya per transaksi tidak '
                'pernah ditagih oleh siapa pun');
        expect(isi, contains("not like 'INV-UJI%'"),
            reason: '$nama: tagihan uji webhook bukan uang');
      }
    });
  });
}
