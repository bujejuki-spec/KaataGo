import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:pos_app/models/pendapatan_layanan.dart';
import 'package:pos_app/utils/tax_calculator.dart';

/// Layar KaataGo Admin: berapa yang terkumpul, dan dari siapa.
///
/// ── Yang diminta ─────────────────────────────────────────────────────
///
/// "Di KaataGo Admin ditambahin menu untuk lihat nominal biaya aplikasi
/// berjalan dari tiap resto-nya, ada breakdown juga per hari resto itu
/// ada berapa pesanan dan KaataGo dapat biaya aplikasinya berapa."
void main() {
  group('model', () {
    test('dibaca dari kembalian server', () {
      final p = PendapatanLayanan.fromMap({
        'resto_id': 'r1',
        'nama': 'Kopi Maman',
        'billing_day': 25,
        'mulai': '2026-11-25',
        'sampai': '2026-12-05',
        'app_fee_mode': 'flat',
        'app_fee_flat': 1000,
        'app_fee_percent': 0,
        'app_fee_bearer': 'customer',
        'aktif': true,
        'pesanan': 42,
        'biaya': 42000,
      });
      expect(p.nama, 'Kopi Maman');
      expect(p.pesanan, 42);
      expect(p.biaya, 42000);
      expect(p.tarif.mode, ModeBiayaLayanan.tetap);
      expect(p.mulai.day, 25);
    });

    test('rata per pesanan memperlihatkan tarif yang tidak seragam', () {
      // Pada tarif rupiah tetap, angka ini harus sama dengan tarifnya.
      // Kalau tidak, ada pesanan yang masuk dengan tarif lama — hal
      // yang perlu terlihat, bukan disembunyikan.
      final p = PendapatanLayanan(
        restoId: 'r',
        nama: 'X',
        billingDay: 1,
        mulai: _tgl,
        sampai: _tgl,
        tarif: TarifLayananAplikasi.mati,
        aktif: true,
        pesanan: 4,
        biaya: 3000,
      );
      expect(p.rataPerPesanan, 750);
    });

    test('tanpa pesanan tidak membagi dengan nol', () {
      final p = PendapatanLayanan(
        restoId: 'r',
        nama: 'X',
        billingDay: 1,
        mulai: _tgl,
        sampai: _tgl,
        tarif: TarifLayananAplikasi.mati,
        aktif: true,
        pesanan: 0,
        biaya: 0,
      );
      expect(p.rataPerPesanan, 0);
    });

    test('nama kosong tidak jadi baris tanpa judul', () {
      final p = PendapatanLayanan.fromMap({
        'resto_id': 'r1',
        'nama': '   ',
        'mulai': '2026-11-25',
        'sampai': '2026-12-05',
      });
      expect(p.nama, '(tanpa nama)');
    });

    test('rincian harian terbaca', () {
      final h = BiayaHarian.fromMap(
          {'tanggal': '2026-12-03', 'pesanan': 7, 'biaya': 7000});
      expect(h.tanggal.day, 3);
      expect(h.pesanan, 7);
      expect(h.biaya, 7000);
    });
  });

  group('yang dijaga server', () {
    final sql =
        File('supabase/pendapatan_biaya_layanan.sql').readAsStringSync();

    test('keduanya hanya untuk KaataGo Admin', () {
      // Ini angka pendapatan seluruh platform. Merchant yang bisa
      // membacanya tahu omzet tetangganya.
      expect("if not is_super_admin() then".allMatches(sql).length, 2);
      expect(sql, contains("raise exception 'Hanya KaataGo Admin.'"));
    });

    test('periodenya sama dengan yang dilihat merchant', () {
      // Dua perhitungan periode yang berbeda berarti angka di layar
      // KaataGo Admin tidak cocok dengan angka di layar merchantnya —
      // dan yang akan dipercaya adalah yang lebih besar.
      expect(sql, contains('_billing_day_in_month('));
      final negara =
          File('supabase/penanggung_biaya_layanan.sql').readAsStringSync();
      expect(negara, contains('_billing_day_in_month('));
    });

    test('hanya pesanan lunas yang dihitung', () {
      expect("x.payment_status = 'paid'".allMatches(sql).length, 1);
      expect("o.payment_status = 'paid'".allMatches(sql).length, 1);
    });

    test('yang dijumlahkan app_fee_accrued, bukan bagian pelanggan', () {
      // Bagian pelanggan nol untuk merchant yang menanggung biayanya
      // sendiri — dipakai di sini, merchant itu terbaca tidak
      // menghasilkan apa pun.
      expect(sql, contains('sum(x.app_fee_accrued)'));
      expect(sql, contains('sum(o.app_fee_accrued)'));
      expect(sql, isNot(contains('app_fee_amount')));
    });

    test('tanggalnya dibaca di zona Jakarta', () {
      // Dihitung di UTC, penjualan pukul 23.30 WIB jatuh ke hari
      // berikutnya — dan rincian hariannya salah setiap malam.
      // Tiga: satu di penjumlahan periode berjalan, dua di rincian
      // harian (kolom tanggalnya dan penyaringnya).
      expect("at time zone 'Asia/Jakarta'".allMatches(sql).length, 3);
    });

    test('prasyaratnya disebut keras-keras', () {
      // Tanpa ini pesan galatnya "column app_fee_accrued does not
      // exist" — benar, tapi tidak memberi tahu apa yang harus
      // dilakukan.
      expect(sql, contains('Jalankan supabase/penanggung_biaya_layanan.sql'));
    });

    test('blok transaksinya seimbang', () {
      expect(RegExp(r'^begin;', multiLine: true).allMatches(sql).length,
          RegExp(r'^commit;', multiLine: true).allMatches(sql).length);
    });
  });

  group('layarnya', () {
    final layar = File('lib/screens/super_admin_pendapatan_screen.dart')
        .readAsStringSync();
    final beranda =
        File('lib/screens/super_admin_home_screen.dart').readAsStringSync();

    test('terpasang di beranda KaataGo Admin', () {
      expect(beranda, contains('SuperAdminPendapatanScreen()'));
      expect(beranda, contains("title: 'Pendapatan Biaya Layanan'"));
    });

    test('rinciannya diambil saat dibuka, bukan sekaligus', () {
      // Daftar 50 merchant yang semuanya membawa rinciannya berarti
      // 1.500 baris terkirim tiap layarnya dibuka, dan 49 di antaranya
      // tidak dibaca siapa pun.
      expect(layar,
          contains('if (!_terbuka || _harian != null || _memuat) return;'));
    });

    test('kegagalannya terlihat, bukan jadi layar kosong', () {
      // Layar kosong tanpa sebab membuat orang menyangka memang belum
      // ada pendapatan sama sekali — angka nol yang paling mahal.
      expect(layar, contains('_galat = pesanGalat(e)'));
      expect(layar, contains('if (_galat != null)'));
    });

    test('menyebut bahwa periodenya berbeda-beda', () {
      // Dibaca sebagai "bulan ini", angkanya akan dibandingkan dengan
      // bulan kalender yang tidak pernah sama.
      expect(layar.replaceAll(RegExp(r"'\s*\n\s*'"), ''),
          contains('Tiap merchant punya tanggal tagihnya sendiri'));
    });

    test('galat mentah tidak bocor', () {
      expect(layar, isNot(contains(r'${e}')));
      expect(layar, contains('pesanGalat(e)'));
    });
  });
}

final _tgl = DateTime(2026, 12, 1);
