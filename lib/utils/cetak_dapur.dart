import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../widgets/app_toast.dart';
import 'cetak_bluetooth.dart';
import 'pesan_galat.dart';
import 'struk_dapur.dart';

/// Mencetak tiket dapur: printer termal dulu, dialog cetak Android
/// sebagai jalan belakang.
///
/// Susunannya sengaja sama dengan [printReceipt] — printer Bluetooth
/// yang sudah dipasang merchant dipakai lebih dulu, kegagalannya
/// disebutkan sekali, lalu alur bawaan diteruskan. Dapur yang tidak
/// menerima tiketnya karena Bluetooth dimatikan orang lain adalah
/// pesanan yang tidak dimasak, dan itu baru diketahui saat pelanggannya
/// bertanya.
Future<void> cetakTiketDapur(
  BuildContext context, {
  required String? nomor,
  required String referensi,
  required String tipe,
  String? namaPelanggan,
  required DateTime waktu,
  required List<BarisDapur> item,
}) async {
  if (!kIsWeb && await CetakBluetooth.tersimpan() != null) {
    final galat = await CetakBluetooth.cetakDapur(
      nomor: nomor,
      referensi: referensi,
      tipe: tipe,
      namaPelanggan: namaPelanggan,
      waktu: waktu,
      item: item,
    );
    if (galat == null) return;
    if (!context.mounted) return;
    showAppToast(context, '$galat Memakai dialog cetak bawaan.',
        isError: true);
  }

  try {
    final doc = await _dokumen(
      nomor: nomor,
      referensi: referensi,
      tipe: tipe,
      namaPelanggan: namaPelanggan,
      waktu: waktu,
      item: item,
    );
    await Printing.layoutPdf(
      onLayout: (_) => doc.save(),
      name: 'dapur-$referensi',
    );
  } catch (e) {
    if (!context.mounted) return;
    showAppToast(context, 'Gagal mencetak tiket dapur: ${pesanGalat(e)}',
        isError: true);
  }
}

/// Versi PDF-nya, disusun dari baris yang SAMA dengan jalur termal.
///
/// Bukan tata letak kedua yang ditulis sendiri: dua penyusun untuk satu
/// dokumen berarti suatu hari level pedas muncul di kertas termal dan
/// tidak muncul di PDF, dan yang menemukannya juru masak yang sudah
/// menggoreng ayamnya.
Future<pw.Document> _dokumen({
  required String? nomor,
  required String referensi,
  required String tipe,
  String? namaPelanggan,
  required DateTime waktu,
  required List<BarisDapur> item,
}) async {
  final mono = await PdfGoogleFonts.robotoMonoRegular();
  final monoBold = await PdfGoogleFonts.robotoMonoBold();
  final garis = StrukDapur.baris(
    nomor: nomor,
    referensi: referensi,
    tipe: tipe,
    namaPelanggan: namaPelanggan,
    waktu: waktu,
    item: item,
    lebarMm: 58,
  );

  final doc = pw.Document();
  doc.addPage(pw.Page(
    pageFormat: PdfPageFormat(
      58 * PdfPageFormat.mm,
      // Tinggi ditaksir dari jumlah barisnya, bukan dipatok.
      // Dipatok, tiket panjang terpotong di halaman kedua yang tidak
      // pernah ikut tercetak.
      (60 + garis.fold<double>(0, (a, b) => a + (b.besar ? 17 : 11))) *
          PdfPageFormat.point,
      marginAll: 6 * PdfPageFormat.mm,
    ),
    build: (_) => pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: [
        for (final b in garis)
          pw.Container(
            alignment:
                b.tengah ? pw.Alignment.center : pw.Alignment.centerLeft,
            child: pw.Text(
              b.teks,
              style: pw.TextStyle(
                font: b.tebal ? monoBold : mono,
                fontSize: b.besar ? 13 : 8.5,
              ),
            ),
          ),
      ],
    ),
  ));
  return doc;
}
