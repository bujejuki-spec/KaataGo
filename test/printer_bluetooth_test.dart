import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pos_app/screens/printer_screen.dart';
import 'package:pos_app/models/receipt_data.dart';
import 'package:pos_app/utils/cetak_bluetooth.dart';
import 'package:pos_app/utils/katalog_menu.dart';

void main() {
  _render();

  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('printer yang dipilih merchant', () {
    test('belum ada printer berarti null, bukan nilai bawaan', () async {
      expect(await CetakBluetooth.tersimpan(), isNull);
    });

    test('lebar kertasnya ikut tersimpan', () async {
      // Lebar kertas bukan hiasan: 80 mm yang disimpan sebagai 58
      // membuat separuh kanan struknya hilang tanpa satu pun galat.
      await CetakBluetooth.simpan(
          mac: 'DC:0D:30:11:22:33', nama: 'RPP02N', lebarMm: 80);

      final p = await CetakBluetooth.tersimpan();
      expect(p?.mac, 'DC:0D:30:11:22:33');
      expect(p?.nama, 'RPP02N');
      expect(p?.lebarMm, 80);
    });

    test('dilepas berarti benar-benar hilang', () async {
      await CetakBluetooth.simpan(
          mac: 'AA:BB:CC:DD:EE:FF', nama: 'Printer Meja', lebarMm: 58);
      await CetakBluetooth.lupakan();

      // Menyisakan MAC-nya saja sudah cukup untuk membuat struk
      // berikutnya mencoba printer yang sengaja dilepas merchant.
      expect(await CetakBluetooth.tersimpan(), isNull);
    });
  });

  group('kegagalan dikembalikan, bukan dilempar', () {
    // Ini yang menjaga struk tetap keluar.
    //
    // Dilempar, kegagalan menyambung printer menggagalkan seluruh
    // pemanggilnya — dan pemanggilnya adalah alur pembayaran. Pelanggan
    // yang sudah membayar lalu melihat layar galat karena printer di
    // belakang kasir mati adalah akibat yang jauh lebih buruk daripada
    // struk yang tidak tercetak.
    test('cetakStruk menyebut alasannya saat belum ada printer', () async {
      final galat = await CetakBluetooth.cetakStruk(ReceiptData(
        restoName: 'Warung Maman',
        reference: 'TRX-001',
        dateTime: DateTime(2026, 12, 4),
        lines: const [
          ReceiptLine(
              name: 'Kopi', quantity: 1, unitPrice: 10000, subtotal: 10000)
        ],
        total: 10000,
      ));
      expect(galat, isNotNull);
      expect(galat, contains('Belum ada printer'));
    });

    test('cetakUji juga tidak melempar saat belum ada printer', () async {
      expect(await CetakBluetooth.cetakUji(), contains('Belum ada printer'));
    });
  });

  group('menu Printer terdaftar', () {
    // KaataGo Admin sengaja tidak diperiksa: perannya tidak ada di
    // katalogMenu sama sekali — lihat catatan di berkas itu. Yang
    // mengatur akses menu tidak diberi cara mengunci dirinya sendiri.
    for (final peran in ['owner', 'admin', 'kasir']) {
      test('peran $peran bisa dikunci-buka KaataGo Admin', () {
        expect(katalogMenu[peran], contains('Printer'));
      });
    }

    test('peran yang tidak memegang uang tidak diberi menunya', () {
      // Waiters dan HR tidak pernah mencetak struk. Menu yang muncul
      // tapi tidak pernah dipakai cuma menambah yang harus dibaca
      // orang yang sedang mencari menu lain.
      expect(katalogMenu['chef'], isNot(contains('Printer')));
      expect(katalogMenu['hr'], isNot(contains('Printer')));
    });
  });
}

/// Layarnya terender, dan itu bukan sepele.
///
/// Di dalam pengujian tidak ada plugin Bluetooth sama sekali, jadi
/// setiap panggilannya melempar MissingPluginException — persis seperti
/// yang terjadi di perangkat yang Bluetooth-nya bermasalah. Yang dijaga
/// di sini adalah layarnya tetap berdiri dan menyebutkan keadaannya,
/// bukan menampilkan layar merah.
void _render() {
  group('layar Printer', () {
    // Plugin Bluetooth-nya dipalsukan di sini.
    //
    // Tanpa ini layarnya berhenti di pemuat yang berputar — panggilan
    // kanalnya tidak pernah dijawab siapa pun di dalam pengujian — dan
    // pemeriksaan luber di bawah cuma memeriksa satu lingkaran
    // berputar, bukan daftar printer yang jadi pokok layarnya.
    setUp(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
              const MethodChannel('groons.web.app/print'), (panggilan) async {
        switch (panggilan.method) {
          case 'ispermissionbluetoothgranted':
          case 'bluetoothenabled':
            return true;
          case 'pairedbluetooths':
            // Nama panjang disengaja: nama pendek tidak pernah
            // meluberkan baris, jadi tidak membuktikan apa pun.
            return [
              'Printer Kasir Depan Meja Satu RPP02N#DC:0D:30:11:22:33',
              'XP-58IIH#AA:BB:CC:DD:EE:FF',
            ];
          default:
            return null;
        }
      });
      addTearDown(() => TestDefaultBinaryMessengerBinding
          .instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
              const MethodChannel('groons.web.app/print'), null));
    });

    for (final lebar in [320.0, 1024.0]) {
      testWidgets('berdiri di lebar ${lebar.toInt()} tanpa luber',
          (tester) async {
        SharedPreferences.setMockInitialValues({});
        tester.view.physicalSize = Size(lebar, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(const MaterialApp(home: PrinterScreen()));
        // pump() berulang, bukan pumpAndSettle(): layar ini bisa
        // berhenti pada pemuat yang berputar terus, dan pumpAndSettle
        // menunggu animasi itu diam — yang tidak akan pernah terjadi.
        for (var i = 0; i < 6; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }

        expect(tester.takeException(), isNull);
        // Daftarnya benar-benar sampai ke layar, bukan berhenti di
        // pemuat.
        expect(find.text('XP-58IIH'), findsOneWidget);
        expect(find.textContaining('RPP02N'), findsOneWidget);
        expect(find.byType(CircularProgressIndicator), findsNothing);
      });
    }
  });
}
