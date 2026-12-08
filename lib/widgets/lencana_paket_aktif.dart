import 'package:flutter/material.dart';

import '../models/paket_langganan.dart';

// Lencana paket di header beranda merchant DICABUT.
//
// Penagihan KaataGo per transaksi sekarang, bukan langganan bulanan:
// "Basic" di kepala beranda menamai sesuatu yang tidak lagi
// menentukan apa yang dibayar merchant, dan penanda yang menamai hal
// yang tidak berlaku lebih buruk daripada tidak ada penanda.
//
// Yang TIDAK ikut dicabut: paketnya sendiri. Ia masih menentukan menu
// mana yang muncul, masih disetel dari KaataGo Admin, dan empat
// merchant masih memakainya. Yang hilang cuma tampilannya di beranda
// merchant: [LencanaPaket] di bawah, yang dipakai layar Super Admin,
// tetap ada.

// ─────────────────────────────────────────────────────────────────────
// Lencana paket
// ─────────────────────────────────────────────────────────────────────

/// Kuning untuk Basic, hijau untuk Premium.
///
/// Warnanya ditetapkan di satu tempat, bukan diketik ulang di tiap
/// layar. Lencana yang warnanya berbeda-beda antar layar berhenti
/// berfungsi sebagai penanda — orang berhenti membacanya sebagai
/// keterangan dan mulai membacanya sebagai hiasan.
Color warnaPaket(Paket paket) => switch (paket) {
      Paket.basic => const Color(0xFFF59E0B),
      Paket.premium => const Color(0xFF10B981),
    };

/// Penanda paket yang sedang berjalan.
class LencanaPaket extends StatelessWidget {
  final Paket paket;
  final bool kecil;

  const LencanaPaket({super.key, required this.paket, this.kecil = false});

  @override
  Widget build(BuildContext context) {
    final warna = warnaPaket(paket);
    return Container(
      padding: EdgeInsets.symmetric(
          horizontal: kecil ? 8 : 10, vertical: kecil ? 3 : 5),
      decoration: BoxDecoration(
        color: warna,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            paket == Paket.premium
                ? Icons.workspace_premium
                : Icons.star_outline,
            size: kecil ? 12 : 14,
            color: Colors.white,
          ),
          SizedBox(width: kecil ? 4 : 5),
          Text(
            paket.label,
            style: TextStyle(
              fontSize: kecil ? 10.5 : 12,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
        ],
      ),
    );
  }
}
