import 'package:flutter/material.dart';
import '../utils/field_rules.dart';
import 'package:intl/intl.dart';

import '../theme.dart';
import 'responsive.dart';

import '../models/level_option.dart';
import '../models/discount.dart';
import '../models/product.dart';
import 'foto_menu.dart';
import '../models/product_badge.dart';
import '../models/product_review.dart';
import '../utils/deskripsi_diskon.dart';
import 'dialog_actions.dart';
import 'product_badge_chips.dart';

/// What [QuantityDialog] hands back once "Tambah ke Keranjang" is tapped:
/// the quantity, one chosen option per the product's level group (e.g.
/// spice/sugar level), and an optional free-text note — used by
/// customer/kasir/admin alike when adding a line to the cart.
/// Bentuk chip pilihan di popup ini: kotak bersudut tumpul.
///
/// Tema aplikasi memberi chip radius 20, dan pada chip setinggi 32
/// piksel radius itu membulatkan sisinya penuh — jadi kapsul. Di sini
/// bentuknya kotak, supaya deretan pilihan terbaca sebagai deretan
/// tombol yang setara, bukan sebagai label yang menempel.
///
/// Sudutnya tetap tumpul. Sudut tajam di kontrol yang disentuh terbaca
/// keras, dan tidak ada satu pun sudut tajam lain di layar ini.
///
/// Disebut sekali dan dipakai bersama pilihan level maupun topping:
/// dua bentuk berbeda dalam satu popup terbaca sebagai dua jenis
/// kontrol yang berbeda, padahal keduanya sama-sama dipilih.
const _bentukChip = RoundedRectangleBorder(
  borderRadius: BorderRadius.all(Radius.circular(10)),
);

class QuantityDialogResult {
  final int quantity;
  final Map<String, String> selectedLevels;
  final List<String> selectedToppings;
  final String? notes;

  const QuantityDialogResult({
    required this.quantity,
    required this.selectedLevels,
    this.selectedToppings = const [],
    this.notes,
  });
}

/// Popup shown when a product card is tapped: lets the cashier/customer
/// type/adjust the quantity, pick a level per variant group (e.g. Level
/// Pedas, Level Gula) the product offers, add an optional note, and see
/// the computed subtotal (qty × unit price) live before it's added to
/// the cart.
class QuantityDialog extends StatefulWidget {
  final Product product;
  final int initialQuantity;
  final Map<String, String>? initialLevels;

  /// Topping yang sudah dipilih sebelumnya — dipakai saat baris
  /// keranjang disunting kembali.
  final List<String>? initialToppings;
  final String? initialNotes;

  /// Menampilkan sisa stok. Mati untuk pelanggan — lihat
  /// [ProductGridCard.showStock].
  final bool showStock;

  /// True when reopened on a line already in the cart. Changes the
  /// confirm label from "Tambah" to "Simpan" and offers a delete, so
  /// removing something you added by mistake doesn't require fiddling
  /// the quantity down to zero.
  final bool editing;

  /// Bintang dan angka terjual menu ini, kalau sudah dimuat layarnya.
  final ProductStats? stats;

  /// Sedang kena promo hari ini.
  final bool sedangDiskon;

  /// Promo yang mengenai menu ini, untuk dijelaskan isinya.
  ///
  /// Label DISKON di kartunya cuma memberi tahu ada potongan, tidak
  /// berapa dan tidak syaratnya. Yang sudah tertarik lalu mengetuk
  /// menunya justru sedang menanyakan dua hal itu — dan sebelumnya
  /// jawabannya baru muncul di layar bayar, saat pesanannya sudah
  /// terlanjur disusun.
  final List<Discount> diskon;

  /// Nama menu lain, untuk menyebut isi paket bundling.
  final Map<String, String> namaMenu;

  const QuantityDialog({
    super.key,
    required this.product,
    this.initialQuantity = 1,
    this.initialLevels,
    this.initialToppings,
    this.initialNotes,
    this.editing = false,
    this.showStock = false,
    this.stats,
    this.sedangDiskon = false,
    this.diskon = const [],
    this.namaMenu = const {},
  });

