import '../widgets/cangkang_menu.dart';
import '../widgets/penilaian_tile.dart';
import '../widgets/tombol_menu_cangkang.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../theme.dart';

import '../widgets/language_theme_toggle.dart';
import 'package:provider/provider.dart';

import '../db/order_repository.dart';
import '../models/customer_order.dart';
import '../providers/auth_provider.dart';
import '../widgets/resto_switcher.dart';
import '../utils/id_time.dart';
import '../widgets/inbox_icon_button.dart';
import '../widgets/kitchen_checklist_dialog.dart';
import '../utils/logout_confirm.dart';
import '../widgets/grouped_order_list.dart';
import '../widgets/app_toast.dart';
import '../utils/pesan_galat.dart';

/// Chef's entire app: a live, tabbed feed of incoming orders — from both
/// Employee Kasir sales and customer self-orders — with full item detail.
/// Chef can advance an order from "Baru" → "Diproses" → "Selesai"; the
/// status updates live for the customer to see too. No product
/// management, no cashier access, no settings.
class ChefHomeScreen extends StatefulWidget {
  const ChefHomeScreen({super.key});

  @override
  State<ChefHomeScreen> createState() => _ChefHomeScreenState();
}

class _ChefHomeScreenState extends State<ChefHomeScreen> {
  final _repo = OrderRepository();

  /// Langganan pesanannya dibuat SEKALI, bukan di dalam build().
  ///
  /// `watchAktif()` mengembalikan stream baru tiap kali dipanggil.
  /// Dipanggil dari build, tiap pembangunan ulang melahirkan langganan
  /// yang berbeda: StreamBuilder memutus yang lama, menyambung yang
  /// baru, dan mulai lagi dari cuplikan awal.
  ///
  /// Akibatnya daftar ini hanya segar saat widget-nya kebetulan
  /// dibangun ulang — berpindah tab salah satunya. Kasir yang menutup
  /// satu pesanan melihat antreannya kosong padahal masih ada pesanan
  /// lain di dalamnya, dan baru muncul sesudah pindah tab bolak-balik.
  ///
  /// Realtime Supabase juga punya batas koneksi. Melahirkan langganan
  /// baru tiap build membakarnya tanpa ada yang bertambah.
  Stream<List<CustomerOrder>>? _aliran;
  String? _restoAliran;

  /// Stream untuk [restoId], dibuat ulang hanya kalau restonya berganti.
  Stream<List<CustomerOrder>> _aliranUntuk(String restoId) {
    if (_restoAliran != restoId) {
      _restoAliran = restoId;
      _aliran = _repo.watchAktif(restoId);
    }
    return _aliran!;
  }

  /// Dua tab saja: yang sedang dikerjakan, dan yang sudah.
  ///
  /// "Menunggu Bayar" dan "Baru" dulu berdiri di sini, dan keduanya
  /// bukan pekerjaan layar ini lagi. Pesanan yang belum dibayar diurus
  /// kasir di Pending Payment, dan yang menyatakan sebuah pesanan mulai
  /// disiapkan juga kasir — dari Pesanan Masuk, saat pesanannya benar-
  /// benar diteruskan.
  ///
  /// Yang memakai layar ini mengantar makanan, bukan memutuskan mana
  /// yang mulai dikerjakan. Dua tab yang tidak pernah dia sentuh cuma
  /// menambah dua tempat yang harus dilewati tiap kali membuka layarnya.
  static const _tabs = <(KitchenStatus?, String)>[
    (KitchenStatus.onProgress, 'Diproses'),
    (KitchenStatus.done, 'Selesai'),
  ];

  /// Pesanan yang uangnya belum diterima ditarik keluar dari tiga tab
  /// kerja dan dikumpulkan di tab pertama.
  ///
  /// Semua yang belum lunas, bukan hanya yang memilih bayar tunai:
  /// pesanan QRIS yang ditinggal tanpa dibayar sama belum lunasnya, dan
  /// penanda yang lebih sempit membuatnya jatuh ke antrean "Baru"
  /// seolah sudah beres — persis yang tidak boleh terjadi.
  bool _awaitingPayment(CustomerOrder o) => o.isAwaitingPayment;

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final restoId = auth.restoId!;
    final employeeName =
        auth.employeeName?.isNotEmpty == true ? auth.employeeName! : 'Waiters';

