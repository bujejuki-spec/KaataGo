import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import '../db/foto_menu_repository.dart';
import '../utils/pesan_galat.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../models/level_option.dart';
import '../models/product.dart';
import '../models/product_badge.dart';
import '../providers/category_provider.dart';
import '../widgets/edit_action_bar.dart';
import '../providers/product_provider.dart';
import 'category_management_screen.dart';
import 'katalog_siap.dart';
import '../utils/rupiah_input.dart';
import '../utils/tax_calculator.dart';
import '../theme.dart';
import '../db/restaurant_repository.dart';
import '../providers/auth_provider.dart';
import '../utils/field_rules.dart';
import '../widgets/app_toast.dart';
import '../utils/akses_menu.dart';
import '../widgets/dialog_actions.dart';
import '../widgets/required_label.dart';
import '../utils/lebar_web.dart';

class ProductFormScreen extends StatefulWidget {
  final Product? existing;

  const ProductFormScreen({super.key, this.existing});

  @override
  State<ProductFormScreen> createState() => _ProductFormScreenState();
}

class _ProductFormScreenState extends State<ProductFormScreen> {
  final _fotoMenu = FotoMenuRepository();
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameCtrl;
  late final TextEditingController _descriptionCtrl;
  late final TextEditingController _priceCtrl;
  late final TextEditingController _stockCtrl;
  final _picker = ImagePicker();
  String? _selectedCategory;
  String? _existingPhotoBase64;
  Uint8List? _pickedPhoto;
  bool _photoRemoved = false;
  late Set<String> _selectedLevelGroups;

  /// Baris topping yang sedang disunting. Nama dan harganya dipegang
  /// controller supaya isian yang belum disimpan tidak hilang saat baris
  /// lain ditambah atau dibuang.
  final List<({TextEditingController nama, TextEditingController harga})>
      _topping = [];
  late final _maxToppingCtrl = TextEditingController();

  /// Resto's PPN rate, loaded once so the form can preview the selling
  /// price. Nothing is stored with the product — only the original price
  /// is persisted, and PPN is applied wherever the price is shown.
  double _ppnPercent = 0;

  late bool _ppnExempt;

  /// Label yang dinyatakan merchant. Kode, bukan enum, karena inilah
  /// bentuk yang tersimpan — dan menyimpan enum berarti satu penerjemah
  /// lagi yang bisa tidak sepakat.
  late Set<String> _badges;
  late bool _outOfStock;
  late bool _serviceExempt;

  /// Adding a brand-new product has nothing to accidentally overwrite,
  /// so it starts directly editable. Editing an existing one opens
  /// view-only (all fields greyed) until "Edit" is tapped.
  late bool _editing;
  bool _saving = false;

  /// Everything Batal has to put back. Only populated for an existing
  /// product — for a new one, Batal just abandons the screen instead.
  Map<String, dynamic> _snapshot = const {};

  /// One price-delta controller per (group, option) — e.g. "Ukuran" →
  /// "Large" → "5000" means picking Large adds Rp 5.000 on top of the
  /// base price. Pre-built for every known option so toggling a group's
  /// chip on/off never loses what was typed.
  final Map<String, Map<String, TextEditingController>> _priceDeltaCtrls = {};

  @override
  void initState() {
    super.initState();
    final p = widget.existing;
    _nameCtrl = TextEditingController(text: p?.name ?? '');
    _descriptionCtrl = TextEditingController(text: p?.description ?? '');
    _priceCtrl = TextEditingController(text: formatRupiahInput(p?.price));
    _stockCtrl = TextEditingController(text: p?.stock.toString() ?? '');
    _selectedCategory = p?.category;
    _existingPhotoBase64 = p?.photoBase64;
    _selectedLevelGroups = (p?.levelGroups ?? const []).toSet();
    for (final t in p?.toppings ?? const <Topping>[]) {
      _topping.add((
        nama: TextEditingController(text: t.name),
        harga: TextEditingController(
            text: t.price == 0 ? '' : formatRupiahInput(t.price)),
      ));
    }
    _maxToppingCtrl.text =
        (p?.maxToppings ?? 0) == 0 ? '' : '${p!.maxToppings}';
    _ppnExempt = p?.ppnExempt ?? false;
    _badges = {...?p?.badges};
    _outOfStock = p?.outOfStock ?? false;
    _serviceExempt = p?.serviceExempt ?? false;
    _editing = widget.existing == null;
    for (final entry in LevelGroupRegistry.all.entries) {
      _priceDeltaCtrls[entry.key] = {
        for (final option in entry.value)
          option: TextEditingController(
            text: formatRupiahInput(p?.priceDeltaFor(entry.key, option) ?? 0),
          ),
      };
    }

    WidgetsBinding.instance.addPostFrameCallback((_) => _loadPpnRate());
  }