  @override
  State<QuantityDialog> createState() => _QuantityDialogState();
}

class _QuantityDialogState extends State<QuantityDialog> {
  late final TextEditingController _qtyCtrl;
  late final TextEditingController _notesCtrl;
  int _quantity = 1;
  late Map<String, String> _selectedLevels;

  /// Topping yang dipilih. Kosong secara bawaan — topping adalah
  /// tambahan, dan tambahan yang tercentang sendiri berarti pelanggan
  /// membayar sesuatu yang tidak pernah dia minta.
  late Set<String> _selectedToppings;

  @override
  void initState() {
    super.initState();
    _quantity = widget.initialQuantity < 1 ? 1 : widget.initialQuantity;
    _qtyCtrl = TextEditingController(text: '$_quantity');
    _notesCtrl = TextEditingController(text: widget.initialNotes ?? '');
    // Default every level group to its first option so a selection is
    // always present without the pemesan needing to touch each dropdown.
    _selectedLevels = {
      for (final group in widget.product.levelGroups)
        group: widget.initialLevels?[group] ??
            LevelGroupRegistry.firstOptionOf(group) ??
            '',
    };
    _selectedToppings = {...?widget.initialToppings};
  }

  /// Batas topping sudah tercapai — sisanya dimatikan, bukan
  /// disembunyikan. Pilihan yang lenyap membuat orang mengira menunya
  /// berubah; pilihan yang meredup memberi tahu ada batas.
  bool get _batasTercapai =>
      _selectedToppings.length >= widget.product.effectiveMaxToppings;

  /// Sisa stok hanya untuk yang berhak melihatnya, dan hanya kalau
  /// restonya memang menghitungnya.
  String get _stockNote => widget.showStock && widget.product.stock > 0
      ? ' • Stok: ${widget.product.stock}'
      : '';

  @override
  void dispose() {
    _qtyCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  /// Batas atas jumlah pesanan.
  ///
  /// Angka stok cuma membatasi kalau restonya memang mengisinya. Yang
  /// membiarkannya 0 bukan berarti tidak punya barang — dia cuma tidak
  /// menghitungnya, dan dulu itu membuat semua jumlah terkunci di 1.
  int get _maxQuantity => widget.product.stock > 0 ? widget.product.stock : 999;

  void _setQuantity(int value) {
    final clamped = value.clamp(1, _maxQuantity);
    setState(() {
      _quantity = clamped;
      _qtyCtrl.text = '$_quantity';
      _qtyCtrl.selection =
          TextSelection.collapsed(offset: _qtyCtrl.text.length);
    });
  }

  /// Harga yang ditampilkan: dasar, belum termasuk PPN.
  ///
  /// Dulu ia menambahkan PPN supaya cocok dengan kartu menunya. Kartu
  /// menunya kini menampilkan harga dasar, dan PPN berdiri sebagai
  /// barisnya sendiri saat membayar — jadi di sini pun tidak ada yang
  /// perlu ditambahkan.
  int _hargaTampil(int amount) => amount;

  /// Pengatur jumlah: kurang, angka, tambah.
  ///
  /// Satu tempat, dipakai di kepala dialog pada layar lebar dan di
  /// bawah pada layar sempit. Disalin jadi dua, suatu hari yang satu
  /// diperbaiki dan yang lain ketinggalan — dan yang ketinggalan adalah
  /// yang mengatur berapa banyak yang ditagihkan.
  Widget _pengaturJumlah({MainAxisAlignment rata = MainAxisAlignment.center}) =>
      Row(
        mainAxisAlignment: rata,
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton.filledTonal(
            icon: const Icon(Icons.remove),
            onPressed: () => _setQuantity(_quantity - 1),
          ),
          SizedBox(
            width: 56,
            child: TextField(
              inputFormatters: batasPanjang(kQtyMaxLength),
              controller: _qtyCtrl,
              textAlign: TextAlign.center,
              keyboardType: TextInputType.number,
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
              decoration: const InputDecoration(border: InputBorder.none),
              onChanged: (v) {
                final parsed = int.tryParse(v);
                if (parsed != null) _setQuantity(parsed);
              },
            ),
          ),
          IconButton.filledTonal(
            icon: const Icon(Icons.add),
            onPressed: () => _setQuantity(_quantity + 1),
          ),
        ],
      );

