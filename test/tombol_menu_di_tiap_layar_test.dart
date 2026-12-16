import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Tiap layar yang bisa dibuka dari sidebar harus punya tombol menunya.
///
/// Tanpa itu, membuka menu tersebut mengurung orangnya: layar barunya
/// MENGGANTI beranda (bukan menumpuknya), jadi tidak ada panah kembali
/// — dan tanpa tombol menu, tidak ada satu pun jalan ke menu lain.
/// Itu yang terjadi pada Kotak Masuk: ia bukan `destination:` di daftar
/// kartu melainkan cabang tersendiri di `_entriDari`, jadi ia terlewat
/// saat tombolnya dipasang ke tiga puluh layar lain.
void main() {
  /// Kelas layar yang jadi tujuan sebuah entri sidebar.
  Set<String> tujuanSidebar() {
    final hub = File('lib/screens/owner_home_screen.dart').readAsStringSync();
    // Tiap kelas berakhiran Screen yang disebut di dalam sebuah
    // `destination:`, bukan hanya yang bentuknya `() => const X()`.
    //
    // Pola lama menuntut bentuk itu persis, dan Tagihan Langganan
    // menulisnya bersyarat (`restoId == null ? null : () => ...`) —
    // jadi ia lolos dari penjaga ini DAN dari pemasangan tombolnya.
    // Penjaga yang mengunci satu bentuk penulisan berhenti menjaga
    // bentuk penulisan lain, tanpa bunyi.
    final dari = <String>{};
    for (final m
        in RegExp(r'destination:([\s\S]{0,200}?),\n\s*\)').allMatches(hub)) {
      for (final k
          in RegExp(r'\b([A-Z][A-Za-z0-9]*Screen)\(').allMatches(m.group(1)!)) {
        dari.add(k.group(1)!);
      }
    }
    // Yang tidak lewat daftar kartu: cabang InboxTile di cangkangnya.
    final cangkang = File('lib/widgets/cangkang_menu.dart').readAsStringSync();
    final inbox = cangkang.substring(cangkang.indexOf('w is InboxTile'));
    for (final m in RegExp(r'const ([A-Z][A-Za-z0-9]*Screen)\(')
        .allMatches(inbox.substring(0, inbox.indexOf('tandai:')))) {
      dari.add(m.group(1)!);
    }
    return dari;
  }

  test('semuanya memasang TombolMenuCangkang', () {
    final tujuan = tujuanSidebar();
    // 15, dulu 25: banyak menu dibuang. Angkanya menjaga POLANYA
    // masih cocok, bukan menghitung menu — yang penting ia tidak
    // diam-diam jadi nol.
    expect(tujuan.length, greaterThanOrEqualTo(15),
        reason: 'Polanya tidak lagi cocok; penjaga ini jadi buta.');

    final berkas = <String, String>{};
    for (final f in Directory('lib/screens').listSync()) {
      if (f is! File || !f.path.endsWith('.dart')) continue;
      final isi = f.readAsStringSync();
      for (final k in tujuan) {
        if (RegExp('class $k extends').hasMatch(isi)) berkas[k] = f.path;
      }
    }

    // Layar Pelanggan sengaja tanpa AppBar: ia menghadap PELANGGAN di
    // perangkat kedua, dan menaruh menu merchant di sana berarti
    // memperlihatkan menu itu ke orang luar. Jalan keluarnya tombol
    // kembali Android, yang dibawa cangkang pulang ke Kasir.
    const dikecualikan = {'CustomerDisplayScreen'};

    final tanpaTombol = <String>[];
    for (final e in berkas.entries) {
      if (dikecualikan.contains(e.key)) continue;
      final isi = File(e.value).readAsStringSync();
      if (!isi.contains('TombolMenuCangkang')) tanpaTombol.add(e.key);
    }

    expect(tanpaTombol, isEmpty,
        reason: 'Layar ini dibuka dari sidebar tapi tidak punya tombol '
            'menu — dan tidak punya panah kembali juga: $tanpaTombol');
  });

  test('tombolnya memutuskan sendiri, bukan ditentukan tiap layar', () {
    // Ditentukan per layar, cabang "di luar cangkang" paling mudah
    // terlupa: layar yang sama dibuka dari dua tempat, dan yang satu
    // mendapat tombol yang menutupi judulnya.
    final isi =
        File('lib/widgets/tombol_menu_cangkang.dart').readAsStringSync();
    expect(isi, contains('ModalRoute.of(context)?.canPop'));
    expect(isi, contains('return const BackButton()'));
    expect(isi, contains('CangkangMenu.of(context)'));
    expect(isi, contains('return const SizedBox.shrink()'));
  });
}
