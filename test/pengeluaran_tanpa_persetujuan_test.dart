import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Menu Pengeluaran mencatat belanja uang PERUSAHAAN, langsung.
///
/// Petty cash punya alur pengajuan karena uangnya dipegang kasir: yang
/// membelanjakan dan yang mempertanggungjawabkan orang berbeda. Uang
/// perusahaan tidak begitu — meminta yang berwenang menyetujui
/// catatannya sendiri cuma menambah ketukan yang tidak memutuskan apa
/// pun.
void main() {
  final layar = File('lib/screens/pengeluaran_screen.dart').readAsStringSync();

  test('tidak ada alur persetujuan di layarnya', () {
    for (final kata in [
      'approve',
      'setujui',
      'menunggu persetujuan',
      'pending'
    ]) {
      expect(layar.toLowerCase(), isNot(contains(kata.toLowerCase())),
          reason: 'Layar ini sengaja tanpa persetujuan, tapi menyebut "$kata"');
    }
  });

  test('sumbernya cash atau non-cash, bukan petty cash', () {
    // Petty cash dibelanjakan dari Saldo & Pengeluaran, tempat alur
    // persetujuannya hidup. Dua pintu ke kantong yang sama membuat yang
    // satu pasti ketinggalan saat aturannya berubah.
    expect(layar, contains("e.fundSource == 'cash' || e.fundSource == 'bank'"));
    expect(layar, contains("('Cash', 'cash')"));
    expect(layar, contains("('Non-Cash', 'bank')"));
  });

  test('formulirnya satu, dipakai bersama layar Saldo Perusahaan', () {
    // Disalin, keduanya akan berbeda suatu saat: satu mendapat kolom
    // baru, satunya tidak.
    expect(layar, contains('DialogPengeluaran('));
    final saldo =
        File('lib/screens/saldo_perusahaan_screen.dart').readAsStringSync();
    expect(saldo, contains('DialogPengeluaran('));
    expect(File('lib/widgets/dialog_pengeluaran.dart').existsSync(), isTrue);
  });

  test('menunya terdaftar di beranda owner dan punya destination', () {
    final hub = File('lib/screens/owner_home_screen.dart').readAsStringSync();
    expect(hub, contains("title: 'Pengeluaran'"));
    expect(hub, contains('destination: () => const PengeluaranScreen()'));
  });
}
