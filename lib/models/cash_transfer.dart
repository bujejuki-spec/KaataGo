/// Satu perpindahan uang tunai ke rekening.
///
/// Bukan pemasukan dan bukan pengeluaran: jumlah uang merchant tidak
/// berubah sepeser pun, cuma tempatnya yang pindah.
class CashTransfer {
  final String id;
  final String restoId;
  final int amount;

  /// Bukti transfernya, base64 — boleh kosong.
  final String? proofBase64;

  final String? note;

  /// Email yang memindahkan. Riwayatnya dibaca untuk mencari orang,
  /// dan email yang mereka kenali.
  final String createdBy;
  final DateTime createdAt;

  const CashTransfer({
    required this.id,
    required this.restoId,
    required this.amount,
    this.proofBase64,
    this.note,
    required this.createdBy,
    required this.createdAt,
  });

  Map<String, dynamic> toMap() => {
        'resto_id': restoId,
        'amount': amount,
        if (proofBase64 != null) 'proof_base64': proofBase64,
        if (note != null && note!.isNotEmpty) 'note': note,
        'created_by': createdBy,
      };

  factory CashTransfer.fromMap(Map<String, dynamic> map) => CashTransfer(
        id: map['id']?.toString() ?? '',
        restoId: map['resto_id']?.toString() ?? '',
        amount: (map['amount'] as num?)?.toInt() ?? 0,
        proofBase64: map['proof_base64'] as String?,
        note: map['note'] as String?,
        createdBy: map['created_by']?.toString() ?? '',
        createdAt:
            DateTime.tryParse(map['created_at']?.toString() ?? '')?.toUtc() ??
                DateTime.now().toUtc(),
      );
}
