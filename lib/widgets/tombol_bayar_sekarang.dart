import 'package:flutter/material.dart';

import '../models/customer_order.dart';
import '../screens/customer_cash_pending_screen.dart';
import '../screens/customer_qris_screen.dart';
import '../screens/customer_qris_statis_screen.dart';

/// Kembali ke layar pembayaran sebuah pesanan yang belum dibayar.
///
/// ── Kenapa widget ini ada ────────────────────────────────────────────
///
/// Layar pembayaran — QRIS dinamis, QR merchant, atau petunjuk bayar di
/// kasir — hanya pernah dibuka dari satu tempat: `pushReplacement` tepat
/// sesudah checkout. Begitu pelanggan menekan kembali, tidak ada satu
/// pun jalan untuk membukanya lagi.
///
/// Yang tersisa untuknya cuma label "Menunggu Pembayaran" di daftar
/// pesanan, dan label bukan jalan. Pesanannya sah, tenggangnya berjalan,
/// uangnya belum masuk — dan satu-satunya cara membayar adalah
/// membatalkan lalu memesan ulang dari nol.
///
/// Ditekan kembali bukan kecelakaan langka. Orang menekan kembali untuk
/// memeriksa pesanannya, menunjukkan layarnya ke temannya, atau karena
/// mengira sudah selesai.
///
/// ── Satu widget, bukan disalin ───────────────────────────────────────
///
/// Alasannya sama dengan [CancelOrderButton] di sebelahnya: pelanggan
/// menemui pesanannya di dua tempat — "Pesanan Saya" selagi masih di
/// restonya, dan "Riwayat" sesudahnya. Tombol yang cuma ada di salah
/// satunya adalah fitur yang dianggap tidak ada.
class TombolBayarSekarang extends StatelessWidget {
  final CustomerOrder pesanan;

  const TombolBayarSekarang({super.key, required this.pesanan});

  /// Layar bayar yang sesuai dengan cara bayar yang DIPILIH pelanggan
  /// waktu checkout.
  ///
  /// Cabangnya sengaja sama persis dengan yang di layar keranjang. Kalau
  /// keduanya berbeda, pelanggan yang memilih QR merchant akan kembali
  /// ke layar QRIS dinamis — dan membayar ke tempat yang salah.
  Widget _layarBayar() => switch (pesanan.paymentMethod) {
        'cash' => CustomerCashPendingScreen(
            orderId: pesanan.id,
            amount: pesanan.total,
            createdAt: pesanan.createdAt,
          ),
        'qris_static' => CustomerQrisStatisScreen(
            orderId: pesanan.id,
            amount: pesanan.total,
            restoId: pesanan.restoId,
            createdAt: pesanan.createdAt,
          ),
        // Termasuk saat cara bayarnya tidak tercatat: QRIS dinamis
        // adalah pilihan bawaan di keranjang, jadi itu pula yang paling
        // mungkin dipakai.
        _ => CustomerQrisScreen(
            orderId: pesanan.id,
            amount: pesanan.total,
            restoId: pesanan.restoId,
            createdAt: pesanan.createdAt,
          ),
      };

  /// Pesanan ini masih menunggu uangnya.
  ///
  /// Yang hangus dan yang dibatalkan tidak dihitung — tenggangnya sudah
  /// lewat atau pesanannya sudah ditarik, dan membuka layar bayarnya
  /// cuma menunjukkan QR yang tidak bisa dipakai.
  bool get _belumDibayar =>
      pesanan.paymentStatus == OrderPaymentStatus.pending &&
      !pesanan.dibatalkan;

  @override
  Widget build(BuildContext context) {
    if (!_belumDibayar) return const SizedBox.shrink();

    return SizedBox(
      width: double.infinity,
      child: FilledButton.icon(
        icon: const Icon(Icons.payments_outlined, size: 16),
        label: Text(pesanan.paymentMethod == 'cash'
            ? 'Lihat Cara Bayar'
            : 'Bayar Sekarang'),
        style: FilledButton.styleFrom(
          minimumSize: const Size.fromHeight(38),
        ),
        // push, bukan pushReplacement. Yang dibuka dari daftar pesanan
        // harus bisa ditutup kembali ke daftarnya — pushReplacement di
        // sini akan memakan layar yang menampilkannya.
        onPressed: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => _layarBayar()),
        ),
      ),
    );
  }
}
