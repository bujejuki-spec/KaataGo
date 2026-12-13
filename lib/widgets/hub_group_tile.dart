import 'package:flutter/material.dart';

import '../theme.dart';
import 'badged_hub_tile.dart';
import 'hub_menu_tile.dart';
import 'responsive.dart';
import 'tampak_menu.dart';
import 'tombol_menu_cangkang.dart';

/// Satu kelompok menu, dibuka sebagai halaman tersendiri.
///
/// Hub dengan belasan menu memaksa orang membaca seluruh daftar tiap
/// kali, karena tidak ada yang menandai di mana satu urusan berakhir.
/// Menumpuknya jadi beberapa pintu membuat halaman awalnya bisa dibaca
/// sekali lihat.
///
/// ── Yang harus ikut naik: penandanya ─────────────────────────────────
///
/// Menyembunyikan menu di balik pintu juga menyembunyikan titik merahnya
/// — dan titik merah itu satu-satunya cara orang tahu ada pengajuan yang
/// menunggu keputusannya tanpa membuka apa pun. Karena itu [loadCount]
/// di sini menjumlahkan penanda seluruh isinya: pintunya sendiri yang
/// memakai bulatan itu.
class HubGroupTile extends StatelessWidget {
  final IconData icon;
  final String title;

  /// Isi kelompoknya, ditulis apa adanya: "Kasir, Pesanan Masuk,
  /// Riwayat". Judul kelompok saja tidak memberi tahu siapa pun apa yang
  /// ada di baliknya, dan pintu yang isinya harus ditebak akan dibuka
  /// satu per satu sampai ketemu.
  final String subtitle;

  final Color color;

  /// Menu di dalamnya. Dibuat lewat fungsi supaya layarnya baru dibangun
  /// saat pintunya benar-benar dibuka.
  final List<Widget> Function() tiles;

  /// Jumlah penanda seluruh isinya. Null berarti tidak ada yang perlu
  /// ditandai.
  final Future<int> Function()? loadCount;

  const HubGroupTile({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.color,
    required this.tiles,
    this.loadCount,
  });

