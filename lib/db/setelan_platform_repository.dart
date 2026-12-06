import 'package:supabase_flutter/supabase_flutter.dart';

import '../utils/tautan_meja.dart';

/// Setelan milik KaataGo sendiri, bukan milik merchant mana pun.
///
/// Dibaca siapa pun — termasuk sebelum login — dan hanya bisa diubah
/// KaataGo Admin. Penjaganya ada di basis data, bukan di sini.
class SetelanPlatformRepository {
  final _client = Supabase.instance.client;

  /// Tautan situs yang dipakai kalau basis data belum bisa dibaca.
  ///
  /// Tidak pernah jadi kosong. Layar Tentang KaataGo dibuka dari halaman
  /// login, sering tanpa sinyal yang bagus — dan tombol "Situs KaataGo"
  /// yang tidak bisa ditekan karena gagal memuat alamatnya lebih buruk
  /// daripada membuka alamat yang barangkali sudah sedikit tua.
  ///
  /// ── Diturunkan dari [kAlamatWeb], bukan ditulis lagi ───────────────
  ///
  /// Landing page sekarang ikut dibangun bersama konsolnya dan terbit
  /// di `<alamat web>/landing-page/`. Menuliskannya lagi di sini
  /// berarti dua alamat yang harus setuju selamanya — dan yang satu
  /// pasti tertinggal saat pindah ke kaatago.app.
  ///
  /// Jadi ia mengikuti: ganti `WEB_BASE_URL`, tautan ini ikut.
  ///
  /// Dan nilai di BASIS DATA yang berlaku, bukan yang di sini; ini cuma
  /// cadangan saat basis datanya belum terbaca. Semaiannya memakai
  /// `on conflict do nothing`, jadi baris yang sudah ada TIDAK ikut
  /// berubah — nilainya harus diubah dari Superadmin → Setelan
  /// Platform, atau dengan `supabase/tautan_situs_ke_landing_page.sql`.
  static const tautanSitusBawaan = '${kAlamatWeb}landing-page/';

  static const _kunciTautanSitus = 'tautan_situs';

  /// Jawaban terakhir, supaya membuka layar Tentang berkali-kali tidak
  /// berarti bertanya ke server berkali-kali untuk hal yang jarang sekali
  /// berubah.
  static String? _ingatan;

  Future<String> tautanSitus() async {
    final ingat = _ingatan;
    if (ingat != null) return ingat;
    try {
      final baris = await _client
          .from('setelan_platform')
          .select('nilai')
          .eq('kunci', _kunciTautanSitus)
          .maybeSingle();
      final nilai = baris?['nilai']?.toString().trim();
      if (nilai != null && tautanSah(nilai)) {
        return _ingatan = nilai;
      }
    } catch (_) {
      // Jatuh ke bawaan — lihat catatan di tautanSitusBawaan.
    }
    return tautanSitusBawaan;
  }

  Future<void> simpanTautanSitus(String tautan, {String? oleh}) async {
    final bersih = tautan.trim();
    if (!tautanSah(bersih)) {
      throw const FormatException(
          'Tautannya harus diawali https:// dan tidak boleh berisi spasi.');
    }
    await _client.from('setelan_platform').upsert({
      'kunci': _kunciTautanSitus,
      'nilai': bersih,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
      'updated_by': oleh,
    });
    _ingatan = bersih;
  }

  // ── Nomor WhatsApp KaataGo Admin ───────────────────────────────────

  /// Nomor yang dipakai kalau basis datanya belum bisa dibaca.
  ///
  /// Sama alasannya dengan tautan situs: tombol "Chat KaataGo Admin"
  /// yang mati karena gagal memuat nomornya lebih buruk daripada nomor
  /// yang barangkali sudah tua.
  static const nomorWhatsAppBawaan = '6287761875706';

  static const _kunciWhatsApp = 'whatsapp_admin';

  static String? _ingatanWa;

  Future<String> nomorWhatsApp() async {
    final ingat = _ingatanWa;
    if (ingat != null) return ingat;
    try {
      final baris = await _client
          .from('setelan_platform')
          .select('nilai')
          .eq('kunci', _kunciWhatsApp)
          .maybeSingle();
      final nilai = baris?['nilai']?.toString().trim();
      if (nilai != null && nomorSah(nilai)) return _ingatanWa = nilai;
    } catch (_) {
      // Jatuh ke bawaan.
    }
    return nomorWhatsAppBawaan;
  }

  Future<void> simpanNomorWhatsApp(String nomor, {String? oleh}) async {
    final bersih = rapikanNomor(nomor);
    if (!nomorSah(bersih)) {
      throw const FormatException(
          'Nomornya harus angka saja dan diawali 62, mis. 6281316090867.');
    }
    await _client.from('setelan_platform').upsert({
      'kunci': _kunciWhatsApp,
      'nilai': bersih,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
      'updated_by': oleh,
    });
    _ingatanWa = bersih;
  }

  /// Bentuk yang dimengerti wa.me: angka saja, diawali kode negara.
  ///
  /// `08…` dan `+62…` diterima lalu diperbaiki, bukan ditolak — itu dua
  /// cara paling lazim orang menuliskan nomornya, dan menolaknya cuma
  /// memaksa orang menebak bentuk yang benar.
  static String rapikanNomor(String nomor) {
    var n = nomor.replaceAll(RegExp(r'[^0-9+]'), '');
    if (n.startsWith('+')) n = n.substring(1);
    if (n.startsWith('0')) n = '62${n.substring(1)}';
    return n;
  }

  static bool nomorSah(String nomor) =>
      RegExp(r'^62[0-9]{8,14}$').hasMatch(nomor);

  /// Sama dengan pemeriksaan di basis data: https, tanpa spasi.
  ///
  /// Diperiksa di dua tempat bukan karena yang satu tidak dipercaya,
  /// melainkan karena keduanya menjawab orang yang berbeda. Basis data
  /// menolak yang lolos; layar ini memberi tahu SEBELUM menyimpan,
  /// dengan kalimat yang bisa dibaca.
  static bool tautanSah(String tautan) {
    final uri = Uri.tryParse(tautan);
    return uri != null &&
        uri.scheme == 'https' &&
        uri.host.isNotEmpty &&
        !tautan.contains(RegExp(r'\s'));
  }
}
