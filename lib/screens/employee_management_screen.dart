import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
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
import '../widgets/pemilih_merchant.dart';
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
        // SELURUH penempatan milik email ini, bukan satu baris.
        //
        // Formulir yang hanya menampilkan satu memaksa orang
        // membukanya sekali per merchant — tanpa pernah menunjukkan
        // bahwa penempatan lainnya ada.
        penempatan: existing == null
            ? const []
            : [
                for (final e in _employees)
                  if (e.email.toLowerCase() == existing.email.toLowerCase()) e
              ],
        restaurants: _restaurants,
        bolehSuperAdmin: _semuaMerchant,
      ),
    );
    if (saved == true) _load();
  }

  Future<void> _delete(Employee e) async {
    // Barisnya mewakili ORANG, bukan satu penempatan — jadi
    // menghapusnya mencabut seluruh penempatannya.
    //
    // Mencabut satu saja akan membuat orangnya tetap muncul di daftar
    // sesudah "Hapus" ditekan, dan yang melihatnya menekan Hapus lagi.
    // Kalau yang dimaksud cuma satu merchant, tempatnya di formulir
    // Edit — di sana tiap penempatan punya tombol hapusnya sendiri.
    final milikDia = [
      for (final x in _employees)
        if (x.email.toLowerCase() == e.email.toLowerCase()) x
    ];
    final merchant = _merchantPerEmail[e.email.toLowerCase()] ?? const [];

    final confirm = await showDialog<bool>(
      context: context,
      // Dialognya dibuka di navigator yang SAMA dengan yang
      // menutupnya. Lihat catatan di dialog_di_navigator_test.dart.
      useRootNavigator: false,
      builder: (_) => AlertDialog(
        title: const Text('Hapus karyawan?'),
        content: Text(
          milikDia.length > 1
              ? '${e.email} akan dikeluarkan dari '
                  '${milikDia.length} merchant sekaligus'
                  '${merchant.isEmpty ? '' : ' (${merchant.join(', ')})'}.\n\n'
                  'Untuk mencabut satu merchant saja, pakai Edit.'
              : '${e.email} akan kehilangan akses staff sepenuhnya.',
        ),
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
    for (final x in milikDia) {
      await _employeeRepo.delete(x.id);
    }
    if (!mounted) return;
    // Barisnya hanya ditandai, jadi membatalkannya benar-benar
    // mengembalikan orang yang sama — beserta sejak kapan dia bekerja
    // dan kapan terakhir masuk. Tanpa tawaran ini, penandaannya tidak
    // berguna bagi siapa pun yang salah tekan, karena tidak ada satu
    // pun layar yang bisa membukanya lagi.
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('${e.email} dihapus.'),
        duration: const Duration(seconds: 8),
        action: SnackBarAction(
          label: 'Batalkan',
          onPressed: () async {
            for (final x in milikDia) {
              await _employeeRepo.kembalikan(x.id);
            }
            if (mounted) _load();
          },
        ),
      ),
    );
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

  /// Satu baris riwayat: sejak kapan terdaftar, kapan terakhir masuk.
  String _jejak(Employee e) {
    final fmt = DateFormat('d MMM yyyy', 'id_ID');
    final bagian = <String>[
      if (e.createdDate != null) 'Terdaftar ${fmt.format(e.createdDate!)}',
      e.lastLogin == null
          ? 'belum pernah masuk'
          : 'masuk terakhir ${fmt.format(e.lastLogin!)}',
    ];
    return bagian.join(' · ');
  }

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
            // Kapan terakhir masuk, kalau pernah.
            //
            // "Belum pernah masuk" adalah satu-satunya cara melihat
            // email yang salah ketik sebelum orangnya mengeluh — akun
            // yang didaftarkan ke alamat yang tidak dia punya terlihat
            // persis sama dengan akun yang baik-baik saja.
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                _jejak(e),
                style:
                    TextStyle(fontSize: 11, color: KaataTheme.mutedOf(context)),
              ),
            ),
          ],
        ),
      ),
      isThreeLine: true,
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

/// Satu penempatan yang sedang disunting.
///
/// Bukan [Employee] langsung: baris yang belum tersimpan tidak punya
/// id, dan yang dihapus harus tetap diingat id-nya sampai disimpan.
class _Penempatan {
  /// Kosong berarti penempatan baru yang belum pernah tersimpan.
  final String id;
  String? restoId;

  _Penempatan({this.id = '', this.restoId});
}

