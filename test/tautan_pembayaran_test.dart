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

    // Tautannya hidup: tombol utama MEMBUKA halamannya, dan penerbitan
    // ulang turun jadi tombol kecil di bawahnya. Yang menekan tombol
    // besar mau membayar, bukan membuat tautan.
    test('tautan masih hidup: tombol utama membuka halamannya', () {
      expect(layar, contains("'Buka Halaman Pembayaran'"));
      expect(layar, isNot(contains("'Buat Ulang Tautan'")),
          reason: 'label lama yang menyuruh menerbitkan ulang sudah turun');
    });

    // Di jalur VA yang harus disalin nomor rekening, dan menyebut
    // banknya memang hal yang berbeda.
    test('jalur VA tetap menyebut banknya', () {
      expect(layar, contains("'Buat Virtual Account'"));
      expect(layar, contains("'Ganti Bank'"));
    });
  });

  group('tautan yang dihapus dari Midtrans bisa diterbitkan ulang', () {
    final fn =
        File('supabase/functions/create-billing-va/index.ts').readAsStringSync();

    // Tautan bisa DIHAPUS dari dasbor Midtrans, dan kolom kita tidak
    // ikut berubah. Tanpa pemeriksaan ini, tiap permintaan memulangkan
    // alamat yang sudah 404 sampai kedaluwarsa menurut kolom kita --
    // berminggu-minggu -- dan tombol "buat ulang" pun lewat sini juga,
    // jadi tidak ada satu pun jalan keluar dari aplikasi.
    test('pakai-ulang bertanya dulu ke Midtrans', () {
      expect(fn, contains('async function tautanHilang('));
      expect(fn, contains('await tautanHilang(orderLama, secret, testMode)'));
      final i = fn.indexOf('const orderLama = orderIdDari(inv.va_id);');
      final j = fn.indexOf('reused: true', i);
      expect(i, greaterThan(0), reason: 'pemeriksaan harus di blok pakai-ulang');
      expect(j, greaterThan(i), reason: 'pakai-ulang hanya setelah diperiksa');
    });

    // Salah menebak hilang berarti menerbitkan tautan kedua, dan alamat
    // lama yang terlanjur diteruskan diam-diam berhenti berlaku. Salah
    // menebak ada cuma berarti satu tombol ditekan lagi.
    test('HANYA 404 yang dihitung hilang', () {
      final mulai = fn.indexOf('async function tautanHilang(');
      final blok = fn.substring(mulai, fn.indexOf('\n}', mulai));
      expect(blok, contains('res.status === 404'));
      expect(blok, contains('return false;'),
          reason: 'galat jaringan dijawab "masih ada"');
    });
  });

  group('tombolnya membawa ke halaman bayarnya', () {
    final layar = File('lib/screens/billing_screen.dart').readAsStringSync();

    test('tautan hidup: tombol utama MEMBUKA, bukan menerbitkan ulang', () {
      expect(layar, contains("'Buka Halaman Pembayaran'"));
      expect(layar, contains('bukaTautanPembayaran(\n                            context, invoice.paymentUrl!)'));
    });

    test('penerbitan ulang turun jadi tombol kecil', () {
      expect(layar, contains("'Tautannya bermasalah? Buat ulang'"));
    });

    // Yang menekan "Bayar Sekarang" mau membayar; menerbitkan tautan
    // cuma hal yang harus terjadi dulu.
    test('tautan baru langsung dibuka', () {
      final i = layar.indexOf("final tautan = hasil['payment_url'] as String?;");
      expect(i, greaterThan(0));
      expect(layar.substring(i, i + 300),
          contains('bukaTautanPembayaran(context, tautan)'));
    });

    // Alamat Payment Link panjang dan acak; dipajang utuh ia memenuhi
    // kartu dan membuat layarnya terasa menyuruh orang menyalin sendiri.
    test('alamat mentahnya tidak dipajang di kartu', () {
      final i = layar.indexOf('class _KartuTautan');
      final kartu = layar.substring(i, layar.indexOf('\n}', i));
      expect(kartu, isNot(contains('SelectableText(\n            tautan')));
      expect(kartu, contains("'Salin tautan'"),
          reason: 'menyalin tetap ada, untuk mengirimkannya ke orang lain');
    });
  });

  group('tautan yang hilang saat diperiksa', () {
    final fn =
        File('supabase/functions/create-billing-va/index.ts').readAsStringSync();
    final layar = File('lib/screens/billing_screen.dart').readAsStringSync();

    // Tanpa cabang ini `purchases` cuma kosong, dan yang terbaca
    // "Belum ada percobaan pembayaran pada tautan ini" -- kalimat yang
    // terdengar yakin sementara yang sebenarnya terjadi adalah kita
    // kehilangan tempat bertanya.
    test('404 dibedakan dari "belum dibayar"', () {
      final mulai = fn.indexOf('async function periksaTautan(');
      final blok = fn.substring(mulai, fn.indexOf('\n}', mulai));
      expect(blok, contains('if (res.status === 404)'));
      expect(blok, contains('tautan_hilang: true'));
      final i404 = blok.indexOf('res.status === 404');
      final iJson = blok.indexOf('const hasil = await res.json()');
      expect(i404, lessThan(iJson),
          reason: '404 diperiksa sebelum badannya dibaca');
    });

    test('payment_url dikosongkan, va_id dibiarkan', () {
      final mulai = fn.indexOf('if (res.status === 404)');
      final blok = fn.substring(mulai, mulai + 400);
      expect(blok, contains('payment_url: null'));
      expect(blok, isNot(contains('va_id')),
          reason: 'nomor percobaan dihitung dari va_id; '
              'dikosongkan, tautan berikutnya memakai order_id yang sudah terpakai');
    });

    // Yang berubah bukan cuma kalimat di layar, tapi tombolnya sendiri.
    test('layar memuat ulang walau pemeriksaannya diam', () {
      final i = layar.indexOf("if (hasil['tautan_hilang'] == true)");
      expect(i, greaterThan(0));
      final blok = layar.substring(i, i + 260);
      expect(blok.indexOf('await _muat();'), lessThan(blok.indexOf('diam')),
          reason: 'dimuat ulang DULU, baru diputuskan bersuara atau tidak');
    });

    // "a " "b" di JS bukan galat: ASI memutusnya jadi dua pernyataan
    // dan yang kedua dibuang diam-diam. node --check meloloskannya.
    test('tidak ada string berdampingan yang separuhnya terbuang', () {
      final baris = fn.split('\n');
      for (var i = 0; i < baris.length - 1; i++) {
        final kini = baris[i].trimRight();
        final lanjut = baris[i + 1].trim();
        if (kini.endsWith('"') &&
            !kini.endsWith('+') &&
            !kini.endsWith(',') &&
            !kini.endsWith(';') &&
            lanjut.startsWith('"')) {
          fail('baris ${i + 1}: string berdampingan tanpa `+` -- '
              'separuhnya akan terbuang diam-diam');
        }
      }
    });
  });

  group('custom field terbaca di layar aplikasi bank', () {
    final fn =
        File('supabase/functions/create-billing-va/index.ts').readAsStringSync();

    // Tanpa ini yang terbaca pembayar cuma tiga setrip: nominal dan
    // nama PT, tanpa satu pun petunjuk tagihan MANA yang dibayar.
    test('ketiganya dikirim saat tautan dibuat', () {
      final mulai = fn.indexOf('async function terbitkanTautan(');
      final blok = fn.substring(mulai, fn.indexOf('\n}', mulai));
      expect(blok, contains('custom_field1: namaResto'));
      expect(blok, contains('custom_field2: inv.id'));
      expect(blok, contains('custom_field3: periodeRingkas('));
    });

    test('periodenya ikut diminta dari basis data', () {
      expect(fn, contains('period_start, period_end'),
          reason: 'kolom yang tidak diminta memulangkan null tanpa bergalat');
      expect(fn, contains('period_start: string | null;'));
    });

    // Midtrans memotong custom field di 255 aksara.
    test('ketiganya dipotong di 255', () {
      final mulai = fn.indexOf('custom_field1:');
      final blok = fn.substring(mulai, mulai + 300);
      expect('.slice(0, 255)'.allMatches(blok).length, 3);
    });
  });

  group('masa berlaku tautan sengaja pendek', () {
    final fn =
        File('supabase/functions/create-billing-va/index.ts').readAsStringSync();

    // Tautan yang menganggur berhari-hari berbahaya: alamatnya bisa
    // diteruskan, dan tiap alamat hidup yang beredar adalah satu cara
    // lagi membayar tagihan yang salah.
    test('satu jam, bukan sepekan sesudah jatuh tempo', () {
      expect(fn, contains('const menitTautan = 60;'));
      expect(fn,
          contains('new Date(Date.now() + menitTautan * 60000)'));
    });

    test('yang dikirim ke Midtrans masa berlaku tautannya', () {
      final i = fn.indexOf('if (jalurLink) {\n      // Tautan pembayaran');
      expect(i, greaterThan(0));
      final blok = fn.substring(i, fn.indexOf('    }', i));
      expect(blok, contains('menitTautan,'));
      expect(blok, contains('kedaluwarsaTautan,'));
      expect(blok, isNot(RegExp(r'\n        menit,')),
          reason: 'masa berlaku VA tidak boleh ikut terbawa');
    });

    // Nomor VA dicatat resto di aplikasi banknya dan dibayar kapan
    // saja; itu alasan yang tidak berlaku untuk tautan.
    test('jalur VA tetap sampai sepekan sesudah jatuh tempo', () {
      expect(fn, contains('kedaluwarsa.setDate(kedaluwarsa.getDate() + 7);'));
    });
  });

  group('pembayar tahu ini tagihan siapa', () {
    final fn =
        File('supabase/functions/create-billing-va/index.ts').readAsStringSync();

    // Tanpa title, yang dilihat pemilik resto cuma "PT Zero State
    // Tech" -- sama persis untuk setiap merchant.
    test('title menyebut aplikasi dan restonya, tanpa periode', () {
      expect(fn, contains('title: judulTautan(namaAsli),'));
      expect(fn, contains('const AWALAN = "KaataGo - ";'));
      expect(fn, isNot(contains('judulTautan(namaAsli, inv.period_start')),
          reason: 'periode sengaja tidak masuk judul');
    });

    // Dokumen Midtrans menulis String(255); API-nya menolak di 40:
    // "title length must be less than or equal to 40 characters long".
    // Memotong di 255 sesuai dokumen tidak pernah bekerja.
    test('batas judul 40, bukan 255 seperti ditulis dokumen', () {
      expect(fn, contains('const BATAS = 40;'));
      expect(fn, isNot(contains(r'title: `KaataGo')),
          reason: 'judul harus lewat judulTautan yang menghitung batasnya');
    });

    // Memotong mentah di 40 akan memenggal periodenya dan menyisakan
    // nama setengah jadi; ruang untuk nama dihitung dari sisanya.
    // Diminta tegas oleh pengguna: nama resto kepanjangan boleh
    // terpotong, yang tidak boleh itu tautannya gagal terbit.
    test('ada penjaga terakhir yang memotong di 40', () {
      expect(fn, contains(r'return `${AWALAN}${dipakai}`.slice(0, BATAS);'));
    });

    test('tidak ada tempat lain yang menyetel title', () {
      final jumlah = RegExp(r'\btitle:').allMatches(fn).length;
      expect(jumlah, 1,
          reason: 'judul cuma boleh lahir dari judulTautan; '
              'tempat kedua akan melewati penjaganya');
    });

    test('nama kepanjangan dipotong, bukan ditolak Midtrans', () {
      expect(fn, contains('const ruang = BATAS - AWALAN.length;'));
      expect(fn, contains(r'bersih.slice(0, Math.max(1, ruang - 1))'));
    });

    // Layar VA bank memakai huruf besar dan dipotong 30; judul halaman
    // dibaca manusia, jadi harus apa adanya. Keduanya tidak boleh
    // tertukar.
    test('nama apa adanya dipisah dari versi huruf besar', () {
      expect(fn, contains('const namaAsli = String(resto?.name ?? "Resto")'));
      expect(fn, contains('namaAsli.toUpperCase().slice(0, 30)'));
      expect(fn, isNot(contains(r'title: `KaataGo - ${namaResto}')),
          reason: 'judul tidak boleh memakai nama huruf besar');
    });

    // Baris "Nama" di aplikasi bank diisi dari customer_details, dan
    // itu yang selama ini tidak pernah kita kirim.
    test('customer_details dikirim, memakai nama resto', () {
      expect(fn, contains('customer_details: {'));
      expect(fn, contains('first_name: namaResto.slice(0, 20)'));
    });

    test('telepon dan email ikut hanya kalau ada', () {
      expect(fn, contains('...(kontak.telepon ? { phone:'));
      expect(fn, contains('...(kontak.email ? { email:'));
    });

    test('kontaknya diambil dari restonya', () {
      expect(fn, contains('.select("name, phone, email")'));
    });

    // custom_field menurut dokumen Midtrans hanya tampil di dasbor dan
    // ikut di notifikasi HTTP -- TIDAK sampai ke layar bank. Dibiarkan
    // karena berguna untuk mencocokkan baris di halaman Transaksi.
    test('custom_field tetap dikirim', () {
      expect(fn, contains('custom_field2: inv.id'));
    });
  });
}
