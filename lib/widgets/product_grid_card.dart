import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/product.dart';
import 'foto_menu.dart';
import '../models/product_badge.dart';
import '../models/product_review.dart';
import '../theme.dart';
import 'product_badge_chips.dart';

/// One product tile in the ordering grid — used by Kasir/Admin and
/// Customer alike. The photo is the hero: it fills the whole upper half
/// of a portrait-shaped card, with the name/price block sized to its own
/// content underneath so it can never overflow no matter how tall the
/// grid cell ends up.
///
/// Products with no photo get a branded placeholder rather than a blank
/// gap, and sold-out ones are dimmed with an explicit badge instead of
/// only turning one line of text red — which was far too easy to miss.
class ProductGridCard extends StatelessWidget {
  final Product product;
  final int quantityInCart;
  final VoidCallback? onTap;

  /// Angka sisa stok ditampilkan atau tidak.
  ///
  /// Mati untuk pelanggan. Sisa stok adalah urusan dapur: pelanggan yang
  /// melihat "sisa 2" jadi terburu-buru atau justru mengurungkan
  /// niatnya, dan angka yang ternyata tidak diperbarui membuatnya
  /// merasa dibohongi. Yang perlu dia tahu cuma satu — masih bisa
  /// dipesan atau tidak.
  final bool showStock;

  /// Sedang kena promo yang berlaku hari ini.
  ///
  /// Datang dari luar, bukan dari produknya: label diskon adalah
  /// kenyataan yang tersimpan di tabel promo, dan menyalinnya ke menu
  /// berarti label yang masih terpasang seminggu setelah promonya habis.
  final bool sedangDiskon;

  /// Bintang dan angka terjual. Null berarti belum sempat dimuat — dan
  /// itu berbeda dari nol, jadi barisnya disembunyikan, bukan diisi nol.
  final ProductStats? stats;

  const ProductGridCard({
    super.key,
    required this.product,
    required this.quantityInCart,
    required this.onTap,
    this.showStock = false,
    this.sedangDiskon = false,
    this.stats,
  });

