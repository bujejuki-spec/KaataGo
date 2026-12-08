import '../widgets/cangkang_menu.dart';
import 'pos_home_screen.dart';
import '../widgets/kaata_logo.dart';
import '../utils/gambar_base64.dart';
import '../models/restaurant.dart';
import '../widgets/kaata_qr_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../db/customer_display_repository.dart';
import '../db/metode_bayar_repository.dart';
import '../widgets/gambar_tersimpan.dart';
import '../utils/tax_calculator.dart' show formatPercent, TarifLayananAplikasi;
import '../db/restaurant_repository.dart';
import '../providers/auth_provider.dart';
import '../theme.dart';
import '../widgets/promo_banner_carousel.dart';

final _rupiah =
    NumberFormat.currency(locale: 'id_ID', symbol: 'Rp ', decimalDigits: 0);

/// Layar yang menghadap pelanggan di meja kasir.
///
/// Dibuka di perangkat kedua — HP atau tablet bekas yang diputar
/// menghadap keluar. Isinya mengikuti apa yang sedang ditagih kasir,
/// berubah seketika lewat realtime.
///
/// Yang ditampilkan datang dari satu baris `customer_displays` milik
/// restonya, bukan ditebak dari tagihan terakhir. Tebakan semacam itu
/// meleset persis saat paling ramai: dua kasir melayani berbarengan,
/// dan layar depan menampilkan tagihan orang yang mengantre di
/// belakang.
class CustomerDisplayScreen extends StatefulWidget {
  const CustomerDisplayScreen({super.key});

  @override
  State<CustomerDisplayScreen> createState() => _CustomerDisplayScreenState();
}

class _CustomerDisplayScreenState extends State<CustomerDisplayScreen> {
  final _repo = CustomerDisplayRepository();
  final _merchantRepo = RestaurantRepository();
  Stream<TampilanLayar>? _aliran;

  /// Merchant-nya, dibaca dari barisnya sendiri.
  ///
  /// Bukan dari SettingsProvider: nilai bawaannya "Toko Kamu", dan itu
  /// yang terpampang ke pelanggan selama setelannya belum sempat
  /// dimuat — nama yang jelas bukan nama tempat itu, di layar yang
  /// justru paling dilihat orang luar.
  Restaurant? _merchant;

  /// QR statis milik merchant, dibaca sekali dari setelannya.
  ///
  /// Tidak ikut dikirim lewat baris tampilan tiap transaksi: QR-nya
  /// sama untuk seluruh transaksi merchant ini, dan sebagai base64 ia
  /// ratusan kilobita — mengirimkannya ulang setiap kali kasir menekan
  /// bayar berarti membayar harga itu berkali-kali sehari untuk gambar
  /// yang tidak pernah berubah.
  RefGambar? _qrStatis;

  String? get _namaMerchant => _merchant?.name;

  String? _restoId;

  @override
  void initState() {
    super.initState();
    // Layar penuh: perangkat ini tidak dipakai menavigasi apa pun, dan
    // bilah status yang menampilkan jam serta notifikasi pemiliknya
    // bukan sesuatu yang perlu dilihat pelanggan.
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  }

