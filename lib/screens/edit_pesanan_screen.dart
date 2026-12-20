import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../db/discount_repository.dart';
import '../db/order_repository.dart';
import '../db/restaurant_repository.dart';
import '../db/tarif_layanan_repository.dart';
import '../models/customer_order.dart';
import '../models/discount.dart';
import '../models/metode_bayar.dart';
import '../models/order_type.dart';
import '../models/product.dart';
import '../providers/product_provider.dart';
import '../theme.dart';
import '../utils/hitung_ulang_pesanan.dart';
import '../utils/pesan_galat.dart';
import '../utils/tax_calculator.dart';
import '../widgets/app_toast.dart';
import '../widgets/dialog_actions.dart';
import '../widgets/responsive.dart';

/// Mengubah isi pesanan yang belum dibayar.
///
/// ── Kenapa ada ───────────────────────────────────────────────────────
///
/// Pelanggan yang sudah memesan sering menambah satu menu lagi di meja
/// kasir, atau berganti pikiran soal cara bayarnya. Sebelum ini
/// satu-satunya jalan adalah membatalkan lalu memesan ulang dari awal —
/// yang berarti nomor pesanan baru, antrean dapur yang kacau, dan
/// pesanan lama yang menggantung di layar sampai tenggangnya lewat.
///
/// ── Semuanya dihitung ulang ──────────────────────────────────────────
///
/// Bukan cuma totalnya: dasar, service, PPN, biaya layanan, pembulatan,
/// dan promonya ikut dihitung ulang dari isi yang baru. Pesanan
/// menyimpan tiap bagian itu sendiri, dan yang menyimpan total baru di
/// atas rincian lama menghasilkan struk yang angkanya tidak berjumlah ke
/// totalnya.
///
/// Dihitung lagi di layar ini, dan dihitung lagi sekali lagi saat
/// pembayarannya diterima — tarif bisa berubah di antara keduanya, dan
/// yang berlaku adalah tarif saat uangnya berpindah tangan.
class EditPesananScreen extends StatefulWidget {
  final CustomerOrder order;
  final MetodeBayarMerchant metode;

  const EditPesananScreen({
    super.key,
    required this.order,
    required this.metode,
  });

  @override
  State<EditPesananScreen> createState() => _EditPesananScreenState();
}

class _EditPesananScreenState extends State<EditPesananScreen> {
  final _currency =
      NumberFormat.currency(locale: 'id_ID', symbol: 'Rp ', decimalDigits: 0);

  late final List<CustomerOrderItem> _items = [
    for (final i in widget.order.items)
      CustomerOrderItem(
        productId: i.productId,
        productName: i.productName,
        price: i.price,
        quantity: i.quantity,
        notes: i.notes,
      ),
  ];

  late String _metodeBayar = widget.order.paymentMethod ?? 'cash';

  double _ppn = 0;
  double _service = 0;
  int _pembulatan = 0;
  TarifLayananAplikasi _tarif = TarifLayananAplikasi.mati;
  List<Discount> _diskon = const [];

  bool _memuat = true;
  bool _menyimpan = false;

  @override
  void initState() {
    super.initState();
    _muatTarif();
  }

  /// Tarif dan promo yang BERLAKU SEKARANG.
  ///
  /// Bukan yang tersimpan di pesanannya: yang dibayar di kasir adalah
  /// tagihan hari ini. Gagal memuatnya menghentikan penyuntingan — lebih
  /// baik tidak bisa menyunting daripada menyimpan tagihan yang dihitung
  /// dengan tarif nol karena jaringannya sedang putus.
  Future<void> _muatTarif() async {
    final restoId = widget.order.restoId;
    try {
      final resto = await RestaurantRepository().getOnce(restoId);
      final tarif = await TarifLayananRepository().muat(restoId);
      final diskon = await DiscountRepository().liveForResto(restoId);
      if (!mounted) return;
      setState(() {
        _ppn = resto?.ppnPercent ?? 0;
        _service = resto?.servicePercent ?? 0;
        _pembulatan = resto?.roundingStep ?? 0;
        _tarif = tarif;
        _diskon = diskon;
        _memuat = false;
      });
    } catch (e) {
      if (!mounted) return;
      showAppToast(context, pesanGalat(e), isError: true);
      Navigator.of(context).pop();
    }
  }

