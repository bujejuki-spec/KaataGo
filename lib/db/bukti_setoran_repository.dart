import 'package:supabase_flutter/supabase_flutter.dart';

/// Bukti setoran dan bukti serah terima pickup, di tabelnya sendiri.
///
/// ── Kenapa tidak di `cash_deposits` ─────────────────────────────────
///
/// `cash_deposits` dialirkan realtime oleh `watchForResto`, dan
/// `.stream()` selalu mengirim baris utuh — tidak bisa memilih kolom.
///
/// Barisnya punya DUA gambar: `proof_base64` (bukti transfer, rata-rata
/// 48 kB) dan `receipt_proof` (bukti serah terima, rata-rata 32 kB).
/// Delapan puluh kilobyte per baris, disiarkan ulang setiap kali
/// statusnya berubah — diajukan, disetujui, diterima.
///
/// ── Apakah ada buktinya tetap ikut mengalir ─────────────────────────
///
/// `cash_deposits.ada_bukti` dan `ada_bukti_terima` tetap di barisnya —
/// dua boolean, supaya layar Finance tahu mana yang punya bukti tanpa
/// membuka setorannya satu per satu. Gambarnya diambil di sini, saat
/// ada yang memang mau melihatnya.
class BuktiSetoranRepository {
  final SupabaseClient _client = Supabase.instance.client;

  /// Ingatan sesi. Dua gambar per setoran, disimpan sebagai satu
  /// pasangan supaya satu kali baca melayani keduanya — layar
  /// Terima Pickup menampilkan keduanya bersebelahan.
  static final Map<String, ({String? bukti, String? terima})> _ingatan = {};

  Future<({String? bukti, String? terima})> pasangan(String depositId) async {
    final ingat = _ingatan[depositId];
    if (ingat != null) return ingat;
    try {
      final baris = await _client
          .from('bukti_setoran')
          .select('base64, receipt_base64')
          .eq('deposit_id', depositId)
          .maybeSingle();
      String? bersih(Object? v) {
        final s = v as String?;
        return (s == null || s.isEmpty) ? null : s;
      }

      final hasil = (
        bukti: bersih(baris?['base64']),
        terima: bersih(baris?['receipt_base64']),
      );
      _ingatan[depositId] = hasil;
      return hasil;
    } catch (_) {
      // Gagal membaca bukan berarti tidak ada buktinya. Tidak diingat,
      // supaya yang mencoba lagi benar-benar bertanya lagi — bukti yang
      // hilang karena jaringan sekejap berarti setoran yang sudah
      // dipertanggungjawabkan terlihat seperti tanpa bukti.
      return (bukti: null, terima: null);
    }
  }

  Future<String?> gambar(String depositId) async =>
      (await pasangan(depositId)).bukti;

  Future<String?> gambarTerima(String depositId) async =>
      (await pasangan(depositId)).terima;

  static void lupakan(String depositId) => _ingatan.remove(depositId);

  /// Hanya untuk tes.
  static void kosongkanIngatan() => _ingatan.clear();
}