  @override
  void dispose() {
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  Future<void> _muatQrStatis(String restoId) async {
    try {
      final m = await MetodeBayarRepository().baca(restoId);
      if (!mounted || !m.adaQrStatis) return;
      setState(() =>
          _qrStatis = (base64: m.qrisStatisBase64, jalurLama: m.qrisStatisUrl));
    } catch (_) {
      // Gagal dibaca: blok QR-nya tetap menampilkan pesan mintanya ke
      // kasir, bukan kotak kosong.
    }
  }

  Future<void> _muatNama(String restoId) async {
    try {
      final m = await _merchantRepo.getOnce(restoId);
      if (!mounted || m == null) return;
      setState(() => _merchant = m);
    } catch (_) {
      // Namanya gagal dibaca: layarnya tetap jalan tanpa judul, bukan
      // menampilkan nama yang salah.
    }
  }

  /// Menutup layar pelanggan, dan mendarat di Kasir / Input Pesanan.
  ///
  /// Bukan `maybePop`. Cangkang menu MENGGANTI isinya saat sebuah menu
  /// dibuka, jadi layar ini tidak punya rute di bawahnya dan `pop` di
  /// sana tidak melakukan apa-apa -- tombolnya ada, ditekan, dan tidak
  /// terjadi apa pun. Itu lebih buruk daripada tidak ada tombol sama
  /// sekali: yang menekannya menyimpulkan aplikasinya menggantung.
  ///
  /// Mendarat di Kasir, bukan di beranda: yang membuka layar pelanggan
  /// sedang melayani di konter, dan beranda cuma satu ketukan lagi
  /// yang harus dia lakukan sendiri.
  void _tutup(BuildContext context) {
    final cangkang = CangkangMenu.of(context);
    if (cangkang != null) {
      cangkang.bukaMenu('Kasir / Input Pesanan', () => const PosHomeScreen());
      return;
    }
    // Tanpa cangkang -- layar ini didorong sebagai rute biasa.
    final nav = Navigator.of(context);
    if (nav.canPop()) {
      nav.pop();
    } else {
      nav.pushReplacement(
        MaterialPageRoute(builder: (_) => const PosHomeScreen()),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final restoId = context.watch<AuthProvider>().restoId;
    if (restoId == null) {
      return const Scaffold(
        body: Center(
            child: Text('Pilih merchant dulu sebelum membuka layar ini.')),
      );
    }
    if (_restoId != restoId) {
      _restoId = restoId;
      _aliran = _repo.watch(restoId);
      _muatNama(restoId);
      _muatQrStatis(restoId);
    }

    return Scaffold(
      backgroundColor: KaataTheme.backgroundOf(context),
      body: SafeArea(
        child: Stack(
          children: [
            Column(
              children: [
                Expanded(
                  child: StreamBuilder<TampilanLayar>(
                    stream: _aliran,
                    builder: (context, snapshot) {
                      final t = snapshot.data ?? const TampilanLayar();
                      return switch (t.status) {
                        StatusLayar.menunggu => _Menunggu(
                            tampilan: t,
                            nama: _namaMerchant,
                            qrStatis: _qrStatis,
                          ),
                        StatusLayar.lunas => _Lunas(tampilan: t),
                        StatusLayar.menganggur => _Menganggur(
                            restoId: restoId,
                            merchant: _merchant,
                          ),
                      };
                    },
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.only(bottom: 10, top: 4),
                  child: _PoweredBy(),
                ),
              ],
            ),
            // Jalan keluar yang terlihat.
            //
            // Layar ini immersive: bilah sistem disembunyikan, jadi
            // tidak ada tombol kembali dan tidak ada tepi yang bisa
            // digeser selain dari ujung paling luar -- gestur yang
            // harus ditemukan lebih dulu untuk bisa dipakai, dan yang
            // menemukannya biasanya pelanggan yang tidak sengaja.
            //
            // Pudar, kecil, dan di pojok: ia untuk pegawai yang mencari
            // jalan keluar, bukan ajakan untuk ditekan. Layar yang
            // menghadap pelanggan tidak boleh menawarkan tombol yang
            // menutup dirinya sendiri.
            Positioned(
              top: 4,
              right: 4,
              child: Opacity(
                opacity: 0.35,
                child: IconButton(
                  icon: const Icon(Icons.close),
                  iconSize: 20,
                  tooltip: 'Tutup layar pelanggan',
                  onPressed: () => _tutup(context),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Saat tidak ada yang ditagih.
///
/// Diisi banner promo restonya, bukan dibiarkan kosong: layar yang
/// menghadap pelanggan dan menampilkan ruang kosong selama berjam-jam
/// adalah ruang iklan yang dibuang.
class _Menganggur extends StatelessWidget {
  final String restoId;
  final Restaurant? merchant;

  const _Menganggur({required this.restoId, this.merchant});

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        _LogoMerchant(merchant: merchant, ukuran: 84),
        if (merchant != null) ...[
          const SizedBox(height: 12),
          Text(merchant!.name,
              style:
                  const TextStyle(fontSize: 30, fontWeight: FontWeight.bold)),
        ],
        const SizedBox(height: 24),
        PromoBannerCarousel(restoId: restoId),
      ],
    );
  }
}

/// Rincian pesanan di layar depan.
///
/// Sengaja tanpa harga satuan: yang dibaca pelanggan dari jarak
/// sejangkauan tangan adalah apa yang dipesan, berapa banyak, dan berapa
/// totalnya. Kolom keempat membuat ketiganya jadi lebih kecil.
class _RincianPesanan extends StatelessWidget {
  final List<BarisTampilan> items;

  const _RincianPesanan({required this.items});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: KaataTheme.surfaceOf(context),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: KaataTheme.borderOf(context)),
      ),
      child: Column(
        children: [
          for (final i in items)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 34,
                    child: Text('${i.qty}×',
                        style: const TextStyle(
                            fontSize: 15, fontWeight: FontWeight.bold)),
                  ),
                  Expanded(
                    child: Text(i.nama, style: const TextStyle(fontSize: 15)),
                  ),
                  const SizedBox(width: 10),
                  Text(_rupiah.format(i.total),
                      style: const TextStyle(
                          fontSize: 15, fontWeight: FontWeight.w600)),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Dari mana totalnya berasal.
///
/// Baris pesanan di atasnya sudah memuat harga menu berikut PPN yang
/// menempel di harga itu, jadi yang disebut di sini cuma yang tidak
/// terlihat di baris mana pun. Menyebut PPN lagi sebagai baris tersendiri
/// berarti menjumlahkannya dua kali di mata orang yang membacanya.
class _RincianBiaya extends StatelessWidget {
  final RincianBiaya rincian;
  final int total;

  const _RincianBiaya({required this.rincian, required this.total});

  @override
  Widget build(BuildContext context) {
    final muted = KaataTheme.mutedOf(context);

    // Harga barang, service, dan PPN masing-masing barisnya sendiri —
    // sama persis dengan layar bayar kasir dan dengan struknya.
    //
    // Dulu subtotalnya sudah ber-PPN dan baris service dihitung mundur
    // dari totalnya supaya ikut membawa PPN atas service. Sekarang
    // ketiganya dikirim apa adanya dari TaxBreakdown, yang menjamin
    // base + service + ppn = total — jadi tidak ada lagi yang perlu
    // diturunkan dari selisih.
    final subtotal = rincian.subtotal;
    final service = rincian.service;

    final baris = <(String, int, bool)>[
      ('Subtotal', subtotal, false),
      if (service > 0)
        (
          'Biaya Service ${formatPercent(rincian.servicePercent)}',
          service,
          false
        ),
      if (rincian.ppn > 0)
        ('PPN ${formatPercent(rincian.ppnPercent)}', rincian.ppn, false),
      if (rincian.appFee > 0)
        (TarifLayananAplikasi.label, rincian.appFee, false),
      if (rincian.discount > 0)
        (
          rincian.discountName?.isNotEmpty == true
              ? 'Diskon ${rincian.discountName}'
              : 'Diskon',
          -rincian.discount,
          true
        ),
    ];

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: KaataTheme.softFillOf(context),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (rincian.adaBaris) ...[
            for (final (nama, nilai, hijau) in baris)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(nama,
                          style: TextStyle(fontSize: 14, color: muted)),
                    ),
                    Text(
                      nilai < 0
                          ? '\u2212 ${_rupiah.format(-nilai)}'
                          : _rupiah.format(nilai),
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: hijau ? const Color(0xFF15803D) : null,
                      ),
                    ),
                  ],
                ),
              ),
            const Divider(height: 16),
            Row(
              children: [
                const Expanded(
                  child: Text('Total',
                      style:
                          TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
                ),
                Text(_rupiah.format(total),
                    style: const TextStyle(
                        fontSize: 15, fontWeight: FontWeight.bold)),
              ],
            ),
          ],
          // Catatan "harga sudah termasuk PPN" dibuang: PPN-nya kini
          // ditagihkan sebagai barisnya sendiri di atas. Mengatakannya
          // sudah termasuk DAN menagihkannya terpisah adalah dua
          // pernyataan yang bertentangan dalam satu kotak.
        ],
      ),
    );
  }
}

/// Rekening tujuan transfer, untuk dibaca dan disalin pelanggan sendiri.
///
/// Nomor rekening yang dibacakan dengan suara di tengah keramaian adalah
/// nomor yang salah ditulis.
class _KartuRekening extends StatelessWidget {
  final TampilanLayar tampilan;

  const _KartuRekening({required this.tampilan});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: KaataTheme.surfaceOf(context),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: KaataTheme.borderOf(context)),
      ),
      child: Column(
        children: [
          Text('TRANSFER KE REKENING',
              style: TextStyle(
                  fontSize: 12,
                  letterSpacing: 1.2,
                  fontWeight: FontWeight.bold,
                  color: KaataTheme.mutedOf(context))),
          const SizedBox(height: 10),
          Text(tampilan.bankName ?? '-', style: const TextStyle(fontSize: 17)),
          const SizedBox(height: 4),
          SelectableText(
            tampilan.accountNumber ?? '-',
            style: const TextStyle(
                fontSize: 30, fontWeight: FontWeight.bold, letterSpacing: 1.5),
          ),
          const SizedBox(height: 4),
          Text('a.n. ${tampilan.accountHolder ?? '-'}',
              style:
                  TextStyle(fontSize: 15, color: KaataTheme.mutedOf(context))),
        ],
      ),
    );
  }
}