    return DefaultTabController(
      length: _tabs.length,
      child: Scaffold(
        appBar: AppBar(
          // `atau`, bukan widgetnya langsung: Waiters berada di luar
          // cangkang menu dan tidak punya rute di bawahnya, jadi di
          // sini tidak ada apa pun untuk digambar — dan slot leading
          // yang terisi widget kosong tetap memesan 56 piksel,
          // mendorong namanya ke tengah.
          leading: TombolMenuCangkang.atau(context),
          toolbarHeight: 60,
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(employeeName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.bold)),
              Text(
                '${auth.roleLabel ?? 'Waiters'} • ${auth.user?.email ?? ''}',
                style: const TextStyle(fontSize: 11, color: Colors.white70),
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
          // Bisa digeser, tapi ditaruh di tengah.
          //
          // Empat tab dengan satu label dua kata tidak muat dibagi rata
          // di layar HP, jadi tetap harus bisa digeser. Yang berubah cuma
          // perataannya: rata kiri menyisakan ruang kosong menganggur di
          // kanan dan membuat barisnya terlihat terpotong — seolah ada
          // tab kelima yang gagal dimuat.
          // Dua tab muat dibagi rata, jadi tidak perlu digeser lagi.
          //
          // Tab yang bisa digeser padahal isinya muat membuat orang
          // mencari-cari tab ketiga yang tidak pernah ada.
          // Pemindah merchant duduk di KEPALA, bukan di area isi.
          //
          // Ditaruh di atas antrean, ia mendorong pesanan ke bawah —
          // padahal antrean itu yang dibaca sambil berjalan membawa
          // piring, dan tiap baris yang hilang dari pandangan pertama
          // adalah satu pesanan yang terlewat.
          bottom: _KepalaBawah(
            tabs: TabBar(tabs: _tabs.map((t) => Tab(text: t.$2)).toList()),
            // Owner tidak kebagian: dia membuka layar ini dari hub-nya
            // sendiri, yang sudah membawa pemindah merchant di
            // headernya. Alasan yang sama dengan tombol-tombol di
            // `actions` di bawah.
            // Diputuskan DI SINI, bukan di dalam widgetnya: kalau
            // widgetnya yang memutuskan menghilang, tingginya sudah
            // terlanjur dicadangkan dan menyisakan pita kosong di
            // bawah nama — untuk Waiters yang cuma punya satu
            // merchant, yaitu sebagian besarnya.
            //
            // diAtasGradien: true — latarnya kepala bergradasi merek,
            // jadi putih-di-atas-putih-16% justru yang terbaca.
            pemindah: (!auth.isOwner && auth.hasMultipleRestos)
                ? const RestoSwitcher(diAtasGradien: true)
                : null,
          ),
          actions: [
            // Yang membuka layar ini dari dalam cangkang menu tidak
            // mendapat satu pun dari ketiganya.
            //
            // Cangkangnya sudah membawa sidebar berisi Kotak Masuk dan
            // Penilaian Pelanggan, tiga ikon tema di bilah atasnya, dan
            // menu Keluar sendiri. Mengulangnya di sini bukan cuma
            // menyalin — ia menawarkan pengaturan aplikasi, dan jalan
            // keluar dari akun, di layar yang dibuka untuk satu hal
            // saja: melihat pesanan yang sedang disiapkan.
            //
            // Dulu syaratnya `!auth.isOwner`, waktu owner satu-satunya
            // yang punya cangkang. Kasir dan Admin menyusul kemudian
            // dan ikut terbungkus, tapi syaratnya tidak ikut melebar —
            // jadi keduanya tetap melihat salinan yang sama. Yang
            // menentukan memang bukan perannya melainkan ada tidaknya
            // cangkang di atasnya.
            //
            // Dapur tidak punya cangkang: layarnya satu antrean penuh
            // yang dibaca dari seberang ruangan, dan tidak ada menu
            // kedua untuk dituju. Di sanalah ketiganya satu-satunya
            // jalan, jadi di sana ketiganya tetap ada.
            if (CangkangMenu.of(context) == null) ...[
              // Kotak Masuk tetap berupa ikon sendiri: penanda belum
              // dibacanya adalah seluruh gunanya, dan penanda yang
              // tersembunyi di dalam menu luapan tidak memberi tahu
              // siapa pun bahwa ada yang perlu dibaca.
              const InboxIconButton(),
              // Sisanya diciutkan ke satu menu.
              //
              // Lima ikon berjajar memakan hampir seluruh lebar bilah
              // atas, dan AppBar memberi judulnya SISA ruang sesudah
              // leading dan actions — jadi nama orang yang sedang masuk
              // tinggal satu huruf dan sebuah elipsis. Nama itu bukan
              // hiasan: di satu perangkat yang dipakai bergantian
              // sepanjang hari, ia satu-satunya cara memastikan pesanan
              // yang diproses tercatat atas nama orang yang benar.
              //
              // Yang dipertahankan sebagai ikon cuma yang dipakai
              // berulang kali dalam satu shift. Absensi ditekan dua
              // kali sehari, Tampilan sekali seumur pemasangan, dan
              // Penilaian sesekali — ketiganya tidak sepadan dengan
              // nama yang hilang.
              const _MenuLain(),
            ],
            // Alasannya sama dengan di atas: keluar dari akun bukan
            // sesuatu yang pantas berada satu ketukan jauhnya di layar
            // yang dibuka untuk melihat antrean.
            if (CangkangMenu.of(context) == null)
              IconButton(
                icon: const Icon(Icons.logout),
                tooltip: 'Keluar',
                onPressed: () async {
                  if (!await confirmLogout(context)) return;
                  if (!context.mounted) return;
                  await context.read<AuthProvider>().signOut();
                },
              ),
          ],
        ),
        // Pemindah merchant, untuk yang memegang lebih dari satu.
        //
        // Finance dan HR sudah punya sejak lama; Waiters terlewat —
        // dan yang bekerja di dua cabang tidak punya satu pun cara
        // berpindah, jadi antrean cabang kedua tidak pernah terlihat
        // olehnya sama sekali.
        //
        // Ditaruh sebagai bilah tipis di atas isinya, bukan ikon di
        // AppBar: barisan aksinya sudah berisi empat ikon, dan pil
        // bernama merchant di sampingnya meluber di layar HP.
        body: StreamBuilder<List<CustomerOrder>>(
          stream: _aliranUntuk(restoId),
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError) {
              return Center(
                child: Text(
                    'Gagal memuat pesanan.\n${pesanGalat(snapshot.error)}',
                    textAlign: TextAlign.center),
              );
            }
            // Pesanan yang hangus atau ditarik pelanggannya tidak muncul
            // di mana pun di dapur. Membiarkannya jatuh kembali ke "Baru"
            // hanya karena status bayarnya bukan lagi 'pending' adalah
            // cara paling pasti memasak pesanan yang sudah dibatalkan.
            final allOrders =
                (snapshot.data ?? []).where((o) => !o.isVoid).toList();

            return TabBarView(
              children: _tabs.map((tab) {
                // Tab Selesai punya tanggalnya sendiri.
                //
                // Isinya menumpuk tanpa batas — pesanan kemarin, minggu
                // lalu, bulan lalu — dan yang dicari hampir selalu satu
                // hari tertentu. Tiga tab lainnya adalah antrean kerja
                // yang harus terbaca sekaligus, tanpa tanggal.
                if (tab.$1 == KitchenStatus.done) {
                  return _TabSelesai(
                    restoId: restoId,
                    hariIni: allOrders
                        .where((o) =>
                            o.kitchenStatus == KitchenStatus.done &&
                            !_awaitingPayment(o) &&
                            !o.dibatalkan)
                        .toList(),
                  );
                }
                final orders = tab.$1 == null
                    ? allOrders.where(_awaitingPayment).toList()
                    : allOrders
                        // Yang batal keluar dari antrean dapur. Kolom
                        // kitchen_status-nya berhenti di nilai
                        // terakhirnya — riwayat butuh itu — tapi
                        // membiarkannya di tab "Sedang Dimasak" berarti
                        // dapur memasak pesanan yang sudah dibatalkan.
                        .where((o) => tab.$1 == KitchenStatus.onProgress
                            // Satu pertanyaan, satu tempat ia dijawab —
                            // penanda merah di beranda memakai yang
                            // sama lewat `countSedangDisiapkan`.
                            ? o.sedangDisiapkan
                            : o.kitchenStatus == tab.$1 &&
                                !_awaitingPayment(o) &&
                                !o.dibatalkan)
                        .toList();
                if (orders.isEmpty) {
                  return Center(
                    child: Text(tab.$1 == null
                        ? 'Tidak ada pesanan yang menunggu pembayaran.'
                        : 'Tidak ada pesanan "${tab.$2}".'),
                  );
                }
                return GroupedOrderList(
                  // Kunci yang ikut berganti saat temanya berganti.
                  //
                  // Warna kartunya dibaca sekali saat dibangun. Kalau
                  // subtree-nya bertahan melewati pergantian tema —
                  // dan di layar ini itu memang terjadi, meninggalkan
                  // kartu gelap di halaman terang — warnanya tidak
                  // pernah dihitung ulang. Kunci baru memaksa daftarnya
                  // dibangun dari nol.
                  key: ValueKey(Theme.of(context).brightness),
                  orders: orders,
                  actionsFor: _buildActions,
                  // Layar ini dibaca sambil berjalan membawa piring,
                  // bukan sambil duduk menelusuri daftar.
                  nomorBesar: true,
                  // Antrean, jadi yang masuk duluan di paling atas.
                  terlamaDulu: tab.$1 == KitchenStatus.onProgress,
                );
              }).toList(),
            );
          },
        ),
      ),
    );
  }

  /// Menutup pesanan lewat daftar centang, bukan satu tombol.
  ///
  /// Centang separuh tetap disimpan dan pesanannya bertahan di "Sedang
  /// Dimasak" — dapur yang mengerjakan lima menu sekaligus jarang
  /// menyelesaikan semuanya dalam satu waktu, dan memaksanya sekali klik
  /// hanya akan membuat daftar centangnya diabaikan.
  Future<void> _openChecklist(CustomerOrder order) async {
    final result = await showDialog<Set<int>>(
      context: context,
      builder: (_) => KitchenChecklistDialog(order: order),
    );
    if (result == null) return;

    final allDone = result.length >= order.items.length;
    try {
      await _repo.updateChecklist(
        order.id,
        itemsDone: result,
        status: allDone ? KitchenStatus.done : KitchenStatus.onProgress,
      );
    } catch (e) {
      if (!mounted) return;
      showAppToast(context, 'Gagal menyimpan: ${pesanGalat(e)}', isError: true);
    }
  }

  Widget? _buildActions(CustomerOrder order) {
    // Belum dibayar berarti belum boleh dimasak.
    //
    // Sebelumnya tombolnya tetap ada di sini, dengan alasan supaya
    // pelanggan tidak menunggu dua kali. Tapi tombol yang tersedia akan
    // ditekan — dan yang menanggung bahan yang terlanjur terpakai saat
    // pesanannya batal adalah resto, bukan orang yang menekannya.
    // Kalau memang mau dimasak duluan, kasir tinggal menerima
    // pembayarannya lebih dulu.
    if (order.isAwaitingPayment) return const _AwaitingPaymentNote();

    switch (order.kitchenStatus) {
      case KitchenStatus.waiting:
        return SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            icon: const Icon(Icons.soup_kitchen_outlined, size: 18),
            label: const Text('Mulai Masak'),
            onPressed: () =>
                _repo.updateKitchenStatus(order.id, KitchenStatus.onProgress),
          ),
        );
      case KitchenStatus.onProgress:
        final done = order.itemsDone.length;
        final total = order.items.length;
        final partial = done > 0 && done < total;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (partial) ...[
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: const Color(0xFFF59E0B).withOpacity(0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.pending_actions,
                        size: 14, color: Color(0xFF92400E)),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'Sebagian selesai — $done dari $total menu',
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF92400E),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
            ],
            FilledButton.icon(
              icon: const Icon(Icons.checklist_rtl, size: 18),
              label:
                  Text(partial ? 'Lanjutkan Cek Menu' : 'Cek Menu & Selesai'),
              onPressed: () => _openChecklist(order),
            ),
          ],
        );
      case KitchenStatus.done:
      // Yang batal tidak punya tombol apa pun: tidak ada yang perlu
      // dikerjakan dapur, dan barisnya pun sudah disaring keluar dari
      // tab mana pun. Dicantumkan di sini supaya penambahan nilai baru
      // pada KitchenStatus tidak lolos diam-diam.
      case KitchenStatus.cancelled:
        return null;
    }
  }
}

