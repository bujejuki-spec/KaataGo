import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:pos_app/screens/transfer_saldo_cash_screen.dart';
import 'package:pos_app/theme.dart';

/// Baris bukti transfer harus benar-benar TERGAMBAR.
///
/// Ia terpasang di kode sejak awal, tapi melempar "BoxConstraints
/// forces an infinite width" saat tata letak — dan di build rilis,
/// widget yang melempar digambar sebagai kotak kosong. Tidak ada cara
/// membedakannya dari widget yang memang tidak ditulis kecuali dengan
/// merendernya di dalam tes.
///
/// Dua kali dilaporkan "tidak ada" sebelum penyebabnya ketemu, dan dua
/// kali saya memperbaiki hal yang salah: pertama memindahkannya ke atas
/// kolom catatan, lalu membuang Expanded dari dalamnya.
void main() {
  setUpAll(() => initializeDateFormatting('id_ID', null));

  testWidgets('baris bukti transfer tergambar di dialog sungguhan',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: KaataTheme.dark(),
      home: Builder(
        builder: (ctx) => Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () => showDialog<bool>(
                context: ctx,
                useRootNavigator: false,
                builder: (_) =>
                    const DialogTransferSaldo(restoId: 'r1', saldoCash: 909456),
              ),
              child: const Text('Buka'),
            ),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Buka'));
    await tester.pumpAndSettle();

    // Inilah yang menangkapnya: tata letak yang melempar.
    expect(tester.takeException(), isNull);
    expect(find.text('Bukti transfer'), findsOneWidget);
    expect(find.text('Opsional'), findsOneWidget);
  });
}