  /// Kepala dialog untuk layar lebar: foto petak, harga, pengatur
  /// jumlah — semuanya satu baris.
  /// Label menu: TERLARIS, BARU, DISKON, REKOMENDASI.
  ///
  /// Duduk tepat di atas nominalnya, bukan di bawah.
  ///
  /// Di bawah harga ia terbaca sebagai keterangan baris yang
  /// mendahuluinya — seolah menyifati angkanya, padahal ia menyifati
  /// menunya. Di atas, urutan bacanya jadi urutan yang masuk akal:
  /// menu apa ini, lalu berapa harganya.
  ///
  /// Kosong kalau tidak ada labelnya, dan yang kosong tidak menyisakan
  /// jarak: menu tanpa label tidak boleh punya lubang di tempat yang
  /// seharusnya diisi label.
  Widget _lencanaMenu() {
    final badges = [
      ...badgeDariKodeList(widget.product.badges),
      if (widget.sedangDiskon) ProductBadge.diskon,
    ];
    if (badges.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final b in urutkanBadge(badges))
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
              decoration: BoxDecoration(
                color: kBadgeWarna[b],
                borderRadius: BorderRadius.circular(5),
              ),
              child: Text(
                kBadgeLabel[b]!,
                style: const TextStyle(
                  fontSize: 9,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                  letterSpacing: 0.3,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _kepalaRingkas(NumberFormat currency, int priceDelta, int shownBase,
      int shownDelta, int unitPrice) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        if (FotoMenu.punyaFoto(widget.product)) ...[
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: SizedBox(
              width: 96,
              height: 96,
              child: FotoMenu(
                product: widget.product,
                kosong: const SizedBox.shrink(),
              ),
            ),
          ),
          const SizedBox(width: 14),
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              _lencanaMenu(),
              Text(
                currency.format(unitPrice),
                style:
                    const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
              ),
              if (priceDelta != 0)
                Text(
                  'dasar ${currency.format(shownBase)} '
                  '+ ${currency.format(shownDelta)}',
                  style: const TextStyle(color: Colors.grey, fontSize: 12),
                ),
              if (_stockNote.isNotEmpty)
                Text(
                  _stockNote.trim(),
                  style: const TextStyle(color: Colors.grey, fontSize: 12),
                ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        _pengaturJumlah(rata: MainAxisAlignment.end),
      ],
    );
  }

  /// Deretan pilihan satu kelompok level.
  ///
  /// Pilihan yang langsung terlihat, bukan dropdown. Dropdown
  /// menyembunyikan pilihannya di balik satu ketukan, lalu menuntut
  /// ketukan kedua untuk memilih. Pesanan dengan tiga kelompok level
  /// berarti enam ketukan sebelum satu item masuk keranjang — di depan
  /// antrean, dan di layar yang sebenarnya sanggup menampilkan semua
  /// pilihannya sekaligus.
  ///
  /// Harganya ikut tertulis pada pilihan yang menambah harga. Tanpa
  /// itu, yang memilih "Large" baru tahu harganya berubah saat melihat
  /// subtotal di bawah — dan yang membacakan harga ke pelanggan adalah
  /// kasir, sebelum sempat menggulir ke sana.
  Widget _pilihanLevel(String group, NumberFormat currency) {
    // Bertanda nama kelompoknya.
    //
    // Semua chip di dialog ini tinggal di satu Column yang sama, jadi
    // "chip pertama di bawah tulisan Level Es" sebenarnya menunjuk
    // chip pertama SELURUH dialog. Tanpa tanda ini, tes tata letak
    // membandingkan kelompok yang satu dengan chip milik kelompok
    // yang lain, dan lulus karena kebetulan.
    return KeyedSubtree(
      key: ValueKey('level-$group'),
      child: Wrap(
        spacing: 8,
        runSpacing: 6,
        children: [
          for (final opt in LevelGroupRegistry.optionsOf(group))
            () {
              final tambahan = widget.product.priceDeltaFor(group, opt);
              return ChoiceChip(
                shape: _bentukChip,
                label: Text(tambahan == 0
                    ? opt
                    : '$opt +${currency.format(_hargaTampil(tambahan))}'),
                selected: _selectedLevels[group] == opt,
                // Ketukan pada yang sudah terpilih diabaikan, bukan
                // melepasnya: kelompok level harus selalu punya satu
                // pilihan, dan yang kosong terkirim ke dapur tanpa level
                // sama sekali.
                onSelected: (_) => setState(() => _selectedLevels[group] = opt),
              );
            }(),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final currency = NumberFormat.currency(
      locale: 'id_ID',
      symbol: 'Rp ',
      decimalDigits: 0,
    );
    // Extra price from whichever level options are currently selected
    // (e.g. "Ukuran: Large") — added on top of the base price per item.
    final priceDelta = _selectedLevels.entries.fold<int>(
          0,
          (sum, e) => sum + widget.product.priceDeltaFor(e.key, e.value),
        ) +
        _selectedToppings.fold<int>(
          0,
          (sum, t) => sum + widget.product.toppingPrice(t),
        );
    // Priced the way the customer sees it on the menu: original + PPN.
    // The pre-tax figures are what gets stored on the order; this is
    // display only, so the dialog can't quote a different number than
    // the grid card the customer tapped.
    // Rounded on the combined figure, exactly as the cart does it, so
    // the subtotal shown here can't be a rupiah off what gets added.
    final unitPrice = _hargaTampil(widget.product.price + priceDelta);
    final shownBase = _hargaTampil(widget.product.price);
    final shownDelta = unitPrice - shownBase;
    final subtotal = unitPrice * _quantity;

    final layar = MediaQuery.sizeOf(context);
    // Jarak ke tepi layar: lebih rapat di tablet, karena 40 piksel di
    // tiap sisi di sana adalah ruang kosong yang dibayar dengan
    // gulungan.
    final jarakTepi = layar.width >= Breakpoints.tablet ? 24.0 : 16.0;
    final lebar = layar.width >= Breakpoints.tablet;

    return AlertDialog(
      // Dialog ini melebar mengikuti layar, bukan dibiarkan selebar
      // minimum Material.
      //
      // Tanpa lebar yang disebut tegas, AlertDialog memakai lebar
      // sekecil mungkin yang muat isinya — sekitar 280 piksel. Di
      // ponsel itu memang seluruh layar, tapi di tablet ia jadi kolom
      // kurus di tengah layar lega, dan pilihan ukuran, level es, level
      // gula, topping, serta catatan menumpuk jadi gulungan panjang.
      //
      // Kasir yang sedang melayani antrean menggulir itu satu per satu,
      // untuk tiap item, di layar yang sebenarnya sanggup menampilkan
      // semuanya sekaligus.
      //
      // Jaraknya ke tepi layar ikut dikecilkan di layar lebar: 40
      // piksel di tiap sisi tablet adalah ruang kosong yang dibayar
      // dengan gulungan.
      insetPadding: EdgeInsets.symmetric(horizontal: jarakTepi, vertical: 24),
      title: Text(widget.product.name),
      content: SizedBox(
        // Dihitung dari ruang yang BENAR-BENAR ada: lebar layar dikurangi
        // jarak tepi dialog di kedua sisi dan jarak isinya di kedua sisi.
        //
        // Ditetapkan sebagai batas bawah yang enak dilihat (280), ia
        // justru meluber di layar 320 piksel — lebarnya melebihi ruang
        // yang tersisa, dan isinya terpotong 54 piksel di kanan. Batas
        // bawah tidak boleh lebih besar daripada yang muat.
        //
        // Batas atas 680: melebihi itu barisnya terlalu panjang untuk
        // dibaca sekilas, dan fotonya (4:3) ikut memakan tinggi yang
        // justru sedang dihemat.
        width: (layar.width - jarakTepi * 2 - 48).clamp(200.0, 680.0),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // ── Kepala dialog ────────────────────────────────────────
              //
              // Di layar lebar fotonya mengecil jadi petak di kiri, dan
              // harga serta pengatur jumlah duduk di sebelahnya.
              //
              // Foto 4:3 selebar dialog tablet berarti satu gambar
              // setinggi 400-an piksel sebelum satu pun pilihan terlihat:
              // level es, level gula, ukuran, topping, dan catatan semua
              // terdorong ke bawah lipatan. Kasir yang sedang melayani
              // antrean menggulir melewati foto yang tidak dia butuhkan —
              // dia sudah tahu menu apa yang dipesan, yang dia butuhkan
              // pilihannya.
              //
              // Di ponsel fotonya tetap besar. Di sana lebar dialognya
              // sendiri yang sempit, petak kecil di kiri menyisakan kolom
              // kurus di kanan, dan yang memesan dari HP justru pelanggan
              // yang memang sedang memilih dengan mata.
              if (lebar)
                _kepalaRingkas(
                    currency, priceDelta, shownBase, shownDelta, unitPrice)
              else ...[
                if (FotoMenu.punyaFoto(widget.product))
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    // 4:3, bukan tinggi tetap 120.
                    //
                    // Tinggi tetap pada kotak selebar dialog memotong
                    // fotonya jadi pita — yang tersisa cuma sejalur tengah
                    // gambarnya, dan makanannya jadi tidak dikenali. Dengan
                    // perbandingan sisi, tingginya ikut lebar dialognya di
                    // layar mana pun.
                    child: AspectRatio(
                      aspectRatio: 4 / 3,
                      child: FotoMenu(
                        product: widget.product,
                        kosong: const SizedBox.shrink(),
                      ),
                    ),
                  ),
                if (FotoMenu.punyaFoto(widget.product))
                  const SizedBox(height: 12),
                Align(
                  alignment: Alignment.centerLeft,
                  child: _lencanaMenu(),
                ),
                Text(
                  priceDelta == 0
                      ? '${currency.format(shownBase)} / item$_stockNote'
                      : '${currency.format(unitPrice)} / item (dasar ${currency.format(shownBase)} + ${currency.format(shownDelta)})$_stockNote',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.grey),
                ),
              ],
              // Angka terjual diulang di sini, tidak dianggap sudah
              // terbaca di kartunya. Inilah layar tempat orang
              // benar-benar memutuskan — dan yang membukanya dari
              // keranjang tidak pernah melihat kartunya sama sekali.
              //
              // Labelnya sendiri sudah naik ke atas nominal, lihat
              // [_lencanaMenu].
              if (widget.stats != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child:
                        ProductStatsLine(stats: widget.stats, fontSize: 11.5),
                  ),
                ),
              () {
                final promo = deskripsiDiskon(
                  diskon: widget.diskon,
                  productId: widget.product.id,
                  kategori: widget.product.category,
                  namaMenu: widget.namaMenu,
                );
                if (promo.isEmpty) return const SizedBox.shrink();
                return Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Column(
                    children: [for (final p in promo) _KartuPromo(promo: p)],
                  ),
                );
              }(),
              if (widget.product.description != null &&
                  widget.product.description!.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  widget.product.description!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 13),
                ),
              ],
              if (widget.product.levelGroups.isNotEmpty) ...[
                const SizedBox(height: 16),
                for (final group in widget.product.levelGroups) ...[
                  // Di tablet: nama kelompok dan pilihannya sebaris.
                  //
                  // Bertumpuk, tiga kelompok level memakan enam baris
                  // dan tombol "Tambah ke Keranjang" terdorong ke bawah
                  // lipatan. Bersebelahan, tiga kelompok memakan tiga
                  // baris, dan mata menyusuri satu kolom nama di kiri
                  // alih-alih melompat naik-turun.
                  //
                  // Di ponsel tetap bertumpuk, dan itu bukan kemalasan:
                  // dialognya di sana cuma selebar 300-an piksel. Satu
                  // kolom nama memakan sepertiganya, menyisakan ruang
                  // yang tidak muat dua chip, jadi "Extra Sugar" dan
                  // "No Sugar" turun sendiri-sendiri — empat baris
                  // untuk satu kelompok, lebih panjang daripada yang
                  // hendak dipendekkan.
                  if (lebar)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Lebarnya DITETAPKAN, bukan mengikuti isinya.
                        // Nama yang panjangnya berbeda-beda membuat
                        // pilihannya mulai di tempat berbeda tiap
                        // kelompok, dan tepi kiri bergerigi itu justru
                        // yang dihindari dengan menyejajarkannya.
                        SizedBox(
                          width: 120,
                          child: Padding(
                            // Didorong turun supaya namanya sebaris
                            // dengan tulisan DI DALAM chip, bukan
                            // dengan tepi atas chipnya.
                            padding: const EdgeInsets.only(top: 9),
                            child: Text(group,
                                style: const TextStyle(
                                    fontWeight: FontWeight.w600, fontSize: 13)),
                          ),
                        ),
                        Expanded(child: _pilihanLevel(group, currency)),
                      ],
                    )
                  else ...[
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text(group,
                          style: const TextStyle(
                              fontWeight: FontWeight.w600, fontSize: 13)),
                    ),
                    const SizedBox(height: 6),
                    // Align, bukan Wrap telanjang: kolom dialog ini
                    // memusatkan anak-anaknya — fotonya dan pengatur
                    // jumlahnya memang duduk di tengah — jadi Wrap
                    // selebar isinya ikut terdorong ke tengah tanpa ada
                    // satu baris pun yang menyuruhnya.
                    Align(
                      alignment: Alignment.centerLeft,
                      child: _pilihanLevel(group, currency),
                    ),
                  ],
                  SizedBox(height: lebar ? 10 : 12),
                ],
              ],
              if (widget.product.toppings.isNotEmpty) ...[
                const SizedBox(height: 6),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    widget.product.maxToppings > 0
                        ? 'Topping (maks. ${widget.product.maxToppings})'
                        : 'Topping (opsional)',
                    style: const TextStyle(
                        fontWeight: FontWeight.w600, fontSize: 13),
                  ),
                ),
                const SizedBox(height: 6),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      for (final t in widget.product.toppings)
                        FilterChip(
                          shape: _bentukChip,
                          label: Text(t.price == 0
                              ? t.name
                              : '${t.name} +${currency.format(_hargaTampil(t.price))}'),
                          selected: _selectedToppings.contains(t.name),
                          // Yang sudah dipilih tetap bisa dilepas walau
                          // batasnya tercapai — kalau ikut mati, satu-satunya
                          // jalan mengubah pilihan adalah menutup dialognya.
                          onSelected: _batasTercapai &&
                                  !_selectedToppings.contains(t.name)
                              ? null
                              : (pilih) => setState(() {
                                    if (pilih) {
                                      _selectedToppings.add(t.name);
                                    } else {
                                      _selectedToppings.remove(t.name);
                                    }
                                  }),
                        ),
                    ],
                  ),
                ),
                if (_batasTercapai && widget.product.maxToppings > 0)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      'Sudah ${widget.product.maxToppings} topping — lepas satu '
                      'dulu untuk mengganti.',
                      style: TextStyle(
                          fontSize: 11, color: KaataTheme.mutedOf(context)),
                    ),
                  ),
                const SizedBox(height: 4),
              ],
              const SizedBox(height: 6),
              const Align(
                alignment: Alignment.centerLeft,
                child: Text('Catatan (opsional)',
                    style:
                        TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
              ),
              const SizedBox(height: 4),
              TextField(
                inputFormatters: batasPanjang(kNoteMaxLength),
                controller: _notesCtrl,
                maxLines: 2,
                decoration: InputDecoration(
                  isDense: true,
                  hintText: 'Contoh: tanpa bawang, pisah kuah, dll',
                  // Lebih pudar dan tidak tebal — ini contoh, bukan isi.
                  //
                  // Teks contoh yang sepekat teks sungguhan terbaca
                  // seperti catatan yang sudah tertulis: kasir
                  // membacakannya ke dapur, dan dapur menyiapkan pesanan
                  // "pisah kuah" yang tidak pernah diminta siapa pun.
                  hintStyle: TextStyle(
                    color: KaataTheme.mutedOf(context).withOpacity(0.7),
                    fontWeight: FontWeight.normal,
                    fontSize: 13.5,
                  ),
                  border: const OutlineInputBorder(),
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                ),
              ),
              // Di layar lebar pengaturnya sudah ada di kepala dialog,
              // sebaris dengan foto dan harganya.
              if (!lebar) ...[
                const SizedBox(height: 20),
                _pengaturJumlah(),
              ],
              const SizedBox(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  // Keduanya Flexible: subtotal besar seperti
                  // Rp 1.806.525 pada 18 piksel tebal bisa mepet di
                  // ponsel sempit, dan baris yang meluber memotong
                  // angkanya — yang dipotong justru digit paling kiri,
                  // jadi yang terbaca harga yang lebih murah daripada
                  // yang sebenarnya.
                  const Flexible(
                    child: Text('Subtotal', style: TextStyle(fontSize: 16)),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      currency.format(subtotal),
                      textAlign: TextAlign.right,
                      style: const TextStyle(
                          fontSize: 18, fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
      actionsAlignment: MainAxisAlignment.center,
      actions: [
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DialogActions(
              confirmLabel:
                  widget.editing ? 'Simpan Perubahan' : 'Tambah ke Keranjang',
              onConfirm: () => Navigator.of(context).pop(QuantityDialogResult(
                quantity: _quantity,
                selectedLevels: _selectedLevels,
                selectedToppings: _selectedToppings.toList(),
                notes: _notesCtrl.text.trim().isEmpty
                    ? null
                    : _notesCtrl.text.trim(),
              )),
              onCancel: () => Navigator.of(context).pop(),
            ),
            if (widget.editing)
              TextButton.icon(
                icon: const Icon(Icons.delete_outline, size: 18),
                label: const Text('Hapus dari keranjang'),
                style: TextButton.styleFrom(foregroundColor: Colors.red),
                onPressed: () => Navigator.of(context).pop(
                  const QuantityDialogResult(quantity: 0, selectedLevels: {}),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

/// Satu promo yang mengenai menu ini, dijelaskan isinya.
///
/// Diletakkan di dialog pesan, bukan di kartu menu: kartu selebar
/// setengah layar tidak muat menampung syarat jumlah dan daftar isi
/// paket, dan memaksakannya berarti kalimat terpotong — yang justru
/// lebih menyesatkan daripada tidak ada.
class _KartuPromo extends StatelessWidget {
  final DeskripsiDiskon promo;

  const _KartuPromo({required this.promo});

  @override
  Widget build(BuildContext context) {
    const merah = Color(0xFFDC2626);
    final muted = KaataTheme.mutedOf(context);

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 11),
      decoration: BoxDecoration(
        color: merah.withOpacity(0.07),
        border: Border.all(color: merah.withOpacity(0.35)),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.sell_outlined, size: 15, color: merah),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  promo.judul,
                  style: const TextStyle(
                      fontSize: 13, fontWeight: FontWeight.bold, color: merah),
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          Text(promo.potongan,
              style:
                  const TextStyle(fontSize: 14.5, fontWeight: FontWeight.bold)),
          const SizedBox(height: 3),
          Text(promo.syarat,
              style: TextStyle(fontSize: 12, color: muted, height: 1.35)),
          if (promo.paket.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              'Harus dibeli bersama: ${promo.paket.join(', ')}',
              style: TextStyle(fontSize: 12, color: muted, height: 1.35),
            ),
          ],
          if (promo.sampai != null) ...[
            const SizedBox(height: 4),
            Text(promo.sampai!, style: TextStyle(fontSize: 11.5, color: muted)),
          ],
        ],
      ),
    );
  }
}