/// Tab "Selesai", satu tanggal pada satu waktu.
///
/// Bawaannya hari ini. Dulu tab ini menampilkan seluruh yang pernah
/// selesai sekaligus: dapur yang ingin memastikan satu pesanan barusan
/// sudah keluar harus melewati daftar berminggu-minggu lebih dulu, dan
/// yang paling sering dicari justru yang paling atas.
///
/// Tanggal lampau dibaca sekali dari server, bukan disaring dari aliran
/// realtime-nya: aliran itu dipotong 300 baris terakhir, dan pada
/// merchant ramai hari kemarin sudah terdorong keluar dari 300 itu —
/// yang tampil bukan hari yang sepi, melainkan hari yang tidak lengkap,
/// tanpa satu pun tanda bahwa ada yang hilang.
class _TabSelesai extends StatefulWidget {
  final String restoId;

  /// Yang selesai hari ini, ikut aliran realtime layarnya — supaya
  /// pesanan yang baru saja ditutup dapur langsung muncul di sini.
  final List<CustomerOrder> hariIni;

  const _TabSelesai({required this.restoId, required this.hariIni});

  @override
  State<_TabSelesai> createState() => _TabSelesaiState();
}

class _TabSelesaiState extends State<_TabSelesai> {
  static final _tanggalPanjang = DateFormat('EEEE, d MMM yyyy', 'id_ID');

