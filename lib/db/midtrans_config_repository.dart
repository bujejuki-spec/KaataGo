import 'package:supabase_flutter/supabase_flutter.dart';

/// Setelan Midtrans yang boleh disunting dari KaataGo Admin.
///
/// Isinya cuma bank mana yang ditawarkan, dan itu disengaja.
///
/// Midtrans dalam pemakaian kita cuma punya SATU nilai: Server Key. Ia
/// bukan penanda melainkan kunci — yang memegangnya bisa menagih dan
/// membatalkan atas nama KaataGo — jadi tempatnya Supabase Secrets,
/// bukan sebuah layar. Tidak ada Client Key, Partner ID, atau Channel ID
/// seperti di GDCPay yang standarnya SNAP.
///
/// Alamat API-nya juga tidak di sini: Midtrans cuma punya dua, keduanya
/// tetap, dan yang dipakai diturunkan dari awalan Server Key.
class KonfigMidtrans {
  /// Bank yang ditawarkan ke merchant saat meminta VA tagihan.
  final Set<String> bankAktif;

  /// Cara tagihan diterbitkan: `core` (nomor VA) atau `payment_link`.
  ///
  /// Akun Midtrans yang Core API-nya belum dibuka menolak SETIAP kanal
  /// dengan 402 — bank apa pun, bahkan GoPay, bahkan pada payload
  /// minimal dari dokumentasi mereka sendiri. Yang masih bisa dipakai
  /// di akun seperti itu adalah Payment Link, dan jalurnya disimpan
  /// sebagai setelan supaya merchant selalu melihat hal yang sama,
  /// bukan nomor VA sekali dan tautan di lain waktu.
  final String jalur;

  bool get lewatTautan => jalur == 'payment_link';

  final DateTime? updatedAt;
  final String? updatedBy;

  const KonfigMidtrans({
    this.bankAktif = const {
      'BCA',
      'BNI',
      'BRI',
      'CIMB',
      'PERMATA',
      'BSI',
      'MANDIRI',
    },
    this.jalur = 'core',
    this.updatedAt,
    this.updatedBy,
  });

  /// Seluruh bank yang didukung Midtrans, berikut namanya untuk layar.
  ///
  /// MANDIRI ikut meski bukan VA melainkan Bill Payment: yang diberikan
  /// ke pembayar adalah kode biller dan kode bayar, bukan satu nomor
  /// rekening. Bedanya ditangani kode, tapi bagi yang menyetel ia tetap
  /// "bank yang bisa dipakai bayar".
  static const Map<String, String> semuaBank = {
    'BCA': 'BCA',
    'BNI': 'BNI',
    'BRI': 'BRI',
    'CIMB': 'CIMB Niaga',
    'PERMATA': 'Permata',
    'BSI': 'BSI',
    'MANDIRI': 'Mandiri (Bill Payment)',
  };

  KonfigMidtrans copyWith({Set<String>? bankAktif, String? jalur}) =>
      KonfigMidtrans(
        bankAktif: bankAktif ?? this.bankAktif,
        jalur: jalur ?? this.jalur,
        updatedAt: updatedAt,
        updatedBy: updatedBy,
      );

  static KonfigMidtrans fromMap(Map<String, dynamic> m) => KonfigMidtrans(
        bankAktif: m['bank_aktif'] == null
            ? const KonfigMidtrans().bankAktif
            : (m['bank_aktif'] as List).map((e) => e as String).toSet(),
        jalur: (m['jalur'] as String?) ?? 'core',
        updatedAt: m['updated_at'] == null
            ? null
            : DateTime.tryParse(m['updated_at'] as String)?.toLocal(),
        updatedBy: m['updated_by'] as String?,
      );
}

class MidtransConfigRepository {
  SupabaseClient get _db => Supabase.instance.client;

  Future<KonfigMidtrans> baca() async {
    final r = await _db.from('midtrans_config').select().maybeSingle();
    if (r == null) return const KonfigMidtrans();
    return KonfigMidtrans.fromMap(r);
  }

  /// Hanya UPDATE, tidak pernah INSERT.
  ///
  /// Barisnya tepat satu dan sudah dibuat berkas SQL-nya. Tabelnya pun
  /// tidak punya kebijakan INSERT, jadi menambah baris akan ditolak
  /// server — ini bukan sekadar kesepakatan di sisi aplikasi.
  Future<void> simpan(KonfigMidtrans k, {String? oleh}) async {
    if (k.bankAktif.isEmpty) {
      // Dijaga di sini juga, bukan hanya di database: merchant yang
      // menekan minta VA lalu tidak melihat satu pun pilihan bank tidak
      // punya cara apa pun untuk tahu sebabnya.
      throw ArgumentError('Minimal satu bank harus aktif.');
    }
    await _db.from('midtrans_config').update({
      'bank_aktif': k.bankAktif.toList(),
      'updated_at': DateTime.now().toUtc().toIso8601String(),
      'updated_by': oleh,
    }).eq('id', true);
  }
}
