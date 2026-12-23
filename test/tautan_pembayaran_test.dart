import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pos_app/db/midtrans_config_repository.dart';
import 'package:pos_app/models/billing.dart';

/// Jalur Payment Link: dipakai saat Core API Midtrans belum dibuka.
///
/// Akun yang begitu menolak SETIAP kanal dengan 402 — bank apa pun,
/// GoPay sekalipun, bahkan pada payload minimal dari dokumentasi
/// Midtrans sendiri. Yang masih bisa diterbitkan di akun seperti itu
/// cuma sebuah tautan.
BillingInvoice _tagihan({
  String? tautan,
  String status = 'unpaid',
  DateTime? kedaluwarsa,
}) =>
    BillingInvoice.fromMap({
      'id': 'INV-UJI',
      'resto_id': 'r1',
      'period_start': '2026-12-01',
      'period_end': '2026-12-31',
      'due_date': '2026-12-30',
      'amount': 20000,
      'status': status,
      'payment_url': tautan,
      'va_expires_at': kedaluwarsa?.toIso8601String(),
    });

void main() {
  group('BillingInvoice.paymentUrl', () {
    test('terbaca dari kolom payment_url', () {
      expect(_tagihan(tautan: 'https://app.midtrans.com/x').paymentUrl,
          'https://app.midtrans.com/x');
    });

    test('tanpa tautan, tautanHidup false', () {
      expect(_tagihan().tautanHidup, isFalse);
    });

    test('tautan kosong tidak dianggap hidup', () {
      expect(_tagihan(tautan: '').tautanHidup, isFalse);
    });

    test('tagihan terbuka dengan tautan: hidup', () {
      expect(_tagihan(tautan: 'https://x').tautanHidup, isTrue);
    });

    // Tautan yang masih terpampang di bawah tulisan "Lunas" adalah
    // undangan untuk membayar dua kali, dan uang kedua itu tidak punya
    // tagihan untuk dilunasi.
    test('tagihan lunas: tautannya TIDAK hidup meski kolomnya terisi', () {
      expect(_tagihan(tautan: 'https://x', status: 'paid').tautanHidup, isFalse);
    });

    test('tautan kedaluwarsa tidak hidup', () {
      expect(
        _tagihan(
          tautan: 'https://x',
          kedaluwarsa: DateTime.now().subtract(const Duration(hours: 1)),
        ).tautanHidup,
        isFalse,
      );
    });

    test('tautan yang masih berlaku hidup', () {
      expect(
        _tagihan(
          tautan: 'https://x',
          kedaluwarsa: DateTime.now().add(const Duration(days: 3)),
        ).tautanHidup,
        isTrue,
      );
    });

    // Keduanya memakai kolom masa berlaku yang sama, jadi mereka tidak
    // pernah boleh hidup bersamaan.
    test('tautan dan VA tidak pernah hidup bersamaan di tagihan uji', () {
      final t = _tagihan(tautan: 'https://x');
      expect(t.tautanHidup && t.vaHidup, isFalse);
    });
  });

  group('KonfigMidtrans.jalur', () {
    test('bawaannya core', () {
      expect(const KonfigMidtrans().jalur, 'core');
      expect(const KonfigMidtrans().lewatTautan, isFalse);
    });

    test('kolom kosong dibaca sebagai core', () {
      expect(KonfigMidtrans.fromMap({'jalur': null}).jalur, 'core');
    });

    test('payment_link menyalakan lewatTautan', () {
      expect(
          KonfigMidtrans.fromMap({'jalur': 'payment_link'}).lewatTautan, isTrue);
    });

    test('copyWith mempertahankan jalur', () {
      const k = KonfigMidtrans(jalur: 'payment_link');
      expect(k.copyWith(bankAktif: {'BNI'}).lewatTautan, isTrue);
    });
  });

  group('create-billing-va menerbitkan tautan', () {
    final kode =
        File('supabase/functions/create-billing-va/index.ts').readAsStringSync();

    test('memakai endpoint payment-links, bukan /v2/charge', () {
      expect(kode, contains('/v1/payment-links'));
    });

    // Satu tautan untuk satu pembayaran. Tanpa batas ini, satu alamat
    // yang terlanjur diteruskan bisa dibayar dua kali.
    test('usage_limit dibatasi 1', () {
      expect(kode, contains('usage_limit: 1'));
    });

    test('tautannya disimpan ke kolom payment_url', () {
      expect(kode, contains('payment_url: tautan'));
    });

    // Jalurnya setelan, bukan tebakan dari galat: merchant tidak boleh
    // melihat nomor VA sekali dan tautan di lain waktu.
    test('jalur dibaca dari setelan, bukan dari kode galat Midtrans', () {
      expect(kode, contains('cfgMidtrans?.jalur === "payment_link"'));
      expect(kode, isNot(contains('402')));
    });

    test('bank tidak lagi dijaga di jalur tautan', () {
      expect(kode, contains('!jalurLink && bankAktif'));
    });

    // /v2/<order_id>/status selalu kosong untuk tautan: akhiran stempel
    // waktunya lahir di sisi Midtrans dan tidak pernah kita lihat.
    test('cek status tautan memakai endpoint payment-links', () {
      expect(kode, contains('periksaTautan('));
      expect(kode, contains('/v1/payment-links/'));
    });

    // Payment Link mengeja "SETTLEMENT", Core API "settlement". Dua
    // endpoint di satu penyedia, dua ejaan.
    test('keadaan dari Payment Link dibandingkan tanpa peduli besar kecil',
        () {
      expect(kode, contains('.toLowerCase();'));
    });

    test('tagihan yang punya tautan tidak ditanyakan ke /v2/status', () {
      expect(kode, contains('if (inv.payment_url) {'));
    });
  });

  group('webhook mengenali order_id dari Payment Link', () {
    final kode = File('supabase/functions/midtrans-billing-webhook/index.ts')
        .readAsStringSync();

    // Payment Link menambahkan "-<stempel waktu>" pada tiap percobaan
    // bayar. Tanpa dibuang, tagihannya tidak dikenali dan yang tercatat
    // adalah "uangnya masuk, tagihannya tidak dikenali" untuk
    // pembayaran yang sebenarnya benar sepenuhnya.
    test('akhiran stempel waktu dibuang', () {
      expect(kode, contains(r'replace(/-[0-9]{8,}$/'));
    });

    test('pemotongan di titik tetap ada, untuk jalur VA', () {
      expect(kode, contains('orderId.indexOf(".")'));
    });
  });

  group('aturan pemotongan order_id', () {
    // Ditirukan di Dart supaya aturannya teruji, bukan cuma ada.
    String invoiceIdDari(String orderId) {
      final titik = orderId.indexOf('.');
      final dipotong = titik < 0 ? orderId : orderId.substring(0, titik);
      return dipotong.replaceAll(RegExp(r'-[0-9]{8,}$'), '');
    }

    test('order_id Payment Link dipulangkan ke nomor tagihan', () {
      expect(
        invoiceIdDari('INV-Periode-Desember-2026-c07e-1798038923137'),
        'INV-Periode-Desember-2026-c07e',
      );
    });

    test('order_id VA biasa tidak berubah', () {
      expect(invoiceIdDari('INV-Periode-Desember-2026-c07e'),
          'INV-Periode-Desember-2026-c07e');
    });

    test('percobaan VA kedua tetap terpotong di titik', () {
      expect(invoiceIdDari('INV-Periode-Desember-2026-c07e.2'),
          'INV-Periode-Desember-2026-c07e');
    });

    // Nomor tagihan berakhir empat aksara dari UUID resto. Empat angka
    // tidak boleh ikut terpotong -- itu bagian dari nomornya.
    test('akhiran pendek TIDAK dipotong', () {
      expect(invoiceIdDari('INV-Periode-Desember-2026-1234'),
          'INV-Periode-Desember-2026-1234');
    });

    test('tujuh angka masih dianggap bagian nomor', () {
      expect(invoiceIdDari('INV-Uji-1234567'), 'INV-Uji-1234567');
    });
  });

  group('tombolnya berbicara dari sudut pandang yang menekannya', () {
    final layar = File('lib/screens/billing_screen.dart').readAsStringSync();

    // Yang menekan tombol ini pemilik merchant yang mau membayar
    // tagihannya sendiri. Tautan pembayaran cuma CARA-nya.
    test('belum ada tautan: "Bayar Sekarang", bukan jargon tautan', () {
      expect(layar, contains("'Bayar Sekarang'"));
      expect(layar, isNot(contains("'Buat Tautan Pembayaran'")));
    });

    // Kartu tautannya sudah punya "Buka Halaman"; tombol ini turun
    // pangkat jadi penerbit ulang, dan di situ namanya memang jujur.
    test('tautan masih hidup: tombolnya jadi penerbit ulang', () {
      expect(layar, contains("'Buat Ulang Tautan'"));
    });

    // Di jalur VA yang harus disalin nomor rekening, dan menyebut
    // banknya memang hal yang berbeda.
    test('jalur VA tetap menyebut banknya', () {
      expect(layar, contains("'Buat Virtual Account'"));
      expect(layar, contains("'Ganti Bank'"));
    });
  });
}