/// Logo merchant, dengan logo KaataGo sebagai penggantinya.
///
/// Merchant yang belum memasang logo tetap butuh sesuatu di sana —
/// ruang kosong di puncak layar yang menghadap pelanggan terbaca seperti
/// gambar yang gagal dimuat. Logo KaataGo mengisinya, dan itu memang
/// benar: yang mereka pakai memang KaataGo.
class _LogoMerchant extends StatelessWidget {
  final Restaurant? merchant;
  final double ukuran;

  const _LogoMerchant({required this.merchant, this.ukuran = 64});

  @override
  Widget build(BuildContext context) {
    final logo = merchant?.logoBase64;
    if (logo == null || logo.isEmpty) {
      return KaataLogo(size: ukuran);
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(ukuran * 0.22),
      child: Image.memory(
        byteGambar(logo),
        width: ukuran,
        height: ukuran,
        fit: BoxFit.cover,
        // Logo yang rusak jangan mengosongkan puncak layarnya; jatuhkan
        // ke logo KaataGo, sama seperti merchant yang belum memasangnya.
        errorBuilder: (_, __, ___) => KaataLogo(size: ukuran),
      ),
    );
  }
}

/// Tanda kecil di dasar layar.
///
/// Layar ini menghadap pelanggan sepanjang jam buka — satu-satunya
/// tempat di seluruh aplikasi yang dilihat orang yang belum tentu
/// memakai KaataGo.
class _PoweredBy extends StatelessWidget {
  const _PoweredBy();

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text('powered by',
            style: TextStyle(fontSize: 11, color: KaataTheme.mutedOf(context))),
        const SizedBox(width: 6),
        const KaataLogo(size: 18, showBadgeBackground: false),
        const SizedBox(width: 5),
        Text('KaataGo',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.bold,
              color: KaataTheme.brandOf(context),
            )),
      ],
    );
  }
}