  final _repo = OrderRepository();

  DateTime _tanggal = _hariIni();

  /// Diisi hanya saat yang dilihat bukan hari ini.
  Future<List<CustomerOrder>>? _lampau;

  static DateTime _hariIni() {
    final wib = DateTime.now().toWib();
    return DateTime(wib.year, wib.month, wib.day);
  }

  bool get _iniHariIni => _tanggal == _hariIni();

  bool _hariIniSaja(CustomerOrder o) {
    final wib = o.createdAt.toWib();
    return DateTime(wib.year, wib.month, wib.day) == _tanggal;
  }

  Future<void> _pilihTanggal() async {
    final dipilih = await showDatePicker(
      context: context,
      initialDate: _tanggal,
      firstDate: DateTime(2020),
      // Hari yang belum terjadi tidak punya pesanan untuk ditampilkan.
      lastDate: _hariIni(),
      helpText: 'Lihat pesanan selesai tanggal',
    );
    if (dipilih == null || !mounted) return;
    final hari = DateTime(dipilih.year, dipilih.month, dipilih.day);
    setState(() {
      _tanggal = hari;
      _lampau = hari == _hariIni()
          ? null
          : _repo.padaTanggal(widget.restoId, tanggal: hari);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _PemilihTanggal(
          label: _iniHariIni
              ? 'Hari ini · ${_tanggalPanjang.format(_tanggal)}'
              : _tanggalPanjang.format(_tanggal),
          iniHariIni: _iniHariIni,
          onPilih: _pilihTanggal,
          onKembaliKeHariIni: _iniHariIni
              ? null
              : () => setState(() {
                    _tanggal = _hariIni();
                    _lampau = null;
                  }),
        ),
        Expanded(
          child: _iniHariIni
              // Aliran realtime-nya membawa 300 pesanan terakhir, bukan
              // pesanan hari ini — pada merchant sepi isinya menjangkau
              // berhari-hari ke belakang, dan tanpa saringan ini tab yang
              // berjudul hari ini menampilkan minggu lalu juga.
              ? _daftar(widget.hariIni.where(_hariIniSaja).toList())
              : FutureBuilder<List<CustomerOrder>>(
                  future: _lampau,
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    if (snapshot.hasError) {
                      return Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text(
                              'Gagal memuat pesanan.\n${pesanGalat(snapshot.error)}',
                              textAlign: TextAlign.center),
                        ),
                      );
                    }
                    // Disaring di sini dengan aturan yang sama seperti
                    // hari ini: yang batal dan yang belum dibayar bukan
                    // pekerjaan dapur yang selesai.
                    final pesanan = (snapshot.data ?? [])
                        .where((o) =>
                            o.kitchenStatus == KitchenStatus.done &&
                            !o.isVoid &&
                            !o.isAwaitingPayment &&
                            !o.dibatalkan)
                        .toList();
                    return _daftar(pesanan);
                  },
                ),
        ),
      ],
    );
  }

  Widget _daftar(List<CustomerOrder> pesanan) {
    if (pesanan.isEmpty) {
      return Center(
        child: Text(_iniHariIni
            ? 'Belum ada pesanan yang selesai hari ini.'
            : 'Tidak ada pesanan selesai pada tanggal ini.'),
      );
    }
    return GroupedOrderList(
      key: ValueKey('${Theme.of(context).brightness}|$_tanggal'),
      orders: pesanan,
      expandItems: false,
    );
  }
}

