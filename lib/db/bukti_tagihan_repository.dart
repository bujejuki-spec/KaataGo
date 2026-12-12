import 'package:supabase_flutter/supabase_flutter.dart';

/// Bukti bayar sebuah tagihan, diambil saat benar-benar akan dilihat.
///
/// ── Kenapa tidak ikut di daftarnya ──────────────────────────────────
///
/// `billing_invoices.proof_base64` rata-rata 83 kB per baris, dan layar
/// Super Admin mengambil sampai 500 baris sekaligus. Dua puluh lima
/// megabita untuk layar yang sebagian besar isinya nama resto dan
/// nominal.
///
/// Pola yang sama dengan [GambarPengumumanRepository]: daftarnya cukup
/// tahu `has_proof`, isinya menyusul — sebanyak yang kelihatan di layar.
class BuktiTagihanRepository {
  final SupabaseClient _client = Supabase.instance.client;

  /// Ingatan sesi, dibagi semua layar.
  ///
  /// Kunci yang ada dengan nilai null berarti "sudah pernah ditanya,
  /// memang tidak ada" — tanpa membedakan itu, tagihan tanpa bukti
  /// ditanyakan ulang tiap kali daftarnya digulirkan.
  static final Map<String, String?> _ingatan = {};

  /// Dipakai sesudah bukti baru diunggah atau tagihannya diputuskan.
  static void lupakan([String? id]) {
    if (id == null) {
      _ingatan.clear();
    } else {
      _ingatan.remove(id);
    }
  }

  Future<String?> satu(String invoiceId) async {
    if (_ingatan.containsKey(invoiceId)) return _ingatan[invoiceId];
    final hasil = await banyak([invoiceId]);
    return hasil[invoiceId];
  }

  /// Bukti untuk sekumpulan tagihan sekaligus.
  ///
  /// Diambil borongan, bukan satu per satu: layar yang menampilkan
  /// beberapa kartu sekaligus akan membuat beberapa permintaan
  /// berurutan, dan itu memindahkan masalahnya dari besar jadi banyak.
  Future<Map<String, String?>> banyak(Iterable<String> ids) async {
    final perlu = ids.where((i) => !_ingatan.containsKey(i)).toSet();
    if (perlu.isNotEmpty) {
      try {
        final rows = await _client
            .from('billing_invoices')
            .select('id, proof_base64')
            .inFilter('id', perlu.toList());
        for (final r in rows) {
          _ingatan[r['id'] as String] = r['proof_base64'] as String?;
        }
        for (final i in perlu) {
          _ingatan.putIfAbsent(i, () => null);
        }
      } catch (_) {
        // Offline. TIDAK ditandai sudah ditanya — jaringan yang putus
        // sebentar tidak boleh membuat buktinya hilang selamanya dari
        // sesi ini.
      }
    }
    return {for (final i in ids) i: _ingatan[i]};
  }
}
