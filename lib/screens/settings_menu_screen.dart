import '../widgets/penilaian_tile.dart';
import '../widgets/tombol_menu_cangkang.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../theme.dart';

import '../providers/auth_provider.dart';
import '../widgets/hub_menu_tile.dart';
import 'restaurant_info_screen.dart';
import 'payment_info_screen.dart';
import 'settings_screen.dart';
import 'table_qr_generator_screen.dart';
import 'printer_screen.dart';
import 'promo_banner_screen.dart';

/// Admin's settings hub — groups the less-frequently-used screens
/// (restaurant info, table QR codes, payment info) instead of cluttering
/// the main app bar with a separate icon for each one. No Logout here:
/// [AdminHomeScreen] already has one in its own app bar, one screen
/// back.
///
/// Styled the same as the Super Admin/Finance hub screens (gradient hero
/// header + colorful icon-badge menu rows) for a consistent look across
/// every "menu" screen in the app.
class SettingsMenuScreen extends StatelessWidget {
  const SettingsMenuScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: KaataTheme.backgroundOf(context),
      // Fixed header like the role hubs. This one is a pushed route, so
      // the back arrow the SliverAppBar used to provide is layered onto
      // the header instead of disappearing with it.
      // Bilah atas biasa, sama seperti setiap halaman kelompok menu.
      //
      // Dulu layar ini memakai HubHeader bergradien — kepala besar
      // dengan logo dan surel, lengkap dengan tombol kembali yang
      // ditempel sendiri di atasnya karena bilah atasnya memang tidak
      // ada. Hasilnya satu-satunya halaman menu yang terlihat berbeda
      // dari semua saudaranya, dan tombol kembalinya berada di tempat
      // yang tidak sama dengan halaman lain.
      //
      // HubHeader memang untuk BERANDA sebuah peran: di sana ia
      // menyebut siapa yang sedang masuk. Halaman yang didorong di atas
      // beranda tidak perlu memperkenalkan orangnya lagi.
      appBar: AppBar(
        leading: const TombolMenuCangkang(),
        title: const Text('Pengaturan'),
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                const Text('Menu',
                    style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                        color: Colors.grey)),
                const SizedBox(height: 10),
                HubMenuTile(
                  icon: Icons.storefront_outlined,
                  title: 'Info Merchant',
                  subtitle: 'Nama & alamat yang dilihat customer',
                  color: const Color(0xFF6366F1),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                        builder: (_) => const RestaurantInfoScreen()),
                  ),
                ),
                const SizedBox(height: 12),
                kartuPenilaian(context),
                const SizedBox(height: 12),
                HubMenuTile(
                  icon: Icons.campaign_outlined,
                  title: 'Banner Promo',
                  subtitle: 'Pasang promo di halaman menu customer',
                  color: const Color(0xFFF59E0B),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                        builder: (_) => const PromoBannerScreen()),
                  ),
                ),
                const SizedBox(height: 12),
                HubMenuTile(
                  icon: Icons.qr_code_2_outlined,
                  title: 'QR Meja',
                  subtitle: 'Generate & cetak QR code per nomor meja',
                  color: const Color(0xFF0EA5E9),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                        builder: (_) => const TableQrGeneratorScreen()),
                  ),
                ),
                const SizedBox(height: 12),
                HubMenuTile(
                  icon: Icons.print_outlined,
                  title: 'Printer',
                  subtitle: 'Sambungkan printer Bluetooth untuk cetak struk',
                  color: const Color(0xFF6366F1),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const PrinterScreen()),
                  ),
                ),
                const SizedBox(height: 12),
                // Owner menyunting, Admin cuma melihat.
                //
                // Rekening tujuan dan ID merchant menentukan ke mana
                // uang resto mengalir; yang boleh mengubahnya adalah
                // yang menanggung akibatnya kalau salah. Finance
                // memegangnya sehari-hari, dan Owner — pemilik
                // rekeningnya sendiri — tidak masuk akal dikunci di
                // balik layar baca-saja di restonya sendiri.
                //
                // Database sudah mengizinkannya sejak awal: peran owner
                // lolos setiap pemeriksaan peran. Yang menghalanginya
                // cuma layar ini.
                HubMenuTile(
                  icon: Icons.payments_outlined,
                  title: 'Info Pembayaran',
                  subtitle: context.read<AuthProvider>().isOwner
                      ? 'QRIS & rekening bank — bisa diubah'
                      : 'QRIS & rekening bank (hanya lihat)',
                  color: const Color(0xFFF59E0B),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => context.read<AuthProvider>().isOwner
                          ? const SettingsScreen()
                          : const PaymentInfoScreen(),
                    ),
                  ),
                ),
                // Bagian "Tampilan" dibuang dari sini.
                //
                // Isinya cuma tombol tema — pemilih bahasa dimatikan
                // lewat kLanguageSwitcherEnabled — dan tombol tema itu
                // sudah ada di bilah atas cangkang untuk owner, serta
                // di header hub untuk peran lain yang bisa membuka
                // layar ini. Dua tempat untuk satu setelan berarti
                // orang mencarinya di tempat yang salah lebih dulu.
              ],
            ),
          ),
        ],
      ),
    );
  }
}