  Map<String, Product> get _produk => {
        for (final p in context.read<ProductProvider>().products) p.id: p,
      };

  HitunganPesanan get _hitungan => hitungUlangPesanan(
        items: _items,
        produk: _produk,
        orderType: widget.order.orderType,
        ppnPercent: _ppn,
        servicePercent: _service,
        tarifLayanan: _tarif,
        pembulatan: _pembulatan,
        diskon: _diskon,
        voucherAmount: widget.order.voucherAmount,
      );

  void _ubahJumlah(int index, int delta) {
    setState(() {
      final baru = _items[index].quantity + delta;
      if (baru <= 0) {
        _items.removeAt(index);
        return;
      }
      final lama = _items[index];
      _items[index] = CustomerOrderItem(
        productId: lama.productId,
        productName: lama.productName,
        price: lama.price,
        quantity: baru,
        notes: lama.notes,
      );
    });
  }

  Future<void> _tambahMenu() async {
    final produk = context.read<ProductProvider>().products;
    final dipilih = await showModalBottomSheet<Product>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _PilihMenuSheet(products: produk),
    );
    if (dipilih == null || !mounted) return;

    setState(() {
      // Menu yang sudah ada ditambah jumlahnya, bukan dibuat baris baru.
      //
      // Baris kembar tidak salah hitung, tapi membuat struk menyebut
      // menu yang sama dua kali — dan yang membacanya mengira dapur
      // menerima dua pesanan terpisah.
      final adaIndex = _items.indexWhere(
          (i) => i.productId == dipilih.id && (i.notes ?? '').isEmpty);
      if (adaIndex >= 0) {
        _ubahJumlah(adaIndex, 1);
        return;
      }
      _items.add(CustomerOrderItem(
        productId: dipilih.id,
        productName: dipilih.name,
        price: dipilih.price,
        quantity: 1,
      ));
    });
  }

  Future<void> _simpan() async {
    if (_items.isEmpty) {
      showAppToast(context, 'Pesanan tidak boleh kosong.', isError: true);
      return;
    }

    final hitungan = _hitungan;
    final selisih = hitungan.total - widget.order.total;

    final yakin = await showDialog<bool>(
      context: context,
      useRootNavigator: false,
      builder: (ctx) => AlertDialog(
        title: const Text('Simpan perubahan?'),
        content: Text(
          'Total berubah dari ${_currency.format(widget.order.total)} '
          'jadi ${_currency.format(hitungan.total)}'
          '${selisih == 0 ? '' : selisih > 0 ? ' (naik ${_currency.format(selisih)})' : ' (turun ${_currency.format(-selisih)})'}.'
          '\n\nStoknya ikut menyesuaikan, dan pelanggan melihat '
          'perubahannya di HP-nya.',
        ),
        actionsAlignment: MainAxisAlignment.center,
        actions: [
          DialogActions(
            confirmLabel: 'Simpan',
            onConfirm: () => Navigator.pop(ctx, true),
            cancelLabel: 'Batal',
          ),
        ],
      ),
    );
    if (yakin != true || !mounted) return;

    setState(() => _menyimpan = true);
    try {
      await OrderRepository().ubahPesananTertunda(
        widget.order.id,
        items: _items,
        hitungan: hitungan,
        paymentMethod: _metodeBayar,
      );
      if (!mounted) return;
      showAppToast(context, 'Pesanan diperbarui');
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      // Kalimatnya datang dari server, dan menyebut nama menunya saat
      // stoknya tidak cukup.
      showAppToast(context, pesanGalat(e), isError: true);
    } finally {
      if (mounted) setState(() => _menyimpan = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final muted = KaataTheme.mutedOf(context);

    if (_memuat) {
      return Scaffold(
        appBar: AppBar(title: const Text('Ubah Pesanan')),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    final h = _hitungan;

    return Scaffold(
      appBar: AppBar(title: const Text('Ubah Pesanan')),
      body: ResponsiveCenter(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          children: [
            Text(
              '${widget.order.customerName ?? widget.order.customerLabel} • '
              '${widget.order.orderType == OrderType.takeAway ? 'Take Away' : 'Meja ${widget.order.tableNumber ?? '-'}'}',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 14),

            for (var i = 0; i < _items.length; i++)
              Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  title: Text(_items[i].productName,
                      style: const TextStyle(fontSize: 14)),
                  subtitle: Text(
                    '${_currency.format(_items[i].price)} × '
                    '${_items[i].quantity} = '
                    '${_currency.format(_items[i].subtotal)}',
                    style: TextStyle(fontSize: 12, color: muted),
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        icon: const Icon(Icons.remove_circle_outline, size: 20),
                        onPressed: () => _ubahJumlah(i, -1),
                      ),
                      Text('${_items[i].quantity}',
                          style: const TextStyle(fontWeight: FontWeight.bold)),
                      IconButton(
                        icon: const Icon(Icons.add_circle_outline, size: 20),
                        onPressed: () => _ubahJumlah(i, 1),
                      ),
                    ],
                  ),
                ),
              ),

            OutlinedButton.icon(
              onPressed: _tambahMenu,
              icon: const Icon(Icons.add, size: 18),
              label: const Text('Tambah menu'),
            ),
            const SizedBox(height: 18),

            Text('Cara bayar', style: TextStyle(fontSize: 12, color: muted)),
            const SizedBox(height: 6),
            DropdownButtonFormField<String>(
              value: widget.metode.yangAktif
                      .any((m) => m.kode == _metodeBayar)
                  ? _metodeBayar
                  : null,
              decoration: const InputDecoration(border: OutlineInputBorder()),
              items: [
                for (final m in widget.metode.yangAktif)
                  DropdownMenuItem(value: m.kode, child: Text(m.label)),
              ],
              onChanged: (v) =>
                  setState(() => _metodeBayar = v ?? _metodeBayar),
            ),
            const SizedBox(height: 18),

            _RincianHitungan(
              hitungan: h,
              currency: _currency,
              ppn: _ppn,
              service: _service,
              orderType: widget.order.orderType,
            ),

            if (h.promoTakTerhitung.isNotEmpty) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFFEF3C7),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  'Promo ${h.promoTakTerhitung.join(', ')} tidak ikut '
                  'dihitung: potongannya menempel pada topping atau level '
                  'yang dipilih pemesan, dan pilihan itu tidak tersimpan '
                  'sebagai data di pesanan. Kalau promonya memang harus '
                  'keluar, batalkan lalu buat pesanan baru dari keranjang.',
                  style: const TextStyle(fontSize: 12, color: Color(0xFF92400E)),
                ),
              ),
            ],
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: ResponsiveCenter(
          child: FilledButton(
            onPressed: _menyimpan ? null : _simpan,
            child: _menyimpan
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: Colors.white))
                : Text('Simpan — ${_currency.format(h.total)}'),
          ),
        ),
      ),
    );
  }
}

