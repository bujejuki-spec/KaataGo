import 'package:flutter/widgets.dart';

import '../utils/akses_menu.dart';
import '../utils/menu_dimatikan.dart';
import 'badged_hub_tile.dart';
import 'hub_group_tile.dart';
import 'hub_menu_tile.dart';
import 'inbox_tile.dart';

/// Apakah sebuah kartu menu akan benar-benar tampil.
///
/// Tiap kartu sudah menyembunyikan dirinya sendiri saat aksesnya
/// dicabut. Yang tidak ikut hilang adalah JARAK di sekelilingnya: tata
/// letaknya menyisipkan pemisah di antara kartu, dan pemisah milik
/// kartu yang menghilang tetap berdiri — meninggalkan lubang selebar
/// dua jarak di tengah daftar.
///
/// Lubang itu bukan sekadar kurang rapi. Ia terbaca sebagai menu yang
/// gagal dimuat, dan yang membacanya akan menutup lalu membuka
/// aplikasinya untuk memastikan.
///
/// Yang tidak dikenali dianggap tampil — sama seperti seluruh fitur
/// akses menu, yang tidak jelas jatuh ke "boleh".
bool tileTerlihat(BuildContext context, Widget tile) {
  if (tile is HubMenuTile) {
    return menuMerchantAktif(tile.title) &&
        bolehLihatMenu(context, tile.title);
  }
  if (tile is BadgedHubTile) {
    return menuMerchantAktif(tile.title) &&
        bolehLihatMenu(context, tile.title);
  }
  if (tile is HubGroupTile) return tile.terlihat(context);
  return true;
}

/// Kartu yang tersisa sesudah yang dicabut dibuang, berikut jaraknya.
List<Widget> tileTampak(BuildContext context, List<Widget> tiles) =>
    [for (final t in tiles) if (tileTerlihat(context, t)) t];

/// Kartu yang tersisa, berikut jaraknya disisipkan SESUDAH penyaringan.
///
/// Beranda yang menuliskan jaraknya sendiri di antara kartu punya
/// masalah yang tidak terlihat sampai ada menu yang dicabut UAM:
/// kartunya hilang, tapi dua `SizedBox` pengapitnya tetap tinggal.
/// Yang terlihat lubang selebar dua kali jarak biasa — dan itu terbaca
/// sebagai kartu yang gagal dimuat, bukan sebagai kartu yang memang
/// tidak boleh dilihat.
///
/// Jaraknya disisipkan di sini, sesudah yang dicabut dibuang, jadi tidak
/// ada beranda yang perlu ingat menyaring sendiri — dan tidak ada yang
/// bisa lupa.
List<Widget> tileBerjarak(
  BuildContext context,
  List<Widget> tiles, {
  double jarak = 12,
}) {
  final tampak = tileTampak(context, tiles);
  return [
    for (var i = 0; i < tampak.length; i++) ...[
      if (i > 0) SizedBox(height: jarak),
      tampak[i],
    ],
  ];
}

/// Judul sebuah kartu menu, kalau ia memang kartu menu.
String? judulTile(Widget tile) {
  if (tile is HubMenuTile) return tile.title;
  if (tile is BadgedHubTile) return tile.title;
  if (tile is HubGroupTile) return tile.title;
  // InboxTile membangun HubMenuTile di dalam build-nya, jadi tipenya
  // tidak cocok — judulnya tetap sama di mana pun ia dirender.
  if (tile is InboxTile) return 'Kotak Masuk';
  return null;
}

/// Kartu di dalam sebuah KELOMPOK, urut menaik menurut namanya.
///
/// Hanya di dalam kelompok, bukan di halaman awal. Di halaman awal
/// urutannya punya arti — yang paling sering dipakai ditaruh paling
/// atas, dan mengurutkannya A–Z akan mendorong Kasir ke tengah daftar
/// hanya karena namanya berawalan K.
///
/// Di dalam kelompok arti itu hilang: isinya sudah satu bidang, dan
/// yang membukanya mencari satu nama tertentu. Daftar yang urutannya
/// mengikuti urutan penulisan di kode memaksa dia membaca semuanya.
///
/// Yang bukan kartu menu dibiarkan di tempatnya — pemisah dan jarak
/// tidak punya nama untuk diurutkan.
List<Widget> urutNamaMenu(List<Widget> tiles) {
  final berjudul = <Widget>[];
  final lainnya = <Widget>[];
  for (final t in tiles) {
    (judulTile(t) == null ? lainnya : berjudul).add(t);
  }
  berjudul.sort((a, b) => judulTile(a)!
      .toLowerCase()
      .compareTo(judulTile(b)!.toLowerCase()));
  return [...berjudul, ...lainnya];
}
