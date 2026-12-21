import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../utils/daftar_bank.dart';

/// Master Bank — daftar bank yang bisa dipilih merchant.
///
/// Sumbernya tabel `bank_codes`, diurus dari KaataGo Admin. Daftar bank
/// berubah karena merger, ganti nama, dan bank baru — bukan karena
/// aplikasinya berubah, jadi menanamkannya di APK berarti satu bank
/// ganti nama menuntut rilis baru dan pemasangan ulang di tiap merchant.
///
/// ── Tidak ada daftar bawaan di kode ──────────────────────────────────
///
/// Masternya satu-satunya sumber. Yang ada cuma dua lapis, dan
/// keduanya master yang sama:
///
///   1. salinan pembacaan terakhir yang berhasil, tersimpan di
///      perangkat — bukan daftar tandingan, melainkan master itu
///      sendiri, supaya pemilik yang sedang luring tetap bisa memilih
///      bank;
///   2. basis data.
///
/// Dibaca dari belakang ke depan. Pembacaan yang GAGAL tidak menyentuh
/// apa pun: yang sudah terpasang tetap dipakai. Tapi pembacaan yang
/// BERHASIL dan pulang kosong diteruskan apa adanya — master yang
/// sengaja dikosongkan sebelum Get Latest memang kosong, dan
/// menyembunyikannya cuma membuat layar rekening berbohong.
class BankRepository {
  BankRepository({SupabaseClient? client})
      : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  static const _kunciSimpanan = 'master_bank_v1';

  /// Memuat masternya: salinan lokal dulu, lalu basis data.
  ///
  /// Tidak pernah melempar. Yang memanggilnya adalah layar yang sedang
  /// dibuka orang, dan daftar bank yang gagal disegarkan bukan alasan
  /// untuk menggagalkan layarnya.
  Future<void> muat() async {
    await _dariSimpanan();
    await _dariServer();
  }

  Future<void> _dariSimpanan() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final mentah = prefs.getString(_kunciSimpanan);
      if (mentah == null) return;
      final peta = (jsonDecode(mentah) as Map).map(
        (k, v) => MapEntry(k as String, v as String?),
      );
      pasangMasterBank(peta);
    } catch (_) {
      // Salinan yang rusak dibiarkan; daftar bawaan tetap bekerja.
    }
  }

  Future<void> _dariServer() async {
    try {
      final rows = await _client
          .from('bank_codes')
          .select('nama, sandi')
          .eq('aktif', true)
          // `ascending` WAJIB disebut: default supabase-dart adalah
          // MENURUN, jadi `.order('nama')` saja memberi Z-A — daftar bank
          // yang dimulai dari UOB, dan tidak ada galat yang menyebutkannya.
          .order('nama', ascending: true);

      final peta = <String, String?>{
        for (final r in rows) (r['nama'] as String): r['sandi'] as String?,
      };

      // Kosong pun dipasang dan disimpan: itu keadaan master yang
      // sebenarnya, bukan kegagalan. Yang gagal tertangkap `catch` di
      // bawah dan tidak pernah sampai ke sini.
      pasangMasterBank(peta);

      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kunciSimpanan, jsonEncode(peta));
    } catch (_) {
      // Luring, atau servernya sedang tidak bisa dihubungi. Yang sudah
      // terpasang tetap dipakai.
    }
  }

  /// Seluruh baris master, termasuk yang dimatikan — untuk KaataGo Admin.
  Future<List<Map<String, dynamic>>> semua() async {
    final rows = await _client
        .from('bank_codes')
        .select('id, nama, sandi, bic, aktif')
        .order('nama', ascending: true);
    return [for (final r in rows) Map<String, dynamic>.from(r as Map)];
  }

  Future<void> simpan({
    String? id,
    required String nama,
    String? sandi,
    String? bic,
    required bool aktif,
  }) async {
    final data = {
      'nama': nama.trim(),
      'sandi': (sandi?.trim().isEmpty ?? true) ? null : sandi!.trim(),
      'bic': (bic?.trim().isEmpty ?? true) ? null : bic!.trim().toUpperCase(),
      'aktif': aktif,
    };
    if (id == null) {
      await _client.from('bank_codes').insert(data);
    } else {
      await _client.from('bank_codes').update(data).eq('id', id);
    }
  }

  /// Berhenti ditawarkan, jejaknya tetap.
  ///
  /// Dipakai untuk bank yang sudah tidak dilayani tapi masih ingin
  /// terlihat di master.
  Future<void> setAktif(String id, bool aktif) async {
    await _client.from('bank_codes').update({'aktif': aktif}).eq('id', id);
  }

  /// Menghapus satu baris master.
  ///
  /// Aman terhadap rekening merchant yang sudah ada: rekening menyimpan
  /// NAMA banknya, bukan tautan ke baris ini, dan `daftarBankUntuk`
  /// menyisipkan nama tersimpan yang tidak ada di daftar — jadi
  /// menyunting rekening lama tidak diam-diam mengganti banknya.
  Future<void> hapus(String id) async {
    await _client.from('bank_codes').delete().eq('id', id);
  }

  /// Mengosongkan seluruh master.
  ///
  /// Alurnya: dikosongkan, lalu Get Latest mengisinya ulang dari sumber.
  /// Di antara keduanya aplikasi TIDAK kehilangan daftarnya — master
  /// yang kosong diabaikan `pasangMasterBank`, dan daftar bawaan di
  /// kode yang dipakai.
  Future<int> kosongkan() async {
    // Saringannya sengaja ditulis, bukan dihilangkan: PostgREST menolak
    // DELETE tanpa saringan, dan `not.is.null` atas kunci primer cocok
    // ke seluruh baris tanpa mengandaikan isinya.
    final rows = await _client
        .from('bank_codes')
        .delete()
        .not('id', 'is', null)
        .select('id');
    return (rows as List).length;
  }
}
