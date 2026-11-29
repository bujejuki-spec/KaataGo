import 'package:flutter/material.dart';
import '../widgets/tombol_menu_cangkang.dart';
import 'package:provider/provider.dart';

import '../theme.dart';
import '../utils/akses_menu.dart';

import '../db/employee_repository.dart';
import '../db/restaurant_repository.dart';
import '../models/employee.dart';
import '../models/restaurant.dart';
import '../providers/auth_provider.dart';
import '../widgets/dialog_actions.dart';
import '../widgets/kotak_cari.dart';
import '../utils/field_rules.dart';
import '../widgets/app_toast.dart';
import '../widgets/responsive.dart';
import '../widgets/required_label.dart';

const _roleLabels = {
  'super_admin': 'KaataGo Admin',
  'owner': 'Owner',
  'admin': 'Admin',
  'kasir': 'Kasir',
  // Labelnya saja yang berganti, bukan nilainya di basis data. Nilai
  // 'chef' disebut puluhan kali di kebijakan RLS — lihat
  // `_roleDisplayLabels` di lib/providers/auth_provider.dart.
  'chef': 'Waiters',
  'finance': 'Finance',
  // Disebut lengkap di sini, bukan cuma "HR".
  //
  // Daftar ini yang dibaca orang saat memilih peran seseorang, dan
  // singkatan dua huruf di antara "Kasir" dan "Finance" menuntut yang
  // memilihnya sudah tahu artinya.
  'hr': 'HR (Human Resource)',
};

const _roleColors = {
  'super_admin': Color(0xFF7C3AED),
  'owner': Color(0xFFD97706),
  'admin': Color(0xFF6366F1),
  'kasir': Color(0xFF0EA5E9),
  'chef': Color(0xFFF97316),
  'finance': Color(0xFF10B981),
  'hr': Color(0xFFEC4899),
};

/// Super Admin only: lists every employee across every restaurant, and
/// lets you add/edit/deactivate/remove any of them — this is the "insert
/// data employee" screen the app previously had no UI for at all (only
/// possible via the Supabase Dashboard directly).
class EmployeeManagementScreen extends StatefulWidget {
  const EmployeeManagementScreen({super.key});

  @override
  State<EmployeeManagementScreen> createState() =>
      _EmployeeManagementScreenState();
}

class _EmployeeManagementScreenState extends State<EmployeeManagementScreen> {
  final _employeeRepo = EmployeeRepository();
  final _restaurantRepo = RestaurantRepository();
  List<Employee> _employees = [];
  List<Restaurant> _restaurants = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// Merchant yang boleh dikelola orang yang sedang masuk.
  ///
  /// KaataGo Admin memegang semuanya. Owner dan Admin merchant hanya
  /// yang dipetakan ke mereka — dan itu bukan sekadar tampilan: RLS
  /// menegakkan hal yang sama lewat is_resto_employee, jadi menambah
  /// karyawan di resto orang lain ditolak server meskipun layarnya
  /// dipaksa menampilkannya.
  ///
  /// Disaring di sini juga supaya yang tidak berhak tidak pernah melihat
  /// pilihan yang pasti gagal. Menawarkan tombol yang selalu ditolak
  /// adalah cara memberi tahu orang bahwa aplikasinya rusak.
  bool _semuaMerchant = false;
  Set<String> _restoSaya = const {};

  Future<void> _load() async {
    setState(() => _loading = true);

    final auth = context.read<AuthProvider>();
    _semuaMerchant = auth.isSuperAdmin;
    _restoSaya = {
      ...auth.restoIds,
      if (auth.restoId != null) auth.restoId!,
    };

    final results = await Future.wait([
      _employeeRepo.getAll(),
      _restaurantRepo.getAll(),
    ]);
    if (!mounted) return;

    final semuaResto = results[1] as List<Restaurant>;
    final semuaKaryawan = results[0] as List<Employee>;

    setState(() {
      _restaurants = _semuaMerchant
          ? semuaResto
          : [
              for (final r in semuaResto)
                if (_restoSaya.contains(r.id)) r
            ];
      // Sisi merchant: karyawan resto yang SEDANG AKTIF saja.
      //
      // Bukan seluruh resto yang dimiliki orangnya. Owner dua cabang
      // yang sedang membuka cabang satu lalu melihat karyawan cabang
      // dua di daftar yang sama tidak punya cara tahu yang mana milik
      // mana — dan menghapus orang dari cabang yang salah tidak bisa
      // dibatalkan.
      //
      // KaataGo Admin (restoId null) tidak pernah tampil di sisi
      // merchant: ia bukan karyawan resto mana pun.
      final aktif = auth.restoId;
      _employees = _semuaMerchant
          ? semuaKaryawan
          : [
              for (final e in semuaKaryawan)
                if (e.restoId != null && e.restoId == aktif) e
            ];
      _loading = false;
    });
  }

