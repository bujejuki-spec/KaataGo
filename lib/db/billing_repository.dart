import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/billing.dart';

/// Kolom tagihan TANPA `proof_base64`.
///
/// Rata-rata 83 kB per baris, dan daftarnya mengambil sampai 500 baris
/// sekaligus — sampai 25 MB sekali buka, untuk layar yang sebagian
/// besar isinya nama resto dan nominal. Yang dibawa cuma `has_proof`,
/// satu boolean yang cukup untuk memutuskan apakah kotak buktinya
/// digambar. Isinya diambil [BuktiTagihanRepository] belakangan.
const _kolomTagihan = 'id, resto_id, period_start, period_end, due_date, '
    'amount, gross_amount, status, paid_note, paid_via, submitted_at, '
    'confirmed_at, confirmed_by, reject_reason, discount_id, '
    'discount_name, discount_amount, va_id, va_bank, va_number, '
    // payment_url WAJIB ikut: tanpanya BillingInvoice.paymentUrl selalu
    // null, tautanHidup selalu false, dan kartu "Halaman Pembayaran"
    // tidak pernah muncul -- tautannya terbit di basis data, tersimpan
    // dengan benar, dan tidak ada satu pun cara bagi pemilik merchant
    // untuk melihatnya. Pelanggan tidak punya apa pun untuk dibayar.
    //
    // Daftar kolom di sini ditulis satu per satu, bukan `*`, supaya
    // proof_base64 (rata-rata 83 kB per baris) tidak ikut terbawa.
    // Harganya: tiap kolom BARU harus didaftarkan di sini juga, dan
    // yang lupa didaftarkan gagal tanpa bersuara sedikit pun.
    'va_expires_at, has_proof, payment_url';

/// Sama, ditambah nama restonya — dipakai layar lintas resto.
const _kolomTagihanDenganResto = '$_kolomTagihan, restaurants(name)';

class BillingRepository {
  final _client = Supabase.instance.client;

  /// Keadaan langganan sebuah resto.
  ///
  /// Dibaca dari fungsi server, bukan disusun dari tabelnya di sini.
  /// Aturan "terkunci" dipakai juga oleh kebijakan RLS; kalau aplikasi
  /// menghitungnya sendiri, dua perhitungan itu akan berpisah suatu
  /// hari — dan yang terlihat adalah layar yang mengaku aman sementara
  /// database menolak menyimpan apa pun.
  Future<BillingState> stateOf(String restoId) async {
    final rows = await _client.rpc(
      'resto_billing_state',
      params: {'p_resto_id': restoId},
    );
    final list = (rows as List?) ?? const [];
    if (list.isEmpty) return BillingState.tenang;
    return BillingState.fromMap(Map<String, dynamic>.from(list.first as Map));
  }

  /// Berapa tagihan terbuka yang menunggu dibayar: 0 atau 1.
  ///
  /// Selalu 0 atau 1 karena fungsi servernya hanya mengembalikan tagihan
  /// terbuka yang PALING TUA. Nilainya tetap int, bukan bool, supaya
  /// cocok dengan [BadgedHubTile] yang menggambar bulatan berangka —
  /// dan supaya kalau suatu saat servernya menghitung semuanya, yang
  /// berubah cuma di sini.
  ///
  /// Kegagalan tidak ditelan di sini; penelannya ada di kartunya, yang
  /// memang lebih baik diam daripada menyambut orang dengan galat.
  Future<int> tagihanTerbukaCount(String restoId) async {
    final state = await stateOf(restoId);
    return state.adaTagihanTerbuka ? 1 : 0;
  }

  /// Rincian sebuah tagihan: berapa transaksi, dibebani berapa.
  ///
  /// Dihitung server dari pesanannya sendiri, bukan dari tarif yang
  /// berlaku sekarang. `billing_invoices` tidak menyimpan potret
  /// tarifnya, jadi menghitungnya dari setelan hari ini akan salah untuk
  /// setiap periode yang tarifnya sudah berubah -- dan yang terlihat
  /// merchant adalah tagihan yang membantah dirinya sendiri.
  ///
  /// Gagal berarti kosong, bukan melempar: rincian yang tidak bisa
  /// dimuat tidak boleh menjatuhkan layar tagihan. Yang hilang cuma
  /// rinciannya, dan totalnya tetap terbaca.
  Future<RincianTagihan> rincianOf(String invoiceId) async {
    try {
      final rows = await _client
          .rpc('rincian_tagihan', params: {'p_invoice_id': invoiceId});
      final list = (rows as List?) ?? const [];
      return RincianTagihan(list
          .map((r) => BarisRincian.fromMap(Map<String, dynamic>.from(r as Map)))
          .toList());
    } catch (_) {
      return RincianTagihan.kosong;
    }
  }

