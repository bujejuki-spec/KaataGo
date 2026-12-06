import 'package:supabase_flutter/supabase_flutter.dart';

/// Gambar QRIS statis merchant, di tabelnya sendiri.
///
/// ── Kenapa tidak di `settings` ──────────────────────────────────────
///
/// Alasannya sama dengan foto menu, dan berlaku lebih keras di sini.
/// `.stream()` Supabase selalu mengirim BARIS UTUH dan tidak bisa
/// memilih kolom. `settings` dialirkan dua kali — metode bayar di
/// checkout, dan layar QRIS pelanggan — dan keduanya dibuka PELANGGAN.
///
/// Gambar QRIS statis rata-rata 82 kB, terbesar 245 kB: kolom gambar
/// terbesar di seluruh basis data, duduk di tabel yang dialirkan ke
/// orang terbanyak. Tiap pelanggan yang membuka checkout menerimanya,
/// lalu menerimanya lagi tiap koneksinya tersambung ulang, dan lagi
/// tiap ada perubahan apa pun pada setelan restonya.
///
/// ── Diambil sekali, lalu diingat ────────────────────────────────────
///
/// QRIS statis merchant hampir tidak pernah berganti — itu memang
/// intinya, dibanding QRIS dinamis. Jadi diambil sekali per resto per
/// sesi sudah cukup, dan [lupakan] dipanggil saat merchant menggantinya
/// supaya yang berikutnya membaca yang baru.
class QrisStatisRepository {
  final SupabaseClient _client = Supabase.instance.client;

  /// Ingatan sesi, dibagi semua layar.
  ///
  /// Kunci yang ada dengan nilai null berarti "sudah pernah ditanya,
  /// memang tidak ada" — bedanya penting, kalau tidak resto tanpa QRIS
  /// statis akan ditanyakan ulang tiap kali layarnya dibuka.
  static final Map<String, String?> _ingatan = {};

  Future<String?> gambar(String restoId) async {
    if (_ingatan.containsKey(restoId)) return _ingatan[restoId];
    try {
      final baris = await _client
          .from('qris_statis_foto')
          .select('base64')
          .eq('resto_id', restoId)
          .maybeSingle();
      final isi = baris?['base64'] as String?;
      _ingatan[restoId] = (isi == null || isi.isEmpty) ? null : isi;
    } catch (_) {
      // Gagal membaca bukan berarti tidak ada. Tidak diingat, supaya
      // percobaan berikutnya benar-benar bertanya lagi — QR yang hilang
      // karena jaringan sekejap tidak boleh hilang sampai sesi berakhir.
      return null;
    }
    return _ingatan[restoId];
  }

  Future<void> simpan(String restoId, String? base64) async {
    if (base64 == null || base64.isEmpty) {
      await _client.from('qris_statis_foto').delete().eq('resto_id', restoId);
    } else {
      await _client.from('qris_statis_foto').upsert({
        'resto_id': restoId,
        'base64': base64,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      });
    }
    lupakan(restoId);
  }

  static void lupakan(String restoId) => _ingatan.remove(restoId);

  /// Hanya untuk tes.
  static void kosongkanIngatan() => _ingatan.clear();
}