  Future<void> _loadPpnRate() async {
    final restoId = context.read<AuthProvider>().restoId;
    if (restoId == null) return;
    try {
      final resto = await RestaurantRepository().getOnce(restoId);
      if (!mounted || resto == null) return;
      setState(() => _ppnPercent = resto.ppnPercent);
    } catch (_) {
      // Offline — the preview just mirrors the original price.
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _descriptionCtrl.dispose();
    _priceCtrl.dispose();
    _stockCtrl.dispose();
    for (final group in _priceDeltaCtrls.values) {
      for (final ctrl in group.values) {
        ctrl.dispose();
      }
    }
    super.dispose();
  }

  Future<void> _pickPhoto() async {
    // Kept small (max 500px wide, 70% JPEG quality) so the base64 string
    // stays a reasonable size in both local SQLite and Firestore.
    final picked = await _picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 500,
      imageQuality: 70,
    );
    if (picked == null) return;
    // Byte, bukan `File`. `File` datang dari `dart:io` dan di konsol web
    // cuma tempelan yang melempar galat begitu disentuh — `picked.path`
    // di sana bukan jalur berkas melainkan alamat blob. Akibatnya
    // mengganti foto menu dari peramban tidak pernah bisa dilakukan, dan
    // tidak ada pesan yang menjelaskannya.
    final bytes = await picked.readAsBytes();
    if (!mounted) return;
    setState(() {
      _pickedPhoto = bytes;
      _photoRemoved = false;
    });
  }

  void _removePhoto() {
    setState(() {
      _pickedPhoto = null;
      _existingPhotoBase64 = null;
      _photoRemoved = true;
    });
  }

  bool get _isEditingExisting => widget.existing != null;

  void _startEdit() {
    _snapshot = {
      'name': _nameCtrl.text,
      'description': _descriptionCtrl.text,
      'price': _priceCtrl.text,
      'stock': _stockCtrl.text,
      'category': _selectedCategory,
      'levelGroups': {..._selectedLevelGroups},
      'ppnExempt': _ppnExempt,
      'badges': {..._badges},
      'outOfStock': _outOfStock,
      'serviceExempt': _serviceExempt,
      'existingPhoto': _existingPhotoBase64,
      'pickedPhoto': _pickedPhoto,
      'photoRemoved': _photoRemoved,
      'deltas': {
        for (final g in _priceDeltaCtrls.entries)
          g.key: {for (final o in g.value.entries) o.key: o.value.text},
      },
    };
    setState(() => _editing = true);
  }

  void _cancelEdit() {
    // Creating a new product has no previous state to return to, so
    // cancelling means leaving the form entirely.
    if (!_isEditingExisting) {
      Navigator.of(context).pop();
      return;
    }

    _nameCtrl.text = _snapshot['name'] as String? ?? '';
    _descriptionCtrl.text = _snapshot['description'] as String? ?? '';
    _priceCtrl.text = _snapshot['price'] as String? ?? '';
    _stockCtrl.text = _snapshot['stock'] as String? ?? '';
    _selectedCategory = _snapshot['category'] as String?;
    _selectedLevelGroups = {
      ...(_snapshot['levelGroups'] as Set<String>? ?? const {})
    };
    _ppnExempt = _snapshot['ppnExempt'] as bool? ?? false;
    _badges = {...(_snapshot['badges'] as Set<String>? ?? const {})};
    _outOfStock = _snapshot['outOfStock'] as bool? ?? false;
    _serviceExempt = _snapshot['serviceExempt'] as bool? ?? false;
    _existingPhotoBase64 = _snapshot['existingPhoto'] as String?;
    _pickedPhoto = _snapshot['pickedPhoto'] as Uint8List?;
    _photoRemoved = _snapshot['photoRemoved'] as bool? ?? false;
    final deltas =
        _snapshot['deltas'] as Map<String, Map<String, String>>? ?? const {};
    for (final g in _priceDeltaCtrls.entries) {
      for (final o in g.value.entries) {
        o.value.text = deltas[g.key]?[o.key] ?? '';
      }
    }
    _formKey.currentState?.reset();
    setState(() => _editing = false);
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _saving = true);
    final provider = context.read<ProductProvider>();
    final name = _nameCtrl.text.trim();
    final description = _descriptionCtrl.text.trim();
    final category = _selectedCategory!;
    final price = parseRupiah(_priceCtrl.text)!;
    // Stok boleh kosong. Yang tidak mengisinya bukan resto yang
    // kehabisan — cuma resto yang tidak menghitung, dan itu mayoritas.
    final stock = int.tryParse(_stockCtrl.text.trim()) ?? 0;