  void _buka(BuildContext context) {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => HubGroupScreen(title: title, tiles: tiles()),
    ));
  }

  /// Judul menu di dalam sebuah kartu, kalau kartunya memang menu.
  static String? _judul(Widget w) {
    if (w is HubMenuTile) return w.title;
    if (w is BadgedHubTile) return w.title;
    return null;
  }

  /// Apakah pintunya akan dipajang.
  ///
  /// Ditanyakan juga oleh tata letak di sekelilingnya: kartu yang
  /// menghilang tapi jaraknya tetap ada meninggalkan lubang di tengah
  /// daftar, dan lubang itu terbaca sebagai menu yang gagal dimuat.
  /// Dipakai PENGGARIS YANG SAMA dengan menunya sendiri: [tileTerlihat].
  ///
  /// Sebelumnya di sini hanya hak akses yang diperiksa, sementara
  /// [tileTerlihat] menyaring menu dengan DUA syarat — `menuMerchantAktif`
  /// dan `bolehLihatMenu`. Kelompok yang seluruh isinya dimatikan lewat
  /// fitur merchant karena itu tetap lolos: Kasir melihat "Keuangan 0",
  /// pintu yang di baliknya tidak ada apa-apa.
  ///
  /// Dua penggaris untuk satu pertanyaan akan berselisih lagi setiap
  /// kali salah satunya ditambah syarat. Sekarang cuma ada satu.
  ///
  /// Harganya: `tiles()` kini selalu dibangun, bukan hanya saat merchant
  /// punya pembatasan. Yang dibangun cuma objek widget-nya — tidak
  /// dirender, tidak membaca jaringan — dan jumlah kelompoknya segelintir.
  bool terlihat(BuildContext context) => _terlihatDari(context, tiles());

  /// Sama, tapi atas daftar yang SUDAH dibangun.
  ///
  /// [build] perlu daftarnya juga, dan memanggil [tiles] dua kali dalam
  /// satu gambar membangun ulang semua kartunya tanpa guna. Dijaga
  /// hub_grouping_test: "boleh dihitung, tapi tidak berkali-kali dalam
  /// satu gambar".
  static bool _terlihatDari(BuildContext context, List<Widget> isi) {
    final menu = [
      for (final w in isi)
        if (_judul(w) != null) w,
    ];
    // Kelompok yang isinya bukan menu sama sekali tidak pernah
    // disembunyikan: yang tidak dikenali jatuh ke "boleh".
    return menu.isEmpty || menu.any((w) => tileTerlihat(context, w));
  }

  @override
  Widget build(BuildContext context) {
    // Pintu yang di baliknya tidak ada apa-apa tidak dipajang.
    //
    // Tiap menu menyembunyikan dirinya sendiri saat aksesnya dicabut,
    // dan itu cukup untuk menunya — tapi kelompoknya tidak ikut tahu.
    // Yang tersisa adalah kartu yang mengundang orang masuk ke halaman
    // kosong, dan halaman kosong tanpa sebab terbaca sebagai aplikasi
    // yang rusak.
    //
    // Yang dihitung hanya kartu yang memang menu. Kelompok yang isinya
    // bukan menu sama sekali — keterangan, pemisah, apa pun — tidak
    // pernah disembunyikan: sama seperti seluruh fitur ini, yang tidak
    // dikenali jatuh ke "boleh".
    //
    // Isinya baru dibangun kalau merchant ini memang punya pembatasan.
    // [tiles] sengaja berupa fungsi supaya isinya tidak dibangun sampai
    // pintunya dibuka; memanggilnya di sini untuk setiap kelompok
    // membatalkan itu. Selama petanya kosong — keadaan setiap merchant
    // yang belum diatur KaataGo Admin — tidak ada yang perlu diperiksa,
    // jadi tidak ada yang dibangun.
    // Dibangun SEKALI, lalu dipakai pemeriksaan tampak dan penyaringan
    // di bawahnya.
    final semua = tiles();
    if (!_terlihatDari(context, semua)) return const SizedBox.shrink();

    // Kelompok yang tersisa satu menu membubarkan dirinya sendiri.
    //
    // Pintu yang di baliknya cuma ada satu kartu menambah satu ketukan
    // tanpa menyembunyikan apa pun: judul kelompoknya dan judul menunya
    // sama-sama harus dibaca, dan yang kedua baru terlihat setelah yang
    // pertama diketuk.
    //
    // Dihitung SESUDAH penyaringan UAM, bukan dari jumlah yang ditulis
    // di beranda. Kelompok bisa berisi tiga menu dan dicabut dua oleh
    // UAM — dan yang tersisa tetap satu pintu berisi satu kartu, persis
    // keadaan yang mau dihindari. Menghitungnya dari kode tidak akan
    // pernah menangkap itu, karena di kode jumlahnya memang tiga.
    final isi = tileTampak(context, semua);

    // Kelompok tanpa isi sama sekali tidak dipajang.
    //
    // Janji itu sudah ditulis di komentar di atas, tapi dulu hanya
    // ditegakkan lewat [terlihat] — yang menjawab "boleh" untuk
    // kelompok kosong, karena yang tidak dikenali memang jatuh ke
    // "boleh". Akibatnya kelompok yang benar-benar tidak berisi apa pun
    // tetap mengundang orang masuk ke halaman kosong.
    if (isi.isEmpty) return const SizedBox.shrink();

    if (isi.length == 1 && _judul(isi.single) != null) {
      return isi.single;
    }

    if (loadCount == null) {
      return HubMenuTile(
        icon: icon,
        title: title,
        subtitle: subtitle,
        color: color,
        onTap: () => _buka(context),
      );
    }
    return BadgedHubTile(
      icon: icon,
      title: title,
      subtitle: subtitle,
      color: color,
      loadCount: loadCount!,
      destination: () => HubGroupScreen(title: title, tiles: tiles()),
    );
  }
}

/// Halaman isi sebuah kelompok menu.
class HubGroupScreen extends StatelessWidget {
  final String title;
  final List<Widget> tiles;

  const HubGroupScreen({super.key, required this.title, required this.tiles});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: KaataTheme.backgroundOf(context),
      appBar: AppBar(
        leading: const TombolMenuCangkang(),
        title: Text(title),
      ),
      // Urut A–Z, hanya di dalam kelompok. Lihat urutNamaMenu().
      body: HubMenuLayout(tiles: urutNamaMenu(tiles)),
    );
  }
}
