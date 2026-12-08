import 'package:flutter_test/flutter_test.dart';
import 'package:pos_app/models/billing.dart';

BillingInvoice _inv(
  String id, {
  required DateTime periode,
  DateTime? tempo,
  InvoiceStatus status = InvoiceStatus.paid,
}) =>
    BillingInvoice(
      id: id,
      restoId: 'r1',
      periodStart: periode,
      periodEnd: periode.add(const Duration(days: 30)),
      dueDate: tempo ?? DateTime(2026, 12, 15),
      amount: 20000,
      status: status,
    );

/// Riwayat tagihan berurutan, periode terbaru di atas.
///
/// ── Yang dilaporkan ──────────────────────────────────────────────────
///
/// Tagihan yang baru saja dibayar muncul di tengah riwayat, bukan di
/// urutan yang masuk akal.
///
/// ── Sebabnya ─────────────────────────────────────────────────────────
///
/// `order by due_date` di query memang benar — sampai dua tagihan punya
/// jatuh tempo yang sama. Di antara keduanya urutannya ditentukan
/// Postgres, yang tidak menjanjikan apa pun, dan daftar yang urutannya
/// berubah-ubah berhenti bisa dibaca sebagai daftar.
void main() {
  test('periode terbaru di atas', () {
    final daftar = [
      _inv('A', periode: DateTime(2026, 9, 1)),
      _inv('B', periode: DateTime(2026, 11, 1)),
      _inv('C', periode: DateTime(2026, 10, 1)),
    ]..sort(urutanTagihanTerbaru);

    expect(daftar.map((t) => t.id), ['B', 'C', 'A']);
  });

  test('jatuh tempo jadi penentu saat periodenya kembar', () {
    final daftar = [
      _inv('A', periode: DateTime(2026, 11, 1), tempo: DateTime(2026, 12, 1)),
      _inv('B', periode: DateTime(2026, 11, 1), tempo: DateTime(2026, 12, 20)),
    ]..sort(urutanTagihanTerbaru);

    expect(daftar.map((t) => t.id), ['B', 'A']);
  });

  test('nomor tagihan jadi pemutus terakhir', () {
    // Tanpa pemutus yang pasti, dua baris yang semua tanggalnya kembar
    // kembali ke urutan yang tidak menentu — persoalannya cuma
    // berpindah lebih dalam, tidak hilang.
    final daftar = [
      _inv('INV-1', periode: DateTime(2026, 11, 1)),
      _inv('INV-3', periode: DateTime(2026, 11, 1)),
      _inv('INV-2', periode: DateTime(2026, 11, 1)),
    ]..sort(urutanTagihanTerbaru);

    expect(daftar.map((t) => t.id), ['INV-3', 'INV-2', 'INV-1']);
  });
}