    // Id-nya ditentukan di sini untuk produk baru, bukan di provider.
    // Berkas di Storage dinamai menurut id produknya, jadi id itu harus
    // sudah ada sebelum fotonya diunggah — bukan sesudah barisnya
    // tersimpan.
    final productId = widget.existing?.id ?? const Uuid().v4();

    // Foto baru naik ke Storage, dan base64-nya TIDAK ditulis lagi.
    //
    // Aliran realtime Supabase tidak bisa memilih kolom, jadi selama
    // base64 ada di baris produk ia terkirim ulang tiap kali menu dibuka
    // dan tiap kali satu produk berubah. Yang lama dibiarkan apa adanya
    // di barisnya sampai dipindahkan lewat tombol di Kelola Produk —
    // mengosongkannya sekarang membuat menu di aplikasi versi lama
    // kehilangan gambarnya.
    String? photoBase64 = _existingPhotoBase64;
    String? photoUrl = widget.existing?.photoUrl;
    if (_pickedPhoto != null) {
      final bytes = _pickedPhoto!;
      try {
        await _fotoMenu.simpan(
          restoId: provider.restoId!,
          productId: productId,
          bytes: bytes,
        );
        // Fotonya sekarang di `product_photos`. Keduanya di baris
        // produk dilepas supaya tidak ada salinan kedua yang ikut
        // terkirim tiap kali barisnya berubah.
        photoBase64 = null;
        photoUrl = null;
      } catch (e) {
        if (!mounted) return;
        setState(() => _saving = false);
        showAppToast(context, 'Foto gagal diunggah: ${pesanGalat(e)}',
            isError: true);
        return;
      }
    } else if (_photoRemoved) {
      photoBase64 = null;
      photoUrl = null;
      if (widget.existing != null) {
        // Kegagalannya diabaikan: barisnya sudah tidak menunjuk ke sana,
        // dan berkas yatim di Storage jauh lebih ringan daripada
        // penyimpanan produk yang gagal gara-gara pembersihan.
        try {
          await _fotoMenu.hapus(productId);
        } catch (_) {}
      }
    }

    final levelPrices = <String, Map<String, int>>{
      for (final group in _selectedLevelGroups)
        group: {
          for (final entry in _priceDeltaCtrls[group]!.entries)
            entry.key: parseRupiah(entry.value.text) ?? 0,
        },
    };

    // Baris tanpa nama dibuang diam-diam: itu baris yang ditambah lalu
    // ditinggalkan, dan menyimpannya berarti menawarkan topping tak
    // bernama ke pelanggan.
    final toppings = <Topping>[
      for (final t in _topping)
        if (t.nama.text.trim().isNotEmpty)
          Topping(
            name: t.nama.text.trim(),
            price: parseRupiah(t.harga.text) ?? 0,
          ),
    ];
    final maxToppings =
        (int.tryParse(_maxToppingCtrl.text.trim()) ?? 0).clamp(0, 99);

    // ── Kenapa ada try di sini sekarang ─────────────────────────
    //
    // Sebelumnya tidak ada sama sekali. Galat apa pun menggantung
    // _saving di true: tombolnya mati, tidak ada pesan, dan
    // satu-satunya jalan keluar adalah menutup layarnya — yang
    // membuang apa yang baru diketik.
    try {
      if (widget.existing == null) {
        await provider.addProduct(
          id: productId,
          photoUrl: photoUrl,
          name: name,
          category: category,
          price: price,
          stock: stock,
          description: description.isEmpty ? null : description,
          photoBase64: photoBase64,
          levelGroups: _selectedLevelGroups.toList(),
          levelPrices: levelPrices,
          toppings: toppings,
          maxToppings: maxToppings,
          ppnExempt: _ppnExempt,
          serviceExempt: _serviceExempt,
          outOfStock: _outOfStock,
          badges: _badges.toList(),
        );
      } else {
        await provider.updateProduct(widget.existing!.copyWith(
          name: name,
          category: category,
          price: price,
          stock: stock,
          description: description.isEmpty ? null : description,
          photoBase64: photoBase64,
          photoUrl: photoUrl,
          levelGroups: _selectedLevelGroups.toList(),
          levelPrices: levelPrices,
          toppings: toppings,
          maxToppings: maxToppings,
          ppnExempt: _ppnExempt,
          serviceExempt: _serviceExempt,
          outOfStock: _outOfStock,
          badges: _badges.toList(),
        ));
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      showAppToast(context, 'Gagal menyimpan: ${pesanGalat(e)}', isError: true);
      return;
    }

    if (!mounted) return;
    if (widget.existing != null) {
      setState(() {
        _editing = false;
        _saving = false;
      });
      showAppToast(context, 'Produk disimpan');
    } else {
      Navigator.of(context).pop();
    }
  }