  String _restoName(String? id) {
    if (id == null) return '—';
    final match = _restaurants.where((r) => r.id == id);
    return match.isEmpty ? id : match.first.name;
  }

  Future<void> _openForm({Employee? existing}) async {
    final saved = await showDialog<bool>(
      context: context,
      // Dialognya dibuka di navigator yang SAMA dengan yang
      // menutupnya. Lihat catatan di dialog_di_navigator_test.dart.
      useRootNavigator: false,
      builder: (_) => _EmployeeFormDialog(
        existing: existing,
        restaurants: _restaurants,
        bolehSuperAdmin: _semuaMerchant,
        // Merchant lain tempat orang ini juga bekerja. Tanpa ini, yang
        // mengedit satu penempatan tidak punya cara tahu ada
        // penempatan lain — lalu mengubah perannya di sini dan
        // mengira perannya berubah di mana-mana.
        merchantLain: existing == null
            ? const []
            : (_merchantPerEmail[existing.email.toLowerCase()] ?? const []),
      ),
    );
    if (saved == true) _load();
  }

  Future<void> _delete(Employee e) async {
    final confirm = await showDialog<bool>(
      context: context,
      // Dialognya dibuka di navigator yang SAMA dengan yang
      // menutupnya. Lihat catatan di dialog_di_navigator_test.dart.
      useRootNavigator: false,
      builder: (_) => AlertDialog(
        title: const Text('Hapus karyawan?'),
        content: Text('${e.email} akan kehilangan akses staff sepenuhnya.'),
        actionsAlignment: MainAxisAlignment.center,
        actions: [
          DialogActions(
            confirmLabel: 'Hapus',
            destructive: true,
            onConfirm: () => Navigator.pop(context, true),
          ),
        ],
      ),
    );
    if (confirm != true) return;
    await _employeeRepo.delete(e.id);
    _load();
  }

