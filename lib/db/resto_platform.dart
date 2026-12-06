import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Id penyewa platform — baris KaataGo sendiri di tabel `restaurants`.
///
/// ── Kenapa dicari, bukan ditulis ────────────────────────────────────
///
/// Dulu nilainya konstanta teks `'kaatago'`, dan itu bekerja selama
/// `restaurants.id` masih teks. Sesudah kolomnya jadi uuid, tiap layar
/// keuangan KaataGo mengirim teks itu ke kolom uuid dan ditolak dengan
///
///   invalid input syntax for type uuid: "kaatago"
///
/// Godaan berikutnya adalah menempelkan uuid hasil migrasi ke sini.
/// Jangan. Nilainya berbeda antara proyek produksi, proyek lama, dan
/// basis data lokal siapa pun yang menjalankan `JALANKAN-INI.sql` dari
/// nol — dan kalau salah ia tidak error, ia menunjuk merchant lain atau
/// tidak menunjuk apa-apa. Yang menemukannya bukan tes, melainkan orang
/// yang membuka Jurnal GL KaataGo dan melihat angka milik orang lain.
///
/// Yang tetap sama di semua lingkungan adalah penandanya: `is_platform`.
/// Jadi itu yang ditanya.
///
/// ── Kenapa tidak di `main()` ────────────────────────────────────────
///
/// Hanya super admin yang pernah membutuhkannya. Mencarinya saat
/// aplikasi mulai berarti setiap pelanggan dan setiap kasir menunggu
/// satu permintaan jaringan demi layar yang tidak akan mereka buka.
class RestoPlatform {
  RestoPlatform._();

  static String? _id;
  static Future<String>? _berjalan;

  /// Nilai yang sudah ketemu, atau null kalau belum pernah dicari.
  ///
  /// Untuk perbandingan di layar yang memang sudah dibuka lewat
  /// [PemuatRestoPlatform] — di sana nilainya pasti sudah ada.
  static String? get tersimpan => _id;

  /// Mencarinya sekali, lalu menyimpannya.
  ///
  /// Permintaan yang datang bersamaan berbagi satu pencarian: dua layar
  /// yang dibuka berdekatan tidak perlu bertanya dua kali.
  static Future<String> id() {
    final sudah = _id;
    if (sudah != null) return Future.value(sudah);
    return _berjalan ??= _cari();
  }

  static Future<String> _cari() async {
    try {
      final baris = await Supabase.instance.client
          .from('restaurants')
          .select('id')
          .eq('is_platform', true)
          .limit(1)
          .maybeSingle();
      final id = baris?['id'] as String?;
      if (id == null || id.isEmpty) {
        throw StateError(
          'Baris penyewa platform tidak ada. Jalankan bagian '
          '"KaataGo membukukan dirinya sendiri" di JALANKAN-INI.sql.',
        );
      }
      _id = id;
      return id;
    } finally {
      // Kegagalan tidak boleh menetap: percobaan berikutnya harus
      // benar-benar bertanya lagi, bukan mengulang Future yang sudah
      // gagal karena jaringan sempat putus.
      _berjalan = null;
    }
  }

  /// Hanya untuk tes.
  @visibleForTesting
  static void setUntukTes(String? id) {
    _id = id;
    _berjalan = null;
  }
}

/// Menunggu [RestoPlatform.id] lalu membangun layarnya.
///
/// Dipakai di tempat yang dulu menulis `restoId: kPlatformRestoId`
/// secara harfiah — nilainya kini baru ada sesudah satu permintaan,
/// jadi layarnya tidak bisa dibangun seketika.
class PemuatRestoPlatform extends StatelessWidget {
  const PemuatRestoPlatform({super.key, required this.bangun, this.judul});

  final Widget Function(String restoId) bangun;

  /// Judul untuk layar tunggu dan layar gagal, supaya orang tahu apa
  /// yang sedang dibuka saat jaringannya lambat.
  final String? judul;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<String>(
      future: RestoPlatform.id(),
      builder: (context, snap) {
        if (snap.hasData) return bangun(snap.data!);
        if (snap.hasError) {
          return Scaffold(
            appBar: AppBar(title: Text(judul ?? 'KaataGo')),
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  'Gagal memuat data KaataGo.\n\n${snap.error}',
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          );
        }
        return Scaffold(
          appBar: AppBar(title: Text(judul ?? 'KaataGo')),
          body: const Center(child: CircularProgressIndicator()),
        );
      },
    );
  }
}