  Future<RestoBilling?> settingsOf(String restoId) async {
    final rows = await _client
        .from('resto_billing')
        .select()
        .eq('resto_id', restoId)
        .limit(1);
    if (rows.isEmpty) return null;
    return RestoBilling.fromMap(rows.first);
  }

  /// Setelan seluruh resto, untuk layar Super Admin.
  Future<Map<String, RestoBilling>> allSettings() async {
    final rows = await _client.from('resto_billing').select();
    return {
      for (final r in rows) r['resto_id'] as String: RestoBilling.fromMap(r),
    };
  }

  Future<void> saveSettings(RestoBilling billing) async {
    await _client.from('resto_billing').upsert({
      ...billing.toMap(),
      'updated_at': DateTime.now().toIso8601String(),
    });
  }

  Future<List<BillingInvoice>> invoicesOf(String restoId) async {
    final rows = await _client
        .from('billing_invoices')
        .select(_kolomTagihan)
        .eq('resto_id', restoId)
        .order('due_date', ascending: false);
    return rows.map((r) => BillingInvoice.fromMap(r)).toList();
  }

  /// Tagihan lintas resto — hanya Super Admin yang bisa membacanya.
  Future<List<BillingInvoice>> allInvoices({bool onlyOpen = false}) async {
    var q = _client.from('billing_invoices').select(_kolomTagihanDenganResto);
    if (onlyOpen) {
      q = q.inFilter('status', ['unpaid', 'review']);
    }
    final rows = await q.order('due_date', ascending: false).limit(300);
    return rows.map((r) => BillingInvoice.fromMap(r)).toList();
  }

  /// Resto mengunggah bukti bayar.
  ///
  /// Lewat RPC, bukan UPDATE langsung: kalau langsung, tidak ada yang
  /// mencegah restonya menulis status 'paid' untuk dirinya sendiri.
  Future<void> submitPayment(
    String invoiceId, {
    String? proofBase64,
    String? note,
  }) async {
    await _client.rpc('submit_billing_payment', params: {
      'p_invoice_id': invoiceId,
      'p_proof_base64': proofBase64,
      'p_note': note,
    });
  }

  /// KaataGo menerima atau menolak bukti bayar.
  Future<void> review(String invoiceId,
      {required bool accept, String? reason}) async {
    await _client.rpc('review_billing_payment', params: {
      'p_invoice_id': invoiceId,
      'p_accept': accept,
      'p_reason': reason,
    });
  }

  /// Meminta nomor Virtual Account untuk sebuah tagihan.
  ///
  /// Nominalnya tidak dikirim dari sini — fungsi edge membacanya sendiri
  /// dari tabel tagihan. Nominal yang datang dari aplikasi bisa diubah
  /// siapa pun yang ingin melunasi tagihan sejuta rupiah dengan seribu.
  Future<Map<String, dynamic>> requestVa(String invoiceId,
      {String bank = 'BCA'}) async {
    try {
      final res = await _client.functions.invoke('create-billing-va', body: {
        'invoice_id': invoiceId,
        'bank': bank,
      });
      final data = Map<String, dynamic>.from(res.data as Map);
      if (data['error'] != null) throw Exception(data['error']);
      return data;
    } on FunctionException catch (e) {
      // Jawaban selain 2xx dilempar sebagai FunctionException, jadi
      // pemeriksaan data['error'] di atas tidak pernah sampai. Tanpa ini
      // yang tampil di layar adalah seluruh bungkusnya — status, detail
      // bersarang, reasonPhrase — dan orang resto yang membacanya tidak
      // punya cara menemukan kalimat yang sebenarnya menjelaskan apa
      // yang salah.
      throw Exception(
          _pesanGalat(e.details) ?? 'Penyedia pembayaran menolak permintaan');
    }
  }

  /// Kalimat penjelas dari dalam jawaban penyedia pembayaran, sedalam
  /// apa pun ia dibungkus.
  static String? _pesanGalat(Object? details) {
    if (details is Map) {
      // 'pesan' ikut, dan bukan tambahan sepele.
      //
      // Fungsi-fungsi kami menulis kalimat untuk MANUSIA di 'pesan',
      // dan 'error' untuk kegagalan teknis. Tanpa 'pesan' di daftar
      // ini, kalimat yang sudah ditulis dengan hati-hati di server
      // hilang di jalan dan yang sampai ke layar cuma teks cadangan.
      for (final kunci in ['error', 'pesan', 'message', 'detail']) {
        final nilai = details[kunci];
        if (nilai is String && nilai.isNotEmpty) return nilai;
        if (nilai is Map) {
          final dalam = _pesanGalat(nilai);
          if (dalam != null) return dalam;
        }
      }
    }
    if (details is String && details.isNotEmpty) return details;
    return null;
  }

