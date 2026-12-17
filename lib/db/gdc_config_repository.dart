import 'package:supabase_flutter/supabase_flutter.dart';

/// Konfigurasi GDCPay yang boleh disunting dari KaataGo Admin.
///
/// HANYA penanda dan alamat. Dua kunci sungguhan — Client Secret dan
/// private key RSA — tidak pernah lewat sini dan tetap di Supabase
/// Secrets. Yang memegang Client Secret bisa menandatangani transaksi
/// apa pun atas nama KaataGo, dan kunci yang bisa dibaca dari layar
/// bukan lagi kunci.
class KonfigGdc {
  /// Alamat GDC. Hanya domain gdc.co.id yang diterima — dijaga CHECK di
  /// database DAN diperiksa ulang di edge function.
  ///
  /// Batasan itu bukan kerewelan: alamat yang bisa disunting dari layar
  /// berarti akun super admin yang bocor bisa mengarahkan panggilan
  /// pembayaran ke server penyerang yang menjawab "VA terbit" sambil
  /// mencatat tiap nominal dan nomor tagihan yang lewat.
  final String baseUrl;
  final String clientKey;
  final String partnerId;
  final String channelId;
  final DateTime? updatedAt;
  final String? updatedBy;

  const KonfigGdc({
    this.baseUrl = 'https://neo-sandbox-api.gdc.co.id',
    this.clientKey = '',
    this.partnerId = '',
    this.channelId = '',
    this.updatedAt,
    this.updatedBy,
  });

  bool get sandbox => baseUrl.contains('sandbox');

  /// Lengkap berarti VA sudah bisa diterbitkan — selama kedua kunci di
  /// Secrets juga sudah terpasang, yang tidak bisa diperiksa dari sini.
  bool get lengkap =>
      clientKey.isNotEmpty && partnerId.isNotEmpty && channelId.isNotEmpty;

  static final _alamatSah = RegExp(r'^https://[a-z0-9.-]+\.gdc\.co\.id$');

  /// Kenapa alamatnya tidak bisa disimpan, atau null kalau boleh.
  ///
  /// Diperiksa di sini supaya orangnya tahu sebelum menekan Simpan,
  /// bukan lewat galat constraint database yang berbunyi
  /// "violates check constraint".
  static String? galatAlamat(String alamat) {
    if (alamat.trim().isEmpty) return 'Alamat tidak boleh kosong.';
    if (!alamat.startsWith('https://')) return 'Harus https, bukan http.';
    if (!_alamatSah.hasMatch(alamat.trim())) {
      return 'Hanya alamat di domain gdc.co.id yang diterima.';
    }
    return null;
  }

  KonfigGdc copyWith({
    String? baseUrl,
    String? clientKey,
    String? partnerId,
    String? channelId,
  }) =>
      KonfigGdc(
        baseUrl: baseUrl ?? this.baseUrl,
        clientKey: clientKey ?? this.clientKey,
        partnerId: partnerId ?? this.partnerId,
        channelId: channelId ?? this.channelId,
        updatedAt: updatedAt,
        updatedBy: updatedBy,
      );

  factory KonfigGdc.fromMap(Map<String, dynamic> map) => KonfigGdc(
        baseUrl:
            map['base_url'] as String? ?? 'https://neo-sandbox-api.gdc.co.id',
        clientKey: map['client_key'] as String? ?? '',
        partnerId: map['partner_id'] as String? ?? '',
        channelId: map['channel_id'] as String? ?? '',
        updatedAt: map['updated_at'] == null
            ? null
            : DateTime.tryParse(map['updated_at'] as String),
        updatedBy: map['updated_by'] as String?,
      );
}

/// Pembaca dan penulis gdc_config.
///
/// RLS tabelnya hanya mengizinkan super admin, dan TIDAK ada kebijakan
/// baca untuk umum — berbeda dari setelan_platform yang kebijakan
/// bacanya `true` dan karenanya terbaca siapa pun yang memegang anon
/// key. Jadi repositori ini akan gagal, bukan mengembalikan data, kalau
/// dipanggil oleh peran lain.
class GdcConfigRepository {
  final SupabaseClient _client;

  GdcConfigRepository([SupabaseClient? client])
      : _client = client ?? Supabase.instance.client;

  Future<KonfigGdc> baca() async {
    final row = await _client
        .from('gdc_config')
        .select('base_url, client_key, partner_id, channel_id, '
            'updated_at, updated_by')
        .eq('id', true)
        .maybeSingle();
    if (row == null) return const KonfigGdc();
    return KonfigGdc.fromMap(Map<String, dynamic>.from(row));
  }

  /// Menyimpan. Hanya UPDATE: barisnya sudah ada dan memang cuma boleh
  /// satu, jadi tabelnya tidak punya kebijakan INSERT sama sekali.
  Future<void> simpan(KonfigGdc konfig, {String? oleh}) async {
    final galat = KonfigGdc.galatAlamat(konfig.baseUrl);
    if (galat != null) throw Exception(galat);

    await _client.from('gdc_config').update({
      'base_url': konfig.baseUrl.trim(),
      'client_key': konfig.clientKey.trim(),
      'partner_id': konfig.partnerId.trim(),
      'channel_id': konfig.channelId.trim(),
      'updated_at': DateTime.now().toUtc().toIso8601String(),
      'updated_by': oleh,
    }).eq('id', true);
  }
}
