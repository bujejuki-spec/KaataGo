import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/nomor_pks.dart';

/// Penomoran PKS, milik KaataGo Admin.
///
/// Nomornya DIBUAT SERVER, tidak pernah di aplikasi. Dua admin yang
/// menekan Terbitkan pada detik yang sama akan berbaris di satu
/// advisory lock di sana; dihitung di sini, keduanya membaca nomor
/// terakhir yang sama lalu menuliskan nomor yang sama — dan dua PKS
/// dengan nomor yang sama adalah dua dokumen hukum yang tidak bisa
/// dibedakan satu dari yang lain.
class NomorPksRepository {
  SupabaseClient get _client => Supabase.instance.client;

  /// Seluruh nomor yang pernah terbit, yang terbaru lebih dulu.
  Future<List<NomorPks>> semua() async {
    final rows = await _client
        .from('pks_numbers')
        .select()
        .order('urut_global', ascending: false);
    return [
      for (final r in rows) NomorPks.fromMap(Map<String, dynamic>.from(r)),
    ];
  }

  /// Menerbitkan satu nomor untuk [restoId].
  Future<NomorPks> terbitkan({
    required String restoId,
    String? catatan,
  }) async {
    final hasil = await _client.rpc('terbitkan_nomor_pks', params: {
      'p_resto_id': restoId,
      'p_catatan': catatan,
    });
    return NomorPks.fromMap(Map<String, dynamic>.from(hasil as Map));
  }

  /// Membatalkan sebuah nomor, berikut alasannya.
  ///
  /// Nomornya tetap tercatat dan counternya tidak diputar kembali —
  /// nomor yang sudah keluar dari aplikasi mungkin sudah tertulis di
  /// dokumen, sudah dikirim, sudah ditandatangani.
  Future<NomorPks> batalkan(String id, String alasan) async {
    final hasil = await _client.rpc('batalkan_nomor_pks', params: {
      'p_id': id,
      'p_alasan': alasan,
    });
    return NomorPks.fromMap(Map<String, dynamic>.from(hasil as Map));
  }
}
