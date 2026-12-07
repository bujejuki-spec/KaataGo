import 'package:flutter/material.dart';

import '../utils/akses_menu.dart';

import '../theme.dart';

import 'count_badge.dart';
import 'language_theme_toggle.dart';
import 'lencana_paket_aktif.dart';

/// A colorful menu row used on "hub" home screens (Super Admin, Finance)
/// — an icon in a soft gradient badge, title/subtitle, and a chevron.
/// Nicer than a plain ListTile-in-a-Card, and each entry can carry its
/// own accent color so the menu doesn't read as one flat block.
class HubMenuTile extends StatelessWidget {
  final IconData icon;
  /// KUNCI hak aksesnya, dan sekaligus label bawaannya.
  ///
  /// Dipakai `bolehLihatMenu` di bawah, dan nilainya tersimpan sebagai
  /// baris di `menu_access` untuk tiap merchant dan tiap peran.
  /// Menggantinya tidak menampilkan galat apa pun -- kartunya cuma
  /// HILANG untuk setiap merchant yang hak aksesnya pernah disetel
  /// menunjuk nama lama.
  ///
  /// Untuk mengubah yang TERLIHAT, pakai [label].
  final String title;

  /// Yang dibaca orang, kalau berbeda dari [title].
  ///
  /// Ada karena satu nama bisa basi tanpa kuncinya ikut berganti:
  /// "Tagihan Langganan" sudah tidak benar sejak tagihan KaataGo
  /// dihitung per transaksi dan bukan per bulan.
  final String? label;

  final String subtitle;
  final Color color;
  final VoidCallback onTap;

  /// Layar tujuannya, kalau memang kartu ini membuka sebuah layar.
  ///
  /// `onTap` saja tidak cukup bagi cangkang menu: ia closure yang
  /// mendorong rutenya sendiri, jadi cangkang tidak tahu layar apa yang
  /// akan dibuka dan tidak bisa menggantinya dengan isi baru tanpa
  /// menumpuk. Akibatnya kartu yang punya `destination` tampil tanpa
  /// tombol kembali sementara yang tidak punya tetap bertombol — dua
  /// perilaku untuk satu ketukan.
  ///
  /// Dibiarkan null untuk kartu yang memang BUKAN pembuka layar, mis.
  /// Keluar.
  final Widget Function()? destination;

  /// Jumlah hal yang menunggu di balik menu ini. Nol atau null berarti
  /// tidak ada penanda sama sekali — bulatan berisi "0" justru menarik
  /// perhatian ke tempat yang tidak perlu didatangi.
  final int badgeCount;

  const HubMenuTile({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    this.label,
    required this.color,
    required this.onTap,
    this.destination,
    this.badgeCount = 0,
  });

  @override
  Widget build(BuildContext context) {
    // Satu tempat untuk seluruh beranda.
    //
    // Tiap kartu menu di aplikasi ini berakhir di sini, termasuk yang
    // berpenanda — jadi menyaringnya di sini berarti tidak ada satu pun
    // layar beranda yang perlu ingat menyaring sendiri, dan tidak ada
    // yang bisa lupa.
    if (!bolehLihatMenu(context, title)) return const SizedBox.shrink();

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              // Penandanya menempel di ikon, bukan di ujung kanan baris.
              // Di ujung kanan ia akan berbaris rapi dengan tanda panah
              // milik setiap kartu dan larut jadi satu kolom seragam; di
              // sini ia justru memotong bentuk yang sudah dikenal mata.
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Container(
                    width: 52,
                    height: 52,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [color, Color.lerp(color, Colors.black, 0.18)!],
                      ),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(icon, color: Colors.white, size: 26),
                  ),
                  if (badgeCount > 0)
                    Positioned(
                      top: -5,
                      right: -6,
                      child: CountBadge(count: badgeCount),
                    ),
                ],
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label ?? title,
                        style: const TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 15.5)),
                    const SizedBox(height: 3),
                    Text(subtitle,
                        style: TextStyle(
                            color: KaataTheme.mutedOf(context),
                            fontSize: 12.5)),
                  ],
                ),
              ),
              Icon(Icons.chevron_right, color: KaataTheme.mutedOf(context)),
            ],
          ),
        ),
      ),
    );
  }
}

