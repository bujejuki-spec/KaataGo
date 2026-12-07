import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../models/billing.dart';

final _rupiah =
    NumberFormat.currency(locale: 'id_ID', symbol: 'Rp ', decimalDigits: 0);
final _tanggal = DateFormat('d MMMM yyyy', 'id_ID');

/// Dokumen tagihan biaya layanan aplikasi, untuk disimpan dan dikirim.
///
/// Judulnya ikut keadaan tagihannya — lihat [_judul]. Yang lunas jadi
/// "Bukti Pembayaran Biaya Layanan Aplikasi"; yang belum tetap
/// "Tagihan", karena bukti pembayaran untuk uang yang belum masuk bisa
/// dipakai membuktikan pembayaran yang tidak pernah terjadi.
///
/// Nomor Virtual Account tidak pernah ikut, lunas atau belum. Di
/// dokumen bertuliskan "Lunas" ia undangan untuk mentransfer dua kali;
/// di dokumen tagihan ia nomor yang bisa sudah kedaluwarsa saat
/// kertasnya dibaca, dan transfer ke VA mati tidak pernah sampai
/// sekaligus tidak pernah ditolak di tempat.
///
/// [rincian] mengisi tabel Description / Biaya / QTY / Total. Ia hanya
/// dicetak kalau berjumlah sama dengan yang ditagihkan — lihat
/// [RincianTagihan.cocokDengan].
///
/// Harga daftar dan potongannya ditulis terpisah, bukan langsung
/// nettonya. Bagian keuangan resto mencocokkan angka ini dengan harga
/// yang disepakati, dan netto tanpa rinciannya membuat mereka mengira
/// harganya berubah diam-diam.
Future<void> cetakInvoiceLangganan({
  required BillingInvoice invoice,
  required String restoName,
  int listPrice = 0,
  String? discountLabel,
  RincianTagihan rincian = RincianTagihan.kosong,
}) async {
  final regular = await PdfGoogleFonts.notoSansRegular();
  final bold = await PdfGoogleFonts.notoSansBold();

  // Logonya boleh gagal dimuat tanpa menjatuhkan strukmya. Bukti bayar
  // yang tidak terbit karena satu gambar tidak ada adalah kehilangan
  // yang jauh lebih besar daripada kepala surat tanpa logo.
  pw.MemoryImage? logo;
  try {
    final data = await rootBundle.load('assets/icon/kaata_icon.png');
    logo = pw.MemoryImage(data.buffer.asUint8List());
  } catch (_) {
    logo = null;
  }

  final potongan = listPrice > invoice.amount ? listPrice - invoice.amount : 0;

  final doc = pw.Document();
  doc.addPage(
    pw.Page(
      pageTheme: pw.PageTheme(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(38),
        theme: pw.ThemeData.withFont(base: regular, bold: bold),
      ),
      build: (context) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  if (logo != null) ...[
                    pw.ClipRRect(
                      horizontalRadius: 7,
                      verticalRadius: 7,
                      child: pw.Image(logo, width: 34, height: 34),
                    ),
                    pw.SizedBox(width: 10),
                  ],
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text('KaataGo',
                          style: pw.TextStyle(
                              fontSize: 22, fontWeight: pw.FontWeight.bold)),
                      pw.SizedBox(height: 2),
                      pw.Text(_judul(invoice),
                          style: const pw.TextStyle(
                              fontSize: 11, color: PdfColors.grey700)),
                    ],
                  ),
                ],
              ),
              if (_lunas(invoice))
                pw.Container(
                  padding: const pw.EdgeInsets.symmetric(
                      horizontal: 12, vertical: 6),
                  decoration: pw.BoxDecoration(
                    color: PdfColors.green50,
                    borderRadius: pw.BorderRadius.circular(6),
                    border: pw.Border.all(color: PdfColors.green400),
                  ),
                  child: pw.Text('LUNAS',
                      style: pw.TextStyle(
                          fontSize: 12,
                          fontWeight: pw.FontWeight.bold,
                          color: PdfColors.green800)),
                )
              else
                pw.Container(
                  padding: const pw.EdgeInsets.symmetric(
                      horizontal: 12, vertical: 6),
                  decoration: pw.BoxDecoration(
                    color: PdfColors.orange50,
                    borderRadius: pw.BorderRadius.circular(6),
                    border: pw.Border.all(color: PdfColors.orange400),
                  ),
                  child: pw.Text('BELUM DIBAYAR',
                      style: pw.TextStyle(
                          fontSize: 12,
                          fontWeight: pw.FontWeight.bold,
                          color: PdfColors.orange800)),
                ),
            ],
          ),
          pw.SizedBox(height: 22),
          pw.Divider(color: PdfColors.grey300),
          pw.SizedBox(height: 14),
          _baris('Nomor Tagihan', invoice.id),
          _baris('Merchant', restoName),
          _baris(
              'Periode',
              '${_tanggal.format(invoice.periodStart)} — '
                  '${_tanggal.format(invoice.periodEnd)}'),
          _baris('Jatuh Tempo', _tanggal.format(invoice.dueDate)),
          if (invoice.confirmedAt != null)
            _baris('Dibayar', _tanggal.format(invoice.confirmedAt!)),
          if (rincian.cocokDengan(invoice.grossAmount ?? invoice.amount)) ...[
            pw.SizedBox(height: 18),
            _tabelRincian(rincian),
          ],
          pw.SizedBox(height: 18),
          pw.Container(
            padding: const pw.EdgeInsets.all(14),
            decoration: pw.BoxDecoration(
              color: PdfColors.grey100,
              borderRadius: pw.BorderRadius.circular(8),
            ),
            child: pw.Column(
              children: [
                if (listPrice > 0) ...[
                  _hitung('Harga langganan', _rupiah.format(listPrice)),
                  if (potongan > 0)
                    _hitung(discountLabel ?? 'Potongan',
                        '-${_rupiah.format(potongan)}'),
                  pw.SizedBox(height: 6),
                  pw.Divider(color: PdfColors.grey400),
                  pw.SizedBox(height: 6),
                ],
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Text(_lunas(invoice) ? 'Total Dibayar' : 'Total Tagihan',
                        style: pw.TextStyle(
                            fontSize: 13, fontWeight: pw.FontWeight.bold)),
                    pw.Text(_rupiah.format(invoice.amount),
                        style: pw.TextStyle(
                            fontSize: 16, fontWeight: pw.FontWeight.bold)),
                  ],
                ),
              ],
            ),
          ),
          pw.Spacer(),
          pw.Text(
            'Dokumen ini dibuat otomatis oleh aplikasi KaataGo dan sah '
            'tanpa tanda tangan.',
            style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey600),
          ),
        ],
      ),
    ),
  );

  await Printing.layoutPdf(
    onLayout: (format) async => doc.save(),
    name: 'KaataGo-${invoice.id}.pdf',
  );
}