/// Rincian tagihan sesudah dihitung ulang.
class _RincianHitungan extends StatelessWidget {
  final HitunganPesanan hitungan;
  final NumberFormat currency;
  final double ppn;
  final double service;
  final OrderType orderType;

  const _RincianHitungan({
    required this.hitungan,
    required this.currency,
    required this.ppn,
    required this.service,
    required this.orderType,
  });

  @override
  Widget build(BuildContext context) {
    final muted = KaataTheme.mutedOf(context);
    final p = hitungan.pajak;
    final potongan = hitungan.diskon?.amount ?? 0;

    Widget baris(String label, int nilai, {bool tebal = false}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(label,
                  style: TextStyle(
                      fontSize: 13,
                      color: tebal ? null : muted,
                      fontWeight: tebal ? FontWeight.bold : null)),
              Text(currency.format(nilai),
                  style: TextStyle(
                      fontSize: 13,
                      fontWeight: tebal ? FontWeight.bold : null)),
            ],
          ),
        );

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        border: Border.all(color: KaataTheme.borderOf(context)),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          baris('Subtotal', p.base),
          if (hitungan.diskon != null)
            baris('Diskon — ${hitungan.diskon!.discount.name}',
                -hitungan.diskon!.amount),
          if (p.service > 0)
            baris(labelPungutan('Service', p.service, p.base - potongan),
                p.service),
          if (p.ppn > 0)
            baris(labelPungutan('PPN', p.ppn, p.base - potongan + p.service),
                p.ppn),
          if (p.appFee > 0) baris('Biaya layanan', p.appFee),
          if (hitungan.pembulatan != 0)
            baris('Pembulatan', hitungan.pembulatan),
          if (hitungan.voucher > 0) baris('Voucher', -hitungan.voucher),
          const Divider(height: 18),
          baris('Total', hitungan.total, tebal: true),
        ],
      ),
    );
  }
}

