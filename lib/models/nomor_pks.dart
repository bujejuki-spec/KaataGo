/// Satu nomor PKS (Perjanjian Kerja Sama) yang pernah diterbitkan.
///
/// Bentuknya `0042/PKS-KTG/0137/2026`:
///
///   - `0042` nomor urut dalam tahun itu, reset tiap tahun
///   - `PKS-KTG` tetap, penanda dokumen KaataGo
///   - `0137` nomor urut yang tidak pernah reset
///   - `2026` tahun terbit, waktu Jakarta
class NomorPks {
  final String id;

  /// Nomor lengkapnya, sebagaimana tersimpan.
  ///
  /// Dibaca apa adanya, tidak disusun ulang dari [urut] dan [tahun]:
  /// yang tertulis di dokumen adalah teks ini, dan teks itu tidak boleh
  /// berubah karena formatnya kelak disesuaikan.
  final String nomor;

  final int urut;
  final int urutGlobal;
  final int tahun;

  final String restoId;

  /// Nama merchant SAAT nomornya terbit.
  ///
  /// Disalin, bukan dibaca ulang: merchant bisa berganti nama, dokumen
  /// yang sudah ditandatangani tidak.
  final String namaMerchant;

  final String? catatan;

  final bool batal;
  final String? alasanBatal;

  final String? diterbitkanOleh;
  final DateTime diterbitkanPada;
  final DateTime? dibatalkanPada;

  const NomorPks({
    required this.id,
    required this.nomor,
    required this.urut,
    required this.urutGlobal,
    required this.tahun,
    required this.restoId,
    required this.namaMerchant,
    this.catatan,
    this.batal = false,
    this.alasanBatal,
    this.diterbitkanOleh,
    required this.diterbitkanPada,
    this.dibatalkanPada,
  });

  factory NomorPks.fromMap(Map<String, dynamic> map) => NomorPks(
        id: map['id'].toString(),
        nomor: map['nomor'] as String,
        urut: (map['urut'] as num?)?.toInt() ?? 0,
        urutGlobal: (map['urut_global'] as num?)?.toInt() ?? 0,
        tahun: (map['tahun'] as num?)?.toInt() ?? 0,
        restoId: map['resto_id'].toString(),
        namaMerchant: (map['nama_merchant'] as String?)?.trim().isEmpty ?? true
            ? '(tanpa nama)'
            : map['nama_merchant'] as String,
        catatan: (map['catatan'] as String?)?.trim().isEmpty ?? true
            ? null
            : (map['catatan'] as String).trim(),
        batal: map['batal'] == true,
        alasanBatal: map['alasan_batal'] as String?,
        diterbitkanOleh: map['diterbitkan_oleh'] as String?,
        diterbitkanPada:
            DateTime.parse(map['created_at'].toString()).toLocal(),
        dibatalkanPada: map['dibatalkan_pada'] == null
            ? null
            : DateTime.parse(map['dibatalkan_pada'].toString()).toLocal(),
      );
}
