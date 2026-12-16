import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Pending Payment harus muncul tanpa perlu pindah menu dulu.
///
/// ── Dua sebab, keduanya di layar ini ─────────────────────────────────
///
/// 1. `stream:` memanggil watchPendingCashPayments() langsung di dalam
///    build, jadi SETIAP setState membongkar langganannya lalu memasang
///    yang baru. Kanal yang terus dibongkar-pasang tidak pernah sempat
///    menerima apa pun.
///
/// 2. Realtime Supabase sudah beberapa kali terbukti tidak sampai di
///    aplikasi ini — layar QRIS pelanggan dan layar tagihan kasir
///    keduanya memasang penjaga yang sama. Di sini taruhannya lebih
///    besar: pesanan yang tidak muncul adalah pelanggan yang berdiri di
///    depan kasir sementara kasirnya tidak tahu ada yang harus ditagih.
void main() {
  final layar =
      File('lib/screens/pending_payment_screen.dart').readAsStringSync();

  test('alirannya dipegang, bukan dibuat ulang tiap build', () {
    expect(layar, contains('Stream<List<CustomerOrder>>? _aliran;'));
    expect(
        layar, contains('stream: _aliran ??= _repo.watchPendingCashPayments('));
    // Bentuk lamanya tidak boleh kembali: ia tidak menimbulkan galat
    // apa pun, cuma daftar yang diam.
    expect(layar,
        isNot(contains('stream: _repo.watchPendingCashPayments(restoId),')));
  });

  test('ada detak penjaga kalau alirannya tersendat', () {
    expect(layar, contains('Timer.periodic(const Duration(seconds: 10)'));
    expect(layar, contains('_detak?.cancel();'));
  });

  test('detaknya menanyakan JUMLAHNYA, bukan seluruh daftarnya', () {
    // Daftar penuhnya menarik sampai tiga ratus baris; menanyakannya
    // tiap sepuluh detik sepanjang hari berarti membayar mahal untuk
    // jawaban yang hampir selalu "tidak ada yang berubah".
    expect(layar, contains('_repo.pendingCashPaymentCount(restoId)'));
    expect(layar, contains('if (!mounted || jumlah == _jumlahTampil) return;'));
  });

  test('luring tidak memunculkan galat di layar', () {
    // Kasir yang sinyalnya putus sebentar tidak boleh melihat pesan
    // merah di atas daftar pesanan yang masih sah.
    final blok = layar.substring(layar.indexOf('Future<void> _periksa()'));
    expect(blok.substring(0, blok.indexOf('\n  }')), contains('} catch (_) {'));
  });
}
