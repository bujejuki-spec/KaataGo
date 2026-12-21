import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/cash_variance.dart';

/// Sisa shift kasir yang masih dibaca pembukuan KaataGo.
///
/// ── Kenapa masih ada, padahal Shift Kasir dibuang ───────────────────
///
/// Shift Kasir dicabut dari merchant: layarnya, riwayatnya, gerbang
/// "belum buka shift" di beranda kasir, dan tombol buka-tutupnya.
///
/// Dua hal TIDAK ikut, karena pembukuan KaataGo sendiri membacanya —
/// layar Saldo & Pengeluaran milik Super Admin, yang menunjuk baris
/// platform di `restaurants`:
///
/// * [selisih]       — selisih laci yang pernah tercatat
/// * [saldoCashLaci] — saldo tunai menurut server
///
/// Keduanya membaca saja. Tidak ada lagi yang MENULIS shift dari
/// aplikasi ini, jadi untuk merchant isinya berhenti bertambah dan
/// yang sudah tercatat tetap terbaca.
///
/// Tabel `cashier_shifts` dan `cash_variances` sengaja tidak di-drop.
/// Keduanya memuat riwayat uang yang pernah dihitung orang, dan tabel
/// yang dijatuhkan membawa serta isinya.
class CashierShiftRepository {
  final _client = Supabase.instance.client;

  /// Selisih laci yang pernah tercatat, terbaru dulu.
  Future<List<CashVariance>> selisih(String restoId, {int batas = 60}) async {
    final rows = await _client
        .from('cash_variances')
        .select()
        .eq('resto_id', restoId)
        .order('status', ascending: true)
        .order('created_at', ascending: false)
        .limit(batas);
    return rows.map((r) => CashVariance.fromMap(r)).toList();
  }

  /// Saldo tunai di laci menurut server.
  Future<int> saldoCashLaci(String restoId) async {
    final hasil =
        await _client.rpc('saldo_cash_laci', params: {'p_resto_id': restoId});
    return (hasil as num?)?.toInt() ?? 0;
  }
}
