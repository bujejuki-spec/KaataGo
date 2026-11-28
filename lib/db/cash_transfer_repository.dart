import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/cash_transfer.dart';

class CashTransferRepository {
  final _client = Supabase.instance.client;

  Future<List<CashTransfer>> untukResto(String restoId) async {
    final rows = await _client
        .from('cash_transfers')
        .select()
        .eq('resto_id', restoId)
        .order('created_at', ascending: false);
    return [
      for (final r in rows) CashTransfer.fromMap(Map<String, dynamic>.from(r)),
    ];
  }

  Future<void> buat(CashTransfer transfer) async {
    await _client.from('cash_transfers').insert(transfer.toMap());
  }

  Future<void> hapus(String id) async {
    await _client.from('cash_transfers').delete().eq('id', id);
  }
}
