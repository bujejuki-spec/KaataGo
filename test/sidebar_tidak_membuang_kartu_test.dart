import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Sidebar cangkang membaca TIPE widget di daftar kartu, lewat
/// serangkaian `if (w is X)`. Yang tidak cocok dikembalikan null — dan
/// kartunya hilang dari sidebar tanpa galat, tanpa ruang kosong, tanpa
/// petunjuk apa pun.
///
/// Begitulah Kotak Masuk hilang: [InboxTile] bukan HubMenuTile, ia
/// widget tersendiri yang MERENDER satu. Tiga tes lebar ponsel dan dua
/// puluh tes cangkang semuanya hijau.
void main() {
  test('tiap jenis kartu di beranda owner dikenali sidebar', () {
    final hub = File('lib/screens/owner_home_screen.dart').readAsStringSync();
    final cangkang = File('lib/widgets/cangkang_menu.dart').readAsStringSync();

    // Isi daftar `final kartu = <Widget>[ ... ];`
    final awal = hub.indexOf('final kartu = <Widget>[');
    expect(awal, greaterThan(-1),
        reason: 'Daftar kartunya berganti nama; penjaga ini jadi buta.');
    var i = hub.indexOf('[', awal);
    final mulai = i + 1;
    var dalam = 1;
    i++;
    while (i < hub.length && dalam > 0) {
      if (hub[i] == '[') dalam++;
      if (hub[i] == ']') dalam--;
      i++;
    }
    final daftar = hub.substring(mulai, i - 1);

    // Tiap konstruktor widget yang disebut di dalamnya, pada tingkat
    // mana pun — kartu di dalam grup ikut terbaca.
    final jenis = RegExp(r'\b(?:const )?([A-Z][A-Za-z0-9]*)\(')
        .allMatches(daftar)
        .map((m) => m.group(1)!)
        .toSet();

    // Yang bukan kartu menu: pembungkus tata letak, nilai, dan layar
    // tujuan yang disebut di dalam destination.
    const bukanKartu = {
      'SizedBox',
      'Color',
      'Icons',
      'EdgeInsets',
      'Padding',
      'Future',
      'Text',
      'Icon',
      'Column',
      'Row',
      'Expanded',
      'MaterialPageRoute',
      'BillingScreen',
      'AuthProvider',
    };

    // Repositori yang dipanggil di dalam loadCount sebuah kartu, bukan
    // kartunya sendiri.
    bool repositori(String j) => j.endsWith('Repository');

    final tidakDikenal = <String>[];
    for (final j in jenis) {
      if (bukanKartu.contains(j)) continue;
      if (j.endsWith('Screen')) continue;
      if (repositori(j)) continue;
      // Dikenali kalau cangkangnya benar-benar memeriksa tipenya.
      if (cangkang.contains('w is $j')) continue;
      tidakDikenal.add(j);
    }

    expect(
      tidakDikenal,
      isEmpty,
      reason: 'Kartu jenis ini ada di beranda owner tapi tidak diperiksa '
          '_entriDari di cangkang_menu.dart, jadi ia akan hilang dari '
          'sidebar tanpa bunyi: $tidakDikenal',
    );
  });

  test('penjaga ini benar-benar membaca kartunya', () {
    // Kalau polanya tidak lagi cocok, himpunannya kosong dan tes di
    // atas lolos tanpa memeriksa apa pun.
    final hub = File('lib/screens/owner_home_screen.dart').readAsStringSync();
    expect(hub, contains('HubGroupTile('));
    expect(hub, contains('InboxTile()'));
    final cangkang = File('lib/widgets/cangkang_menu.dart').readAsStringSync();
    for (final j in [
      'HubMenuTile',
      'BadgedHubTile',
      'HubGroupTile',
      'InboxTile'
    ]) {
      expect(cangkang, contains('is $j'), reason: j);
    }
  });
}
