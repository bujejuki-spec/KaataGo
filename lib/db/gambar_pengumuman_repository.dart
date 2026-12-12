import 'package:supabase_flutter/supabase_flutter.dart';

/// Gambar pengumuman, diambil hanya kalau benar-benar mau dilihat.
///
/// ── Kenapa terpisah dari barisnya ───────────────────────────────────
///
/// 148 pengumuman di server. EMPAT punya gambar, dan empat itu
/// menyumbang 2,02 MB dari 2,15 MB seluruh tabel. Kotak masuk mengambil
/// seratus baris sekaligus, jadi tiap kali pelanggan membukanya dua
/// megabita gambar ikut terbang — untuk empat thumbnail 56 piksel.
///
/// Pola yang sama dengan [LogoRestoRepository] dan QRIS statis: yang
/// berat dipisahkan dari yang sering dibaca, lalu disisipkan kembali di
/// repositori supaya tidak ada layar yang perlu tahu.
///
/// Bedanya di sini gambarnya TIDAK pindah tabel. Yang berubah cuma
/// kapan ia ditanyakan: daftarnya memakai kolom bentukan `has_image`
/// untuk tahu mana yang bergambar, dan isinya diambil belakangan —
/// sebanyak yang kelihatan di layar, bukan seratus baris sekaligus.
class GambarPengumumanRepository {
  final SupabaseClient _client = Supabase.instance.client;

  /// Ingatan sesi, dibagi semua layar.
  ///
  /// Kunci yang ada dengan nilai null berarti "sudah pernah ditanya,
  /// memang tidak ada" — tanpa membedakan itu, pengumuman tanpa gambar
  /// ditanyakan ulang tiap kali daftarnya digulirkan.
  static final Map<String, String?> _ingatan = {};

  /// Dipakai tes, dan saat pengumumannya baru saja diubah.
  static void lupakan([String? id]) {
    if (id == null) {
      _ingatan.clear();
    } else {
      _ingatan.remove(id);
    }
  }

  Future<String?> satu(String id) async {
    if (_ingatan.containsKey(id)) return _ingatan[id];
    final hasil = await banyak([id]);
    return hasil[id];
  }

  /// Gambar untuk sekumpulan pengumuman sekaligus.
  ///
  /// Diambil borongan, bukan satu per satu: daftar yang menampilkan
  /// beberapa thumbnail sekaligus akan membuat beberapa permintaan
  /// berurutan, dan itu memindahkan masalahnya dari besar jadi banyak.
  Future<Map<String, String?>> banyak(Iterable<String> ids) async {
    final perlu = ids.where((i) => !_ingatan.containsKey(i)).toSet();
    if (perlu.isNotEmpty) {
      try {
        final rows = await _client
            .from('app_announcements')
            .select('id, image_base64')
            .inFilter('id', perlu.toList());
        for (final r in rows) {
          _ingatan[r['id'] as String] = r['image_base64'] as String?;
        }
        // Yang ditanyakan tapi tidak kembali: ditandai sudah ditanya,
        // supaya tidak ditanyakan lagi tiap kali layarnya digambar.
        for (final i in perlu) {
          _ingatan.putIfAbsent(i, () => null);
        }
      } catch (_) {
        // Offline. TIDAK ditandai sudah ditanya — jaringan yang putus
        // sebentar tidak boleh membuat gambarnya hilang selamanya dari
        // sesi ini.
      }
    }
    return {for (final i in ids) i: _ingatan[i]};
  }
}