  @override
  Widget build(BuildContext context) {
    return berdasarkanAkses(
        context,
        'Kelola Karyawan',
        Scaffold(
          appBar: AppBar(
            leading: const TombolMenuCangkang(),
            title: const Text('Kelola Karyawan'),
          ),
          floatingActionButton: !bolehUbahDiSini(context)
              ? null
              : FloatingActionButton.extended(
                  onPressed: () => _openForm(),
                  icon: const Icon(Icons.person_add_alt_1),
                  label: const Text('Tambah Karyawan'),
                ),
          body: _loading
              ? const Center(child: CircularProgressIndicator())
              : _employees.isEmpty
                  ? const Center(child: Text('Belum ada karyawan.'))
                  : Column(
                      children: [
                        KotakCari(
                          controller: _cariCtrl,
                          petunjuk:
                              'Cari nama, email, NIP, peran, atau merchant',
                          onUbah: (v) => setState(() => _cari = v),
                        ),
                        if (_terlihat.isEmpty)
                          Expanded(
                            child: Center(
                              child: Text(
                                  'Tidak ada karyawan yang cocok dengan "$_cari".'),
                            ),
                          )
                        else
                          Expanded(
                            child: RefreshIndicator(
                              onRefresh: _load,
                              child: ListView(
                                padding: const EdgeInsets.fromLTRB(
                                    0, 8, 0, kFabSafeBottom),
                                children: [
                                  for (final e in _terlihat)
                                    _EmployeeRow(
                                      employee: e,
                                      merchants: e.restoId == null
                                          ? const []
                                          : (_merchantPerEmail[
                                                  e.email.toLowerCase()] ??
                                              [_restoName(e.restoId)]),
                                      onEdit: () => _openForm(existing: e),
                                      onDelete: () => _delete(e),
                                    ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
        ));
  }

  /// Groups employees by restaurant name (Super Admins — no resto — get
  /// their own "Super Admin" group), each group sorted alphabetically by
  /// resto name with "Super Admin" pinned first.
  final _cariCtrl = TextEditingController();
  String _cari = '';

  @override
  void dispose() {
    _cariCtrl.dispose();
    super.dispose();
  }

  /// Merchant tempat satu email bekerja, menurut namanya.
  ///
  /// Satu orang bisa punya baris di beberapa merchant — datanya memang
  /// satu baris per (email, resto). Dikumpulkan lewat EMAIL, bukan
  /// nama: dua orang bisa bernama sama, dan satu orang bisa berganti
  /// nama di salah satu merchant tanpa yang lain ikut.
  Map<String, List<String>> get _merchantPerEmail {
    final hasil = <String, List<String>>{};
    for (final e in _employees) {
      if (e.restoId == null) continue;
      final nama = _restoName(e.restoId);
      final daftar = hasil.putIfAbsent(e.email.toLowerCase(), () => []);
      if (!daftar.contains(nama)) daftar.add(nama);
    }
    for (final d in hasil.values) {
      d.sort();
    }
    return hasil;
  }

  /// Karyawan yang terlihat — satu daftar rata, urut nama.
  ///
  /// Dulu dikelompokkan per merchant di balik pintu yang harus diketuk.
  /// Di sisi merchant kelompoknya selalu satu, jadi pintunya cuma satu
  /// ketukan tambahan menuju satu-satunya isi. Di sisi KaataGo Admin
  /// pengelompokannya justru menyembunyikan orang yang bekerja di dua
  /// merchant: ia muncul dua kali di dua kelompok, dan yang
  /// mengubahnya di salah satu mengira yang lain baris orang lain.
  ///
  /// Nama merchantnya tetap disebut di tiap baris, jadi tidak ada
  /// keterangan yang hilang bersama kelompoknya.
  List<Employee> get _terlihat {
    // Satu baris per ORANG, bukan per penempatan.
    //
    // Di sisi KaataGo Admin, orang yang bekerja di dua merchant punya
    // dua baris yang terlihat kembar — nama, email, dan perannya sama
    // persis. Yang mengubah salah satunya mengira yang lain baris
    // orang lain, lalu mengubahnya juga.
    //
    // Merchantnya tidak hilang: keduanya disebut sebagai keping di
    // barisnya.
    final sumber = _semuaMerchant ? _satuPerEmail(_employees) : _employees;
    final hasil = [
      for (final e in sumber)
        // Nama, email, NIP, peran, dan nama restonya sekaligus. Yang
        // mencari seorang karyawan kadang cuma ingat emailnya, kadang
        // cuma ingat dia kasir di cabang mana.
        if (cocokCari(_cari, [
          e.name,
          e.email,
          e.nip,
          _roleLabels[e.role] ?? e.role,
          _restoName(e.restoId),
        ]))
          e,
    ];
    hasil.sort(
        (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return hasil;
  }

  /// Satu baris per email — yang aktif didahulukan.
  ///
  /// Kalau salah satu penempatannya nonaktif dan yang lain aktif, yang
  /// ditampilkan yang aktif: menampilkan "nonaktif" untuk orang yang
  /// masih bekerja di merchant lain adalah keterangan yang salah.
  List<Employee> _satuPerEmail(List<Employee> semua) {
    final pilihan = <String, Employee>{};
    for (final e in semua) {
      final kunci = e.email.toLowerCase();
      final ada = pilihan[kunci];
      if (ada == null || (!ada.active && e.active)) pilihan[kunci] = e;
    }
    return pilihan.values.toList();
  }
}

class _EmployeeRow extends StatelessWidget {
  final Employee employee;
  /// Merchant tempat orang ini bekerja. Kosong untuk KaataGo Admin,
  /// yang memang tidak terikat merchant mana pun.
  final List<String> merchants;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const _EmployeeRow({
    required this.employee,
    required this.merchants,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final e = employee;
    final color = _roleColors[e.role] ?? Colors.grey;
    return ListTile(
      leading: CircleAvatar(
        backgroundColor: e.active ? color : KaataTheme.borderOf(context),
        child: Icon(e.active ? Icons.person : Icons.person_off_outlined,
            color: Colors.white),
      ),
      title: Text(
        e.name.isEmpty ? e.email : e.name,
        style: const TextStyle(fontWeight: FontWeight.w600),
      ),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (e.name.isNotEmpty)
              Text(e.email, style: const TextStyle(fontSize: 12)),
            if (e.nip != null && e.nip!.isNotEmpty)
              Text('NIP: ${e.nip}',
                  style: TextStyle(
                      fontSize: 12, color: KaataTheme.mutedOf(context))),
            const SizedBox(height: 4),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: color.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    _roleLabels[e.role] ?? e.role,
                    style: TextStyle(
                        color: color,
                        fontWeight: FontWeight.bold,
                        fontSize: 11),
                  ),
                ),
                // Merchantnya disebut di barisnya, bukan cuma dioper
                // ke widget lalu tidak digambar — itu yang terjadi
                // sebelum ini, dan daftarnya sama sekali tidak
                // menyebutkan siapa bekerja di mana.
                for (final m in merchants)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: KaataTheme.softFillOf(context),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(m,
                        style: TextStyle(
                            fontSize: 11,
                            color: KaataTheme.textOf(context))),
                  ),
                if (!e.active)
                  Text('nonaktif',
                      style:
                          TextStyle(color: Colors.red.shade400, fontSize: 12)),
              ],
            ),
          ],
        ),
      ),
      isThreeLine: e.name.isNotEmpty,
      trailing: PopupMenuButton<String>(
        onSelected: (v) {
          if (v == 'edit') onEdit();
          if (v == 'delete') onDelete();
        },
        itemBuilder: (_) => const [
          PopupMenuItem(value: 'edit', child: Text('Edit')),
          PopupMenuItem(value: 'delete', child: Text('Hapus')),
        ],
      ),
    );
  }
}

class _EmployeeFormDialog extends StatefulWidget {
  final Employee? existing;
  final List<Restaurant> restaurants;

  /// Hanya KaataGo Admin yang boleh mengangkat KaataGo Admin baru.
  ///
  /// Peran itu tidak terikat merchant mana pun, jadi memberikannya
  /// berarti memberi akses ke seluruh merchant — dan tidak ada Owner
  /// yang berhak memutuskan itu untuk merchant orang lain.
  final bool bolehSuperAdmin;

  /// Seluruh merchant tempat email ini bekerja.
  ///
  /// Satu baris data berarti satu penempatan. Orang yang bekerja di dua
  /// merchant punya dua baris, dan formulir ini mengubah SATU di
  /// antaranya — yang tidak tahu itu akan mengira perubahannya berlaku
  /// di keduanya.
  final List<String> merchantLain;

  const _EmployeeFormDialog({
    this.existing,
    required this.restaurants,
    required this.bolehSuperAdmin,
    this.merchantLain = const [],
  });

  @override
  State<_EmployeeFormDialog> createState() => _EmployeeFormDialogState();
}

class _EmployeeFormDialogState extends State<_EmployeeFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _emailCtrl;
  late final TextEditingController _nameCtrl;
  late final TextEditingController _nipCtrl;
  late String _role;
  String? _restoId;
  late bool _active;
  final _repo = EmployeeRepository();
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _emailCtrl = TextEditingController(text: e?.email ?? '');
    _nameCtrl = TextEditingController(text: e?.name ?? '');
    _nipCtrl = TextEditingController(text: e?.nip ?? '');
    _role = e?.role ?? 'kasir';
    _restoId = e?.restoId;
    // Satu merchant berarti tidak ada yang perlu dipilih. Dropdown
    // berisi satu pilihan yang wajib diisi cuma satu ketukan tambahan
    // yang jawabannya sudah pasti.
    if (_restoId == null && widget.restaurants.length == 1) {
      _restoId = widget.restaurants.first.id;
    }
    _active = e?.active ?? true;
  }