/// Pemilih menu untuk ditambahkan ke pesanan.
class _PilihMenuSheet extends StatefulWidget {
  final List<Product> products;

  const _PilihMenuSheet({required this.products});

  @override
  State<_PilihMenuSheet> createState() => _PilihMenuSheetState();
}

class _PilihMenuSheetState extends State<_PilihMenuSheet> {
  String _cari = '';

  @override
  Widget build(BuildContext context) {
    final muted = KaataTheme.mutedOf(context);
    final hasil = widget.products
        .where((p) => p.name.toLowerCase().contains(_cari.toLowerCase()))
        .toList();

    return Padding(
      padding: EdgeInsets.fromLTRB(
          16, 12, 16, MediaQuery.of(context).viewInsets.bottom + 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 38,
            height: 4,
            decoration: BoxDecoration(
              color: KaataTheme.borderOf(context),
              borderRadius: BorderRadius.circular(999),
            ),
          ),
          const SizedBox(height: 14),
          TextField(
            autofocus: true,
            maxLength: 40,
            decoration: const InputDecoration(
              hintText: 'Cari menu',
              prefixIcon: Icon(Icons.search),
              border: OutlineInputBorder(),
              counterText: '',
            ),
            onChanged: (v) => setState(() => _cari = v),
          ),
          const SizedBox(height: 10),
          Flexible(
            child: ListView.builder(
              shrinkWrap: true,
              itemCount: hasil.length,
              itemBuilder: (_, i) {
                final p = hasil[i];
                // Yang ditandai habis tetap terlihat, tapi tidak bisa
                // dipilih. Menyembunyikannya membuat kasir mengira
                // menunya terhapus, lalu mencarinya lagi dari awal.
                final habis = p.outOfStock;
                return ListTile(
                  dense: true,
                  enabled: !habis,
                  title: Text(p.name, style: const TextStyle(fontSize: 14)),
                  subtitle: Text(
                    habis ? 'Ditandai habis' : p.category,
                    style: TextStyle(fontSize: 12, color: muted),
                  ),
                  trailing: Text(
                    NumberFormat.currency(
                            locale: 'id_ID', symbol: 'Rp ', decimalDigits: 0)
                        .format(p.price),
                    style: const TextStyle(fontSize: 13),
                  ),
                  onTap: habis ? null : () => Navigator.pop(context, p),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