  // ── Diskon langganan ───────────────────────────────────────────────

  Future<List<BillingDiscount>> discounts() async {
    final rows = await _client
        .from('billing_discounts')
        .select()
        .order('created_at', ascending: false);
    return rows.map((r) => BillingDiscount.fromMap(r)).toList();
  }

  Future<void> saveDiscount(BillingDiscount d) async {
    await _client.from('billing_discounts').upsert(d.toMap());
  }

  Future<void> deleteDiscount(String id) async {
    await _client.from('billing_discounts').delete().eq('id', id);
  }

  /// Tagihan yang sudah lunas — riwayat pendapatan langganan.
  Future<List<BillingInvoice>> paidInvoices() async {
    final rows = await _client
        .from('billing_invoices')
        .select(_kolomTagihanDenganResto)
        .inFilter('status', ['paid', 'waived'])
        .order('confirmed_at', ascending: false)
        .limit(500);
    return rows.map((r) => BillingInvoice.fromMap(r)).toList();
  }

  /// Menanyakan kepada Midtrans apakah pembayarannya sudah masuk, dan
  /// melunasi tagihannya kalau sudah.
  ///
  /// ── Kenapa ini ada, padahal sudah ada webhook ──────────────────
  ///
  /// Webhook adalah satu kiriman HTTP, dan satu kiriman bisa hilang.
  /// Kalau ia satu-satunya jalan, uang yang sudah masuk meninggalkan
  /// tagihan abadi "belum dibayar" — lalu restonya terkunci oleh
  /// pembayaran yang sudah diterima.
  ///
  /// Itu bukan kekhawatiran teoretis: pernah terjadi di merchant uji,
  /// dengan sebab lain (trigger jurnal menolak id resto), dan yang
  /// menemukannya cuma pemeriksaan seperti ini.
  ///
  /// Tidak melonggarkan apa pun. Yang menyatakan lunas tetap jawaban
  /// Midtrans, dengan syarat yang sama persis dengan webhook-nya.
  Future<Map<String, dynamic>> checkVaPayment(String invoiceId) async {
    return _panggilVa({'invoice_id': invoiceId, 'check': true},
        gagal: 'Pemeriksaan ditolak');
  }

  /// Menekan sendiri formulir simulator Midtrans, lalu memeriksa
  /// hasilnya lewat [checkVaPayment].
  ///
  /// Yang melunasi BUKAN jawaban halaman simulatornya — halaman itu
  /// bisa menjawab "successful" untuk apa pun. Yang melunasi jawaban
  /// Midtrans sendiri.
  ///
  /// Hanya hidup dengan kunci sandbox; kunci produksi ditolak di sisi
  /// server, jadi tidak ada penanda yang bisa tertinggal menyala di
  /// rilis.
  Future<Map<String, dynamic>> simulateVaPayment(String invoiceId) async {
    return _panggilVa({'invoice_id': invoiceId, 'simulate': true},
        gagal: 'Simulasi ditolak');
  }

  /// Satu jalan ke fungsi VA, dipakai bertiga.
  ///
  /// Disatukan karena penanganan galatnya yang penting dan mudah lupa:
  /// Supabase membungkus jawaban non-2xx jadi FunctionException dan
  /// menyimpan pesan kita di `details`. Tanpa membukanya, yang sampai ke
  /// layar cuma "FunctionsHttpError" — dan pesan yang sudah ditulis
  /// server dengan hati-hati hilang di jalan.
  Future<Map<String, dynamic>> _panggilVa(
    Map<String, dynamic> body, {
    required String gagal,
  }) async {
    try {
      final res =
          await _client.functions.invoke('create-billing-va', body: body);
      final data = Map<String, dynamic>.from(res.data as Map);
      if (data['error'] != null) throw Exception(data['error']);
      return data;
    } on FunctionException catch (e) {
      throw Exception(_pesanGalat(e.details) ?? gagal);
    }
  }

  /// Menghitung ulang satu tagihan mengikuti diskon yang berlaku
  /// sekarang.
  ///
  /// Menunggu penjadwal harian berarti resto melihat tagihan penuh
  /// sampai besok, dan yang menjelaskan selisihnya adalah orang yang
  /// menerima telepon.
  Future<int> refreshInvoice(String invoiceId) async {
    final n = await _client.rpc('refresh_billing_invoice', params: {
      'p_invoice_id': invoiceId,
    });
    return (n as num?)?.toInt() ?? 0;
  }

  /// Menerbitkan tagihan sekarang juga, tanpa menunggu penjadwal.
  Future<int> generateNow() async {
    final n = await _client.rpc('generate_billing_invoices');
    return (n as num?)?.toInt() ?? 0;
  }
}