  @override
  void dispose() {
    _emailCtrl.dispose();
    _nameCtrl.dispose();
    _nipCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    // super_admin isn't scoped to a resto — every other role requires one.
    if (_role != 'super_admin' && _restoId == null) {
      showAppToast(context, 'Pilih merchant untuk role ini.');
      return;
    }

    setState(() => _saving = true);
    try {
      // Mengganti merchant pada karyawan yang sudah ada berarti
      // MENAMBAH penempatan, bukan memindahkannya.
      //
      // Satu baris data = satu penempatan. Memperbarui baris lamanya
      // akan mengeluarkan orang itu dari merchant tempat ia masih
      // bekerja — tanpa diminta, dan tanpa terlihat di mana pun sampai
      // ada yang mencarinya di daftar merchant lama.
      //
      // Penempatan yang memang hendak dicabut dihapus lewat menu Hapus,
      // yang menyebut satu baris dengan jelas.
      final lama = widget.existing;
      final pindahMerchant = lama != null &&
          lama.restoId != null &&
          _restoId != null &&
          lama.restoId != _restoId;

      await _repo.upsert(Employee(
        // Baris yang sudah ada dikenali dari id-nya, jadi emailnya boleh
        // ikut berubah tanpa membuat orang baru. Kosong berarti baris
        // baru — termasuk saat menambahkan penempatan kedua.
        id: pindahMerchant ? '' : (lama?.id ?? ''),
        email: _emailCtrl.text.trim().toLowerCase(),
        name: _nameCtrl.text.trim(),
        nip: _nipCtrl.text.trim().isEmpty ? null : _nipCtrl.text.trim(),
        role: _role,
        restoId: _role == 'super_admin' ? null : _restoId,
        active: _active,
      ));
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      showAppToast(context, 'Gagal menyimpan: $e', isError: true);
      setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isEditing = widget.existing != null;
    return AlertDialog(
      title: Text(isEditing ? 'Edit Karyawan' : 'Tambah Karyawan'),
      content: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (widget.merchantLain.length > 1) ...[
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: KaataTheme.softFillOf(context),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Bekerja di ${widget.merchantLain.length} merchant',
                          style: const TextStyle(
                              fontSize: 12.5, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          for (final m in widget.merchantLain)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: KaataTheme.surfaceOf(context),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text(m,
                                  style: const TextStyle(fontSize: 11)),
                            ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Yang diubah di sini hanya penempatan di merchant '
                        'yang dipilih di bawah. Memilih merchant lain lalu '
                        'menyimpan akan MENAMBAH penempatan, bukan '
                        'memindahkannya.',
                        style: TextStyle(
                            fontSize: 11.5,
                            height: 1.4,
                            color: KaataTheme.mutedOf(context)),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
              ],
              TextFormField(
                controller: _nameCtrl,
                decoration: InputDecoration(label: requiredLabel('Nama')),
                inputFormatters: nameFormatters,
                textCapitalization: TextCapitalization.words,
                validator: (v) => validateName(v, label: 'Nama'),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _nipCtrl,
                decoration: const InputDecoration(labelText: 'NIP (opsional)'),
                keyboardType: TextInputType.number,
                inputFormatters: nipFormatters,
                validator: validateNip,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _emailCtrl,
                decoration: InputDecoration(
                  label: requiredLabel('Email Gmail'),
                  helperText: isEditing
                      ? 'Mengubahnya juga mengubah akun yang bisa login'
                      : 'Harus @gmail.com — login aplikasi lewat Google',
                ),
                keyboardType: TextInputType.emailAddress,
                inputFormatters: emailFormatters,
                validator: (v) => validateGmail(v),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                value: _role,
                decoration: InputDecoration(label: requiredLabel('Role')),
                items: _roleLabels.entries
                    .where(
                        (e) => widget.bolehSuperAdmin || e.key != 'super_admin')
                    .map((e) =>
                        DropdownMenuItem(value: e.key, child: Text(e.value)))
                    .toList(),
                onChanged: (v) => setState(() => _role = v!),
              ),
              const SizedBox(height: 12),
              if (_role != 'super_admin')
                DropdownButtonFormField<String>(
                  value: _restoId,
                  decoration: InputDecoration(label: requiredLabel('Merchant')),
                  items: widget.restaurants
                      .map((r) =>
                          DropdownMenuItem(value: r.id, child: Text(r.name)))
                      .toList(),
                  onChanged: (v) => setState(() => _restoId = v),
                ),
              const SizedBox(height: 4),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Aktif'),
                value: _active,
                onChanged: (v) => setState(() => _active = v),
              ),
            ],
          ),
        ),
      ),
      actionsAlignment: MainAxisAlignment.center,
      actions: [
        DialogActions(
          confirmLabel: 'Simpan',
          busy: _saving,
          onConfirm: _save,
          onCancel: () => Navigator.of(context).pop(false),
        ),
      ],
    );
  }
}