pw.Widget _baris(String label, String nilai) => pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: 7),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.SizedBox(
            width: 120,
            child: pw.Text(label,
                style: const pw.TextStyle(
                    fontSize: 10.5, color: PdfColors.grey700)),
          ),
          pw.Expanded(
            child: pw.Text(nilai,
                style: pw.TextStyle(
                    fontSize: 10.5, fontWeight: pw.FontWeight.bold)),
          ),
        ],
      ),
    );

pw.Widget _hitung(String label, String nilai) => pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: 5),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(label, style: const pw.TextStyle(fontSize: 11)),
          pw.Text(nilai, style: const pw.TextStyle(fontSize: 11)),
        ],
      ),
    );

bool _lunas(BillingInvoice invoice) =>
    invoice.status == InvoiceStatus.paid ||
    invoice.status == InvoiceStatus.waived;

/// Judul dokumennya, menurut sudah dibayar atau belum.
///
/// "Bukti Pembayaran" HANYA untuk yang sudah lunas, dan pembedaan ini
/// bukan kerewelan bahasa.
///
/// Dokumen bertuliskan "Bukti Pembayaran Biaya Layanan Aplikasi" adalah
/// dokumen yang menyatakan uangnya sudah diterima. Diterbitkan untuk
/// tagihan yang belum dibayar, ia bisa dipakai membuktikan pembayaran
/// yang tidak pernah terjadi — kepada kami, kepada pemeriksa pajak,
/// atau kepada siapa pun yang memintanya. Yang menandatanganinya
/// KaataGo, lewat baris "sah tanpa tanda tangan" di bawah.
///
/// Jadi yang belum lunas tetap disebut Tagihan. Isinya sama, rinciannya
/// sama; yang berbeda cuma apa yang dokumennya akui tentang dirinya.
String _judul(BillingInvoice invoice) => _lunas(invoice)
    ? 'Bukti Pembayaran Biaya Layanan Aplikasi'
    : 'Tagihan Biaya Layanan Aplikasi';

/// Tabel rincian: Description, Biaya, QTY, Total.
///
/// Dipanggil hanya kalau rinciannya berjumlah sama dengan tagihannya —
/// lihat [RincianTagihan.cocokDengan].
///
/// Tarif yang berubah di tengah periode, atau tarif persen, memberi
/// lebih dari satu baris. Barisnya ditulis semua, dan TIDAK diringkas
/// jadi satu rata-rata: angka rata-rata yang ditulis di kolom "Biaya"
/// tidak pernah dibebankan kepada satu transaksi pun, dan merchant yang
/// mengalikannya dengan QTY akan mendapat angka yang bukan totalnya.
pw.Widget _tabelRincian(RincianTagihan rincian) {
  const abu = PdfColors.grey300;

  pw.Widget sel(String teks, {bool tebal = false, bool kanan = false}) =>
      pw.Padding(
        padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: pw.Text(
          teks,
          textAlign: kanan ? pw.TextAlign.right : pw.TextAlign.left,
          style: pw.TextStyle(
            fontSize: 10.5,
            fontWeight: tebal ? pw.FontWeight.bold : pw.FontWeight.normal,
          ),
        ),
      );

  return pw.Table(
    border: pw.TableBorder.all(color: abu),
    columnWidths: const {
      0: pw.FlexColumnWidth(4),
      1: pw.FlexColumnWidth(2),
      2: pw.FlexColumnWidth(1.2),
      3: pw.FlexColumnWidth(2),
    },
    children: [
      pw.TableRow(
        decoration: const pw.BoxDecoration(color: PdfColors.grey100),
        children: [
          sel('Description', tebal: true),
          sel('Biaya', tebal: true, kanan: true),
          sel('QTY', tebal: true, kanan: true),
          sel('Total', tebal: true, kanan: true),
        ],
      ),
      for (final b in rincian.baris)
        pw.TableRow(children: [
          sel('Biaya Layanan Aplikasi'),
          sel(_rupiah.format(b.biaya), kanan: true),
          sel('${b.jumlah}', kanan: true),
          sel(_rupiah.format(b.subtotal), kanan: true),
        ]),
      if (!rincian.seragam)
        pw.TableRow(
          decoration: const pw.BoxDecoration(color: PdfColors.grey100),
          children: [
            sel('Jumlah', tebal: true),
            sel('', kanan: true),
            sel('${rincian.transaksi}', tebal: true, kanan: true),
            sel(_rupiah.format(rincian.total), tebal: true, kanan: true),
          ],
        ),
    ],
  );
}
