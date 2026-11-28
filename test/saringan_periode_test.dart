import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:pos_app/widgets/saringan_periode.dart';

/// Saringan periode yang bisa DILEPAS, di Pemasukan dan Pengeluaran.
///
/// Saringan yang wajib diisi memaksa orang menebak rentang sebelum ia
/// tahu datanya ada di mana. Dan tanpa tombol lepas, satu-satunya cara
/// kembali melihat seluruhnya adalah mengarang tanggal paling awal —
/// yang menebaknya terlalu pendek menyimpulkan datanya hilang.
void main() {
  // Tanggalnya diformat dalam bahasa Indonesia, sama seperti di
  // aplikasinya — tanpa ini widgetnya melempar sebelum tergambar.
  setUpAll(() => initializeDateFormatting('id_ID', null));

  group('rentangnya inklusif di kedua ujung', () {
    final periode = DateTimeRange(
      start: DateTime(2026, 11, 1),
      end: DateTime(2026, 11, 7),
    );

    test('tanggal awal ikut, sejak lewat tengah malam', () {
      expect(dalamPeriode(DateTime(2026, 11, 1, 0, 0), periode), isTrue);
      expect(dalamPeriode(DateTime(2026, 10, 31, 23, 59), periode), isFalse);
    });

    test('tanggal akhir ikut SELURUHNYA, bukan berhenti dini hari', () {
      // Yang memilih "1–7 November" bermaksud termasuk seluruh tanggal
      // 7. Berhenti di 7 pukul 00:00 membuang satu hari penuh
      // transaksi tanpa memberi tahu siapa pun.
      expect(dalamPeriode(DateTime(2026, 11, 7, 23, 59), periode), isTrue);
      expect(dalamPeriode(DateTime(2026, 11, 8, 0, 0), periode), isFalse);
    });

    test('tanpa periode, semuanya lolos', () {
      expect(dalamPeriode(DateTime(2019, 1, 1), null), isTrue);
      expect(dalamPeriode(DateTime(2030, 1, 1), null), isTrue);
    });
  });

  testWidgets('bisa dilepas kembali ke "Semua data"', (tester) async {
    DateTimeRange? terakhir = DateTimeRange(
      start: DateTime(2026, 11, 1),
      end: DateTime(2026, 11, 7),
    );
    var dilepas = false;

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SaringanPeriode(
          periode: terakhir,
          onGanti: (p) {
            terakhir = p;
            if (p == null) dilepas = true;
          },
        ),
      ),
    ));

    expect(find.byTooltip('Lepas saringan'), findsOneWidget);
    await tester.tap(find.byTooltip('Lepas saringan'));
    await tester.pumpAndSettle();

    expect(dilepas, isTrue);
    expect(terakhir, isNull);
  });

  testWidgets('tanpa saringan, tombol lepasnya tidak ada', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SaringanPeriode(periode: null, onGanti: (_) {}),
      ),
    ));

    expect(find.text('Semua data'), findsOneWidget);
    expect(find.byTooltip('Lepas saringan'), findsNothing);
  });

  group('ekspor mengikuti apa yang terlihat', () {
    // Berkas yang isinya berbeda dari layarnya adalah jebakan: yang
    // menyaring satu bulan berharap mendapat bulan itu, dan yang
    // mendapat tiga tahun tidak akan memeriksanya baris per baris
    // sebelum mengirimkannya ke orang lain.
    test('Pengeluaran mengekspor daftar yang disaring', () {
      final isi =
          File('lib/screens/pengeluaran_screen.dart').readAsStringSync();
      expect(isi, contains('for (final e in _terlihat)'));
      expect(isi, contains("namaPeriode(_periode)"));
      expect(isi, contains('SaringanPeriode('));
    });

    test('Pemasukan mengekspor daftar yang disaring', () {
      final isi =
          File('lib/screens/finance_income_screen.dart').readAsStringSync();
      expect(isi, contains('final pesanan = _pesananTerlihat;'));
      expect(isi, contains('final lain = _lainTerlihat;'));
      expect(isi, contains("namaPeriode(_periode)"));
      expect(isi, contains('SaringanPeriode('));
      // Dan DI BAWAH kartu totalnya: saringan bergaris yang melayang di
      // atas blok gradasi penuh-lebar terlihat seperti dua halaman yang
      // kebetulan bertumpuk.
      expect(isi.indexOf('SaringanPeriode('),
          greaterThan(isi.indexOf("colors: [Color(0xFF10B981)")));
      // Judulnya menyebut periodenya, bukan "semua waktu" yang keliru
      // begitu disaring.
      expect(isi, isNot(contains("'Total Pemasukan (semua waktu)'")));
    });

    test('keduanya memakai saringan yang sama, bukan salinannya', () {
      expect(File('lib/widgets/saringan_periode.dart').existsSync(), isTrue);
      for (final f in ['pengeluaran_screen', 'finance_income_screen']) {
        final isi = File('lib/screens/$f.dart').readAsStringSync();
        expect(isi, contains("import '../widgets/saringan_periode.dart';"),
            reason: f);
        expect(isi, isNot(contains('showDateRangePicker')), reason: f);
      }
    });
  });
}
