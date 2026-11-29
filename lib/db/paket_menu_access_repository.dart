import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/menu_access.dart';

/// Menu apa saja yang dibeli sebuah paket langganan.
///
/// Berbeda dari [MenuAccessRepository], yang menjawab "siapa boleh apa
/// di merchant ini". Ini menjawab "paket ini dapat apa" — keputusan
/// tentang produk, sama untuk setiap merchant yang membelinya.
class PaketMenuAccessRepository {
  final _client = Supabase.instance.client;

  /// Peta menu → tingkat untuk satu paket.
  ///
  /// Yang tidak ada di peta berarti penuh, sama dengan UAM peran: paket
  /// yang belum pernah diatur tidak mencabut apa pun. Arah gagal yang
  /// benar — merchant yang kehilangan menu karena tabel kosong tidak
  /// punya cara menebak apa yang terjadi.
  Future<Map<String, TingkatAkses>> untukPaket(String paket) async {
    final rows = await _client
        .from('paket_menu_access')
        .select()
        .eq('paket', paket);
    return {
      for (final r in rows)
        r['menu_key'].toString(): TingkatAkses.dari(r['level'] as String?),
    };
  }

  /// Seluruh baris, untuk layar pengaturannya.
  Future<Map<String, Map<String, TingkatAkses>>> semua() async {
    final rows = await _client.from('paket_menu_access').select();
    final hasil = <String, Map<String, TingkatAkses>>{};
    for (final r in rows) {
      final paket = r['paket'].toString();
      hasil.putIfAbsent(paket, () => {})[r['menu_key'].toString()] =
          TingkatAkses.dari(r['level'] as String?);
    }
    return hasil;
  }

  /// Menyimpan satu parameter.
  ///
  /// Tingkat penuh MENGHAPUS barisnya, bukan menyimpan 'edit'. Tabel
  /// yang isinya hanya pembatasan bisa dibaca sebagai daftar: apa saja
  /// yang tidak dibeli paket ini, dan tidak ada yang lain.
  Future<void> simpan(
    String paket,
    String menuKey,
    TingkatAkses tingkat, {
    String? oleh,
  }) async {
    if (tingkat == TingkatAkses.ubah) {
      await _client
          .from('paket_menu_access')
          .delete()
          .eq('paket', paket)
          .eq('menu_key', menuKey);
      return;
    }
    await _client.from('paket_menu_access').upsert({
      'paket': paket,
      'menu_key': menuKey,
      'level': tingkat.db,
      if (oleh != null) 'updated_by': oleh,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    });
  }
}
