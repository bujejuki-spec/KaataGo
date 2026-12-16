import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Transfer Saldo Cash memindahkan uang, bukan mengeluarkannya.
///
/// Jumlah uang merchant tidak berubah sepeser pun — cuma tempatnya.
/// Mencatatnya sebagai pengeluaran akan menurunkan total saldo untuk
/// uang yang masih utuh, dan yang membaca angkanya mengira ada uang
/// yang keluar.
void main() {
  final layar =
      File('lib/screens/transfer_saldo_cash_screen.dart').readAsStringSync();
  final helper = File('lib/utils/saldo_merchant.dart').readAsStringSync();
  final sql = File('supabase/transfer_saldo_cash.sql').readAsStringSync();

  test('totalnya tetap: satu kantong berkurang, satunya bertambah', () {
    expect(helper, contains('cash: masukTunai - keluarTunai - dipindah'));
    expect(
        helper, contains('nonCash: masukNonTunai - keluarNonTunai + dipindah'));
    // Dan BUKAN dicatat sebagai pengeluaran.
    expect(layar, isNot(contains('ExpenseRepository')));
  });

  test('buktinya opsional, dan dikatakan opsional', () {
    // Tombol tanpa keterangan membuat orang mengira ia wajib, lalu
    // membatalkan pencatatan karena belum sempat memfoto.
    expect(sql, contains('proof_base64 text'));
    expect(sql, isNot(contains('proof_base64 text not null')));
    expect(layar, contains("'Opsional'"));
    expect(layar, contains("'Bukti transfer'"));
    // Dan di ATAS kolom catatan: di bawahnya ia terdorong keluar layar
    // begitu papan ketik terbuka, dan yang tidak terlihat sama saja
    // dengan tidak ada.
    expect(layar.indexOf("'Bukti transfer'"),
        lessThan(layar.indexOf("labelText: 'Catatan (opsional)'")));
  });

  test('tanpa persetujuan, tapi jejaknya disebut', () {
    for (final kata in ['approve', 'setujui', 'menunggu persetujuan']) {
      expect(layar.toLowerCase(), isNot(contains(kata)), reason: kata);
    }
    // Siapa yang memindahkan ada di tiap baris riwayat, bukan di balik
    // ketukan — itu satu-satunya hal yang dicari orang di sini.
    expect(sql, contains('created_by text not null'));
    expect(layar, contains('transfer.createdBy'));
  });

  test('tidak bisa memindahkan lebih dari yang dipegang', () {
    // Saldo tunai yang berbunyi minus adalah angka yang tidak mungkin,
    // dan yang membacanya akan mengira aplikasinya rusak.
    expect(layar, contains('if (n > widget.saldoCash)'));
  });

  test('layar yang belum dijalankan SQL-nya tetap bisa dibuka', () {
    // Tabelnya baru; proyek yang belum menjalankan SQL-nya tidak boleh
    // kehilangan seluruh layar saldo karena satu query gagal.
    final potong = helper.substring(helper.indexOf('CashTransferRepository'));
    expect(potong, contains('} catch (_) {'));
  });

  test('menunya terdaftar di aplikasi dan di konsol web', () {
    final hub = File('lib/screens/owner_home_screen.dart').readAsStringSync();
    expect(hub, contains("title: 'Transfer Saldo Cash'"));
    expect(hub, contains('destination: () => const TransferSaldoCashScreen()'));
    final web = File('lib/screens/web_menu.dart').readAsStringSync();
    expect(web, contains("judul: 'Transfer Saldo Cash'"));
  });
}