  /// Menghapus produk ini, setelah ditanya sekali.
  ///
  /// Produk yang terhapus TIDAK menghapus pesanan yang pernah
  /// memakainya: riwayat menyimpan nama dan harganya sendiri, bukan
  /// rujukan ke barisnya. Jadi laporan penjualan bulan lalu tetap utuh
  /// sesudah produknya dihapus hari ini — dan itu memang yang
  /// diharapkan orang yang menghapus menu yang sudah tidak dijual.
  ///
  /// Pertanyaannya menyebut NAMANYA. "Hapus produk?" tanpa nama adalah
  /// pertanyaan yang dijawab ya oleh orang yang mengira sedang
  /// menghapus produk lain.
  Future<void> _hapus() async {
    final produk = widget.existing;
    if (produk == null) return;

    // Ditanya SEBELUM pertanyaannya.
    //
    // Penjaga yang sebenarnya ada di server — pemicu yang menolak
    // penghapusan selama masih ada pesanan berjalan. Tapi membiarkan
    // orangnya menjawab "ya" pada pertanyaan yang sudah pasti ditolak
    // adalah cara terburuk menyampaikannya: dia sudah memutuskan,
    // sudah menekan tombol merah, dan baru setelah itu diberi tahu
    // bahwa keputusannya tidak berlaku.
    final berjalan =
        await context.read<ProductProvider>().pesananBerjalanUntuk(produk.id);
    if (!mounted) return;
    if (berjalan > 0) {
      showAppToast(
        context,
        'Belum bisa dihapus — "${produk.name}" masih dipakai $berjalan '
        'pesanan yang belum selesai. Tunggu sampai semuanya selesai '
        'atau dibatalkan.',
        isError: true,
      );
      return;
    }

    final yakin = await showDialog<bool>(
      context: context,
      // Dialognya dibuka di navigator yang SAMA dengan yang
      // menutupnya. Lihat catatan di dialog_di_navigator_test.dart.
      useRootNavigator: false,
      builder: (_) => AlertDialog(
        title: const Text('Hapus produk?'),
        content: Text('"${produk.name}" akan hilang dari daftar menu. '
            'Pesanan yang sudah pernah memakainya tetap tersimpan.'),
        actionsAlignment: MainAxisAlignment.center,
        actions: [
          DialogActions(
            confirmLabel: 'Hapus',
            destructive: true,
            onConfirm: () => Navigator.pop(context, true),
            onCancel: () => Navigator.pop(context, false),
          ),
        ],
      ),
    );
    if (yakin != true || !mounted) return;

    try {
      await context.read<ProductProvider>().deleteProduct(produk.id);
      if (!mounted) return;
      showAppToast(context, '"${produk.name}" dihapus.');
      Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      showAppToast(context, 'Gagal menghapus: ${pesanGalat(e)}', isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isEditing = widget.existing != null;
    final categories = context.watch<CategoryProvider>().categories;

    // If editing a product whose category was since deleted, keep it
    // selectable so saving without changing it doesn't silently fail.
    final categoryNames = categories.map((c) => c.name).toSet();
    if (_selectedCategory != null &&
        !categoryNames.contains(_selectedCategory)) {
      categoryNames.add(_selectedCategory!);
    }

    ImageProvider? photoPreview;
    if (_pickedPhoto != null) {
      photoPreview = MemoryImage(_pickedPhoto!);
    } else if (_existingPhotoBase64 != null) {
      photoPreview = MemoryImage(base64Decode(_existingPhotoBase64!));
    } else if (!_photoRemoved &&
        widget.existing?.photoUrl != null &&
        widget.existing!.photoUrl!.isNotEmpty) {
      // Produk yang fotonya sudah pindah ke Storage tidak punya base64
      // lagi. Tanpa cabang ini formulirnya tampak seperti produk tanpa
      // foto, dan yang membukanya akan mengunggah ulang gambar yang
      // sebenarnya sudah ada.
      photoPreview = NetworkImage(widget.existing!.photoUrl!);
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(isEditing ? 'Edit Produk' : 'Tambah Produk'),
        actions: [
          if (isEditing && !_editing) ...[
            IconButton(
              icon: const Icon(Icons.edit_outlined),
              tooltip: 'Edit',
              onPressed: _startEdit,
            ),
            // Hapus ada di sini, bukan cuma tekan-lama di daftar.
            //
            // Tekan-lama tidak punya penanda apa pun di layar, jadi
            // satu-satunya cara menemukannya adalah diberi tahu orang
            // lain. Yang mencarinya membuka produknya dulu — ke sini —
            // dan tidak menemukan apa-apa.
            //
            // Hanya saat TIDAK sedang menyunting: tombol merah di
            // sebelah formulir yang sedang diisi adalah tombol yang
            // ditekan saat orangnya bermaksud menyimpan.
            if (bolehUbahDiSini(context))
              IconButton(
                icon: const Icon(Icons.delete_outline),
                color: KaataTheme.onTintOf(context, Colors.red),
                tooltip: 'Hapus produk',
                onPressed: _hapus,
              ),
          ],
        ],
      ),
      // Kotak fotonya setinggi 160 piksel dan selebar isi. Tanpa batas
      // lebar, di jendela 1600 piksel ia jadi pita 1600x160 dan
      // gambarnya — yang dipasang dengan BoxFit.cover — terpotong jadi
      // segaris tipis di tengah.
      body: IsiWebTerpusat(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Form(
            key: _formKey,
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Stack(
                    children: [
                      GestureDetector(
                        onTap: _editing ? _pickPhoto : null,
                        child: Container(
                          height: 160,
                          width: double.infinity,
                          decoration: BoxDecoration(
                            color: KaataTheme.softFillOf(context),
                            borderRadius: BorderRadius.circular(12),
                            border:
                                Border.all(color: KaataTheme.borderOf(context)),
                            image: photoPreview != null
                                ? DecorationImage(
                                    image: photoPreview, fit: BoxFit.cover)
                                : null,
                          ),
                          child: photoPreview == null
                              ? Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(Icons.add_a_photo_outlined,
                                        size: 36,
                                        color: KaataTheme.mutedOf(context)),
                                    const SizedBox(height: 6),
                                    Text('Tambah Foto Produk',
                                        style: TextStyle(
                                            color:
                                                KaataTheme.mutedOf(context))),
                                  ],
                                )
                              : Align(
                                  alignment: Alignment.bottomRight,
                                  child: Container(
                                    margin: const EdgeInsets.all(8),
                                    padding: const EdgeInsets.all(6),
                                    decoration: const BoxDecoration(
                                      color: Colors.black54,
                                      shape: BoxShape.circle,
                                    ),
                                    child: const Icon(Icons.edit,
                                        size: 16, color: Colors.white),
                                  ),
                                ),
                        ),
                      ),
                      if (photoPreview != null && _editing)
                        Positioned(
                          top: 8,
                          right: 8,
                          child: GestureDetector(
                            onTap: _removePhoto,
                            child: Container(
                              padding: const EdgeInsets.all(6),
                              decoration: const BoxDecoration(
                                color: Colors.black54,
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(Icons.close,
                                  size: 16, color: Colors.white),
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  SwitchListTile(
                    value: !_ppnExempt,
                    onChanged: _editing
                        ? (v) => setState(() => _ppnExempt = !v)
                        : null,
                    title: const Text('Kena PPN'),
                    subtitle: const Text(
                        'Matikan kalau produk ini dibebaskan PPN',
                        style: TextStyle(fontSize: 12)),
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                  ),
                  SwitchListTile(
                    value: !_serviceExempt,
                    onChanged: _editing
                        ? (v) => setState(() => _serviceExempt = !v)
                        : null,
                    title: const Text('Kena Biaya Service'),
                    subtitle: const Text('Hanya berlaku untuk pesanan Dine In',
                        style: TextStyle(fontSize: 12)),
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                  ),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: _nameCtrl,
                    enabled: _editing,
                    decoration: InputDecoration(
                      label: requiredLabel('Nama produk'),
                      filled: !_editing,
                      fillColor:
                          _editing ? null : KaataTheme.disabledFillOf(context),
                    ),
                    inputFormatters: nameFormatters,
                    textCapitalization: TextCapitalization.words,
                    validator: (v) => validateName(v, label: 'Nama produk'),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    inputFormatters: batasPanjang(kNoteMaxLength),
                    controller: _descriptionCtrl,
                    enabled: _editing,
                    decoration: InputDecoration(
                      labelText: 'Deskripsi (opsional)',
                      alignLabelWithHint: true,
                      filled: !_editing,
                      fillColor:
                          _editing ? null : KaataTheme.disabledFillOf(context),
                    ),
                    maxLines: 3,
                  ),
                  const SizedBox(height: 12),
                  if (categoryNames.isEmpty)
                    Card(
                      color: KaataTheme.tintOf(context, Colors.orange),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('Belum ada kategori.'),
                            const SizedBox(height: 8),
                            OutlinedButton(
                              // Dibungkus KatalogSiap, bukan didorong
                              // telanjang.
                              //
                              // CategoryManagementScreen ditulis tanpa
                              // AppBar karena aslinya sebuah tab —
                              // judul dan tombol kembalinya dipegang
                              // layar induk. Didorong sebagai halaman
                              // penuh, tidak ada yang memegangnya: yang
                              // muncul daftar tanpa judul dan tanpa
                              // jalan kembali.
                              //
                              // KatalogSiap juga yang memuat kategori
                              // dan level lebih dulu. Tanpa induk
                              // "Kelola Produk", tidak ada yang
                              // memuatkannya.
                              onPressed: () => Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => const KatalogSiap(
                                    judul: 'Kategori',
                                    child: CategoryManagementScreen(),
                                  ),
                                ),
                              ),
                              child: const Text('Tambah Kategori Dulu'),
                            ),
                          ],
                        ),
                      ),
                    )
                  else
                    DropdownButtonFormField<String>(
                      value: _selectedCategory,
                      decoration: InputDecoration(
                        label: requiredLabel('Kategori'),
                        filled: !_editing,
                        fillColor: _editing
                            ? null
                            : KaataTheme.disabledFillOf(context),
                      ),
                      items: categoryNames
                          .map((name) =>
                              DropdownMenuItem(value: name, child: Text(name)))
                          .toList(),
                      onChanged: _editing
                          ? (value) => setState(() => _selectedCategory = value)
                          : null,
                      validator: (v) => v == null ? 'Wajib dipilih' : null,
                    ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _priceCtrl,
                    enabled: _editing,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      label: requiredLabel('Harga Original (Rp)'),
                      helperText: 'Harga bersih, belum termasuk PPN',
                      filled: !_editing,
                      fillColor:
                          _editing ? null : KaataTheme.disabledFillOf(context),
                    ),
                    keyboardType: TextInputType.number,
                    inputFormatters: [ThousandsInputFormatter()],
                    validator: (v) {
                      if (parseRupiah(v ?? '') == null) {
                        return 'Wajib diisi, angka';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 12),
                  _SellingPricePreview(
                    basePrice: parseRupiah(_priceCtrl.text) ?? 0,
                    ppnPercent: _ppnPercent,
                    ppnExempt: _ppnExempt,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    inputFormatters: batasPanjang(kAmountMaxLength),
                    controller: _stockCtrl,
                    enabled: _editing,
                    decoration: InputDecoration(
                      labelText: 'Stok (opsional)',
                      helperText: 'Kosongkan kalau tidak dihitung. Tidak '
                          'menentukan produk muncul atau tidak.',
                      helperMaxLines: 2,
                      filled: !_editing,
                      fillColor:
                          _editing ? null : KaataTheme.disabledFillOf(context),
                    ),
                    keyboardType: TextInputType.number,
                    validator: (v) {
                      if (v == null || v.trim().isEmpty) return null;
                      if (int.tryParse(v.trim()) == null) return 'Harus angka';
                      return null;
                    },
                  ),
                  const SizedBox(height: 8),
                  // Inilah yang menentukan produknya bisa dipesan atau
                  // tidak — dinyatakan sengaja, bukan disimpulkan dari angka
                  // stok yang mungkin tidak pernah diperbarui.
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: const Text('Tandai Habis (Out of Stock)'),
                    subtitle: const Text(
                      'Tetap tampil di menu dengan tanda habis, tapi tidak '
                      'bisa dipesan.',
                      style: TextStyle(fontSize: 11.5),
                    ),
                    value: _outOfStock,
                    activeColor: Colors.red,
                    onChanged: _editing
                        ? (v) => setState(() => _outOfStock = v)
                        : null,
                  ),
                  const SizedBox(height: 16),
                  const Text('Label Menu (opsional)',
                      style: TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 4),
                  Text(
                    'Tampil sebagai stiker kecil di atas foto menu — di layar '
                    'kasir maupun di HP pelanggan. Label "DISKON" tidak ada di '
                    'sini: itu muncul sendiri selama promonya berjalan.',
                    style: TextStyle(
                        fontSize: 11.5, color: KaataTheme.mutedOf(context)),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final b in kBadgeBisaDipilih)
                        () {
                          final kode = kBadgeKode[b]!;
                          final aktif = _badges.contains(kode);
                          return FilterChip(
                            selected: aktif,
                            avatar: Icon(kBadgeIkon[b],
                                size: 16,
                                color: aktif ? Colors.white : kBadgeWarna[b]),
                            label: Text(kBadgeKeterangan[b]!),
                            labelStyle: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: aktif
                                  ? Colors.white
                                  : KaataTheme.textOf(context),
                            ),
                            selectedColor: kBadgeWarna[b],
                            checkmarkColor: Colors.white,
                            showCheckmark: false,
                            onSelected: _editing
                                ? (v) => setState(() {
                                      if (v) {
                                        _badges.add(kode);
                                      } else {
                                        _badges.remove(kode);
                                      }
                                    })
                                : null,
                          );
                        }(),
                    ],
                  ),
                  const SizedBox(height: 16),
                  const Text('Level / Varian (opsional)',
                      style: TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 4),
                  Text(
                    'Pilih level yang tersedia untuk produk ini — pemesan akan diminta memilih salah satu opsi per level.',
                    style: TextStyle(
                        color: KaataTheme.mutedOf(context), fontSize: 12),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: LevelGroupRegistry.names.map((group) {
                      final selected = _selectedLevelGroups.contains(group);
                      return FilterChip(
                        label: Text(group),
                        selected: selected,
                        onSelected: !_editing
                            ? null
                            : (value) => setState(() {
                                  if (value) {
                                    _selectedLevelGroups.add(group);
                                  } else {
                                    _selectedLevelGroups.remove(group);
                                  }
                                }),
                      );
                    }).toList(),
                  ),
                  for (final group in _selectedLevelGroups) ...[
                    const SizedBox(height: 12),
                    Card(
                      color: KaataTheme.softFillOf(context),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Tambahan harga — $group',
                                style: const TextStyle(
                                    fontWeight: FontWeight.w600, fontSize: 13)),
                            const SizedBox(height: 4),
                            Text(
                              'Kosongkan/0 kalau opsi itu tidak menambah harga dari harga dasar.',
                              style: TextStyle(
                                  color: KaataTheme.mutedOf(context),
                                  fontSize: 11),
                            ),
                            const SizedBox(height: 8),
                            for (final option
                                in LevelGroupRegistry.optionsOf(group))
                              Padding(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 4),
                                child: Row(
                                  children: [
                                    Expanded(child: Text(option)),
                                    SizedBox(
                                      width: 110,
                                      child: TextFormField(
                                        controller:
                                            _priceDeltaCtrls[group]![option],
                                        enabled: _editing,
                                        keyboardType: TextInputType.number,
                                        inputFormatters: [
                                          ThousandsInputFormatter()
                                        ],
                                        decoration: InputDecoration(
                                          isDense: true,
                                          prefixText: 'Rp ',
                                          border: const OutlineInputBorder(),
                                          contentPadding:
                                              const EdgeInsets.symmetric(
                                                  horizontal: 8, vertical: 8),
                                          filled: !_editing,
                                          fillColor: _editing
                                              ? null
                                              : KaataTheme.disabledFillOf(
                                                  context),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 20),
                  const Text('Topping (opsional)',
                      style: TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 4),
                  Text(
                    'Tambahan yang bisa dipilih beberapa sekaligus, masing-masing '
                    'dengan harganya sendiri. Beda dengan Level yang cuma bisa '
                    'dipilih satu.',
                    style: TextStyle(
                        color: KaataTheme.mutedOf(context), fontSize: 12),
                  ),
                  const SizedBox(height: 10),
                  for (var i = 0; i < _topping.length; i++)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(
                        children: [
                          Expanded(
                            child: TextFormField(
                              inputFormatters: batasPanjang(kNameMaxLength),
                              controller: _topping[i].nama,
                              enabled: _editing,
                              decoration: InputDecoration(
                                isDense: true,
                                labelText: 'Nama topping',
                                hintText: 'Keju, Telur, Extra Pedas',
                                floatingLabelBehavior:
                                    FloatingLabelBehavior.always,
                                border: const OutlineInputBorder(),
                                filled: !_editing,
                                fillColor: _editing
                                    ? null
                                    : KaataTheme.disabledFillOf(context),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          SizedBox(
                            width: 140,
                            child: TextFormField(
                              controller: _topping[i].harga,
                              enabled: _editing,
                              keyboardType: TextInputType.number,
                              inputFormatters: [ThousandsInputFormatter()],
                              decoration: InputDecoration(
                                isDense: true,
                                labelText: 'Harga',
                                hintText: '0',
                                // `prefixText` hanya muncul saat kolomnya
                                // disentuh, jadi kotak yang masih kosong
                                // tampak tanpa keterangan apa pun — dua
                                // kotak berdampingan tanpa label, dan yang
                                // mengisinya harus menebak mana yang mana.
                                // Sebagai prefixIcon, "Rp" selalu terlihat.
                                prefixIcon: Padding(
                                  padding:
                                      const EdgeInsets.only(left: 10, right: 4),
                                  child: Text(
                                    'Rp',
                                    style: TextStyle(
                                      fontSize: 13,
                                      color: KaataTheme.mutedOf(context),
                                    ),
                                  ),
                                ),
                                prefixIconConstraints: const BoxConstraints(
                                    minWidth: 0, minHeight: 0),
                                border: const OutlineInputBorder(),
                                filled: !_editing,
                                fillColor: _editing
                                    ? null
                                    : KaataTheme.disabledFillOf(context),
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: 'Hapus',
                            icon: const Icon(Icons.close, size: 18),
                            onPressed: !_editing
                                ? null
                                : () => setState(() {
                                      _topping[i].nama.dispose();
                                      _topping[i].harga.dispose();
                                      _topping.removeAt(i);
                                    }),
                          ),
                        ],
                      ),
                    ),
                  if (_editing)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: () => setState(() => _topping.add((
                              nama: TextEditingController(),
                              harga: TextEditingController(),
                            ))),
                        icon: const Icon(Icons.add, size: 18),
                        label: const Text('Tambah Topping'),
                      ),
                    ),
                  if (_topping.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    SizedBox(
                      width: 220,
                      child: TextFormField(
                        controller: _maxToppingCtrl,
                        enabled: _editing,
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly
                        ],
                        decoration: InputDecoration(
                          labelText: 'Maks. topping dipilih',
                          // Batasnya ada bukan cuma soal harga: dapur punya
                          // ruang terbatas di atas satu porsi, dan "semua
                          // topping sekaligus" adalah pesanan yang tidak bisa
                          // dibuat.
                          helperText: 'Kosong = tanpa batas',
                          isDense: true,
                          border: const OutlineInputBorder(),
                          filled: !_editing,
                          fillColor: _editing
                              ? null
                              : KaataTheme.disabledFillOf(context),
                        ),
                        validator: (v) {
                          final n = int.tryParse((v ?? '').trim());
                          if (n == null) return null;
                          if (n < 0) return 'Tidak boleh minus';
                          final berisi = _topping
                              .where((t) => t.nama.text.trim().isNotEmpty)
                              .length;
                          if (n > berisi) {
                            return 'Cuma ada $berisi topping';
                          }
                          return null;
                        },
                      ),
                    ),
                  ],
                  const SizedBox(height: 24),
                  if (_editing)
                    EditActionBar(
                      onCancel: _cancelEdit,
                      onSave: categoryNames.isEmpty ? null : _save,
                      saving: _saving,
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The second price: what the customer actually sees on the menu.
///
/// Read-only on purpose — it's derived from the original price and the
/// resto's PPN rate, so letting it be edited would just create two
/// sources of truth that drift apart.
class _SellingPricePreview extends StatelessWidget {
  final int basePrice;
  final double ppnPercent;
  final bool ppnExempt;

  const _SellingPricePreview({
    required this.basePrice,
    required this.ppnPercent,
    required this.ppnExempt,
  });

  @override
  Widget build(BuildContext context) {
    final currency =
        NumberFormat.currency(locale: 'id_ID', symbol: 'Rp ', decimalDigits: 0);
    // Yang dilihat pelanggan di menu adalah harga dasar ini apa adanya.
    //
    // PPN tidak lagi dilipat ke dalamnya: ia berdiri sebagai barisnya
    // sendiri saat membayar. Jadi kotak ini menyebut harga menunya,
    // lalu memberi tahu berapa PPN yang akan ditambahkan di atasnya —
    // bukan menampilkan angka yang tidak akan pernah muncul di layar
    // pelanggan mana pun.
    final selling = basePrice;
    final ppn =
        menuPrice(basePrice, ppnPercent: ppnPercent, ppnExempt: ppnExempt) -
            basePrice;

    final String note;
    if (ppnExempt) {
      note = 'Produk ini dibebaskan PPN';
    } else if (ppnPercent <= 0) {
      note = 'Merchant belum mengatur PPN';
    } else {
      note = 'PPN ${formatPercent(ppnPercent)} (${currency.format(ppn)}) '
          'ditambahkan saat checkout';
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: KaataTheme.brand.withOpacity(0.07),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: KaataTheme.brand.withOpacity(0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Harga di Menu',
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
              ),
              Text(
                currency.format(selling),
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                  color: KaataTheme.brandDark,
                ),
              ),
            ],
          ),
          const SizedBox(height: 3),
          Text(note,
              style: TextStyle(
                  fontSize: 11.5, color: KaataTheme.mutedOf(context))),
          const SizedBox(height: 2),
          Text(
            'Biaya service ditambahkan saat checkout untuk pesanan Dine In.',
            style:
                TextStyle(fontSize: 11.5, color: KaataTheme.mutedOf(context)),
          ),
        ],
      ),
    );
  }
}