  @override
  Widget build(BuildContext context) {
    final currency = NumberFormat.currency(
      locale: 'id_ID',
      symbol: 'Rp ',
      decimalDigits: 0,
    );
    final selected = quantityInCart > 0;
    final inStock = product.available;
    final lowStock = showStock && product.stock > 0 && product.stock <= 5;
    final badges = [
      ...badgeDariKodeList(product.badges),
      if (sedangDiskon) ProductBadge.diskon,
    ];

    // Lebar tepinya dipakai dua kali: menggambar tepinya, dan
    // memotong isinya. Lihat catatan di bawah.
    final lebarTepi = selected ? 2.0 : 1.0;

    return Container(
      decoration: BoxDecoration(
        color: KaataTheme.surfaceOf(context),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: selected ? KaataTheme.brand : KaataTheme.softFillOf(context),
          width: lebarTepi,
        ),
        boxShadow: [
          BoxShadow(
            color: selected
                ? KaataTheme.brand.withOpacity(0.18)
                : Colors.black.withOpacity(0.05),
            blurRadius: selected ? 12 : 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      // ClipRRect sendiri, BUKAN clipBehavior milik Container ini.
      //
      // ── Sudut membulat yang terlihat terpotong ──────────────────────
      //
      // Dengan `clipBehavior: Clip.antiAlias`, Container memotong
      // isinya memakai lengkung TEPI LUAR — radius 16 penuh. Padahal
      // isinya sendiri sudah digeser ke dalam sejauh lebar tepinya,
      // karena garis tepi memakan ruang. Jadi di keempat sudut, sudut
      // siku foto menyembul ke dalam daerah lengkung dan menimpa garis
      // tepi yang digambar lebih dulu.
      //
      // Hasilnya: di sisi lurus garis tepinya utuh, di sudutnya hilang
      // — dan yang terbaca orang bukan "ada garis yang tertimpa", tapi
      // "sudut kartunya terpotong".
      //
      // Makin tebal tepinya makin kentara, jadi kartu yang terpilih
      // (tepi 2) jauh lebih parah daripada yang tidak (tepi 1) — dan
      // paling terlihat di tablet, tempat kartunya paling besar.
      //
      // Radius dalam = radius luar dikurangi lebar tepi. Itu lengkung
      // yang benar-benar ditempati isinya.
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16 - lebarTepi),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: inStock ? onTap : null,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Perbandingan sisi tetap, bukan Expanded.
                //
                // Dengan Expanded, foto mengambil sisa tinggi kartu — jadi
                // kartu yang teksnya lebih panjang (yang punya baris
                // "sekian terjual") mendapat foto lebih pendek daripada
                // tetangganya. Tinggi kartunya sama, fotonya tidak, dan
                // daftar menu jadi terlihat seperti susunan yang gagal.
                //
                // Sekarang fotonya yang tetap dan teksnya yang menyesuaikan.
                AspectRatio(
                  aspectRatio: 1,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      _ProductPhoto(product: product, dimmed: !inStock),
                      if (!inStock)
                        Center(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 5),
                            decoration: BoxDecoration(
                              color: Colors.black.withOpacity(0.65),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: const Text(
                              'HABIS',
                              style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 11,
                                letterSpacing: 0.5,
                              ),
                            ),
                          ),
                        ),
                      // Label menempel di pojok kiri atas foto, bukan di
                      // bawah namanya. Yang menggulir daftar menu membaca
                      // foto lebih dulu daripada teks — label di bawah
                      // nama baru terbaca setelah orangnya sudah memutuskan
                      // untuk melewati menunya.
                      if (badges.isNotEmpty && inStock)
                        Positioned(
                          left: 6,
                          top: 6,
                          child: ProductBadgeChips(badges: badges),
                        ),
                      // Tap affordance — without it the tile reads as a
                      // static picture rather than something orderable.
                      if (inStock && !selected)
                        Positioned(
                          right: 6,
                          bottom: 6,
                          child: Container(
                            padding: const EdgeInsets.all(5),
                            decoration: BoxDecoration(
                              color: KaataTheme.surfaceOf(context),
                              shape: BoxShape.circle,
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withOpacity(0.18),
                                  blurRadius: 5,
                                  offset: const Offset(0, 2),
                                ),
                              ],
                            ),
                            child: const Icon(Icons.add,
                                size: 16, color: KaataTheme.brand),
                          ),
                        ),
                      if (selected)
                        Positioned(
                          right: 6,
                          top: 6,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 7, vertical: 4),
                            constraints: const BoxConstraints(minWidth: 26),
                            decoration: BoxDecoration(
                              color: KaataTheme.brand,
                              borderRadius: BorderRadius.circular(13),
                              boxShadow: [
                                BoxShadow(
                                  color: KaataTheme.brand.withOpacity(0.45),
                                  blurRadius: 6,
                                  offset: const Offset(0, 2),
                                ),
                              ],
                            ),
                            child: Text(
                              '$quantityInCart',
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 13,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                // Teksnya yang menyerap sisa tingginya, dan boleh kurang
                // lega pada kartu yang isinya lebih banyak. Yang tidak
                // boleh kurang adalah fotonya — itu yang dibaca mata lebih
                // dulu saat menggulir menu.
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          product.name,
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 13.5,
                            height: 1.15,
                            color: inStock
                                ? KaataTheme.textOf(context)
                                : Colors.grey,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 3),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                // Harga dasar, BELUM termasuk PPN.
                                //
                                // PPN-nya berdiri sebagai barisnya
                                // sendiri di rincian saat membayar. Harga
                                // menu yang sudah ber-PPN membuat angka
                                // di kartu ini tidak pernah cocok dengan
                                // satu baris pun di struknya.
                                currency.format(product.price),
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 14,
                                  color:
                                      inStock ? KaataTheme.brand : Colors.grey,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (inStock && showStock && product.stock > 0)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: lowStock
                                      ? Colors.orange.withOpacity(0.12)
                                      : Colors.grey.withOpacity(0.12),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  '${product.stock}',
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.bold,
                                    color: lowStock
                                        ? Colors.orange.shade800
                                        : KaataTheme.mutedOf(context),
                                  ),
                                ),
                              ),
                          ],
                        ),
                        if (stats != null &&
                            (stats!.adaNilai || stats!.terjual > 0)) ...[
                          const SizedBox(height: 3),
                          ProductStatsLine(stats: stats),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ProductPhoto extends StatelessWidget {
  final Product product;
  final bool dimmed;

  const _ProductPhoto({required this.product, required this.dimmed});

  @override
  Widget build(BuildContext context) {
    // Sumbernya diputuskan FotoMenu, bukan di sini: selama peralihan ada
    // dua tempat foto bisa berada, dan keputusan yang disalin ke tiap
    // penggambar akan ketinggalan di salah satunya.
    final Widget image = FotoMenu(
      product: product,
      kosong: const _PhotoPlaceholder(),
    );

    if (!dimmed) return image;
    return Opacity(opacity: 0.4, child: image);
  }
}

class _PhotoPlaceholder extends StatelessWidget {
  const _PhotoPlaceholder();

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            KaataTheme.brand.withOpacity(0.09),
            KaataTheme.brand.withOpacity(0.02),
          ],
        ),
      ),
      child: Center(
        child: Icon(
          Icons.restaurant_menu,
          size: 34,
          color: KaataTheme.brand.withOpacity(0.30),
        ),
      ),
    );
  }
}
