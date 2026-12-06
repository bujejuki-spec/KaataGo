import 'package:supabase_flutter/supabase_flutter.dart';

/// Bukti bayar pelanggan, di tabelnya sendiri.
///
/// ── Kenapa tidak di `orders` ────────────────────────────────────────
///
/// `orders` tabel yang paling sering dialirkan di aplikasi ini: enam
/// langganan realtime — kasir, dapur, layar pelanggan, nomor antrean,
/// riwayat, sesi meja. Dan `.stream()` selalu mengirim baris utuh.
///
/// Jadi satu pesanan yang berjalan dari masuk ke dimasak ke siap
/// menyiarkan bukti bayarnya tiga kali penuh, ke setiap perangkat yang
/// mendengarkan. Rata-rata 3,9 kB, terbesar 193 kB.
///
/// Rata-ratanya masih kecil karena baru dua pesanan yang punya bukti.
/// Itu justru alasan memindahkannya sekarang: tiap merchant QRIS
/// Statis mengunggah satu bukti per pesanan.
///
/// ── Apakah ada bukti tetap ikut mengalir ────────────────────────────
///
/// Kasir perlu tahu apakah pelanggan sudah melampirkan bukti tanpa
/// membuka pesanannya satu per satu, jadi `orders.ada_bukti_bayar`
/// tetap di barisnya — satu boolean. Gambarnya diambil di sini, saat
/// ada yang menekan "lihat bukti".
class BuktiBayarRepository {
  final SupabaseClient _client = Supabase.instance.client;

  /// Ingatan sesi. Bukti bayar tidak pernah berubah sesudah diunggah —
  /// pelanggan mengganti bukti berarti mengunggah ulang, dan itu lewat
  /// [lupakan].
  static final Map<String, String?> _ingatan = {};

  Future<String?> gambar(String orderId) async {
    if (_ingatan.containsKey(orderId)) return _ingatan[orderId];
    try {
      final baris = await _client
          .from('bukti_bayar_pesanan')
          .select('base64')
          .eq('order_id', orderId)
          .maybeSingle();
      final isi = baris?['base64'] as String?;
      _ingatan[orderId] = (isi == null || isi.isEmpty) ? null : isi;
    } catch (_) {
      // Gagal membaca bukan berarti tidak ada buktinya. Tidak diingat,
      // supaya kasir yang mencoba lagi benar-benar bertanya lagi —
      // bukti yang hilang karena jaringan sekejap berarti pesanan yang
      // sudah dibayar ditolak.
      return null;
    }
    return _ingatan[orderId];
  }

  static void lupakan(String orderId) => _ingatan.remove(orderId);

  /// Hanya untuk tes.
  static void kosongkanIngatan() => _ingatan.clear();
}
