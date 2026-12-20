// Pemilih bank: bercari, bukan digulir.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_app/utils/daftar_bank.dart';
import 'package:pos_app/widgets/pemilih_cari.dart';

Widget _bungkus(Widget anak) => MaterialApp(
      home: Scaffold(body: Material(child: anak)),
    );

/// Master palsu: daftar bank kini datang dari basis data, jadi tes
/// widget memasok sendiri pilihannya alih-alih meminjam daftar di kode
/// yang sudah tidak ada.
const _bankUji = <String>[
  'BCA',
  'BNI',
  'BRI',
  'BSI',
  'CIMB Niaga',
  'Mandiri',
  'Permata',
];

const _sandiUji = <String, String>{
  'BCA': '014',
  'BNI': '009',
  'BRI': '002',
  'BSI': '451',
  'CIMB Niaga': '022',
  'Mandiri': '008',
  'Permata': '013',
};

void main() {
  // Sandi bank datang dari master, bukan dari kode. Tes yang memeriksa
  // keterangan "Kode 014" harus memasangnya sendiri.
  setUp(() => pasangMasterBank(
      {for (final b in _bankUji) b: _sandiUji[b]}));
  tearDown(kembalikanMasterBawaan);

  testWidgets('mengetik menyaring daftarnya', (tester) async {
    String? dipilih;
    await tester.pumpWidget(_bungkus(PemilihCari(
      pilihan: _bankUji,
      judul: 'Pilih Bank',
      label: const Text('Bank'),
      onPilih: (v) => dipilih = v,
    )));

    await tester.tap(find.byType(InkWell).first);
    await tester.pumpAndSettle();
    // Seluruh daftar terbuka lebih dulu.
    expect(find.text('BCA'), findsOneWidget);

    await tester.enterText(find.byType(TextField).first, 'mand');
    await tester.pumpAndSettle();
    expect(find.text('BCA'), findsNothing);

    await tester.tap(find.textContaining('Mandiri').first);
    await tester.pumpAndSettle();
    expect(dipilih, contains('Mandiri'));
  });

  testWidgets('yang diawali kata carinya didahulukan', (tester) async {
    // Mengetik "bca" harus menaruh "BCA" di baris pertama, bukan di
    // bawah bank lain yang kebetulan memuat huruf-huruf itu di tengah
    // namanya.
    await tester.pumpWidget(_bungkus(PemilihCari(
      pilihan: const ['Bank Lain BCA Syariah', 'BCA'],
      judul: 'Pilih Bank',
      label: const Text('Bank'),
      onPilih: (_) {},
    )));

    await tester.tap(find.byType(InkWell).first);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'bca');
    await tester.pumpAndSettle();

    final baris = tester.widgetList<ListTile>(find.byType(ListTile)).toList();
    expect((baris.first.title! as Text).data, 'BCA');
  });

  testWidgets('tidak ada yang cocok dikatakan, bukan daftar kosong',
      (tester) async {
    await tester.pumpWidget(_bungkus(PemilihCari(
      pilihan: _bankUji,
      judul: 'Pilih Bank',
      label: const Text('Bank'),
      onPilih: (_) {},
    )));

    await tester.tap(find.byType(InkWell).first);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'zzzz');
    await tester.pumpAndSettle();
    expect(find.textContaining('Tidak ada yang cocok'), findsOneWidget);
  });

  testWidgets('ikut validator Form yang memuatnya', (tester) async {
    final kunci = GlobalKey<FormState>();
    await tester.pumpWidget(_bungkus(Form(
      key: kunci,
      child: PemilihCari(
        pilihan: _bankUji,
        judul: 'Pilih Bank',
        label: const Text('Bank'),
        onPilih: (_) {},
        validator: (v) =>
            (v == null || v.isEmpty) ? 'Pilih banknya dulu' : null,
      ),
    )));

    expect(kunci.currentState!.validate(), isFalse);
    await tester.pumpAndSettle();
    expect(find.text('Pilih banknya dulu'), findsOneWidget);
  });

  testWidgets('kode bank tampil dan ikut dicari', (tester) async {
    // Sebagian orang hafal kodenya dan bukan namanya.
    await tester.pumpWidget(_bungkus(PemilihCari(
      pilihan: _bankUji,
      judul: 'Pilih Bank',
      label: const Text('Bank'),
      onPilih: (_) {},
      keterangan: (b) {
        final k = kodeBank(b);
        return k == null ? null : 'Kode $k';
      },
    )));

    await tester.tap(find.byType(InkWell).first);
    await tester.pumpAndSettle();
    expect(find.text('Kode 014'), findsOneWidget);

    await tester.enterText(find.byType(TextField).first, '014');
    await tester.pumpAndSettle();
    expect(find.text('BCA'), findsOneWidget);
    expect(find.text('Mandiri'), findsNothing);
  });
}
