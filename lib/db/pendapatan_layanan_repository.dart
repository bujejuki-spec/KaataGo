import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/pendapatan_layanan.dart';

/// Pendapatan Biaya Layanan Aplikasi, dibaca KaataGo Admin.
///
/// Keduanya RPC, bukan select langsung: angka ini pendapatan seluruh
/// platform, dan merchant yang bisa membacanya tahu omzet tetangganya.
/// Penyaringannya ada di dalam fungsinya — `is_super_admin()` — bukan
/// pada kebijakan tabel yang harus benar di belasan tempat sekaligus.
class PendapatanLayananRepository {
  final _client = Supabase.instance.client;

  Future<List<PendapatanLayanan>> berjalan() async {
    final rows = await _client.rpc('kaatago_pendapatan_berjalan');
    return ((rows as List?) ?? const [])
        .map((r) => PendapatanLayanan.fromMap(Map<String, dynamic>.from(r)))
        .toList();
  }

  /// Rincian per hari untuk satu merchant.
  ///
  /// Hari tanpa pesanan tidak dikembalikan sebagai baris nol — deretan
  /// "Rp 0" sepanjang dua minggu membuat yang membacanya menggulir
  /// melewati hari-hari yang justru berisi.
  Future<List<BiayaHarian>> harian(
    String restoId, {
    required DateTime dari,
    required DateTime sampai,
  }) async {
    String tgl(DateTime d) =>
        '${d.year.toString().padLeft(4, '0')}-'
        '${d.month.toString().padLeft(2, '0')}-'
        '${d.day.toString().padLeft(2, '0')}';

    final rows = await _client.rpc('kaatago_rincian_biaya_harian', params: {
      'p_resto_id': restoId,
      'p_dari': tgl(dari),
      'p_sampai': tgl(sampai),
    });
    return ((rows as List?) ?? const [])
        .map((r) => BiayaHarian.fromMap(Map<String, dynamic>.from(r)))
        .toList();
  }
}