/// Bilah tanggal di atas daftarnya.
///
/// Tanggalnya disebut lengkap berikut nama harinya, bukan cuma angka.
/// Yang membacanya sedang berdiri di dapur mencocokkan ingatan — "Rabu
/// kemarin" jauh lebih mudah dikenali daripada "11/09".
class _PemilihTanggal extends StatelessWidget {
  final String label;
  final bool iniHariIni;
  final VoidCallback onPilih;
  final VoidCallback? onKembaliKeHariIni;

  const _PemilihTanggal({
    required this.label,
    required this.iniHariIni,
    required this.onPilih,
    this.onKembaliKeHariIni,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: KaataTheme.softFillOf(context),
        border: Border(bottom: BorderSide(color: KaataTheme.borderOf(context))),
      ),
      child: Row(
        children: [
          Expanded(
            child: OutlinedButton.icon(
              icon: const Icon(Icons.calendar_today_outlined, size: 16),
              label: Text(label,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 13)),
              onPressed: onPilih,
            ),
          ),
          // Jalan pulang yang tidak menuntut membuka kalender lagi.
          // Tanpa ini, kembali ke antrean hari ini berarti menebak
          // tanggal hari ini sendiri di dalam pemilih tanggal.
          if (onKembaliKeHariIni != null) ...[
            const SizedBox(width: 8),
            TextButton(
              onPressed: onKembaliKeHariIni,
              child: const Text('Hari ini'),
            ),
          ],
        ],
      ),
    );
  }
}

