import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../theme.dart';

/// Saringan periode yang bisa DILEPAS.
///
/// ── Kenapa boleh kosong ──────────────────────────────────────────────
///
/// Saringan yang wajib diisi memaksa orang menebak rentang sebelum ia
/// tahu datanya ada di mana. Yang baru membuka layarnya ingin melihat
/// semuanya dulu, baru mempersempit — bukan sebaliknya.
///
/// Karena itu keadaan awalnya "Semua data", dan melepasnya kembali
/// cukup satu ketukan. Tanpa tombol lepas, satu-satunya cara kembali
/// melihat seluruhnya adalah memilih rentang yang mengarang tanggal
/// paling awal — dan yang menebaknya terlalu pendek menyimpulkan
/// datanya hilang.
///
/// Ditulis sekali, dipakai Pemasukan dan Pengeluaran: dua saringan yang
/// ditulis terpisah akan berbeda suatu saat, dan yang memakainya di
/// layar sebelah mengira bedanya berarti sesuatu.
class SaringanPeriode extends StatelessWidget {
  /// Null berarti tidak disaring — seluruh data.
  final DateTimeRange? periode;

  final ValueChanged<DateTimeRange?> onGanti;

  /// Tanggal terjauh yang boleh dipilih. Bawaannya hari ini.
  final DateTime? paling;

  const SaringanPeriode({
    super.key,
    required this.periode,
    required this.onGanti,
    this.paling,
  });

  Future<void> _pilih(BuildContext context) async {
    final batas = paling ?? DateTime.now();
    final hasil = await showDateRangePicker(
      context: context,
      firstDate: DateTime(batas.year - 3),
      lastDate: batas,
      initialDateRange: periode,
      helpText: 'Pilih periode',
    );
    if (hasil != null) onGanti(hasil);
  }

  @override
  Widget build(BuildContext context) {
    final fmt = DateFormat('d MMM yyyy', 'id_ID');
    final muted = KaataTheme.mutedOf(context);
    final aktif = periode != null;

    return Material(
      color: KaataTheme.surfaceOf(context),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _pilih(context),
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: aktif
                  ? KaataTheme.brandOf(context)
                  : KaataTheme.borderOf(context),
            ),
          ),
          child: Row(
            children: [
              Icon(Icons.event_outlined,
                  size: 18, color: aktif ? KaataTheme.brandOf(context) : muted),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  aktif
                      ? '${fmt.format(periode!.start)} – ${fmt.format(periode!.end)}'
                      : 'Semua data',
                  style: TextStyle(
                    fontWeight: aktif ? FontWeight.w600 : FontWeight.normal,
                    color: aktif ? null : muted,
                  ),
                ),
              ),
              if (aktif)
                IconButton(
                  icon: const Icon(Icons.close, size: 18),
                  tooltip: 'Lepas saringan',
                  onPressed: () => onGanti(null),
                )
              else
                Icon(Icons.expand_more, size: 18, color: muted),
            ],
          ),
        ),
      ),
    );
  }
}

/// Apakah sebuah waktu masuk dalam periode ini.
///
/// Ujung akhirnya INKLUSIF: orang yang memilih "1–7 November" bermaksud
/// termasuk seluruh tanggal 7, bukan berhenti di tengah malam awalnya.
bool dalamPeriode(DateTime waktu, DateTimeRange? periode) {
  if (periode == null) return true;

  // Dibandingkan sebagai TANGGAL, bukan sebagai instan.
  //
  // Dulu fungsi ini membangun batasnya dengan `DateTime(...)` — waktu
  // lokal — lalu memakai isBefore. Tapi isBefore membandingkan instan,
  // bukan angka di kalender, dan yang masuk ke sini adalah hasil
  // `toWib()`: waktu yang sudah digeser +7 jam tapi MASIH BERLABEL UTC.
  // Dart lalu menyamakan keduanya ke instan, batas lokalnya bergeser
  // −7 jam lagi, dan jendelanya meleset tujuh jam.
  //
  // Yang terlihat: saringan 19 Des memulangkan nol transaksi padahal
  // hari itu ada 14, sementara saringan 20 Des ikut menyeret seluruh
  // 19 Des. Angkanya salah tanpa berbunyi, di layar yang dipakai
  // mencocokkan uang.
  //
  // Membandingkan komponen tanggalnya kebal terhadap label waktu mana
  // pun, dan memang itu arti saringan rentang tanggal: hari apa, bukan
  // instan ke berapa.
  DateTime hari(DateTime d) => DateTime.utc(d.year, d.month, d.day);

  final tanggal = hari(waktu);
  return !tanggal.isBefore(hari(periode.start)) &&
      !tanggal.isAfter(hari(periode.end));
}

/// Potongan nama berkas untuk periode ini.
String namaPeriode(DateTimeRange? periode) {
  if (periode == null) return 'semua';
  final f = DateFormat('yyyyMMdd');
  return '${f.format(periode.start)}-${f.format(periode.end)}';
}
