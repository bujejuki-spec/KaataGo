import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pos_app/models/billing.dart';

/// Teks sumber tanpa komentar barisnya.
///
/// Penjaga di bawah memeriksa apa yang dilakukan kode, dan komentar
/// yang MENJELASKAN sebuah pemanggilan menyebut namanya juga. Tanpa ini,
/// sebuah penjaga "jangan panggil settle_billing_va di sini" tersandung
/// kalimat yang justru menerangkan kenapa ia tidak dipanggil -- dan
/// jalan keluar yang paling menggoda adalah menghapus kalimatnya.
String _tanpaKomentar(String sumber) =>
    sumber.split('\n').where((b) => !b.trimLeft().startsWith('//')).join('\n');

BillingState _state({
  bool locked = false,
  int? daysLeft,
  InvoiceStatus? status = InvoiceStatus.unpaid,
  int price = 150000,
  bool active = true,
  String? invoiceId = 'INV-ABC',
}) =>
    BillingState(
      locked: locked,
      daysLeft: daysLeft,
      invoiceStatus: status,
      monthlyPrice: price,
      active: active,
      invoiceId: invoiceId,
      amount: price,
      dueDate: DateTime(2026, 9, 1),
    );

void main() {
  group('pengingat tagihan', () {
    test('muncul sejak tagihannya terbit, bukan cuma H-3', () {
      // Batas H-3 dibuang, dan ini tesnya.
      //
      // Tagihan diterbitkan dengan tenggat TUJUH hari. Dengan batas
      // H-3, empat hari pertamanya tidak berbunyi sama sekali: ada
      // tagihan, bisa dibayar, dan tidak ada satu pun tanda di layar.
      // Yang merchant lihat pertama kali adalah pita merah di hari
      // keempat.
      expect(_state(daysLeft: 7).perluDiingatkan, isTrue);
      expect(_state(daysLeft: 4).perluDiingatkan, isTrue);
      expect(_state(daysLeft: 3).perluDiingatkan, isTrue);
    });

    test('nadanya naik mendekati tenggat, tidak merah sejak hari pertama', () {
      // Jaraknya yang dijaga, bukan cuma munculnya.
      //
      // Semua merah sejak hari pertama mengajari orang mengabaikan
      // merah, dan yang berikutnya diabaikan adalah yang sungguhan:
      // tagihan yang besok mengunci restonya.
      expect(_state(daysLeft: 7).nadaTagihan, NadaTagihan.kabar);
      expect(_state(daysLeft: 4).nadaTagihan, NadaTagihan.kabar);
      expect(_state(daysLeft: 3).nadaTagihan, NadaTagihan.dekat);
      expect(_state(daysLeft: 0).nadaTagihan, NadaTagihan.dekat);
      expect(_state(daysLeft: -1).nadaTagihan, NadaTagihan.mendesak);
    });

    test('bukti bayar yang sedang diperiksa bukan peringatan', () {
      // Tidak ada lagi yang perlu merchant lakukan, jadi pitanya
      // mengabari, bukan mendesak -- bahkan kalau tenggatnya sudah
      // lewat.
      expect(
        _state(daysLeft: -5, status: InvoiceStatus.review).nadaTagihan,
        NadaTagihan.diperiksa,
      );
    });

    test('masih muncul pada hari jatuh tempo', () {
      expect(_state(daysLeft: 0).perluDiingatkan, isTrue);
    });

    test('tetap muncul sesudah lewat tempo', () {
      // Justru di sinilah pengingatnya paling dibutuhkan — berhenti
      // mengingatkan tepat saat keadaannya memburuk adalah kebalikan
      // dari yang dimaksud.
      final lewat = _state(daysLeft: -2);
      expect(lewat.perluDiingatkan, isTrue);
      expect(lewat.lewatTempo, isTrue);
    });

    test('tidak muncul kalau tagihannya sudah lunas', () {
      expect(_state(daysLeft: 1, status: InvoiceStatus.paid).perluDiingatkan,
          isFalse);
    });

    test('tidak muncul kalau dibebaskan', () {
      expect(_state(daysLeft: 1, status: InvoiceStatus.waived).perluDiingatkan,
          isFalse);
    });

    test('harga bulanan nol tidak lagi membungkam pengingatnya', () {
      // Dulu pengingat disaring `monthlyPrice > 0`. Dengan billing per
      // transaksi harga bulanannya NOL untuk semua merchant, jadi
      // saringan itu membungkam pengingat untuk semua orang — tagihan
      // jatuh tempo tanpa satu pun peringatan, lalu restonya terkunci.
      //
      // Yang menggantikannya: adanya tagihan terbuka itu sendiri.
      // Merchant yang tidak ditagih tidak pernah punya tagihan terbuka,
      // jadi dia tetap tidak diingatkan — diuji di 'tanpa tagihan
      // terbuka' di bawah.
      expect(_state(daysLeft: 0, price: 0).perluDiingatkan, isTrue);
    });

    test('langganan yang dimatikan tidak pernah diingatkan', () {
      expect(_state(daysLeft: 0, active: false).perluDiingatkan, isFalse);
    });

    test('tanpa tagihan terbuka, tidak ada yang diingatkan', () {
      expect(_state(daysLeft: 0, invoiceId: null).perluDiingatkan, isFalse);
    });

    test('keadaan tenang tidak mengingatkan apa pun', () {
      expect(BillingState.tenang.perluDiingatkan, isFalse);
      expect(BillingState.tenang.locked, isFalse);
    });
  });

  group('bentuk data', () {
    test('status yang tidak dikenal jatuh ke belum dibayar', () {
      final inv = BillingInvoice.fromMap({
        'id': 'INV-1',
        'resto_id': 'r1',
        'period_start': '2026-08-01',
        'period_end': '2026-08-31',
        'due_date': '2026-09-01',
        'amount': 150000,
        'status': 'entah-apa',
      });
      expect(inv.status, InvoiceStatus.unpaid);
      expect(inv.open, isTrue);
    });

    test('tiap status punya labelnya sendiri', () {
      final semua = InvoiceStatus.values.map((s) => kInvoiceStatusLabels[s]);
      expect(semua.toSet().length, InvoiceStatus.values.length);
    });

    test('hanya belum dibayar dan menunggu verifikasi yang terhitung terbuka',
        () {
      BillingInvoice inv(InvoiceStatus s) => BillingInvoice(
            id: 'x',
            restoId: 'r1',
            periodStart: DateTime(2026, 8, 1),
            periodEnd: DateTime(2026, 8, 31),
            dueDate: DateTime(2026, 9, 1),
            amount: 1,
            status: s,
          );
      expect(
        [
          for (final s in InvoiceStatus.values)
            if (inv(s).open) s
        ],
        [InvoiceStatus.unpaid, InvoiceStatus.review],
      );
    });

    test('setelan bawaan merchant baru adalah gratis', () {
      const s = RestoBilling(restoId: 'r1');
      expect(s.gratis, isTrue);
      expect(s.billingDay, 1);
      expect(s.graceDays, 1);
    });
  });

  group('aturan penguncian di SQL', () {
    // Penguncian yang sebenarnya hidup di database, bukan di Dart —
    // layar yang terkunci hanyalah layar. Yang diperiksa di sini adalah
    // berkas SQL-nya sendiri.
    final sql = File('supabase/billing.sql').readAsStringSync();

    test('penguncian dipasang sebagai kebijakan RESTRICTIVE', () {
      // Kebijakan permissive digabung dengan OR — menambah satu lagi
      // justru MELONGGARKAN aksesnya, dan kunci yang dipasang begitu
      // tidak mengunci apa pun.
      expect(sql, contains('as restrictive for insert'));
      expect(sql, contains('as restrictive for update'));
    });

    test('pesanan dan katalog sama-sama dikunci', () {
      expect(sql, contains('"orders: billing lock"'));
      expect(sql, contains('"products: billing lock"'));
    });

    test('Super Admin tidak pernah terkunci', () {
      expect(sql, contains('when is_super_admin() then false'));
    });

    test('yang sudah mengunggah bukti tidak dikunci', () {
      // Mengunci orang yang sudah membayar adalah kesalahan yang paling
      // mahal di seluruh fitur ini.
      expect(sql, contains("t.status = 'unpaid'"));
    });

    test('merchant gratis tidak pernah dikunci', () {
      expect(sql, contains('s.monthly_price > 0'));
    });

    test('penguncian menghormati tenggang', () {
      expect(sql, contains('current_date > t.due_date + s.grace_days'));
    });

    test('tanggal tagih dibatasi 1-28', () {
      // "Tanggal 31" tidak ada di Februari, dan menggesernya diam-diam
      // membuat tagihan datang di hari yang tidak dijanjikan.
      expect(sql, contains('billing_day between 1 and 28'));
    });

    test('satu tagihan per merchant per periode', () {
      expect(sql, contains('unique (resto_id, period_start)'));
    });

    test('merchant tidak bisa menyatakan dirinya lunas', () {
      // submit_billing_payment hanya boleh menaikkan ke 'review'.
      final fungsi = sql.substring(
          sql.indexOf('function submit_billing_payment'),
          sql.indexOf('function review_billing_payment'));
      expect(fungsi, contains("status = 'review'"));
      expect(fungsi, isNot(contains("status = 'paid'")));
    });

    test('hanya Super Admin yang memutuskan lunas', () {
      final fungsi =
          sql.substring(sql.indexOf('function review_billing_payment'));
      expect(fungsi, contains('if not is_super_admin() then'));
    });

    test('merchant baru langsung punya barisnya, dan gratis', () {
      expect(sql, contains('after insert on restaurants'));
      expect(sql, contains('values (new.id, 0, 1)'));
    });
  });

  group('Virtual Account', () {
    final sql = File('supabase/billing_va.sql').readAsStringSync();
    final fn = File('supabase/functions/create-billing-va/index.ts')
        .readAsStringSync();
    final hook = File('supabase/functions/midtrans-billing-webhook/index.ts')
        .readAsStringSync();
    final pindah = File('supabase/tagihan_midtrans.sql').readAsStringSync();

    test('VA langganan TIDAK memakai sub-akun merchant', () {
      // Ini kesalahan yang paling mahal dan paling sunyi di seluruh
      // fitur: dengan for-user-id terpasang, resto membayar tagihan
      // langganan ke rekeningnya sendiri. Tagihannya tetap lunas,
      // uangnya tidak pernah sampai, dan tidak ada galat apa pun.
      expect(fn, isNot(contains('"for-user-id"')));
      expect(fn, isNot(contains('for_user_id')));
      // Alasannya ditulis di berkasnya, supaya yang menambahkannya
      // suatu hari membaca akibatnya lebih dulu.
      expect(fn, contains('QRIS pelanggan TETAP di Xendit'));
    });

    test('nominalnya dibaca dari database, bukan dari aplikasi', () {
      expect(fn, contains('gross_amount: Math.round(inv.amount)'));
      expect(fn, isNot(contains('body.amount')));
    });

    test('order_id unik tiap permintaan, tapi nomor tagihannya utuh', () {
      // Satu tagihan bisa minta VA lebih dari sekali — bank diganti,
      // atau yang lama kedaluwarsa. Midtrans menolak order_id yang
      // terpakai, dan yang terbaca resto adalah tombol yang rusak.
      expect(fn, contains(r'`${inv.id}.${percobaan}`'));
      // Pemisahnya titik, bukan setrip: nomor tagihannya sendiri
      // memakai setrip (INV-A1B2C3D4E5).
      expect(fn, isNot(contains(r'`${inv.id}-${percobaan}`')));
      expect(hook, contains("orderId.indexOf(\".\")"));
    });

    test('status pending tidak melunasi apa pun', () {
      // `pending` justru status NORMAL sesaat setelah VA dibuat: ia
      // berarti "menunggu dibayar". Melunasinya di situ membuka kunci
      // resto yang belum mentransfer sepeser pun.
      expect(hook, contains('status === "settlement" || status === "capture"'));
      expect(hook, contains('fraud !== "deny"'));
    });

    test('VA yang masih hidup dipakai ulang', () {
      expect(fn, contains('reused: true'));
    });

    test('webhook memeriksa tanda tangan sebelum memakai isinya', () {
      // Midtrans tidak memberi token rahasia untuk disamakan. Yang
      // dikirimnya SHA-512 dari order_id + status_code + gross_amount +
      // Server Key — jadi nominalnya ikut ditandatangani dan tidak
      // perlu dipercaya mentah-mentah.
      //
      // Dijaga sebagai URUTAN, bukan sebagai potongan teks sampai kata
      // tertentu. Versi sebelumnya memotong berkas sampai kemunculan
      // 'transaction_status' pertama -- lalu sebuah parameter pencatat
      // bernama sama muncul lebih awal, potongannya berhenti sebelum
      // pemeriksaan tanda tangannya, dan penjaganya gagal tanpa ada
      // yang melemah.
      expect(hook, contains('signature_key'));
      expect(hook, contains('sha512('));
      expect(hook, contains('401'));

      final periksa = hook.indexOf('samaPanjangTetap(tandaTangan');
      final simpulkan = hook.indexOf('const lunas =');
      final lunasi = hook.indexOf('settle_billing_va');

      expect(periksa, greaterThan(-1));
      expect(periksa, lessThan(simpulkan),
          reason: 'tanda tangan harus diperiksa sebelum isinya disimpulkan');
      expect(periksa, lessThan(lunasi),
          reason: 'tanda tangan harus diperiksa sebelum tagihan dilunasi');
    });

    test('tiap kiriman dicatat sebelum tanda tangannya diperiksa', () {
      // Webhook yang tidak mendarat punya dua sebab yang penanganannya
      // berlawanan: Midtrans tidak memanggil, atau Midtrans memanggil
      // dan kami menolaknya. Keduanya terlihat sama dari sisi tagihan --
      // statusnya tidak berubah -- dan menebaknya berarti memperbaiki
      // yang bukan sebabnya.
      //
      // Dicatat sesudah pemeriksaan, kiriman yang ditolak tidak
      // meninggalkan jejak sama sekali, dan alat ini jadi tidak bisa
      // membedakan kedua sebab itu -- satu-satunya gunanya.
      final catat = hook.indexOf('async function catat(');
      final periksa = hook.indexOf('samaPanjangTetap(tandaTangan');
      expect(catat, greaterThan(-1));
      expect(catat, lessThan(periksa));
      expect(hook, contains('midtrans_webhook_log'));

      // Penolakannya dicatat, dan sebabnya dibedakan.
      expect(hook, contains('ditolak - tanda tangan tidak cocok'));
      expect(hook, contains('ditolak - tanpa tanda tangan'));
    });

    test('pencatatan tidak boleh menjatuhkan webhook-nya', () {
      // Pencatatan yang melempar akan membuat pembayaran gagal
      // dilunasi gara-gara catatannya sendiri -- persis kerusakan yang
      // alat ini ada untuk menemukannya.
      final badan = hook.substring(
        hook.indexOf('async function catat('),
        hook.indexOf('async function jawab('),
      );
      expect(badan, contains('try {'));
      expect(badan, contains('catch'));
    });

    test('tanda tangannya tidak ikut dicatat', () {
      // signature_key adalah SHA-512 dari order_id, status_code,
      // gross_amount, dan Server Key kami. Ketiganya yang pertama ada
      // di baris catatan yang sama -- menyimpan hash-nya bersama mereka
      // memberi siapa pun yang bisa membaca tabel itu bahan untuk
      // menyerang Server Key secara offline.
      final sql = File('supabase/webhook_log.sql').readAsStringSync();
      final kode = sql
          .split('\n')
          .where((b) => !b.trimLeft().startsWith('--'))
          .join('\n');
      expect(kode, isNot(contains('signature')));

      final insert = hook.substring(hook.indexOf('midtrans_webhook_log'));
      expect(insert.substring(0, 400), isNot(contains('signature_key')));
    });

    test('tanda tangannya dibandingkan tanpa berhenti lebih awal', () {
      // Perbandingan biasa berhenti di huruf pertama yang berbeda, dan
      // lamanya membocorkan berapa huruf depan yang sudah benar.
      expect(hook, contains('samaPanjangTetap'));
      expect(hook, isNot(contains('tandaTangan === seharusnya')));
    });

    test('kurang bayar tidak melunasi', () {
      expect(sql, contains('if p_amount < v_inv.amount then'));
      expect(sql, contains("return 'underpaid'"));
    });

    test('callback berulang tidak menimpa catatan pelunasan', () {
      expect(sql, contains("if v_inv.status in ('paid', 'waived') then"));
      expect(sql, contains("return 'already_paid'"));
    });

    test('tiap sebab kegagalan punya jawabannya sendiri', () {
      // Ketiganya sama-sama berarti "tidak dilunasi", tapi menunjuk ke
      // arah yang berbeda saat ditelusuri. Menyatukannya di bawah satu
      // pesan membuat penelusuran uang berangkat ke arah yang salah —
      // dan ini catatan yang dibaca justru saat ada uang yang tidak
      // jelas rimbanya.
      for (final kode in ['paid', 'already_paid', 'not_found', 'underpaid']) {
        expect(sql, contains("return '$kode'"), reason: 'SQL: $kode');
        expect(hook, contains('$kode:'), reason: 'webhook: $kode');
      }
    });

    test('tagihan tidak ditemukan tidak dilaporkan sebagai kurang bayar', () {
      expect(hook, contains('tagihannya tidak dikenali'));
    });

    test('jalur pelunasan dibedakan mesin dan manusia', () {
      expect(sql, contains("when p_accept then 'manual'"));
    });

    test('midtrans_va diizinkan sebelum satu rupiah pun masuk', () {
      // Tanpa ini pelunasan Midtrans pertama ditolak CHECK-nya, webhook
      // menjawab 500, Midtrans mengulanginya terus, dan tagihan yang
      // uangnya SUDAH diterima tetap tercatat belum lunas.
      expect(
          pindah,
          contains(
              "paid_via in ('midtrans_va', 'xendit_va', 'manual', 'waived')"));
      // Yang lama tidak dibuang: baris yang sudah lunas lewat Xendit
      // masih memakainya.
      expect(pindah, contains("'xendit_va'"));
    });

    test('kolomnya tidak lagi menyebut satu penyedia', () {
      expect(pindah,
          contains('rename column xendit_payment_id to gateway_payment_id'));
      expect(pindah, contains('p_via text default'));
    });

    test('daftar bank di Dart sama dengan di database', () {
      // Kode bank yang tidak dikenal ditolak penyedianya, dan yang
      // melihat penolakannya adalah resto yang sedang mencoba membayar.
      for (final b in kBankVA) {
        expect(sql, contains("'$b'"), reason: 'bank $b tidak ada di SQL');
        expect(fn, contains('"$b"'),
            reason: 'bank $b tidak ada di fungsi edge');
      }
    });

    test('penolakan yang terbungkus 200 tetap terbaca sebagai penolakan', () {
      // Midtrans menaruh kegagalannya di status_code DI DALAM badan
      // jawaban, bukan hanya di status HTTP-nya. Memeriksa res.ok saja
      // meloloskan penolakan yang datang dengan 200, dan tagihan tanpa
      // nomor VA tersimpan seolah berhasil.
      expect(fn, contains('hasil?.status_code'));
      expect(fn, contains('!res.ok || !(kode === "200" || kode === "201")'));
    });

    test('nomor VA dicari di tempat yang benar menurut banknya', () {
      // Midtrans menaruhnya di tiga tempat berbeda. Yang salah tempat
      // terbaca sebagai "tidak ada nomor", bukan sebagai galat — dan
      // resto melihat tombol yang gagal tanpa sebab.
      expect(fn, contains('permata_va_number'));
      expect(fn, contains('hasil.bill_key'));
      expect(fn, contains('hasil.va_numbers'));
      // Mandiri bukan VA melainkan Bill Payment: kode perusahaannya
      // harus ikut, kalau tidak transfernya pasti gagal.
      expect(fn, contains('biller_code'));
    });

    test('galat penyedia disaring jadi satu kalimat', () {
      // Jawaban selain 2xx dilempar sebagai FunctionException, jadi
      // pemeriksaan data['error'] tidak pernah sampai — dan yang tampil
      // di layar adalah seluruh bungkusnya.
      final repo = File('lib/db/billing_repository.dart').readAsStringSync();
      expect(repo, contains('on FunctionException catch'));
      expect(repo, contains('_pesanGalat'));
    });

    test('nomor sandbox selalu ketahuan, termasuk sesudah layar dimuat ulang',
        () {
      // `test_mode` di jawaban hanya hidup selama satu panggilan. Tanpa
      // penanda yang ikut TERSIMPAN, layar yang dibuka kembali
      // menampilkan nomor sandbox tanpa peringatan apa pun — dan
      // bentuknya sama persis dengan nomor sungguhan: bisa disalin,
      // bisa diketik di aplikasi bank, ditolak tanpa penjelasan.
      expect(fn, contains('testMode ? "SB:" : ""'));
      final model = File('lib/models/billing.dart').readAsStringSync();
      expect(model, contains("vaId?.startsWith('SB:')"));
      final layar = File('lib/screens/billing_screen.dart').readAsStringSync();
      expect(layar, contains('_modeUji || t.vaSandbox'));
      expect(layar, contains('MODE UJI'));
    });

    test('nomor percobaan tetap terbaca di balik penanda sandbox', () {
      // Penandanya menempel di depan va_id yang sama, dan va_id itulah
      // yang dipakai menghitung percobaan berikutnya. Lupa membuangnya
      // membuat order_id kedua tetap bentrok.
      expect(fn, contains(r'replace(/^SB:/, "")'));
    });

    test('tombol Virtual Account sudah menyala', () {
      final layar = File('lib/screens/billing_screen.dart').readAsStringSync();
      expect(layar, contains('bool get _vaSiap => true;'));
    });

    test('simulasi hanya hidup di mode uji', () {
      // Tidak ada penanda yang bisa tertinggal menyala di rilis:
      // mengganti kuncinya ke produksi sudah cukup mematikannya.
      expect(fn, contains('Simulasi hanya tersedia di mode uji'));
      expect(fn, contains('secret.startsWith("SB-Mid-server-")'));
    });

    test('simulasi tidak melunasi atas kata halaman simulatornya', () {
      // Aturan lamanya "simulasi tidak melunasi apa pun" dan sekarang ia
      // melunasi — tapi yang dijaga aturan itu tetap dijaga, dan ini
      // tesnya.
      //
      // Yang tidak boleh ada: satu jalan di kode kami yang bisa
      // menyatakan tagihan lunas tanpa uang. Simulasi sekarang menekan
      // sendiri formulir simulator Midtrans, lalu BERTANYA kepada
      // Midtrans apakah uangnya masuk. Yang melunasi jawaban Midtrans,
      // bukan halaman yang barusan kita tekan — halaman itu bisa
      // menjawab "successful" untuk apa pun.
      final blok = _tanpaKomentar(fn.substring(
        fn.indexOf('async function simulasiBayar'),
        fn.indexOf('const SIMULATOR ='),
      ));
      expect(blok, isNot(contains('settle_billing_va')));
      expect(blok, isNot(contains("status: 'paid'")));

      // Pelunasannya didelegasikan, dan hanya ke satu tempat.
      expect(blok, contains('periksaStatus(invoiceId, secret)'));

      // Alamat simulatornya tetap dikembalikan kalau penekanannya
      // gagal: halaman itu bukan antarmuka yang dijanjikan Midtrans,
      // jadi ia bisa berubah, dan yang tersisa harus jalan tangan.
      expect(blok, contains('simulator_url'));
    });

    test('simulasi hanya ada di mode uji', () {
      final blok = fn.substring(fn.indexOf('async function simulasiBayar'));
      expect(blok, contains('SB-Mid-server-'));
    });

    test('periksa status melunasi dengan syarat yang sama dengan webhook', () {
      // Dua jalan menuju lunas berarti dua daftar syarat, dan yang
      // berpisah diam-diam adalah yang lebih longgar. 'pending' di
      // Midtrans berarti MENUNGGU dibayar: memperlakukannya sebagai
      // lunas membuat setiap VA yang baru dibuat langsung dianggap
      // terbayar.
      final blok = fn.substring(
        fn.indexOf('async function periksaStatus'),
        fn.indexOf('async function simulasiBayar'),
      );
      expect(
        blok,
        contains('status === "settlement" || status === "capture"'),
      );
      expect(blok, contains('fraud !== "deny"'));
      expect(blok, contains('fraud !== "challenge"'));
      expect(blok, isNot(contains('"pending"' ' ===')));

      final hook = File('supabase/functions/midtrans-billing-webhook/index.ts')
          .readAsStringSync();
      expect(
        hook,
        contains('status === "settlement" || status === "capture"'),
      );
    });

    test('tombol periksa ada di layar, bukan cuma di fungsinya', () {
      // Jalan pemulihan yang hanya bisa dipanggil lewat curl bukan jalan
      // pemulihan: yang membutuhkannya merchant, dan merchant tidak
      // punya curl.
      final layar = File('lib/screens/billing_screen.dart').readAsStringSync();
      expect(layar, contains('onCekStatus'));
      expect(layar, contains('Sudah bayar? Periksa sekarang'));

      final repo = File('lib/db/billing_repository.dart').readAsStringSync();
      expect(repo, contains("'check': true"));
    });

    test('tombol periksa tidak dipagari mode uji', () {
      // Bukan perkakas uji. Yang paling membutuhkannya merchant
      // sungguhan yang webhook-nya hilang.
      final layar = File('lib/screens/billing_screen.dart').readAsStringSync();
      final potong = layar.substring(layar.indexOf('onCekStatus:'));
      final baris = potong.substring(0, potong.indexOf(','));
      expect(baris, isNot(contains('_modeUji')));
      expect(baris, isNot(contains('vaSandbox')));
    });

    test('tagihan tanpa apa pun untuk ditanyakan tidak diberi tombol', () {
      // Tidak ada yang bisa ditanyakan kepada Midtrans, dan tombol yang
      // pasti menjawab "belum ada Virtual Account" lebih buruk daripada
      // tombol yang tidak ada.
      //
      // Syaratnya dulu `t.vaNumber == null`, dan itu salah sejak ada
      // jalur Payment Link: di sana nomor VA tidak pernah ada, yang
      // kita simpan tautannya. Tagihan berjalur tautan jadi kehilangan
      // tombolnya SEKALIGUS pemeriksaan otomatisnya -- pembayaran yang
      // sudah settlement tidak punya cara masuk selain webhook. Lihat
      // periksa_status_jalur_tautan_test.dart.
      final layar = File('lib/screens/billing_screen.dart').readAsStringSync();
      expect(layar, contains('onCekStatus: !t.bisaDiperiksa'));
    });

    test('pemeriksaan otomatis tidak berisik dan tidak berulang', () {
      final layar = File('lib/screens/billing_screen.dart').readAsStringSync();
      // Diam saat otomatis: "Midtrans belum menerima pembayarannya"
      // benar untuk hampir setiap tagihan yang baru dibuka.
      expect(layar, contains('diam: true'));
      // Sekali per tagihan per sesi layar, bukan tiap tarik-muat-ulang.
      expect(layar, contains('_sudahDicek.add(t.id)'));
    });

    test('periksa status aman di produksi, tidak dipagari mode uji', () {
      // Webhook yang hilang justru paling mahal di produksi: uang masuk,
      // tagihannya abadi belum dibayar, restonya terkunci. Memagari
      // pemeriksaan ini di mode uji berarti satu-satunya jalan
      // pemulihannya tidak tersedia di tempat ia dibutuhkan.
      //
      // Yang dicari pagarnya, bukan kata 'SB-Mid-server-': kata itu
      // memang ada di sini, dipakai memilih alamat sandbox atau
      // produksi.
      final blok = fn.substring(
        fn.indexOf('async function periksaStatus'),
        fn.indexOf('async function simulasiBayar'),
      );
      //
      // Komentarnya dibuang: doc comment milik simulasiBayar berdiri
      // SEBELUM deklarasinya, jadi ia ikut terpotong ke dalam blok ini
      // -- dan di situ tertulis kalimat yang menerangkan kapan 403
      // dipakai. Penjaga yang tersandung kalimat penjelas mengundang
      // satu jalan keluar yang salah: menghapus kalimatnya.
      final kode = blok
          .split('\n')
          .where((b) => !b.trimLeft().startsWith('//'))
          .join('\n');
      expect(kode, isNot(contains('hanya tersedia di mode uji')));
      expect(kode, isNot(contains('403')));
    });

    test('mode uji dijawab server, bukan ditebak aplikasi', () {
      final layar = File('lib/screens/billing_screen.dart').readAsStringSync();
      expect(fn, contains('test_mode: testMode'));
      expect(layar, contains("hasil['test_mode'] == true"));
    });

    test('VA berlaku sampai sesudah jatuh tempo', () {
      // VA yang mati tepat di tanggal jatuh tempo menutup pintu justru
      // pada hari orang paling mungkin membayarnya.
      expect(fn, contains('kedaluwarsa.getDate() + 7'));
    });

    test('VA kedaluwarsa tidak lagi dianggap hidup', () {
      final inv = BillingInvoice(
        id: 'INV-1',
        restoId: 'r1',
        periodStart: DateTime(2026, 8, 1),
        periodEnd: DateTime(2026, 8, 31),
        dueDate: DateTime(2026, 9, 1),
        amount: 150000,
        vaNumber: '8808123456',
        vaBank: 'BCA',
        vaExpiresAt: DateTime(2020, 1, 1),
      );
      expect(inv.vaHidup, isFalse);
    });

    test('VA yang belum kedaluwarsa dianggap hidup', () {
      final inv = BillingInvoice(
        id: 'INV-1',
        restoId: 'r1',
        periodStart: DateTime(2026, 8, 1),
        periodEnd: DateTime(2026, 8, 31),
        dueDate: DateTime(2026, 9, 1),
        amount: 150000,
        vaNumber: '8808123456',
        vaBank: 'BCA',
        vaExpiresAt: DateTime.now().add(const Duration(days: 3)),
      );
      expect(inv.vaHidup, isTrue);
    });
  });
}
