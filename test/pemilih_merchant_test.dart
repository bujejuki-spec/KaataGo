import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_app/models/restaurant.dart';
import 'package:pos_app/theme.dart';
import 'package:pos_app/widgets/pemilih_merchant.dart';

/// Memilih merchant harus bisa DICARI.
///
/// Dropdown menampilkan seluruh merchant sebagai satu gulungan panjang.
/// Dengan ratusan merchant — yang memang jadi tujuan KaataGo —
/// menemukan satu nama berarti menggulir melewati semuanya, tanpa satu
/// pun cara mempersempitnya.
void main() {
  List<Restaurant> resto(int n) => [
        for (var i = 0; i < n; i++)
          Restaurant(id: 'r$i', name: 'Merchant Nomor $i', address: '-'),
      ];

  Widget bungkus(Widget anak) => MaterialApp(
        theme: KaataTheme.light(),
        home: Scaffold(
            body: Padding(padding: const EdgeInsets.all(16), child: anak)),
      );

  testWidgets('mengetik nama mempersempit daftarnya', (tester) async {
    String? dipilih;
    await tester.pumpWidget(bungkus(
      StatefulBuilder(
        builder: (c, set) => PemilihMerchant(
          label: 'Merchant',
          pilihan: resto(30),
          terpilih: dipilih,
          onPilih: (v) => set(() => dipilih = v),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.byType(PemilihMerchant));
    await tester.pumpAndSettle();
    expect(find.text('Pilih Merchant'), findsOneWidget);

    await tester.enterText(find.byType(TextField).first, 'Nomor 27');
    await tester.pumpAndSettle();

    expect(find.text('Merchant Nomor 27'), findsOneWidget);
    expect(find.text('Merchant Nomor 1'), findsNothing);

    await tester.tap(find.text('Merchant Nomor 27'));
    await tester.pumpAndSettle();

    expect(dipilih, 'r27');
    // Dan namanya terbaca di kolomnya, bukan cuma id-nya.
    expect(find.text('Merchant Nomor 27'), findsOneWidget);
  });

  testWidgets('yang tidak cocok dikatakan, bukan daftar kosong',
      (tester) async {
    await tester.pumpWidget(bungkus(
      PemilihMerchant(
        label: 'Merchant',
        pilihan: resto(5),
        terpilih: null,
        onPilih: (_) {},
      ),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.byType(PemilihMerchant));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'zzz');
    await tester.pumpAndSettle();

    // Daftar kosong tanpa kalimat terbaca sebagai gagal memuat.
    expect(find.textContaining('Tidak ada merchant bernama'), findsOneWidget);
  });

  testWidgets('saat sedang menyimpan, tidak bisa dibuka', (tester) async {
    await tester.pumpWidget(bungkus(
      const PemilihMerchant(
        label: 'Merchant',
        pilihan: [],
        terpilih: null,
        onPilih: null,
      ),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.byType(PemilihMerchant));
    await tester.pumpAndSettle();
    expect(find.text('Pilih Merchant'), findsNothing);
  });
}
