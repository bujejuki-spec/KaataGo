import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:pos_app/models/paket_langganan.dart';
import 'package:pos_app/utils/katalog_menu.dart';

/// Paket Basic dan Premium, masa percobaan, dan pengajuan berlangganan.
void main() {
  String bacaBerkas(String jalur) => File(jalur).readAsStringSync();

  group('paket disetel manual dari Billing Merchant', () {
    final billing = bacaBerkas('lib/screens/super_admin_billing_screen.dart');

    // Penjaga ini dulu berbunyi sebaliknya: paket TIDAK boleh disetel
    // dari sini, supaya tiap paket yang berjalan punya bukti transfer
    // dari pengajuan yang disetujui.
    //
    // Sejak billing jadi per transaksi, tidak ada lagi yang diajukan
    // dan tidak ada lagi yang dibayar di muka. Paket cuma menentukan
    // menu mana yang terbuka, dan KaataGo Admin yang menentukannya —
    // jadi larangan itu bukan lagi pengamanan, melainkan satu-satunya
    // cara menyetel paket yang ditutup rapat.
    test('paket bisa disetel langsung, bukan cuma masa percobaan', () {
      expect(billing, contains("Text('Setel Langganan')"));
      expect(billing, contains('_PilihanPaket.langganan(\n'
          '                                            _paketLangganan)'));

      // Pemilih paketnya memang ada di bagian Langganan, bukan cuma di
      // bagian masa percobaan — tanpa ini tombolnya tidak punya apa pun
      // untuk disetel.
      expect(billing, contains('terpilih: _paketLangganan,'));
      expect('_PilihPaketBaris('.allMatches(billing).length,
          greaterThanOrEqualTo(3),
          reason: 'Pemilih paket dipakai di Langganan DAN masa '
              'percobaan, selain kelasnya sendiri.');
    });

    test('tombolnya mati kalau pilihannya tidak mengubah apa pun', () {
      // Tombol yang bisa ditekan tapi tidak mengubah apa pun tidak bisa
      // dibedakan dari tombol yang gagal.
      expect(billing, contains('_paketLangganan == k?.paket'));
    });

    test('melepas paket tetap ada, karena kekeliruan butuh jalan pulang', () {
      expect(billing, contains("Text('Lepas Paket')"));
      expect(billing, contains('_PilihanPaket.langganan(null)'));
    });

    test('biaya per bulan tidak lagi diketik tangan', () {
      // Dua tempat yang sama-sama boleh menentukan satu angka akan
      // berselisih — biasanya pada hari harga paketnya naik.
      expect(billing, isNot(contains("requiredLabel('Biaya per Bulan')")));
      expect(billing, isNot(contains('monthlyPrice: parseRupiah')));
    });

    test('tagihan yang dibatalkan tidak ditampilkan', () {
      expect(billing, contains('t.status == InvoiceStatus.cancelled'));
    });
  });

  // Grup 'berhenti berlangganan' dan 'layar pengajuan langganan'
  // DIBUANG bersama layarnya.
  //
  // Merchant tidak lagi memilih, mengajukan, atau menghentikan paket
  // sendiri: KaataGo Admin yang menyetel paket dan tarif Biaya Layanan
  // Aplikasi. `supabase/hentikan_langganan.sql` masih ada dan masih
  // benar, tapi tidak ada lagi layar yang memanggilnya — menjaga
  // kalimat di layar yang sudah tidak ada berarti penjaga yang gagal
  // memuat berkasnya, bukan penjaga yang menemukan masalah.


  group('yang masih mengunci aplikasinya', () {
    final gate = bacaBerkas('lib/widgets/billing_gate.dart');

    test('satu sebab saja: tagihan lewat tenggang', () {
      // Dulu dua: tagihan menunggak, dan paket belum dipilih atau masa
      // percobaan habis. Yang kedua dibuang bersama alur pengajuan
      // paket — menghadang merchant dengan daftar paket yang
      // pengajuannya tidak diproses siapa pun adalah pintu tertutup
      // tanpa kunci yang cocok.
      expect(gate, contains('if (_state.locked)'));
      expect(gate, isNot(contains('_langganan.terkunciPaket')));
      expect(gate, isNot(contains('_LayarPilihPaket')));
    });

    test('gerbangnya tidak lagi memuat keadaan paket', () {
      // Satu panggilan jaringan yang hasilnya tidak dipakai tetap
      // menunda layar pertama yang dilihat orang tiap kali aplikasinya
      // dibuka.
      expect(gate, isNot(contains('PaketLanggananRepository')));
    });
  });

  group('lencana paket', () {
    final lencana = bacaBerkas('lib/widgets/lencana_paket_aktif.dart');

    // Lencana paket di beranda MERCHANT sudah dicabut: penagihan per
    // transaksi sekarang, jadi "Basic" di kepala beranda menamai
    // sesuatu yang tidak lagi menentukan apa yang dibayar merchant.
    //
    // Yang tersisa di berkas ini dipakai layar Super Admin, tempat
    // paket memang masih berlaku -- ia masih menentukan menu mana yang
    // muncul, dan masih disetel dari KaataGo Admin.
    test('tidak lagi dipasang di beranda merchant', () {
      expect(lencana, isNot(contains('class LencanaPaketAktif')));
      for (final berkas in [
        'lib/screens/root_screen.dart',
        'lib/widgets/hub_menu_tile.dart',
      ]) {
        expect(bacaBerkas(berkas), isNot(contains('LencanaPaketAktif')),
            reason: '$berkas masih memasang lencana paket');
      }
    });

    test('lencana Super Admin tetap ada, dan tetap bukan tombol', () {
      // Dulu Owner dan Finance bisa menekannya untuk membuka layar
      // pemilihan paket. Layar itu sudah tidak ada: paket disetel
      // KaataGo Admin. Ketukan yang membuka daftar paket yang
      // pengajuannya tidak diproses siapa pun adalah tombol yang
      // menjanjikan sesuatu yang tidak akan terjadi.
      expect(lencana, contains('class LencanaPaket'));
      expect(lencana, isNot(contains('PilihPaketScreen')));
      expect(lencana, isNot(contains('onTap:')));
    });

    test('warnanya masih disebut satu tempat', () {
      // Lencana yang warnanya berbeda-beda antar layar berhenti
      // berfungsi sebagai penanda.
      expect(lencana, contains('Color warnaPaket(Paket paket)'));
      expect(bacaBerkas('lib/screens/super_admin_billing_screen.dart'),
          contains('warnaPaket('));
    });
  });

  group('pengumuman di kotak masuk', () {
    final teks = bacaBerkas('lib/widgets/teks_pengumuman.dart');

    test('bintang tebal Markdown benar-benar jadi tebal', () {
      // Catatan rilis ditulis di berkas Markdown. Dikirim apa adanya ke
      // satu Text biasa, bintangnya muncul sendiri — dan kalimat yang
      // justru ingin ditonjolkan berubah jadi kalimat yang rusak.
      expect(teks, contains('TextSpan _bertebal('));
      expect(teks, contains('FontWeight.bold'));
      expect(teks, contains('Text.rich('));
    });

    test('pratinjaunya membuang bintangnya, bukan menampilkannya', () {
      final blok = teks.substring(teks.indexOf('String ringkasPengumuman'));
      expect(blok, contains('replaceAll'));
    });
  });


  final sql = File('supabase/paket_langganan.sql').readAsStringSync();

  /// Isi sebuah array SQL yang ditulis sebagai `select array[...]`.
  List<String> arraySql(String namaFungsi) {
    final i = sql.indexOf('function $namaFungsi()');
    expect(i, greaterThan(-1), reason: '$namaFungsi tidak ada di SQL');
    final mulai = sql.indexOf('array[', i);
    final akhir = sql.indexOf(']', mulai);
    return RegExp(r"'([^']*)'")
        .allMatches(sql.substring(mulai, akhir))
        .map((m) => m.group(1)!)
        .toList();
  }

  group('daftar menu di SQL sejalan dengan katalog aplikasi', () {
    // Basis data tidak bisa melihat katalog menu di dalam APK. Yang
    // menjaga keduanya tetap sama adalah pengujian ini — tanpanya, menu
    // baru yang lupa disebut di SQL akan diam-diam terbuka untuk Basic.
    test('_menu_semua memuat setiap menu di katalog', () {
      final diKatalog = {for (final v in katalogMenu.values) ...v};
      final diSql = arraySql('_menu_semua').toSet();

      final ketinggalan = diKatalog.difference(diSql);
      expect(ketinggalan, isEmpty,
          reason: 'menu ini ada di aplikasi tapi belum disebut '
              '_menu_semua() di paket_langganan.sql — Basic tidak akan '
              'menutupnya: ${ketinggalan.join(', ')}');
    });

    test('_menu_semua tidak menyebut menu yang tidak ada', () {
      final diKatalog = {for (final v in katalogMenu.values) ...v};
      final berlebih = arraySql('_menu_semua').toSet().difference(diKatalog);
      expect(berlebih, isEmpty,
          reason: 'menu ini disebut SQL tapi tidak ada di aplikasi: '
              '${berlebih.join(', ')}');
    });

    // Daftar putih, bukan daftar hitam: fitur baru harus ditambahkan
    // dengan sengaja supaya terbuka untuk Basic.
    test('semua menu Basic memang menu yang dikenal', () {
      final semua = arraySql('_menu_semua').toSet();
      final basic = arraySql('_menu_paket_basic').toSet();
      expect(basic.difference(semua), isEmpty);
    });

    test('Basic membuka penjualan, shift, keuangan harian, dan info', () {
      final basic = arraySql('_menu_paket_basic').toSet();
      for (final harus in [
        'Kasir / Input Pesanan',
        'Layar Pelanggan',
        'Pending Payment',
        // Riwayat Kasir dan Pesanan Masuk sudah dilebur jadi satu.
        'Riwayat Pesanan',
        'Shift Kasir',
        'Saldo & Pengeluaran',
        'Setor Saldo Cash',
        'Info Merchant',
        'Pengaturan Pembayaran',
      ]) {
        expect(basic, contains(harus), reason: harus);
      }
    });

    // Yang membedakan Premium dari Basic. Kalau salah satu bocor ke
    // daftar putih, merchant Basic memakai fitur Premium tanpa
    // membayarnya — dan tidak ada galat yang memberitahukannya.
    test('Basic menutup pembukuan, laporan, absensi karyawan, dan payroll', () {
      final basic = arraySql('_menu_paket_basic').toSet();
      for (final jangan in [
        'Laporan Penjualan',
        'Jurnal GL',
        'Mapping GL Account',
        'Laporan Transaksi',
        'Periksa Pembukuan',
        'Saldo Perusahaan',
        'Rekonsiliasi Bank',
        'Absensi Karyawan',
        'Payroll',
        'Kelola Karyawan',
        'Kelola Produk',
      ]) {
        expect(basic, isNot(contains(jangan)), reason: jangan);
      }
    });

    // Menyatakan diri sudah datang bekerja bukan fitur pembukuan, dan
    // menguncinya menyakiti orang yang salah.
    test('absensi diri sendiri tetap terbuka di Basic', () {
      expect(arraySql('_menu_paket_basic'), contains('Absensi'));
    });
  });

  group('yang dijaga server', () {
    // Memasang berkas ini tidak boleh mengunci seluruh merchant yang
    // sudah berjalan hari ini.
    test('merchant tanpa masa percobaan tidak pernah terkunci paket', () {
      expect(sql, contains('s.trial_until is not null'));
      final blok = sql.substring(sql.indexOf('terkunci_paket boolean'));
      expect(blok, contains('s.paket is null and s.trial_until is not null'));
    });

    // Yang bisa menyisipkan barisnya sendiri bisa menyisipkan yang
    // statusnya sudah 'selesai'.
    test('pengajuan hanya bisa ditulis lewat fungsi', () {
      expect(sql, contains('alter table subscription_requests enable row level security'));
      expect(sql, isNot(contains('create policy "subscription_requests: tulis"')));
    });

    // Tombol yang ditekan dua kali karena jaringannya lambat menjadi dua
    // antrean untuk uang yang sama.
    test('satu pengajuan menunggu per merchant', () {
      expect(sql, contains("on subscription_requests (resto_id) where status = 'verifikasi'"));
    });

    // Berlangganan mengikat merchant pada pembayaran bulanan.
    test('hanya Owner yang bisa berlangganan', () {
      expect(sql, contains("Hanya Owner yang bisa berlangganan."));
    });

    test('hanya KaataGo Admin yang memutuskan dan menyetel paket', () {
      for (final pesan in [
        'Hanya KaataGo Admin yang bisa memutuskan pengajuan.',
        'Hanya KaataGo Admin yang bisa menyetel paket.',
        'Hanya KaataGo Admin yang bisa memberi masa percobaan.',
      ]) {
        expect(sql, contains(pesan), reason: pesan);
      }
    });

    // Pengajuan tanpa bukti adalah pengajuan yang tidak bisa diperiksa
    // siapa pun.
    test('bukti transfernya wajib', () {
      expect(sql, contains('bukti_url text not null'));
      expect(sql, contains('Bukti transfernya wajib diunggah.'));
    });

    // Penolakan tanpa alasan membuat merchant mengirim ulang bukti yang
    // sama.
    test('penolakan wajib menyebut alasannya', () {
      expect(sql, contains('Sebutkan alasannya'));
    });

    // Uang paketnya sudah masuk — itulah yang barusan diperiksa
    // KaataGo Admin. Yang dibutuhkan catatan pendapatannya, dan
    // tagihan adalah cara yang salah untuk mencatat uang yang sudah
    // masuk.
    //
    // Tes ini dulu menuntut yang SEBALIKNYA: `insert into
    // billing_invoices` berstatus 'paid'. Itu benar selama penagihan
    // masih langganan bulanan — merchant yang baru transfer tidak
    // boleh langsung melihat tagihan yang menuntutnya membayar lagi,
    // dan tagihan-yang-sudah-lunas adalah cara termurah
    // menyatakannya.
    //
    // Penagihan per transaksi membuatnya salah. Barisnya muncul di
    // daftar Tagihan merchant sebagai Rp 99.000 yang bukan tagihan,
    // dan periodenya menjangkau sebulan ke depan — yang dulu menelan
    // seluruh akrual biaya layanan di dalam rentang itu.
    test('paket dijurnal, bukan diterbitkan sebagai tagihan', () {
      final blok = sql.substring(sql.indexOf('function putuskan_langganan'));
      final badan = blok.substring(0, blok.indexOf('\$fn\$;'));

      expect(badan, isNot(contains('insert into billing_invoices')),
          reason: 'menyetujui paket kembali menerbitkan tagihan — '
              'merchant melihat Rp 99.000 di daftar Tagihan-nya yang '
              'tidak perlu dibayar siapa pun');
      expect(badan, contains('insert into gl_journal_entries'),
          reason: 'tagihannya dihapus tanpa penggantinya. Baris itu '
              'yang dulu memicu log_billing_journal, jadi tanpa jurnal '
              'langsung pendapatan paket hilang dari buku KaataGo');
      expect(badan, contains("'paket', p_request_id::text"),
          reason: "reference_type 'billing' milik tagihan; memakainya "
              'di sini membuat jurnal paket terbaca sebagai tagihan '
              'yang kehilangan barisnya — dan pasangan itu sekaligus '
              'penjaga ganda-nya');
    });

    // Layar yang terkunci hanyalah layar.
    test('penguncian paket ikut ditegakkan RLS', () {
      expect(sql, contains('create or replace function is_resto_billing_locked'));
      expect(sql, contains('terkunci_paket from keadaan_langganan'));
    });

    // Percobaan yang separuh terkunci tidak memperlihatkan apa yang
    // sedang ditawarkan.
    test('masa percobaan membuka semuanya', () {
      final blok = sql.substring(sql.indexOf('function set_trial_resto'));
      expect(blok.substring(0, blok.indexOf('\$fn\$;')),
          contains("terapkan_paket(p_resto_id, 'premium')"));
    });

    // Harga yang tertanam di kode berarti menaikkannya menuntut merilis
    // APK baru.
    test('harganya di basis data, bukan di aplikasi', () {
      expect(sql, contains('create table if not exists paket_langganan'));
      final dart = File('lib/models/paket_langganan.dart').readAsStringSync();
      expect(dart, isNot(contains('99000')));
      expect(dart, isNot(contains('249000')));
    });

    // "Bisa diubah tanpa merilis APK" cuma berlaku bagi orang yang
    // memegang akses basis data selama satu-satunya cara mengubahnya
    // adalah SQL.
    test('harganya bisa diubah dari layar KaataGo Admin', () {
      expect(sql, contains('create policy "paket: super admin ubah"'));
      final repo =
          File('lib/db/paket_langganan_repository.dart').readAsStringSync();
      expect(repo, contains('Future<void> simpanHarga('));
      expect(repo, contains("_client.from('paket_langganan').update("));

      final layar =
          File('lib/screens/harga_paket_screen.dart').readAsStringSync();
      expect(layar, contains('class HargaPaketScreen'));
      // Harga baru tidak boleh menaikkan tagihan yang sudah berjalan —
      // dan itu harus tertulis di layarnya, bukan cuma benar diam-diam.
      expect(layar, contains('Harga baru hanya berlaku untuk yang berlangganan'));

      // Pintu dari layar pengajuan ke Harga Paket tidak diperiksa lagi:
      // layar pengajuannya sudah tidak ada. Harga paket tetap bisa
      // dibuka dari beranda KaataGo Admin.
    });

    // Postgres memberi EXECUTE ke PUBLIC secara bawaan, dan
    // terapkan_paket adalah SECURITY DEFINER tanpa pemeriksaan izin di
    // dalamnya. Tanpa pencabutan ini, siapa pun yang sudah masuk bisa
    // memanggilnya sendiri dan menghapus seluruh pembatasan paket
    // sebuah merchant — Basic membuka setiap menu Premium tanpa
    // membayar, dan tanpa satu pun galat.
    test('fungsi bantu tidak bisa dipanggil aplikasi', () {
      final patch =
          File('supabase/perbaikan_hak_fungsi.sql').readAsStringSync();
      for (final berkas in [sql, patch]) {
        expect(berkas, contains('revoke all on function terapkan_paket'));
      }
      expect(sql, contains('revoke all on function ingatkan_percobaan_habis'));

      final absensi = File('supabase/absensi_payroll.sql').readAsStringSync();
      expect(absensi, contains('revoke all on function _absen('));
    });

    // Id resto yang ditebak orang tidak boleh menjawab paket, harga,
    // dan masa percobaan merchant lain.
    test('keadaan langganan hanya untuk merchant sendiri', () {
      final blok = sql.substring(sql.indexOf('function keadaan_langganan'));
      expect(blok, contains('with boleh as ('));
      expect(blok, contains('is_resto_employee(p_resto_id,'));
      expect(blok, contains('where b.ya;'));
    });

    test('pengingat H-2 dijadwalkan sekali sehari', () {
      expect(sql, contains('b.trial_until - v_ini = 2'));
      expect(sql, contains("cron.schedule('kaatago-ingat-percobaan'"));
    });
  });

  group('masa percobaan punya paketnya sendiri', () {
    final rapi = File('supabase/paket_trial_rapi.sql').readAsStringSync();

    // Yang dicoba-cobakan Basic tidak boleh mencicipi Premium dua minggu
    // lalu kehilangan separuh menunya persis di hari dia mulai membayar.
    test('akses menunya mengikuti paket yang dicoba', () {
      expect(rapi, contains('perform terapkan_paket(p_resto_id, v_paket)'));
      expect(rapi, isNot(contains("terapkan_paket(p_resto_id, 'premium')")));
    });

    // Daftar parameternya berubah — `create or replace` dengan daftar
    // berbeda membuat fungsi KEDUA, bukan menimpa.
    test('fungsi lamanya dibuang lebih dulu', () {
      expect(rapi.indexOf('drop function if exists set_trial_resto(text, integer)'),
          lessThan(rapi.indexOf('create or replace function set_trial_resto')));
      expect(rapi.indexOf('drop function if exists keadaan_langganan(text)'),
          lessThan(rapi.indexOf('create or replace function keadaan_langganan')));
    });

    // Percobaan bukan langganan: penagihannya tidak boleh ikut jalan.
    test('percobaan tidak menyetel paket berbayar', () {
      final blok = rapi.substring(rapi.indexOf('function set_trial_resto'));
      expect(blok.substring(0, blok.indexOf('\$fn\$;')),
          contains('paket = null'));
    });

    // set_trial_resto menyetel paket jadi null dan harganya jadi nol.
    // Dipanggil untuk merchant yang sudah membayar, ia membatalkan
    // langganannya dan menghentikan penagihannya — tanpa galat, dan yang
    // menemukannya adalah tagihan yang berhenti datang.
    test('yang sudah berlangganan tidak bisa diberi percobaan', () {
      final blok = rapi.substring(rapi.indexOf('function set_trial_resto'));
      final badan = blok.substring(0, blok.indexOf(r'$fn$;'));
      expect(badan, contains('paket is not null'));
      expect(badan, contains('sudah berlangganan'));
    });

    // Layar yang menyembunyikan tombol tidak menahan apa pun kalau
    // fungsinya tetap bisa dipanggil — tapi menyembunyikannya tetap
    // benar, supaya tidak ada yang menekan tombol yang pasti ditolak.
    test('layarnya menyembunyikan percobaan untuk yang berlangganan', () {
      final layar = File('lib/screens/super_admin_billing_screen.dart')
          .readAsStringSync();
      expect(layar, contains('if (k?.paket != null) ...['));
      expect(layar, contains('sudah berlangganan, jadi masa '));
    });

    // Kolom yang melupakan angka yang barusan diisi orang membuat setiap
    // pembukaan berikutnya terlihat seperti perubahan yang gagal
    // tersimpan.
    test('dialog membaca kembali lama percobaan yang sudah disetel', () {
      final layar = File('lib/screens/super_admin_billing_screen.dart')
          .readAsStringSync();
      expect(layar, contains("_hari.text = '\${k.trialHari ?? 14}'"));
      expect(layar, contains('_paketPercobaan = k.trialPaket ?? Paket.premium'));
    });

    // Tanpa penanda, layar KaataGo Admin tidak punya satu pun tempat
    // yang menyebut siapa yang sedang percobaan.
    test('daftar merchant menyebut yang sedang percobaan', () {
      final layar = File('lib/screens/super_admin_billing_screen.dart')
          .readAsStringSync();
      expect(layar, contains('class _PenandaBaris'));
      expect(layar, contains("'Trial \${k.sisaHari}h'"));
    });

    // Lencana percobaan di beranda merchant ikut dicabut bersama
    // lencana paketnya. Yang menyebut sisa harinya sekarang cuma layar
    // Super Admin -- dan di sana ia memang masih dibaca orang yang
    // bisa berbuat sesuatu dengan angkanya.
    test('sisa percobaan masih terbaca di layar Super Admin', () {
      final layar = File('lib/screens/super_admin_billing_screen.dart')
          .readAsStringSync();
      expect(layar, contains('sisaHari'));
      expect(layar, contains('trialPaket'));
    });

    // Menampilkan paket yang sedang dipakai sebagai pilihan berarti
    // menawarkan tombol yang tidak mengubah apa pun, lalu menagih
    // bayaran untuknya.
    test('yang sudah berlangganan cuma ditawari paket yang lain', () {
      const basic = KeadaanLangganan(paket: Paket.basic);
      expect(basic.paketTujuanUbah, Paket.premium);
      const premium = KeadaanLangganan(paket: Paket.premium);
      expect(premium.paketTujuanUbah, Paket.basic);
      const belum = KeadaanLangganan();
      expect(belum.paketTujuanUbah, isNull);

      // Layar pemilihan paket sudah tidak ada, jadi yang diperiksa
      // tinggal perhitungannya sendiri — dan itu masih dipakai KaataGo
      // Admin saat menaikkan atau menurunkan paket merchant.
    });

    // Percobaan Basic tetap boleh langsung berlangganan Premium.
    test('yang sedang percobaan tetap bisa memilih dua-duanya', () {
      const coba = KeadaanLangganan(
          dalamPercobaan: true, trialPaket: Paket.basic);
      expect(coba.paketTujuanUbah, isNull);
      expect(coba.paketBerlaku, Paket.basic);
      expect(coba.sudahBerlangganan, isFalse);
    });
  });

  group('keadaan langganan', () {
    // Aturannya dibalik, dan tes lamanya ikut dibalik.
    //
    // Dulu: merchant yang tidak pernah disentuh KaataGo Admin berjalan
    // bebas tanpa kunci — supaya merchant lama tidak mati pada hari
    // fitur paket dipasang. Sekarang: tidak ada paket berarti tidak ada
    // akses, dan yang menjawab boleh-tidaknya adalah server.
    test('belum pernah diberi paket dikenali sebagai keadaannya sendiri', () {
      const k = KeadaanLangganan();
      expect(k.belumPernahDiberiPaket, isTrue);
    });

    test('yang sudah berlangganan bukan "belum pernah diberi"', () {
      const k = KeadaanLangganan(paket: Paket.premium);
      expect(k.belumPernahDiberiPaket, isFalse);
    });

    test('terkunci berarti tidak boleh dipakai', () {
      const kunci = KeadaanLangganan(terkunciPaket: true);
      const bebas = KeadaanLangganan(paket: Paket.basic);
      expect(kunci.bolehDipakai, isFalse);
      expect(bebas.bolehDipakai, isTrue);
    });

    test('diingatkan mulai dua hari sebelum habis', () {
      KeadaanLangganan sisa(int hari) => KeadaanLangganan(
            trialSampai: DateTime(2026, 9, 20),
            dalamPercobaan: true,
            sisaHari: hari,
          );
      expect(sisa(3).mendekatiHabis, isFalse);
      expect(sisa(2).mendekatiHabis, isTrue);
      expect(sisa(0).mendekatiHabis, isTrue);
    });

    test('status pengajuan terbaca', () {
      const diperiksa = KeadaanLangganan(statusPengajuan: 'verifikasi');
      expect(diperiksa.sedangDiperiksa, isTrue);
      const ditolak = KeadaanLangganan(statusPengajuan: 'ditolak');
      expect(ditolak.pengajuanDitolak, isTrue);
    });

    test('dibaca dari kembalian server apa adanya', () {
      final k = KeadaanLangganan.fromMap(const {
        'paket': 'basic',
        'nama_paket': 'Basic',
        'harga': 99000,
        'trial_until': '2026-09-20',
        'trial_days': 14,
        'sisa_hari': -3,
        'dalam_percobaan': false,
        'percobaan_habis': true,
        'status_pengajuan': 'selesai',
        'terkunci_paket': false,
      });
      expect(k.paket, Paket.basic);
      expect(k.harga, 99000);
      expect(k.trialHari, 14);
      expect(k.percobaanHabis, isTrue);
    });
  });
}
