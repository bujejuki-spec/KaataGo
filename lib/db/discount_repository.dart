import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/discount.dart';

class DiscountRepository {
  final _client = Supabase.instance.client;

  Future<List<Discount>> getForResto(String restoId) async {
    final rows = await _client
        .from('discounts')
        .select()
        .eq('resto_id', restoId)
        .order('created_at', ascending: false);
    final diskon = [for (final r in rows) Discount.fromMap(r)];

    // Pemakaiannya DIHITUNG, bukan dibaca dari kolom yang dinaikkan
    // tiap transaksi. Angka yang disimpan terpisah akan berpisah dari
    // kenyataannya suatu hari, dan yang menemukannya adalah pelanggan
    // yang ditolak padahal kuotanya masih ada.
    //
    // Ditanyakan hanya kalau memang ada yang berkuota: merchant yang
    // tidak memakai fitur ini tidak perlu membayar satu permintaan
    // tambahan tiap kali daftar promonya dibuka.
    if (!diskon.any((d) => d.quota > 0 || d.maxQtyTotal > 0)) return diskon;

    final hitung = await _pemakaian(restoId);
    return [
      for (final d in diskon)
        if (d.quota > 0 || d.maxQtyTotal > 0)
          d.denganPemakaian(
            hitung[d.id]?.nota ?? 0,
            qty: hitung[d.id]?.unit ?? 0,
          )
        else
          d,
    ];
  }

  /// Berapa kali tiap promo resto ini sudah dipakai di transaksi yang
  /// dibayar.
  ///
  /// Lewat view `diskon_terpakai`, supaya aturan "hanya yang dibayar"
  /// ditulis satu kali — di SQL, dekat datanya. Aturan yang sama
  /// ditulis dua kali akan berbeda suatu saat, dan bedanya berupa
  /// promo yang kuotanya habis di satu layar tapi belum di layar lain.
  ///
  /// Gagalnya tidak menghentikan daftarnya: tanpa hitungan, promo
  /// berkuota tampil seperti belum terpakai. Itu arah yang benar untuk
  /// gagal — kasir yang tidak bisa memberi promo yang sudah dijanjikan
  /// lebih merugikan daripada satu transaksi yang lewat kuota.
  /// Dua angka sekaligus: jumlah nota dan jumlah unit.
  ///
  /// Keduanya datang dari baris view yang sama, jadi meminta keduanya
  /// tidak menambah satu pun permintaan.
  Future<Map<String, _Pemakaian>> _pemakaian(String restoId) async {
    try {
      final rows = await _client
          .from('diskon_terpakai')
          .select('discount_id, terpakai, terpakai_qty')
          .eq('resto_id', restoId);
      return {
        for (final r in rows)
          r['discount_id'] as String: _Pemakaian(
            nota: (r['terpakai'] as num?)?.toInt() ?? 0,
            unit: (r['terpakai_qty'] as num?)?.toInt() ?? 0,
          ),
      };
    } catch (_) {
      return const {};
    }
  }

  /// Diskon yang sedang berlaku hari ini.
  ///
  /// Disaring di aplikasi, bukan lewat `where` tanggal di server.
  /// Daftarnya pendek, dan aturannya — termasuk hari terakhir yang ikut
  /// berlaku penuh — sudah tertulis satu kali di [PromoPeriod]. Menulis
  /// ulang aturan yang sama sebagai SQL berarti dua tempat yang harus
  /// selalu sepakat.
  Future<List<Discount>> liveForResto(String restoId) async {
    final all = await getForResto(restoId);
    return all.where((d) => d.isLive()).toList();
  }

  Future<void> save(Discount discount) async {
    await _client.from('discounts').upsert(discount.toMap());
  }

  Future<void> delete(String id) async {
    await _client.from('discounts').delete().eq('id', id);
  }

  Future<void> setActive(String id, bool active) async {
    await _client.from('discounts').update({'active': active}).eq('id', id);
  }
}

/// Pemakaian sebuah promo: berapa nota, dan berapa unit menu.
class _Pemakaian {
  final int nota;
  final int unit;

  const _Pemakaian({required this.nota, required this.unit});
}
