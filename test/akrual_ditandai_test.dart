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
  /// Berkas terbaru yang mendefinisikan penagihan berbasis penanda.
  ///
  /// Dicari lewat ISI-nya, bukan namanya. Nama berkas yang dihafal
  /// tes membuat tes itu diam-diam menguji berkas lama begitu migrasi
  /// berikutnya ditulis — lulus tanpa menyentuh yang berlaku.
  late String sql;
  late String nama;

  /// Isi berkasnya tanpa baris komentar.
  ///
  /// Penjelasan di atas tiap fungsi menyebut persis pola-pola yang
  /// dilarang. Tanpa membuangnya, penjaga ini lulus oleh komentarnya
  /// sendiri — dan penjaga yang lulus karena penjelasannya tidak
  /// menjaga apa pun.
  late String kode;

  setUpAll(() {
    final kandidat = Directory('supabase')
        .listSync()
        .whereType<File>()
        .where((f) => f.path.endsWith('.sql'))
        .map((f) => (f.path, f.readAsStringSync()))
        .where((e) => e.$2.contains('app_fee_belum_ditagih'))
        .toList();

    expect(kandidat, isNotEmpty,
        reason: 'tidak ada berkas SQL yang mendefinisikan '
            'app_fee_belum_ditagih — penagihannya kembali memakai '
            'jendela tanggal');

    // Yang terpanjang: definisi yang ditulis ulang biasanya tumbuh,
    // dan kalau ada dua berkas yang menyentuhnya, yang lebih lengkap
    // yang menang.
    kandidat.sort((a, b) => b.$2.length.compareTo(a.$2.length));
    nama = kandidat.first.$1;
    sql = kandidat.first.$2;
    kode = sql
        .split('\n')
        .where((l) => !l.trimLeft().startsWith('--'))
        .join('\n');
  });

  group('satu definisi untuk dua angka', () {
    test('berjalan memakai app_fee_belum_ditagih, bukan jendela tanggal',
        () {
      final i = kode.indexOf('resto_billing_state');
      expect(i, greaterThan(-1), reason: '$nama tidak mendefinisikannya');
      final badan = kode.substring(i);
      final akhir = badan.indexOf(r'$function$;');
      expect(akhir, greaterThan(-1));
      final negara = badan.substring(0, akhir);

      expect(negara, contains('app_fee_belum_ditagih'));
      expect(negara, isNot(contains('app_fee_terkumpul')),
          reason: 'berjalan kembali dihitung dari rentang tanggal; '
              'itulah yang membuatnya berselisih dengan tagihan');
      expect(negara, isNot(contains('_billing_day_in_month')),
          reason: 'jendelanya kembali bergantung pada tanggal tagih, '
              'jadi mengubah tanggal tagih menggeser apa yang ditagih');
    });

    test('penerbitan memakai fungsi yang sama dengan layar', () {
      final i = kode.indexOf('generate_billing_invoices');
      final badan = kode.substring(i);
      final terbit = badan.substring(0, badan.indexOf(r'$function$;'));

      expect(terbit, contains('app_fee_belum_ditagih'),
          reason: 'penerbitan menghitung sendiri; dua perhitungan '
              'untuk satu angka akan berselisih');
      expect(terbit, isNot(contains("interval '1 month'")),
          reason: 'periodenya kembali ditebak satu bulan ke belakang, '
              'jadi penerbitan yang terlewat sehari kehilangan hari itu');
    });
  });

  group('pesanan tidak tertagih dua kali, dan tidak terlewat', () {
    test('penandanya dipasang di transaksi yang sama dengan tagihannya',
        () {
      final i = kode.indexOf('generate_billing_invoices');
      final terbit = kode.substring(i);
      final urutTandai = terbit.indexOf('app_fee_invoice_id = v_id');
      final urutHitung = terbit.indexOf('app_fee_belum_ditagih');

      expect(urutTandai, greaterThan(-1),
          reason: 'tagihan terbit tanpa menandai pesanannya — bulan '
              'depan pesanan yang sama ditagih lagi, dan yang '
              'menemukannya merchant yang membayar dua kali');
      expect(urutTandai, greaterThan(urutHitung));
    });

    test('hanya pesanan tanpa penanda yang ditandai', () {
      expect(kode, contains('app_fee_invoice_id is null'),
          reason: 'tanpa saringan itu, pesanan yang sudah tertagih '
              'dipindahkan ke tagihan baru');
    });

    test('menghapus tagihan melepaskan pesanannya', () {
      expect(kode, contains('on delete set null'),
          reason: 'cascade akan menghapus pesanannya, dan tanpa aksi '
              'apa pun penandanya menunjuk tagihan yang tidak ada — '
              'pesanannya tidak akan pernah bisa ditagih lagi');
    });
  });

  group('setelan admin tidak hangus tanpa hasil', () {
    test('dihapus hanya kalau terbit, atau tanggalnya sudah lewat', () {
      expect(kode, contains('v_terbit or b.next_due_override < v_ini'),
          reason: 'setelannya dihapus tanpa syarat; admin menyetel '
              'tanggal, dibalas nol, dan setelannya hilang tanpa '
              'satu pun tanda kenapa');
    });

    test('pencocokannya tidak persis sehari', () {
      expect(kode, contains('b.next_due_override > v_ini'));
      expect(kode, isNot(contains('b.next_due_override <> v_ini')),
          reason: 'dengan <>, jalanan yang terlewat sehari membuat '
              'setelannya tidak pernah cocok lagi — tanggal yang '
              'disetel admin lewat tanpa pernah dipakai');
    });

    test('tanggal yang sudah lewat tidak ditampilkan sebagai rencana',
        () {
      expect(kode, contains('s.next_due_override >= h.ini'),
          reason: 'setelan basi ditampilkan sebagai "tagihan '
              'berikutnya" di tanggal yang sudah lewat');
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
      expect(kode, contains("not like '%-langganan'"),
          reason: 'tagihan langganan bulanan menagih harga paket, '
              'bukan biaya per transaksi, dan periodenya menjangkau '
              'ke depan — menghitungnya sebagai sudah-menagih '
              'membuat biaya per transaksi tidak pernah ditagih');
      expect(kode, contains("not like 'INV-UJI%'"),
          reason: 'tagihan uji webhook bukan uang');
    });

    test('variabel nomor tagihan dikosongkan tiap putaran', () {
      final i = kode.indexOf('generate_billing_invoices');
      final terbit = kode.substring(i);
      expect(terbit, contains('v_id := null;'),
          reason: 'nilai merchant sebelumnya terbawa, jadi saat '
              'insert-nya bentrok pesanan merchant ini ditandai '
              'dengan nomor tagihan merchant lain');
    });
  });
}