/// A soft gradient hero header used at the top of hub home screens —
/// shows the app mark, the employee's name in large text, and a smaller
/// "Role • email" line underneath it.
class HubHeader extends StatelessWidget {
  final Widget logo;
  final String title;
  final String? subtitle;
  final Color colorA;
  final Color colorB;

  /// Ditampilkan di bawah subtitle. Dipakai pemilih resto, yang hanya
  /// muncul untuk akun pemegang lebih dari satu cabang.
  final Widget? trailing;

  /// Tiga tombol tema tepat di bawah barisan "Peran • email".
  ///
  /// Sebelumnya ini satu menu bernama "Tampilan" di antara menu-menu
  /// kerja — padahal ia bukan pekerjaan, cuma kenyamanan melihat. Yang
  /// mencarinya harus menggulir melewati kasir, keuangan, dan
  /// pengelolaan untuk sampai ke sana, dan menemukannya di situ
  /// menyiratkan ia sederajat dengan menutup shift.
  ///
  /// Dimatikan untuk Chef: layarnya tidak memakai header ini, dan
  /// tampilan dapur yang menyala sepanjang hari memang tidak diutak-atik
  /// dari layarnya sendiri.
  final bool tampilkanTema;

  /// Lencana paket langganan, di bawah tombol temanya.
  ///
  /// Dimatikan untuk beranda pelanggan dan KaataGo Admin: yang pertama
  /// bukan merchant, yang kedua justru yang menetapkan paketnya.
  final bool tampilkanPaket;

  const HubHeader({
    super.key,
    required this.logo,
    required this.title,
    required this.colorA,
    required this.colorB,
    this.subtitle,
    this.trailing,
    this.tampilkanTema = false,
    this.tampilkanPaket = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
        width: double.infinity,
        // Padat, bukan menumpuk.
        //
        // Dulu isinya berdiri enam baris: logo, nama, email, tiga tombol
        // tema, lencana paket, lalu pemilih merchant — masing-masing satu
        // baris sendiri. Di HP 6 inci, menu kerja pertama baru mulai di
        // separuh bawah layar, dan yang dibuka dua kali sehari (Shift
        // Kasir) justru yang paling jauh dijangkau jempol.
        //
        // Sekarang logo, nama, dan tombol tema berbagi satu baris; lencana
        // dan pemilih merchant berbagi baris kedua. Tidak ada yang hilang,
        // cuma berhenti berbaris sendiri-sendiri.
        padding: const EdgeInsets.fromLTRB(16, 40, 16, 14),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [colorA, colorB],
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                // Logonya dikecilkan di sini, bukan di delapan layar yang
                // memanggilnya: semuanya mengirim ukuran 64, dan mengubah
                // kedelapannya berarti delapan tempat yang bisa berselisih.
                SizedBox(
                  width: 46,
                  height: 46,
                  child: FittedBox(fit: BoxFit.contain, child: logo),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 0.2,
                        ),
                      ),
                      if (subtitle != null)
                        Text(
                          subtitle!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              color: Colors.white.withOpacity(0.85),
                              fontSize: 11.5),
                        ),
                    ],
                  ),
                ),
                if (tampilkanTema) ...[
                  const SizedBox(width: 8),
                  const TemaHeader(padat: true),
                ],
              ],
            ),
            if (tampilkanPaket || trailing != null)
              Row(
                children: [
                  if (tampilkanPaket)
                    const Flexible(child: LencanaPaketAktif()),
                  if (tampilkanPaket && trailing != null)
                    const SizedBox(width: 8),
                  if (trailing != null) Flexible(child: trailing!),
                ],
              ),
          ],
        ));
  }
}
