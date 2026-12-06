import 'package:supabase_flutter/supabase_flutter.dart';

/// Logo merchant, di tabelnya sendiri.
///
/// ── Kenapa tidak di `restaurants` ───────────────────────────────────
///
/// Aturan yang sama dengan foto menu dan QRIS statis: `.stream()`
/// Supabase selalu mengirim BARIS UTUH dan tidak bisa memilih kolom.
/// `restaurants` dialirkan, dan barisnya dibaca di banyak tempat yang
/// tidak ada hubungannya dengan logo — pemeriksaan paket, nama resto
/// di struk, status aktif.
///
/// Yang paling mahal daftar resto pelanggan: 17 merchant x 12 kB logo
/// = sekitar 200 kB tiap kali daftarnya dibuka, oleh orang yang baru
/// mau memilih mau makan di mana.
///
/// ── Kenapa ada [banyak] ─────────────────────────────────────────────
///
/// Daftar resto butuh belasan logo sekaligus. Mengambilnya satu per
/// satu berarti belasan permintaan berurutan tiap kali layar dibuka —
/// lebih lambat dari keadaan sebelumnya, dan memindahkan masalah dari
/// besar jadi banyak. Jadi diambil sekali borongan.
class LogoRestoRepository {
  final SupabaseClient _client = Supabase.instance.client;

  /// Ingatan sesi, dibagi semua layar.
  ///
  /// Kunci yang ada dengan nilai null berarti "sudah pernah ditanya,
  /// memang tidak punya logo" — tanpa membedakan itu, resto tanpa logo
  /// ditanyakan ulang tiap kali daftarnya digulirkan.
  static final Map<String, String?> _ingatan = {};

  Future<String?> satu(String restoId) async {
    if (_ingatan.containsKey(restoId)) return _ingatan[restoId];
    final hasil = await banyak([restoId]);
    return hasil[restoId];
  }

  /// Logo untuk sekumpulan resto sekaligus.
  ///
  /// Yang sudah diingat tidak ditanyakan lagi; sisanya diambil dalam
  /// satu permintaan.
  Future<Map<String, String?>> banyak(List<String> restoIds) async {
    final belum = restoIds.where((id) => !_ingatan.containsKey(id)).toList();
    if (belum.isNotEmpty) {
      try {
        final rows = await _client
            .from('resto_logo')
            .select('resto_id, base64')
            .inFilter('resto_id', belum);
        final ketemu = <String, String>{};
        for (final r in rows) {
          final isi = r['base64'] as String?;
          if (isi != null && isi.isNotEmpty) {
            ketemu[r['resto_id'].toString()] = isi;
          }
        }
        for (final id in belum) {
          _ingatan[id] = ketemu[id];
        }
      } catch (_) {
        // Gagal membaca bukan berarti tidak punya logo. Tidak diingat,
        // supaya percobaan berikutnya benar-benar bertanya lagi.
      }
    }
    return {for (final id in restoIds) id: _ingatan[id]};
  }

  Future<void> simpan(String restoId, String? base64) async {
    if (base64 == null || base64.isEmpty) {
      await _client.from('resto_logo').delete().eq('resto_id', restoId);
    } else {
      await _client.from('resto_logo').upsert({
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
