import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/category.dart';

/// Mirrors categories to Supabase (same best-effort pattern as
/// FirestoreProductRepository) so they stay consistent if the Admin
/// manages products from more than one device.
class CategorySyncRepository {
  final _client = Supabase.instance.client;

  Future<void> upsert(ProductCategory category, String restoId) async {
    await _client.from('categories').upsert({
      ...category.toMap(),
      'resto_id': restoId,
    });
  }

  /// Berapa produk yang masih memakai kategori bernama [nama].
  ///
  /// Dipakai untuk memberi tahu SEBELUM dialog konfirmasi muncul.
  /// Penjaga sebenarnya ada di server (trigger
  /// trg_kategori_ditahan_produk); ini cuma supaya orangnya tidak
  /// menekan Hapus lalu bertemu galat.
  Future<int> produkPakaiKategori(String restoId, String nama) async {
    final n = await _client.rpc('produk_pakai_kategori',
        params: {'p_resto_id': restoId, 'p_nama': nama});
    return (n as num?)?.toInt() ?? 0;
  }

  Future<void> delete(String id) async {
    await _client.from('categories').delete().eq('id', id);
  }

  Future<List<ProductCategory>> getAllOnce(String restoId) async {
    final rows =
        await _client.from('categories').select().eq('resto_id', restoId);
    return rows.map((r) => ProductCategory.fromMap(r)).toList();
  }
}