class _EmployeeFormDialog extends StatefulWidget {
  /// SELURUH penempatan milik satu email, bukan satu baris.
  ///
  /// Orang yang bekerja di tiga merchant punya tiga baris data, dan
  /// formulir yang hanya menampilkan satu memaksa orang membukanya tiga
  /// kali — tanpa pernah menunjukkan bahwa dua lainnya ada.
  final List<Employee> penempatan;

  final List<Restaurant> restaurants;

  /// Hanya KaataGo Admin yang boleh mengangkat KaataGo Admin baru.
  ///
  /// Peran itu tidak terikat merchant mana pun, jadi memberikannya
  /// berarti memberi akses ke seluruh merchant — dan tidak ada Owner
  /// yang berhak memutuskan itu untuk merchant orang lain.
  final bool bolehSuperAdmin;

  const _EmployeeFormDialog({
    this.penempatan = const [],
    required this.restaurants,
    required this.bolehSuperAdmin,
  });

  @override
  State<_EmployeeFormDialog> createState() => _EmployeeFormDialogState();
}

class _EmployeeFormDialogState extends State<_EmployeeFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _emailCtrl;
  late final TextEditingController _nameCtrl;
  late final TextEditingController _nipCtrl;

  /// Peran dan status aktif milik ORANGNYA, bukan tiap penempatan.
  ///
  /// Datanya memang menyimpan keduanya per baris, jadi secara teknis
  /// satu orang bisa Kasir di satu cabang dan Admin di cabang lain.
  /// Tapi yang mengelolanya memikirkan "Gamal itu Owner", bukan "Gamal
  /// itu Owner di sini dan Owner di sana" — dan dua kotak peran yang
  /// hampir selalu diisi sama cuma dua kesempatan mengisinya berbeda
  /// tanpa sengaja.
  ///
  /// Nilainya ditulis ke seluruh penempatan saat disimpan.
  late String _role;
  late bool _active;

  /// Merchant tempat orang ini ditempatkan.
  late List<_Penempatan> _baris;

  /// Id penempatan yang ada SAAT DIBUKA.
  ///
  /// Yang hilang dari [_baris] saat disimpan adalah yang dihapus. Tanpa
  /// daftar ini, menghapus sebuah baris cuma menghilangkannya dari
  /// layar — dan orangnya tetap terdaftar di merchant itu.
  late final Set<String> _idAwal;

  final _repo = EmployeeRepository();
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final ada = widget.penempatan;
    final pertama = ada.isEmpty ? null : ada.first;

    _emailCtrl = TextEditingController(text: pertama?.email ?? '');
    _nameCtrl = TextEditingController(text: pertama?.name ?? '');
    _nipCtrl = TextEditingController(text: pertama?.nip ?? '');
    _idAwal = {for (final e in ada) e.id};
    _role = pertama?.role ?? 'kasir';
    _active = pertama?.active ?? true;

    _baris = [
      for (final e in ada) _Penempatan(id: e.id, restoId: e.restoId),
    ];

    if (_baris.isEmpty) {
      // Satu merchant berarti tidak ada yang perlu dipilih. Dropdown
      // berisi satu pilihan yang wajib diisi cuma satu ketukan tambahan
      // yang jawabannya sudah pasti.
      _baris = [
        _Penempatan(
          restoId: widget.restaurants.length == 1
              ? widget.restaurants.first.id
              : null,
        ),
      ];
    }
  }

  @override
  void dispose() {
    _emailCtrl.dispose();
    _nameCtrl.dispose();
    _nipCtrl.dispose();
    super.dispose();
  }

  bool get _isEditing => widget.penempatan.isNotEmpty;

  /// Merchant yang belum dipakai baris lain.
  ///
  /// Dua penempatan di merchant yang sama adalah baris kembar yang
  /// tidak berarti apa-apa — dan yang menghapus salah satunya nanti
  /// akan mengira orangnya sudah keluar.
  List<Restaurant> _pilihanUntuk(_Penempatan b) {
    final dipakai = {
      for (final x in _baris)
        if (x != b && x.restoId != null) x.restoId!,
    };
    return [
      for (final r in widget.restaurants)
        if (!dipakai.contains(r.id) || r.id == b.restoId) r,
    ];
  }

  String? _periksa() {
    if (_role == 'super_admin') return null;
    if (_baris.isEmpty) return 'Minimal satu merchant.';
    for (final b in _baris) {
      if (b.restoId == null) return 'Pilih merchant untuk tiap barisnya.';
    }
    return null;
  }

  /// Menerjemahkan galat simpan jadi kalimat yang bisa ditindaklanjuti.
  ///
  /// Yang muncul sebelum ini adalah PostgrestException mentah beserta
  /// nama indeksnya — kalimat yang benar secara teknis dan tidak
  /// memberi tahu siapa pun apa yang harus dilakukan. Penyebabnya
  /// selalu satu: email itu sudah terdaftar di merchant yang sama,
  /// entah di baris milik orang lain atau baris lama yang belum
  /// terhapus.
  String _pesanGagal(Object e) {
    final teks = e.toString();
    if (teks.contains('employees_email_resto_uidx') ||
        teks.contains('23505')) {
      final nama = [
        for (final b in _baris)
          if (b.restoId != null)
            widget.restaurants
                .where((r) => r.id == b.restoId)
                .map((r) => r.name)
                .firstOrNull
      ].whereType<String>().join(', ');
      return '${_emailCtrl.text.trim()} sudah terdaftar di '
          '${nama.isEmpty ? 'merchant ini' : nama}. '
          'Satu email hanya boleh punya satu baris per merchant — '
          'buka karyawan yang sudah ada itu untuk mengubahnya.';
    }
    return 'Gagal menyimpan: $e';
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final galat = _periksa();
    if (galat != null) {
      showAppToast(context, galat);
      return;
    }

    setState(() => _saving = true);
    try {
      final email = _emailCtrl.text.trim().toLowerCase();
      final nama = _nameCtrl.text.trim();
      final nip = _nipCtrl.text.trim().isEmpty ? null : _nipCtrl.text.trim();

      // KaataGo Admin tidak terikat merchant mana pun: satu baris
      // tanpa resto, bukan satu baris per merchant.
      final disimpan = _role == 'super_admin'
          ? [_Penempatan(id: _baris.isEmpty ? '' : _baris.first.id)]
          : _baris;

      // Yang hilang dari layar dihapus LEBIH DULU, sebelum yang lain
      // disimpan.
      //
      // Dulu urutannya terbalik, dengan alasan supaya kegagalan di
      // tengah jalan tidak menyisakan orang tanpa satu pun penempatan.
      // Tapi urutan itu memblokir hal yang paling wajar dilakukan di
      // formulir ini: menukar merchant.
      //
      // Orang yang memegang Warung A dan Kopi B, lalu menghapus baris
      // Kopi B dan mengubah baris Warung A jadi Kopi B — satu-satunya
      // cara memindahkannya — akan ditolak sebagai duplikat, karena
      // baris Kopi B yang mau dibuang masih memegang tempatnya saat
      // baris Warung A diubah ke sana.
      //
      // Membuangnya duluan aman: penghapusannya cuma penanda
      // (is_delete), barisnya tetap ada dan bisa dikembalikan, dan
      // keunikan email+merchant hanya berlaku untuk baris yang hidup —
      // jadi tempatnya langsung bebas.
      final tersisa = {for (final b in disimpan) b.id};
      for (final id in _idAwal) {
        if (id.isNotEmpty && !tersisa.contains(id)) {
          await _repo.delete(id);
        }
      }

      for (final b in disimpan) {
        await _repo.upsert(Employee(
          // Kosong berarti baris baru — termasuk merchant kedua yang
          // baru ditambahkan di sini.
          id: b.id,
          email: email,
          name: nama,
          nip: nip,
          role: _role,
          restoId: _role == 'super_admin' ? null : b.restoId,
          active: _active,
        ));
      }

      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      showAppToast(context, _pesanGagal(e), isError: true);
      setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final muted = KaataTheme.mutedOf(context);

    return AlertDialog(
      // Judul ikut digulir bersama isinya.
      //
      // SingleChildScrollView di dalam `content` saja tidak cukup:
      // yang digulir hanya isinya, sementara dialognya sendiri tetap
      // tumbuh melebihi layar begitu merchantnya ditambah beberapa
      // baris. Judulnya lalu tertimpa kolom pertama, dan saklar Aktif
      // di bawah terdorong keluar layar — ada, tapi tidak bisa dicapai
      // siapa pun.
      //
      // Dengan scrollable, judul dan isinya duduk dalam satu penggulir
      // yang dibatasi tinggi layar. Ikut menyelamatkan keadaan yang
      // lebih sering terjadi: papan ketik terbuka dan memakan separuh
      // layar saat orangnya mengetik nama.
      scrollable: true,
      title: Text(_isEditing ? 'Edit Karyawan' : 'Tambah Karyawan'),
      content: Form(
        key: _formKey,
        child: SizedBox(
          // Lebarnya dipatok supaya dialognya tidak melar mengikuti
          // kolom terpanjang di layar tablet — tapi tidak pernah
          // melebihi ruang yang benar-benar ada: dikurangi jarak tepi
          // dialog (40 tiap sisi) dan jarak isinya (24 tiap sisi),
          // supaya di ponsel sempit ia tidak meluber ke samping.
          width: (MediaQuery.sizeOf(context).width - 128).clamp(240.0, 380.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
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
                  helperText: _isEditing
                      ? 'Mengubahnya juga mengubah akun yang bisa login'
                      : 'Harus @gmail.com — login aplikasi lewat Google',
                ),
                keyboardType: TextInputType.emailAddress,
                inputFormatters: emailFormatters,
                validator: (v) => validateGmail(v),
              ),
              const SizedBox(height: 18),

              // Peran milik ORANGNYA, satu kali — bukan satu per
              // merchant.
              //
              // Datanya memang menyimpannya per baris, jadi secara
              // teknis satu orang bisa Kasir di satu cabang dan Admin
              // di cabang lain. Tapi yang mengelolanya memikirkan
              // "Gamal itu Owner", bukan "Owner di sini dan Owner di
              // sana" — dan dua kotak peran yang hampir selalu diisi
              // sama cuma dua kesempatan mengisinya berbeda tanpa
              // sengaja.
              DropdownButtonFormField<String>(
                value: _role,
                isExpanded: true,
                decoration: InputDecoration(label: requiredLabel('Role')),
                items: _roleLabels.entries
                    .where(
                        (e) => widget.bolehSuperAdmin || e.key != 'super_admin')
                    .map((e) =>
                        DropdownMenuItem(value: e.key, child: Text(e.value)))
                    .toList(),
                onChanged:
                    _saving ? null : (v) => setState(() => _role = v ?? _role),
              ),
              const SizedBox(height: 12),

              // ── Merchant ─────────────────────────────────────────
              if (_role == 'super_admin')
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Text(
                    'KaataGo Admin tidak terikat merchant mana pun.',
                    style: TextStyle(fontSize: 12, color: muted),
                  ),
                )
              else ...[
                for (var i = 0; i < _baris.length; i++)
                  _kotakMerchant(i, muted),
                // Hanya ditawarkan kalau masih ada merchant yang belum
                // dipakai. Tombol yang membuka dropdown kosong cuma
                // menjanjikan sesuatu yang tidak ada.
                if (widget.restaurants.length > _baris.length)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: _saving
                          ? null
                          : () => setState(() => _baris.add(_Penempatan())),
                      icon: const Icon(Icons.add, size: 18),
                      label: const Text('Merchant'),
                    ),
                  ),
              ],
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Aktif'),
                value: _active,
                onChanged:
                    _saving ? null : (v) => setState(() => _active = v),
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

  /// Satu kotak merchant: "Merchant", "Merchant 2", dan seterusnya.
  ///
  /// Yang pertama tidak punya tombol hapus. Orang tanpa satu pun
  /// merchant tidak bisa masuk ke mana pun, dan barisnya tinggal
  /// sebagai data yang tidak berguna bagi siapa pun — yang memang
  /// hendak mengeluarkannya memakai Hapus di daftarnya.
  Widget _kotakMerchant(int i, Color muted) {
    final b = _baris[i];
    final label = i == 0 ? 'Merchant' : 'Merchant ${i + 1}';

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            // Bisa dicari, bukan dropdown.
            //
            // Dropdown menampilkan seluruh merchant sebagai satu
            // gulungan panjang. Dengan ratusan merchant — yang memang
            // jadi tujuan KaataGo — menemukan satu nama berarti
            // menggulir melewati semuanya.
            child: PemilihMerchant(
              label: label,
              pilihan: _pilihanUntuk(b),
              terpilih: b.restoId,
              onPilih:
                  _saving ? null : (v) => setState(() => b.restoId = v),
            ),
          ),
          if (i > 0)
            IconButton(
              tooltip: 'Hapus $label',
              icon: const Icon(Icons.close, size: 18),
              onPressed:
                  _saving ? null : () => setState(() => _baris.removeAt(i)),
            )
          else
            // Ruang selebar tombolnya, supaya kotak pertama berujung
            // di tempat yang sama dengan kotak di bawahnya.
            const SizedBox(width: 48),
        ],
      ),
    );
  }
}
