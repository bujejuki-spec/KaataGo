import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Tombol tutup layar pelanggan harus benar-benar melakukan sesuatu.
///
/// ── Yang dilaporkan ──────────────────────────────────────────────────
///
/// Tombol silang di layar pelanggan ditekan, dan tidak terjadi apa pun.
///
/// ── Sebabnya ─────────────────────────────────────────────────────────
///
/// Tombolnya memanggil `Navigator.maybePop`. Cangkang menu MENGGANTI
/// isinya saat sebuah menu dibuka — tidak menumpuk — jadi layar ini
/// tidak punya rute di bawahnya dan tidak ada yang bisa di-pop.
///
/// Itu lebih buruk daripada tidak ada tombol sama sekali: yang
/// menekannya menyimpulkan aplikasinya menggantung.
///
/// Dijaga dengan membaca sumbernya, bukan dengan membangun layarnya:
/// layar pelanggan butuh AuthProvider, aliran realtime, dan merchant
/// yang termuat — membangun semuanya cuma untuk memeriksa satu
/// pemanggilan akan gagal karena hal yang tidak ada hubungannya.
void main() {
  late String sumber;
  late String cangkang;

  setUpAll(() {
    sumber = File('lib/screens/customer_display_screen.dart')
        .readAsStringSync()
        .split('\n')
        .where((b) => !b.trimLeft().startsWith('//'))
        .join('\n');
    cangkang = File('lib/widgets/cangkang_menu.dart').readAsStringSync();
  });

  test('tombol silang tidak lagi memanggil maybePop', () {
    expect(sumber.contains('maybePop'), isFalse,
        reason: 'maybePop tidak melakukan apa-apa di dalam cangkang menu');
  });

  test('tombol silang membuka Kasir / Input Pesanan', () {
    expect(sumber, contains("bukaMenu('Kasir / Input Pesanan'"));
    expect(sumber, contains('PosHomeScreen()'));
  });

  test('ada jalan cadangan saat layarnya rute biasa', () {
    // Di ponsel layar ini didorong sebagai rute biasa, dan di sana pop
    // memang benar. Menghapus jalur itu akan mematahkan yang selama
    // ini tidak bermasalah.
    expect(sumber, contains('canPop()'));
    expect(sumber, contains('pushReplacement'));
  });

  test('cangkang menyediakan bukaMenu dan menandai menunya', () {
    expect(cangkang, contains('void bukaMenu('));
    // Tanpa _tandai, orangnya berpindah layar sementara sorotan di rel
    // tertinggal di menu sebelumnya.
    final isi = cangkang.substring(cangkang.indexOf('void bukaMenu('));
    expect(isi.substring(0, isi.indexOf('}')), contains('_tandai(judul)'));
  });

  test('tombolnya masih ada dan masih pudar', () {
    // Layar yang menghadap pelanggan tidak boleh menawarkan tombol
    // yang mengajak ditekan.
    expect(sumber, contains('Icons.close'));
    expect(sumber, contains('Tutup layar pelanggan'));
    expect(sumber, contains('opacity: 0.35'));
  });
}