class _Menunggu extends StatelessWidget {
  final TampilanLayar tampilan;
  final String? nama;

  /// QR statis merchant, dibaca sekali oleh layar induknya.
  final RefGambar? qrStatis;

  const _Menunggu({required this.tampilan, this.nama, this.qrStatis});

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (tampilan.label != null && tampilan.label!.isNotEmpty) ...[
            Text(tampilan.label!,
                style: TextStyle(
                    fontSize: 17, color: KaataTheme.mutedOf(context))),
            const SizedBox(height: 8),
          ],
          Text('Total yang dibayar',
              style:
                  TextStyle(fontSize: 15, color: KaataTheme.mutedOf(context))),
          const SizedBox(height: 4),
          // Nominalnya yang paling besar di layar. Inilah satu-satunya
          // angka yang benar-benar perlu dibaca pelanggan dari jarak
          // sejangkauan tangan.
          Text(
            _rupiah.format(tampilan.amount ?? 0),
            style: TextStyle(
              fontSize: 44,
              fontWeight: FontWeight.bold,
              color: KaataTheme.brandOf(context),
            ),
          ),
          // Rincian pesanannya, di atas cara bayarnya.
          //
          // Pelanggan yang menyerahkan uang tanpa pernah melihat apa
          // yang ditagihkan baru bisa membantah setelah struknya
          // tercetak — kalau ia sempat membacanya sama sekali.
          if (tampilan.items.isNotEmpty) ...[
            const SizedBox(height: 18),
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: _RincianPesanan(items: tampilan.items),
              ),
            ),
          ],
          if (tampilan.rincian != null) ...[
            const SizedBox(height: 10),
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: _RincianBiaya(
                    rincian: tampilan.rincian!, total: tampilan.amount ?? 0),
              ),
            ),
          ],
          const SizedBox(height: 22),
          if (tampilan.adaQr) ...[
            // Kartu QR KaataGo yang sama dengan di layar kasir dan QR
            // meja — bingkai, logo, dan tulisannya sudah dirancang
            // untuk dipindai dari seberang meja. Kotak putih polos
            // tanpa bingkai terbaca seperti gambar yang belum selesai
            // dimuat.
            //
            // Center, bukan sekadar ikut Column: lebarnya dipatok
            // sendiri oleh kartunya, jadi tanpa ini ia menempel ke kiri
            // pada layar yang lebih lebar dari kartunya.
            Center(
              child: KaataQrCard(
                data: tampilan.qrString!,
                kicker: 'BAYAR DENGAN QRIS',
                title: nama ?? 'Pembayaran',
                subtitle: 'Pindai kodenya dengan aplikasi pembayaranmu',
                footer: 'Arahkan kamera HP ke kode di atas',
                width: 300,
              ),
            ),
          ] else if (tampilan.adaGambarQr) ...[
            // QRIS Statis: QR-nya milik merchant dan berupa gambar,
            // bukan teks EMVCo yang bisa digambar ulang. Jadi yang
            // ditampilkan gambarnya sendiri — dan itu memang yang
            // dipindai pelanggan.
            Text('Pindai QRIS di bawah ini',
                style: TextStyle(
                    fontSize: 15, color: KaataTheme.mutedOf(context))),
            const SizedBox(height: 10),
            // Image.network di sini SELALU gagal.
            //
            // qris_static_url bukan URL lagi: QR-nya disimpan sebagai
            // base64 justru supaya CDN tidak terus menyajikan QR lama
            // sesudah merchant menggantinya. Memberikan string base64
            // ke Image.network berarti meminta peramban mengambil
            // alamat yang tidak ada — dan yang terlihat pelanggan
            // "QR-nya gagal dimuat" pada setiap transaksi QRIS statis.
            //
            // GambarTersimpan sudah menangani keduanya: base64 dulu,
            // jalur Storage lama sebagai cadangan untuk merchant yang
            // belum pernah mengganti QR-nya sejak perubahan itu.
            Center(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: SizedBox(
                  width: 300,
                  child: qrStatis == null
                      ? Text(
                          'QR-nya belum dimuat. Minta QR ke kasir.',
                          style: TextStyle(
                              fontSize: 15, color: KaataTheme.mutedOf(context)),
                        )
                      : GambarTersimpan.dariRef(
                          qrStatis!,
                          ember: MetodeBayarRepository.ember,
                          fit: BoxFit.contain,
                          kosong: 'QR-nya gagal dimuat. Minta QR ke kasir.',
                        ),
                ),
              ),
            ),
            const SizedBox(height: 10),
            Text('Nominalnya diisi sendiri sesuai total di atas',
                style: TextStyle(
                    fontSize: 13, color: KaataTheme.mutedOf(context))),
          ] else if (tampilan.adaRekening) ...[
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: _KartuRekening(tampilan: tampilan),
              ),
            ),
          ] else
            Text(
                tampilan.paymentMethod == 'cash'
                    ? 'Silakan bayar tunai di kasir'
                    : 'Silakan bayar di kasir',
                style: TextStyle(
                    fontSize: 16, color: KaataTheme.mutedOf(context))),
        ],
      ),
    );
  }
}

class _Lunas extends StatelessWidget {
  final TampilanLayar tampilan;

  const _Lunas({required this.tampilan});

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const Icon(Icons.check_circle, size: 96, color: Colors.green),
        const SizedBox(height: 16),
        const Text('Pembayaran Diterima',
            style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold)),
        if (tampilan.amount != null) ...[
          const SizedBox(height: 6),
          Text(_rupiah.format(tampilan.amount),
              style:
                  TextStyle(fontSize: 20, color: KaataTheme.mutedOf(context))),
        ],
        const SizedBox(height: 10),
        Text('Terima kasih',
            style: TextStyle(fontSize: 16, color: KaataTheme.mutedOf(context))),
      ],
    );
  }
}