/// Keterangan pengganti tombol untuk pesanan yang belum dibayar.
///
/// Dituliskan, bukan dibiarkan kosong: baris tanpa tombol dan tanpa
/// keterangan terbaca sebagai layar yang rusak, dan yang membacanya
/// sedang berdiri di dapur menunggu pekerjaan.
class _AwaitingPaymentNote extends StatelessWidget {
  const _AwaitingPaymentNote();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: KaataTheme.tintOf(context, Colors.orange),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Icon(Icons.hourglass_empty,
              size: 14, color: KaataTheme.onTintOf(context, Colors.orange)),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              'Menunggu pembayaran — mulai masak setelah kasir menerima '
              'pembayarannya.',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: KaataTheme.onTintOf(context, Colors.orange),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Bagian bawah AppBar: pemindah merchant (kalau ada) lalu tabnya.
///
/// Dijadikan satu di sini supaya keduanya ikut bergulir bersama kepala,
/// bukan memakan tinggi area antrean.
/// Menu luapan untuk yang jarang ditekan Waiters.
///
/// Dibuat sebagai widget tersendiri, bukan ditulis sebaris di `actions`,
/// supaya daftar isinya bisa diuji tanpa membangun seluruh layar
/// antrean beserta providernya.
///
/// Dipasang hanya untuk Dapur; lihat syaratnya di `actions`.
class _MenuLain extends StatelessWidget {
  /// Absensi ditampilkan atau tidak, menurut UAM.

  const _MenuLain();

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<String>(
      icon: const Icon(Icons.more_vert),
      tooltip: 'Menu lain',
      onSelected: (pilihan) {
        switch (pilihan) {
          case 'tampilan':
            showAppearanceDialog(context);
          case 'penilaian':
            bukaPenilaian(context);
        }
      },
      itemBuilder: (_) => [
        const PopupMenuItem(
          value: 'tampilan',
          child: ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.brightness_6_outlined),
            title: Text('Tampilan'),
          ),
        ),
        const PopupMenuItem(
          value: 'penilaian',
          child: ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.star_outline),
            title: Text('Penilaian Pelanggan'),
          ),
        ),
      ],
    );
  }
}

class _KepalaBawah extends StatelessWidget implements PreferredSizeWidget {
  final TabBar tabs;
  final Widget? pemindah;

  const _KepalaBawah({required this.tabs, this.pemindah});

  @override
  Size get preferredSize =>
      Size.fromHeight(tabs.preferredSize.height + (pemindah == null ? 0 : 44));

  @override
  Widget build(BuildContext context) {
    if (pemindah == null) return tabs;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
            child: pemindah,
          ),
        ),
        tabs,
      ],
    );
  }
}
