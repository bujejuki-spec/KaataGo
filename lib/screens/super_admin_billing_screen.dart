import '../utils/field_rules.dart';

import '../utils/pesan_galat.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import 'package:provider/provider.dart';

import '../db/bank_account_repository.dart';
import '../db/gdc_config_repository.dart';
import '../db/midtrans_config_repository.dart';
import '../providers/auth_provider.dart';
import '../db/billing_repository.dart';
import '../db/restaurant_repository.dart';
import '../models/bank_account.dart';
import '../models/billing.dart';
import '../utils/tax_calculator.dart';
import '../models/restaurant.dart';
import '../theme.dart';
import '../widgets/kotak_cari.dart';
import '../utils/kontak_merchant.dart';
import '../widgets/app_toast.dart';
import '../widgets/required_label.dart';
import '../widgets/responsive.dart';
import '../widgets/dialog_actions.dart';
import '../db/resto_platform.dart';
import '../widgets/bukti_tagihan_gambar.dart';

final _rupiah =
    NumberFormat.currency(locale: 'id_ID', symbol: 'Rp ', decimalDigits: 0);
final _tanggal = DateFormat('d MMM yyyy', 'id_ID');

/// Nama bulannya ditulis penuh: tanggal ini dibaca sekali lalu
/// dijadikan dasar keputusan, bukan dipindai di dalam daftar.
final _tanggalPanjang = DateFormat('d MMMM yyyy', 'id_ID');

/// Billing seluruh resto — hanya Super Admin.
///
/// Dua tab yang sengaja dipisah karena dua pekerjaan yang berbeda
/// waktunya: menetapkan harga dilakukan sekali saat resto bergabung,
/// memverifikasi pembayaran dilakukan tiap bulan.
class SuperAdminBillingScreen extends StatefulWidget {
  const SuperAdminBillingScreen({super.key});

  @override
  State<SuperAdminBillingScreen> createState() =>
      _SuperAdminBillingScreenState();
}

class _SuperAdminBillingScreenState extends State<SuperAdminBillingScreen> {
  final _repo = BillingRepository();
  final _restoRepo = RestaurantRepository();

  List<Restaurant> _resto = const [];

  /// Resto pemilik sebuah tagihan, atau null kalau restonya sudah tidak
  /// ada di daftar — dihapus, atau belum termuat.
  Restaurant? _restoDari(String restoId) {
    for (final r in _resto) {
      if (r.id == restoId) return r;
    }
    return null;
  }

  Map<String, RestoBilling> _setelan = const {};

  /// Rekening KaataGo, untuk merchant yang ditagih lewat transfer.
  BankAccount? _rekeningKaataGo;
  List<BillingInvoice> _tagihan = const [];
  bool _memuat = true;
  String? _galat;

  @override
  void initState() {
    super.initState();
    _muat();
  }

  Future<void> _muat() async {
    setState(() {
      _memuat = true;
      _galat = null;
    });
    try {
      final resto = await _restoRepo.getAll();
      final setelan = await _repo.allSettings();
      final tagihan = await _repo.allInvoices();
      // Gagalnya tidak menggagalkan halaman: rekening ini cuma dipakai
      // sebagian merchant, dan daftar tagihan tetap harus terbuka.
      BankAccount? rekening;
      try {
        rekening =
            await BankAccountRepository().utama(await RestoPlatform.id());
      } catch (_) {}
      if (!mounted) return;
      setState(() {
        _resto = resto;
        _setelan = setelan;
        _tagihan = tagihan;
        _rekeningKaataGo = rekening;
        _memuat = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _galat = pesanGalat(e);
        _memuat = false;
      });
    }
  }

  /// Setelan GDCPay: penanda dan alamat saja.
  ///
  /// Ditaruh di sini, bukan sebagai menu tersendiri: ini setelan
  /// tagihan, dan menu baru berarti entri UAM, entri web_menu, dan
  /// hitungan kartu di hub_grouping_test ikut berubah — ongkos yang
  /// tidak sebanding untuk satu dialog.
  Future<void> _setelanMidtrans() async {
    try {
      final awal = await MidtransConfigRepository().baca();
      if (!mounted) return;
      final hasil = await showDialog<KonfigMidtrans>(
        context: context,
        useRootNavigator: false,
        builder: (_) => _DialogMidtrans(awal: awal),
      );
      if (hasil == null || !mounted) return;
      await MidtransConfigRepository().simpan(
        hasil,
        oleh: context.read<AuthProvider>().user?.email,
      );
      if (!mounted) return;
      showAppToast(context, 'Setelan Midtrans tersimpan.');
    } catch (e) {
      if (!mounted) return;
      showAppToast(context, 'Gagal: ${pesanGalat(e)}', isError: true);
    }
  }

  Future<void> _setelanGdc() async {
    try {
      final awal = await GdcConfigRepository().baca();
      if (!mounted) return;
      final hasil = await showDialog<KonfigGdc>(
        context: context,
        // Dialognya dibuka di navigator yang SAMA dengan yang
        // menutupnya. Lihat catatan di dialog_di_navigator_test.dart.
        useRootNavigator: false,
        builder: (_) => _DialogGdc(awal: awal),
      );
      if (hasil == null || !mounted) return;
      await GdcConfigRepository().simpan(
        hasil,
        oleh: context.read<AuthProvider>().user?.email,
      );
      if (!mounted) return;
      showAppToast(context, 'Setelan GDCPay tersimpan.');
    } catch (e) {
      if (!mounted) return;
      showAppToast(context, 'Gagal: ${pesanGalat(e)}', isError: true);
    }
  }

  Future<void> _terbitkanSekarang() async {
    try {
      final n = await _repo.generateNow();
      if (!mounted) return;
      showAppToast(
          context, n == 0 ? 'Tidak ada tagihan baru.' : '$n tagihan terbit.');
      _muat();
    } catch (e) {
      if (!mounted) return;
      showAppToast(context, 'Gagal: ${pesanGalat(e)}', isError: true);
    }
  }

  /// Keadaan paket tiap merchant, ditarik sekali untuk seluruh daftar.

  Future<void> _atur(Restaurant resto) async {
    final hasil = await showDialog<RestoBilling>(
      context: context,
      // Dialognya dibuka di navigator yang SAMA dengan yang
      // menutupnya. Lihat catatan di dialog_di_navigator_test.dart.
      useRootNavigator: false,
      builder: (_) => _DialogSetelan(
        resto: resto,
        awal: _setelan[resto.id] ?? RestoBilling(restoId: resto.id),
      ),
    );
    if (hasil == null || !mounted) return;
    try {
      await _repo.saveSettings(hasil);
      if (!mounted) return;
      showAppToast(context, 'Setelan langganan ${resto.name} tersimpan.');
      _muat();
    } catch (e) {
      if (!mounted) return;
      showAppToast(context, 'Gagal menyimpan: ${pesanGalat(e)}', isError: true);
    }
  }

  Future<void> _segarkan(BillingInvoice inv) async {
    try {
      final baru = await _repo.refreshInvoice(inv.id);
      if (!mounted) return;
      showAppToast(
        context,
        baru == inv.amount
            ? 'Nominalnya sudah sesuai.'
            : 'Diperbarui jadi ${_rupiah.format(baru)}.',
      );
      _muat();
    } catch (e) {
      if (!mounted) return;
      showAppToast(context, 'Gagal: ${pesanGalat(e)}', isError: true);
    }
  }

  Future<void> _putuskan(BillingInvoice inv, bool terima) async {
    String? alasan;
    if (!terima) {
      alasan = await showDialog<String>(
        context: context,
        // Dialognya dibuka di navigator yang SAMA dengan yang
        // menutupnya. Lihat catatan di dialog_di_navigator_test.dart.
        useRootNavigator: false,
        builder: (_) => const _DialogTolak(),
      );
      if (alasan == null) return;
    }
    try {
      await _repo.review(inv.id, accept: terima, reason: alasan);
      if (!mounted) return;
      showAppToast(context,
          terima ? 'Tagihan ${inv.id} lunas.' : 'Bukti ${inv.id} ditolak.');
      _muat();
    } catch (e) {
      if (!mounted) return;
      showAppToast(context, 'Gagal: ${pesanGalat(e)}', isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final menunggu =
        _tagihan.where((t) => t.status == InvoiceStatus.review).length;

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        backgroundColor: KaataTheme.backgroundOf(context),
        appBar: AppBar(
          title: const Text('Billing Merchant'),
          actions: [
            IconButton(
              tooltip: 'Setelan Midtrans',
              icon: const Icon(Icons.account_balance_outlined),
              onPressed: _setelanMidtrans,
            ),
            IconButton(
              tooltip: 'Setelan GDCPay',
              icon: const Icon(Icons.key_outlined),
              onPressed: _setelanGdc,
            ),
            IconButton(
              tooltip: 'Terbitkan tagihan sekarang',
              icon: const Icon(Icons.playlist_add_outlined),
              onPressed: _terbitkanSekarang,
            ),
          ],
          bottom: TabBar(
            tabs: [
              const Tab(text: 'Paket & Harga'),
              Tab(text: menunggu > 0 ? 'Tagihan ($menunggu)' : 'Tagihan'),
            ],
          ),
        ),
        body: _memuat
            ? const Center(child: CircularProgressIndicator())
            : _galat != null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text('Gagal memuat: $_galat',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: KaataTheme.mutedOf(context))),
                    ),
                  )
                : TabBarView(
                    children: [_tabPaket(), _tabTagihan()],
                  ),
      ),
    );
  }

  final _cariPaket = TextEditingController();
  final _cariTagihan = TextEditingController();
  String _kataPaket = '';
  String _kataTagihan = '';

  @override
  void dispose() {
    _cariPaket.dispose();
    _cariTagihan.dispose();
    super.dispose();
  }

  List<Restaurant> get _restoTersaring => [
        for (final r in _resto)
          if (cocokCari(_kataPaket, [r.name, r.address, r.category])) r
      ];

  /// Tagihan dikelompokkan per merchant, terbanyak menunggu di atas.
  ///
  /// Satu daftar panjang berisi tagihan dari puluhan merchant menuntut
  /// yang membacanya menyusun sendiri di kepalanya siapa punya apa —
  /// dan yang dikerjakan orang di layar ini justru per merchant:
  /// memeriksa, menerima, lalu menagih yang belum bayar.
  Map<String, List<BillingInvoice>> get _tagihanPerMerchant {
    final hasil = <String, List<BillingInvoice>>{};
    for (final t in _tagihan) {
      // Tagihan yang dibatalkan tidak ditampilkan.
      //
      // Ia bukan pekerjaan dan bukan riwayat yang dibaca siapa pun di
      // sini: tidak menunggu diperiksa, tidak menunggu dibayar, dan
      // tidak menambah apa-apa ke jumlah yang tertagih. Yang
      // dilakukannya cuma menumpuk di antara baris yang memang harus
      // dilihat — dan makin banyak baris mati di satu daftar, makin
      // besar peluang yang hidup ikut terlewat.
      //
      // Barisnya tetap ada di basis data. Yang dihilangkan tampilannya.
      if (t.status == InvoiceStatus.cancelled) continue;

      final resto = _restoDari(t.restoId);
      final nama = t.restoName ?? resto?.name ?? t.restoId;
      if (!cocokCari(_kataTagihan, [nama, t.id, resto?.address])) continue;
      hasil.putIfAbsent(nama, () => []).add(t);
    }
    final urut = hasil.keys.toList()
      ..sort((a, b) {
        // Yang punya tagihan menunggu diperiksa naik ke atas: itu
        // pekerjaan yang benar-benar menunggu seseorang.
        int menunggu(String k) =>
            hasil[k]!.where((t) => t.status == InvoiceStatus.review).length;
        final selisih = menunggu(b).compareTo(menunggu(a));
        return selisih != 0
            ? selisih
            : a.toLowerCase().compareTo(b.toLowerCase());
      });
    return {for (final k in urut) k: hasil[k]!};
  }

  Widget _tabPaket() => Column(
        children: [
          KotakCari(
            controller: _cariPaket,
            petunjuk: 'Cari merchant',
            onUbah: (v) => setState(() => _kataPaket = v),
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
          ),
          if (_restoTersaring.isEmpty)
            Expanded(
              child: Center(
                child: Text('Tidak ada merchant yang cocok dengan '
                    '"$_kataPaket".'),
              ),
            )
          else
            Expanded(
              child: RefreshIndicator(
                onRefresh: _muat,
                child: ResponsiveCenter(
                  child: ListView.builder(
                    padding: const EdgeInsets.fromLTRB(14, 14, 14, 28),
                    itemCount: _restoTersaring.length,
                    itemBuilder: (_, i) {
                      final r = _restoTersaring[i];
                      final s = _setelan[r.id] ?? RestoBilling(restoId: r.id);
                      return Container(
                        margin: const EdgeInsets.only(bottom: 9),
                        decoration: BoxDecoration(
                          color: KaataTheme.surfaceOf(context),
                          borderRadius: BorderRadius.circular(13),
                          border:
                              Border.all(color: KaataTheme.borderOf(context)),
                        ),
                        child: ListTile(
                          title: Text(r.name,
                              style: const TextStyle(
                                  fontWeight: FontWeight.bold, fontSize: 14)),
                          subtitle: Text(
                            s.gratis || !s.active
                                ? (s.active
                                    ? 'Tanpa biaya layanan'
                                    : 'Billing dimatikan')
                                : '${_tarifRingkas(s)} · terbit tiap tanggal '
                                    '${s.billingDay} · tempo ${s.termDays} hari '
                                    '· tenggang ${s.graceDays} hari · '
                                    '${s.tagihLewatTransfer ? 'Transfer' : 'VA'}',
                            style: TextStyle(
                                fontSize: 12,
                                color: KaataTheme.mutedOf(context)),
                          ),
                          // Dua hal yang berbeda: harga dan tanggal tagihnya
                          // (ketuk barisnya), dan paket berikut masa
                          // percobaannya (tombol di kanan). Menggabungkannya
                          // jadi satu dialog panjang membuat yang cuma ingin
                          // memberi trial menggulir melewati enam kolom yang
                          // tidak dia sentuh.
                          trailing: const Icon(Icons.edit_outlined, size: 19),
                          onTap: () => _atur(r),
                        ),
                      );
                    },
                  ),
                ),
              ),
            ),
        ],
      );

  Widget _tabTagihan() {
    if (_tagihan.isEmpty) {
      return Center(
        child: Text('Belum ada tagihan terbit.',
            style: TextStyle(color: KaataTheme.mutedOf(context))),
      );
    }
    final kelompok = _tagihanPerMerchant;
    return Column(
      children: [
        KotakCari(
          controller: _cariTagihan,
          petunjuk: 'Cari merchant atau nomor tagihan',
          onUbah: (v) => setState(() => _kataTagihan = v),
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
        ),
        if (kelompok.isEmpty)
          Expanded(
            child: Center(
              child: Text('Tidak ada tagihan yang cocok dengan '
                  '"$_kataTagihan".'),
            ),
          )
        else
          Expanded(
            child: RefreshIndicator(
              onRefresh: _muat,
              child: ResponsiveCenter(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(14, 14, 14, 28),
                  children: [
                    for (final e in kelompok.entries)
                      _KelompokTagihan(
                        nama: e.key,
                        tagihan: e.value,
                        // Dibuka sendiri saat sedang mencari, dan saat
                        // ada yang menunggu diperiksa — keduanya berarti
                        // isinya memang yang dicari orang.
                        awalTerbuka: _kataTagihan.isNotEmpty ||
                            e.value
                                .any((t) => t.status == InvoiceStatus.review),
                        resto: _restoDari(e.value.first.restoId),
                        setelan: _setelan[e.value.first.restoId],
                        rekeningKaataGo: _rekeningKaataGo,
                        onTerima: (t) => _putuskan(t, true),
                        onTolak: (t) => _putuskan(t, false),
                        onSegarkan: _segarkan,
                      ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Satu merchant dan tagihannya, ditumpuk di balik satu baris.
class _KelompokTagihan extends StatelessWidget {
  final String nama;
  final List<BillingInvoice> tagihan;
  final bool awalTerbuka;
  final Restaurant? resto;
  final RestoBilling? setelan;
  final BankAccount? rekeningKaataGo;
  final void Function(BillingInvoice) onTerima;
  final void Function(BillingInvoice) onTolak;
  final void Function(BillingInvoice) onSegarkan;

  const _KelompokTagihan({
    required this.nama,
    required this.tagihan,
    required this.awalTerbuka,
    required this.resto,
    required this.setelan,
    required this.rekeningKaataGo,
    required this.onTerima,
    required this.onTolak,
    required this.onSegarkan,
  });

  @override
  Widget build(BuildContext context) {
    final menunggu =
        tagihan.where((t) => t.status == InvoiceStatus.review).length;
    final belum = tagihan.where((t) => t.status == InvoiceStatus.unpaid).length;

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        key: PageStorageKey('tagihan-$nama-$awalTerbuka'),
        initiallyExpanded: awalTerbuka,
        leading: const Icon(Icons.storefront_outlined),
        title: Text(nama,
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
        subtitle: Text(
          [
            '${tagihan.length} tagihan',
            if (menunggu > 0) '$menunggu perlu diperiksa',
            if (belum > 0) '$belum belum dibayar',
          ].join(' · '),
          style: TextStyle(fontSize: 11.5, color: KaataTheme.mutedOf(context)),
        ),
        // Dua penanda, dan keduanya menjawab pertanyaan berbeda.
        //
        // Merah: tagihan yang belum dibayar sama sekali — itu uang yang
        // belum masuk, dan itulah yang dicari saat membuka layar ini.
        // Oranye: yang sudah dibayar dan menunggu diperiksa — pekerjaan
        // yang ada di tangan KaataGo, bukan di tangan merchant.
        //
        // Kalau keduanya ada, merah yang dipajang: yang menunggu
        // diperiksa akan terlihat sendiri begitu kelompoknya dibuka,
        // sedangkan tunggakan adalah alasan membukanya.
        trailing: (belum > 0 || menunggu > 0)
            ? Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (belum > 0) _Penanda(jumlah: belum, warna: Colors.red),
                  if (belum > 0 && menunggu > 0) const SizedBox(width: 6),
                  if (menunggu > 0)
                    _Penanda(jumlah: menunggu, warna: Colors.orange),
                  const SizedBox(width: 4),
                  const Icon(Icons.expand_more, size: 20),
                ],
              )
            : const Icon(Icons.expand_more),
        childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
        children: [
          for (final t in tagihan)
            _KartuTagihanAdmin(
              invoice: t,
              resto: resto,
              setelan: setelan,
              rekeningKaataGo: rekeningKaataGo,
              onTerima: () => onTerima(t),
              onTolak: () => onTolak(t),
              onSegarkan: () => onSegarkan(t),
            ),
        ],
      ),
    );
  }
}

/// Bulatan berisi angka di ujung baris merchant.
class _Penanda extends StatelessWidget {
  final int jumlah;
  final Color warna;

  const _Penanda({required this.jumlah, required this.warna});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: warna.withOpacity(0.15),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text('$jumlah',
          style: TextStyle(
              fontSize: 11.5, fontWeight: FontWeight.bold, color: warna)),
    );
  }
}

class _KartuTagihanAdmin extends StatelessWidget {
  final BillingInvoice invoice;
  final Restaurant? resto;

  /// Cara merchant ini ditagih, dan rekening KaataGo kalau lewat
  /// transfer. Keduanya masuk ke pesan tagihan: pengingat membayar yang
  /// tidak menyebutkan ke mana membayar cuma kabar cemas.
  final RestoBilling? setelan;
  final BankAccount? rekeningKaataGo;
  final VoidCallback onTerima;
  final VoidCallback onTolak;
  final VoidCallback onSegarkan;

  const _KartuTagihanAdmin({
    required this.invoice,
    required this.resto,
    required this.setelan,
    required this.rekeningKaataGo,
    required this.onTerima,
    required this.onTolak,
    required this.onSegarkan,
  });

  /// Isi tagihan yang dikirim ke merchant.
  ///
  /// Ditulis sekali dan dipakai WhatsApp maupun surel. Dua salinan yang
  /// menyebut nominal yang sama akan berpisah pada perubahan berikutnya,
  /// dan yang berpisah pada pesan tagihan berarti dua angka beredar
  /// untuk satu tagihan.
  String _pesan() {
    final nama = invoice.restoName ?? resto?.name ?? invoice.restoId;
    final periode =
        '${_tanggal.format(invoice.periodStart)} – ${_tanggal.format(invoice.periodEnd)}';
    // Cara bayarnya ikut ditulis, berikut nomornya.
    //
    // Pengingat yang cuma menyebut nominal dan tanggal memaksa yang
    // menerimanya membuka aplikasi dulu hanya untuk mencari nomor — dan
    // sebagian tidak jadi membuka sama sekali. Nomor yang ada di pesan
    // bisa langsung disalin ke aplikasi bank.
    final caraBayar = StringBuffer();
    if (setelan?.tagihLewatTransfer ?? false) {
      final r = rekeningKaataGo;
      caraBayar.writeln('Transfer ke rekening KaataGo:');
      if (r == null) {
        caraBayar.writeln('(rekening belum diatur — hubungi KaataGo)');
      } else {
        caraBayar.writeln('Bank      : ${r.bankName}');
        caraBayar.writeln('Rekening  : ${r.accountNumber}');
        caraBayar.writeln('Atas nama : ${r.accountHolder}');
      }
    } else if (invoice.vaHidup) {
      caraBayar.writeln('Bayar lewat Virtual Account:');
      caraBayar.writeln('Bank : ${invoice.vaBank ?? '-'}');
      caraBayar.writeln('No VA : ${invoice.vaNumber}');
    } else {
      caraBayar.writeln(
          'Nomor Virtual Account-nya bisa dilihat di aplikasi KaataGo, '
          'menu Tagihan Langganan.');
    }

    return 'Halo $nama,\n\n'
        'Berikut tagihan langganan KaataGo yang belum dibayar:\n\n'
        'Merchant : $nama\n'
        'Periode  : $periode\n'
        'Nominal  : ${_rupiah.format(invoice.amount)}\n'
        'Jatuh tempo : ${_tanggal.format(invoice.dueDate)}\n'
        'No. tagihan : ${invoice.id}\n\n'
        '$caraBayar\n'
        'Setelah membayar, silakan unggah bukti pembayaran di aplikasi '
        'KaataGo — menu Tagihan Langganan — supaya tagihannya bisa kami '
        'periksa dan ditandai lunas.\n\n'
        'Terima kasih.';
  }

  String _subjek() {
    final nama = invoice.restoName ?? resto?.name ?? invoice.restoId;
    return 'Tagihan Langganan KaataGo — $nama '
        '(${_tanggal.format(invoice.periodStart)} – '
        '${_tanggal.format(invoice.periodEnd)})';
  }

  @override
  Widget build(BuildContext context) {
    final (warna, label) = switch (invoice.status) {
      InvoiceStatus.paid => (Colors.green, 'Lunas'),
      InvoiceStatus.waived => (Colors.blueGrey, 'Dibebaskan'),
      InvoiceStatus.review => (Colors.orange, 'Perlu Diperiksa'),
      InvoiceStatus.unpaid => (Colors.red, 'Belum Dibayar'),
      // Jadwal tagihnya berubah sebelum jatuh tempo. Nomornya
      // tetap ada supaya statusnya tidak menggantung terbuka di
      // penyedia pembayaran.
      InvoiceStatus.cancelled => (Colors.grey, 'Dibatalkan'),
    };

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: KaataTheme.surfaceOf(context),
        borderRadius: BorderRadius.circular(13),
        border: Border.all(
          color: invoice.status == InvoiceStatus.review
              ? Colors.orange
              : KaataTheme.borderOf(context),
          width: invoice.status == InvoiceStatus.review ? 1.4 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(invoice.restoName ?? invoice.restoId,
                    style: const TextStyle(
                        fontWeight: FontWeight.bold, fontSize: 14)),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: warna.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(label,
                    style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: warna)),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: Text(
                  '${_rupiah.format(invoice.amount)} · ${invoice.id}',
                  style: const TextStyle(
                      fontSize: 13, fontWeight: FontWeight.w600),
                ),
              ),
              if (invoice.status == InvoiceStatus.unpaid)
                IconButton(
                  tooltip: 'Hitung ulang mengikuti diskon',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.refresh, size: 18),
                  onPressed: onSegarkan,
                ),
            ],
          ),
          if (invoice.discountAmount > 0)
            Text(
              'Harga ${_rupiah.format(invoice.grossAmount ?? invoice.amount)} · '
              '${invoice.discountName ?? 'Diskon'} '
              '−${_rupiah.format(invoice.discountAmount)}',
              style: const TextStyle(fontSize: 11.5, color: Colors.green),
            ),
          Text(
            'Jatuh tempo ${_tanggal.format(invoice.dueDate)}',
            style:
                TextStyle(fontSize: 11.5, color: KaataTheme.mutedOf(context)),
          ),
          if (invoice.paidNote != null && invoice.paidNote!.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text('Catatan: ${invoice.paidNote}',
                  style: TextStyle(
                      fontSize: 11.5, color: KaataTheme.mutedOf(context))),
            ),
          if (invoice.confirmedBy != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text('Diputuskan ${invoice.confirmedBy}',
                  style: TextStyle(
                      fontSize: 11, color: KaataTheme.mutedOf(context))),
            ),
          if (invoice.hasProof) ...[
            const SizedBox(height: 9),
            BuktiTagihanGambar(tagihan: invoice),
          ],
          // Hanya untuk yang belum dibayar. Mengirimkan tagihan yang
          // sudah lunas adalah cara tercepat membuat merchant berhenti
          // mempercayai pesan tagihan berikutnya.
          if (invoice.status == InvoiceStatus.unpaid) ...[
            const SizedBox(height: 11),
            if (!punyaWhatsApp(resto?.phone) && !punyaSurel(resto?.email))
              Text(
                'Nomor HP dan email merchant belum diisi — tagihannya '
                'belum bisa dikirim. Lengkapi di List Merchant.',
                style: TextStyle(
                    fontSize: 11.5, color: KaataTheme.mutedOf(context)),
              )
            else
              Row(
                children: [
                  if (punyaWhatsApp(resto?.phone))
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => bukaWhatsApp(context, resto!.phone,
                            pesan: _pesan()),
                        icon: const Icon(Icons.chat_outlined,
                            size: 17, color: Color(0xFF25D366)),
                        label: const Text('Kirim WA'),
                      ),
                    ),
                  if (punyaWhatsApp(resto?.phone) && punyaSurel(resto?.email))
                    const SizedBox(width: 9),
                  if (punyaSurel(resto?.email))
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => bukaSurel(context, resto!.email,
                            subjek: _subjek(), isi: _pesan()),
                        icon: const Icon(Icons.mail_outline, size: 17),
                        label: const Text('Kirim Email'),
                      ),
                    ),
                ],
              ),
          ],
          if (invoice.status == InvoiceStatus.review) ...[
            const SizedBox(height: 11),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: onTerima,
                    icon: const Icon(Icons.check, size: 17),
                    label: const Text('Terima'),
                    style:
                        FilledButton.styleFrom(backgroundColor: Colors.green),
                  ),
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: onTolak,
                    icon: const Icon(Icons.close, size: 17, color: Colors.red),
                    label: const Text('Tolak',
                        style: TextStyle(color: Colors.red)),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// Tarif merchant dalam satu potongan kalimat.
///
/// Menyebut tarifnya, bukan nominal tagihannya: tagihan per transaksi
/// tidak punya angka tetap per bulan, dan menampilkan satu angka di
/// daftar ini akan dibaca sebagai "sebesar itulah tagihannya" —
/// padahal besarnya bergantung pada berapa banyak merchant berjualan.
String _tarifRingkas(RestoBilling s) {
  final t = s.tarifLayanan;
  final tarif = switch (t.mode) {
    ModeBiayaLayanan.tetap => 'Rp ${t.tetap} / transaksi',
    ModeBiayaLayanan.persen => '${formatPercent(t.persen)} / transaksi',
    ModeBiayaLayanan.mati => 'Tanpa biaya layanan',
  };
  if (t.mode == ModeBiayaLayanan.mati) return tarif;
  // Penanggungnya ikut disebut, karena dua merchant dengan tarif yang
  // sama bisa punya struk yang sangat berbeda: yang satu menagihkannya
  // ke pelanggan di kasir, yang satu menyerapnya sendiri. Tanpa
  // keterangan ini, daftar yang terlihat seragam menyembunyikan
  // perbedaan yang paling sering ditanyakan.
  return switch (t.penanggung) {
    PenanggungBiaya.merchant => '$tarif — ditanggung merchant',
    PenanggungBiaya.split =>
      '$tarif — split ${formatPercent(t.bagianPelangganPersen)} '
          'ke pelanggan',
    PenanggungBiaya.pelanggan => tarif,
  };
}

class _DialogSetelan extends StatefulWidget {
  final Restaurant resto;
  final RestoBilling awal;

  const _DialogSetelan({required this.resto, required this.awal});

  @override
  State<_DialogSetelan> createState() => _DialogSetelanState();
}

class _DialogSetelanState extends State<_DialogSetelan> {
  late final _tenggang =
      TextEditingController(text: '${widget.awal.graceDays}');
  late final _jatuhTempo =
      TextEditingController(text: '${widget.awal.termDays}');
  late ModeBiayaLayanan _mode = widget.awal.tarifLayanan.mode;
  late PenanggungBiaya _penanggung = widget.awal.tarifLayanan.penanggung;
  late final _tarifTetap = TextEditingController(
      text: widget.awal.tarifLayanan.tetap == 0
          ? ''
          : '${widget.awal.tarifLayanan.tetap}');
  late final _tarifPersen = TextEditingController(
      text: widget.awal.tarifLayanan.persen == 0
          ? ''
          : widget.awal.tarifLayanan.persen.toString());
  late final _bagianPelanggan = TextEditingController(
      text: widget.awal.tarifLayanan.bagianPelangganPersen.toString());
  late final Set<String> _caraTagih = {...widget.awal.caraTagih};
  late bool _diverifikasi = widget.awal.diverifikasi;
  late String _penyedia = widget.awal.penyediaTagihan;
  late int _tanggalTagih = widget.awal.billingDay;
  late bool _aktif = widget.awal.active;

  /// Tanggal terbit berikutnya kalau KaataGo Admin menggesernya.
  ///
  /// Null berarti ikut tanggal tagih seperti biasa.
  late DateTime? _terbitBerikutnya = widget.awal.tanggalTerbitBerikutnya;

  /// Kemunculan tanggal tagih berikutnya SESUDAH hari ini.
  ///
  /// Dihitung ulang di aplikasi, bukan dibaca dari server, karena ia
  /// harus ikut berubah saat tanggal tagihnya digeser di formulir ini
  /// -- sebelum apa pun disimpan. Angka yang baru muncul sesudah
  /// disimpan membuat orang menyimpan dulu untuk melihat akibatnya,
  /// lalu menyimpan lagi untuk membatalkannya.
  ///
  /// Aturannya sama dengan `_billing_due_on` di server: tanggal tagih
  /// yang jatuh tepat hari ini sudah lewat untuk periode ini, dan
  /// tanggal yang melebihi umur bulannya jatuh di hari terakhir.
  DateTime get _terbitBawaan =>
      tanggalTerbitBerikutnya(_tanggalTagih, DateTime.now());

  /// Menggeser tanggal terbit berikutnya, sekali.
  ///
  /// Hari ini boleh dipilih: menyetelnya ke hari ini adalah cara yang
  /// sah menerbitkan tagihan hari ini juga lewat cron, dan melarangnya
  /// berarti melarang satu-satunya penggunaan yang paling masuk akal
  /// pada hari penyetelannya sendiri.
  Future<void> _pilihTerbitBerikutnya() async {
    final kini = DateTime.now();
    final ini = DateTime(kini.year, kini.month, kini.day);
    final pilih = await showDatePicker(
      context: context,
      initialDate: _terbitBerikutnya ?? _terbitBawaan,
      firstDate: ini,
      lastDate: DateTime(ini.year + 2, ini.month, ini.day),
      helpText: 'Tagihan berikutnya terbit',
    );
    if (pilih == null || !mounted) return;
    setState(
        () => _terbitBerikutnya = DateTime(pilih.year, pilih.month, pilih.day));
  }

  /// Tarif yang akan disimpan, sudah dibersihkan.
  TarifLayananAplikasi get _tarif => TarifLayananAplikasi(
        mode: _mode,
        tetap: (int.tryParse(_tarifTetap.text.trim()) ?? 0).clamp(0, 1000000),
        // Dibatasi 100: tarif di atas itu membuat biaya layanannya lebih
        // besar daripada makanannya, dan yang pertama melihatnya
        // pelanggan di meja — bukan kita.
        persen:
            (double.tryParse(_tarifPersen.text.trim().replaceAll(',', '.')) ??
                    0)
                .clamp(0, 100),
        penanggung: _penanggung,
        // Dibatasi 0..100 di sini juga, bukan cuma di basis data.
        // Batasan yang hanya ada di sana muncul sebagai galat tanpa
        // nama kolom, di dialog yang sudah ditutup.
        bagianPelangganPersen: (double.tryParse(
                    _bagianPelanggan.text.trim().replaceAll(',', '.')) ??
                50)
            .clamp(0, 100),
      );

  /// Keterangan split, dengan angkanya sendiri.
  ///
  /// Yang paling sering salah dipahami: split TIDAK mengurangi tagihan
  /// merchant. Tarif penuhnya tetap ditagihkan; yang berubah cuma
  /// berapa banyak dari jumlah itu yang sudah lebih dulu dipungut dari
  /// pelanggan di kasir. Sisanya keluar dari kantong merchant sendiri
  /// saat tagihan datang — dan merchant yang menyetujui split tanpa
  /// mengerti itu akan membantah tagihannya.
  ///
  /// Jadi angkanya disebut, bukan dijelaskan dengan kata "sebagian".
  String _contohSplit() {
    final t = _tarif;
    const contohSubtotal = 50000;
    final penuh = t.akrual(contohSubtotal);
    final pelanggan = t.untuk(contohSubtotal);
    final merchant = penuh - pelanggan;
    final dasar = t.mode == ModeBiayaLayanan.persen
        ? 'Untuk pesanan ${_rupiah.format(contohSubtotal)}: '
        : 'Per transaksi: ';
    return '${dasar}pelanggan melihat dan membayar '
        '${_rupiah.format(pelanggan)} di checkout dan di struk. '
        'Yang ditagihkan ke merchant tetap ${_rupiah.format(penuh)} '
        '— jadi ${_rupiah.format(merchant)} ditanggung merchant '
        'sendiri.';
  }

  /// Mencentang atau melepas satu cara.
  ///
  /// Melepas yang terakhir ditolak di sini, bukan dibiarkan lalu gagal
  /// saat Simpan: yang ditolak saat disentuh langsung memberi tahu
  /// sebabnya, sementara yang ditolak saat Simpan membuat orang mengulang
  /// seluruh formulirnya untuk menemukan mana yang salah.
  void _ubahCara(String cara, bool nyala) {
    if (!nyala && _caraTagih.length <= 1) {
      showAppToast(
        context,
        'Minimal satu cara penagihan harus aktif — tanpa itu merchant '
        'tidak punya cara membayar tagihannya.',
        isError: true,
      );
      return;
    }
    setState(() {
      if (nyala) {
        _caraTagih.add(cara);
      } else {
        _caraTagih.remove(cara);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: Text('Billing ${widget.resto.name}',
          style: const TextStyle(fontSize: 16)),
      content: Scrollbar(
        // Batang gulirnya. Jarak atas membuat label paling atas utuh
        // saat isinya DIAM; batang ini yang menjelaskan keadaan
        // tergulirnya.
        //
        // Tidak ada jarak berapa pun yang menghentikan pemotongan saat
        // tergulir — semua yang lewat tepi atas memang terpotong. Yang
        // bisa diubah cuma bagaimana ia terbaca: tanpa tanda apa pun,
        // huruf yang terpenggal di tepi terbaca sebagai tulisan rusak,
        // bukan sebagai "ada isi di atas sana".
        child: SingleChildScrollView(
          // Jarak atas untuk label mengambangnya. Lihat catatan di
          // level_management_screen.dart.
          padding: const EdgeInsets.only(top: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              // ── Tarif Biaya Layanan Aplikasi ──────────────────────
              //
              // Inilah dasar tagihan sekarang. Harga bulanan sudah tidak
              // dipakai: yang ditagihkan adalah jumlah biaya layanan dari
              // pesanan-pesanan yang LUNAS selama satu periode.
              //
              // Bawaannya 'mati', dan itu disengaja. Merchant yang
              // tarifnya belum disepakati tidak boleh diam-diam mulai
              // memungut dari pelanggannya — biaya yang muncul di struk
              // tanpa pernah dibicarakan adalah hal yang ditanyakan
              // pelanggan ke kasir, bukan ke kita.
              DropdownButtonFormField<ModeBiayaLayanan>(
                value: _mode,
                decoration: const InputDecoration(
                  labelText: 'Biaya Layanan Aplikasi',
                  helperText: 'Dipungut dari pelanggan tiap pesanan, '
                      'lalu ditagihkan ke merchant tiap bulan',
                  helperMaxLines: 3,
                ),
                items: const [
                  DropdownMenuItem(
                      value: ModeBiayaLayanan.mati, child: Text('Tidak ada')),
                  DropdownMenuItem(
                      value: ModeBiayaLayanan.tetap,
                      child: Text('Rupiah per transaksi')),
                  DropdownMenuItem(
                      value: ModeBiayaLayanan.persen,
                      child: Text('Persen dari subtotal')),
                ],
                onChanged: (v) =>
                    setState(() => _mode = v ?? ModeBiayaLayanan.mati),
              ),
              if (_mode == ModeBiayaLayanan.tetap) ...[
                const SizedBox(height: 12),
                TextField(
                  controller: _tarifTetap,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: const InputDecoration(
                    labelText: 'Rupiah per transaksi',
                    prefixText: 'Rp ',
                    helperText: 'Per pesanan, bukan per menu',
                    helperMaxLines: 2,
                  ),
                ),
              ],
              if (_mode == ModeBiayaLayanan.persen) ...[
                const SizedBox(height: 12),
                TextField(
                  inputFormatters: batasPanjang(kAmountMaxLength),
                  controller: _tarifPersen,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'Persen dari subtotal',
                    suffixText: '%',
                    helperText: 'Dihitung dari harga menu saja — tidak dari '
                        'Biaya Service dan tidak dari PPN',
                    helperMaxLines: 3,
                  ),
                ),
              ],
              if (_mode != ModeBiayaLayanan.mati) ...[
                const SizedBox(height: 12),
                // Siapa yang menanggungnya.
                //
                // Tarifnya sama dan tagihan bulanannya sama; yang berbeda
                // cuma apakah pelanggan ikut membayarnya di kasir.
                //
                // Bawaannya pelanggan, karena itu satu-satunya cara yang
                // pernah ada sebelum setelan ini — dan bawaan yang
                // memindahkan beban diam-diam akan memindahkannya untuk
                // seluruh merchant yang barisnya pernah disimpan ulang.
                DropdownButtonFormField<PenanggungBiaya>(
                  value: _penanggung,
                  decoration: const InputDecoration(
                    labelText: 'Dibebankan ke',
                    helperText: 'Menentukan apakah biayanya muncul di '
                        'checkout dan struk. Tagihan bulanannya sama saja.',
                    helperMaxLines: 3,
                  ),
                  items: const [
                    DropdownMenuItem(
                        value: PenanggungBiaya.pelanggan,
                        child: Text('Pelanggan')),
                    DropdownMenuItem(
                        value: PenanggungBiaya.merchant,
                        child: Text('Merchant')),
                    DropdownMenuItem(
                        value: PenanggungBiaya.split,
                        child: Text('Dibagi (split)')),
                  ],
                  onChanged: (v) => setState(
                      () => _penanggung = v ?? PenanggungBiaya.pelanggan),
                ),
                if (_penanggung == PenanggungBiaya.split) ...[
                  const SizedBox(height: 10),
                  TextField(
                    inputFormatters: batasPanjang(kAmountMaxLength),
                    controller: _bagianPelanggan,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(
                      labelText: 'Bagian pelanggan',
                      suffixText: '%',
                      helperText: 'Sisanya ditanggung merchant. Yang '
                          'ditagihkan ke merchant tetap tarif penuh dikali '
                          'jumlah transaksi — split cuma menentukan berapa '
                          'yang sudah lebih dulu dipungut dari pelanggan.',
                      helperMaxLines: 4,
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                ],
                const SizedBox(height: 8),
                Builder(builder: (context) {
                  final muted = KaataTheme.mutedOf(context);
                  return Text(
                    switch (_penanggung) {
                      PenanggungBiaya.merchant =>
                        'Pelanggan tidak melihatnya: tidak muncul di '
                            'checkout, tidak tercetak di struk, dan tidak '
                            'menambah total. Ditagihkan ke merchant pada '
                            'tanggal tagih, sebesar tarif ini dikali jumlah '
                            'transaksi yang lunas.',
                      // Contohnya disebut dengan angka, bukan dijelaskan
                      // dengan kata: "sebagian" sudah salah dibaca sekali
                      // sebagai "tagihannya ikut berkurang".
                      PenanggungBiaya.split => _contohSplit(),
                      PenanggungBiaya.pelanggan =>
                        'Muncul di checkout dan di struk sebagai '
                            '"${TarifLayananAplikasi.label}", menambah total '
                            'yang dibayar pelanggan. Merchant meneruskannya, '
                            'lalu ditagihkan kembali pada tanggal tagih.',
                    },
                    style: TextStyle(fontSize: 11.5, height: 1.4, color: muted),
                  );
                }),
              ],
              const SizedBox(height: 16),

              // Tanggal 29–31 boleh dipilih, dan di bulan yang lebih
              // pendek jatuh di hari terakhirnya — 31 jadi 30 di April,
              // 28 di Februari biasa, 29 di Februari kabisat.
              //
              // Dulu daftarnya berhenti di 28 supaya artinya sama di
              // bulan mana pun. Itu menghindari pertanyaannya dengan cara
              // melarang resto memilih tanggal tagihnya sendiri; resto
              // yang siklus kasnya di akhir bulan terpaksa menagih di
              // tanggal yang bukan tanggalnya.
              DropdownButtonFormField<int>(
                value: _tanggalTagih,
                decoration: const InputDecoration(
                  labelText: 'Tanggal Tagihan Diterbitkan',
                  helperText: 'Tagihan terbit tiap bulan pada tanggal ini, '
                      'untuk sebulan pemakaian sebelumnya. Tanggal 29–31 '
                      'jatuh di hari terakhir bulan yang lebih pendek.',
                  // Tiga, bukan dua. Popup di web lebih sempit daripada
                  // layar HP tempat angka ini dipilih, dan kalimat yang
                  // terpotong di tengah kata justru kalimat yang
                  // menjelaskan kenapa tanggal 31 boleh dipilih.
                  helperMaxLines: 3,
                ),
                items: [
                  for (var d = 1; d <= 31; d++)
                    DropdownMenuItem(
                      value: d,
                      child: Text(d > 28
                          ? 'Tanggal $d (atau akhir bulan)'
                          : 'Tanggal $d'),
                    ),
                ],
                onChanged: (v) => setState(() => _tanggalTagih = v ?? 1),
              ),
              const SizedBox(height: 10),
              // Akibat dari pilihan di atasnya, tertulis sebagai tanggal
              // sungguhan.
              //
              // "Tiap tanggal 31" tidak bisa dijawab tanpa tahu bulan
              // apa, dan yang membacanya tidak sedang menghitung umur
              // bulan di kepalanya.
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: KaataTheme.brand.withOpacity(0.08),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: KaataTheme.brand.withOpacity(0.25)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.event_outlined, size: 16),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Tagihan berikutnya terbit '
                            '${_tanggalPanjang.format(_terbitBerikutnya ?? _terbitBawaan)}',
                            style: const TextStyle(
                                fontSize: 13, fontWeight: FontWeight.w600),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _terbitBerikutnya == null
                          ? 'Mengikuti tanggal tagih di atas.'
                          : 'Digeser sekali. Sesudah tagihannya terbit, '
                              'siklusnya kembali ke tanggal $_tanggalTagih.',
                      style: TextStyle(
                          fontSize: 11.5, color: KaataTheme.mutedOf(context)),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        TextButton.icon(
                          onPressed: _pilihTerbitBerikutnya,
                          icon: const Icon(Icons.edit_calendar_outlined,
                              size: 16),
                          label: Text(_terbitBerikutnya == null
                              ? 'Geser sekali'
                              : 'Ubah'),
                          style: TextButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 4),
                              minimumSize: Size.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap),
                        ),
                        if (_terbitBerikutnya != null) ...[
                          const SizedBox(width: 12),
                          TextButton(
                            onPressed: () =>
                                setState(() => _terbitBerikutnya = null),
                            style: TextButton.styleFrom(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 4),
                                minimumSize: Size.zero,
                                tapTargetSize:
                                    MaterialTapTargetSize.shrinkWrap),
                            child: const Text('Kembalikan'),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _jatuhTempo,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(
                  labelText: 'Jatuh tempo (hari sesudah terbit)',
                  helperText: 'Berapa hari merchant punya waktu membayar',
                  helperMaxLines: 2,
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _tenggang,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(
                  labelText: 'Tenggang (hari)',
                  helperText: 'Merchant terkunci setelah lewat tenggang ini',
                  helperMaxLines: 2,
                ),
              ),
              const SizedBox(height: 12),
              // Cara menagihnya, per merchant — boleh lebih dari satu.
              //
              // Dulu dropdown satu pilihan, dan setelannya praktis tidak
              // berpengaruh: tombol minta VA di layar merchant hanya
              // memeriksa nominalnya, sama sekali tidak melihat setelan
              // ini. Merchant yang disetel transfer tetap melihat
              // kedua cara.
              //
              // Minimal satu harus tercentang. Tidak satu pun berarti
              // merchant punya tagihan tanpa cara membayarnya: jatuh
              // temponya tetap berjalan sementara layarnya kosong.
              // Verifikasi merchant — paling atas, karena tanpa ini
              // setelan apa pun di bawahnya tidak pernah terpakai:
              // merchantnya berhenti di layar "Menunggu Verifikasi"
              // sebelum sempat melihat tagihannya.
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                value: _diverifikasi,
                title: const Text('Terverifikasi',
                    style: TextStyle(fontSize: 13.5)),
                subtitle: Text(
                  _diverifikasi
                      ? 'Merchant bisa memakai aplikasinya'
                      : 'Merchant tertahan di layar Menunggu Verifikasi',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: _diverifikasi
                        ? KaataTheme.mutedOf(context)
                        : Theme.of(context).colorScheme.error,
                  ),
                ),
                onChanged: (v) => setState(() => _diverifikasi = v ?? false),
              ),
              const Divider(height: 20),
              Text('Cara Penagihan',
                  style: TextStyle(
                      fontSize: 12.5, color: KaataTheme.mutedOf(context))),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                value: _caraTagih.contains('va'),
                title: const Text('Virtual Account',
                    style: TextStyle(fontSize: 13.5)),
                subtitle: const Text(
                    'Minimal Rp 20.000 per tagihan — di bawah itu tombolnya '
                    'tidak muncul di merchant',
                    style: TextStyle(fontSize: 11.5)),
                onChanged: (v) => _ubahCara('va', v ?? false),
              ),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                value: _caraTagih.contains('transfer'),
                title: const Text('Transfer Rekening',
                    style: TextStyle(fontSize: 13.5)),
                subtitle: const Text('Transfer manual ke rekening KaataGo',
                    style: TextStyle(fontSize: 11.5)),
                onChanged: (v) => _ubahCara('transfer', v ?? false),
              ),
              // Penyedia yang menerbitkan VA-nya, per merchant.
              //
              // Hanya muncul kalau cara penagihannya VA: transfer manual
              // tidak melewati penyedia mana pun, dan menampilkan
              // pilihan yang tidak berpengaruh membuat orang mengira ia
              // berpengaruh.
              //
              // Satu dropdown, bukan dua saklar. Tepat satu penyedia
              // selalu aktif, dan keadaan "dua-duanya" tidak bisa
              // diungkapkan — bukan dicegah, memang tidak ada bentuknya.
              if (_caraTagih.contains('va')) ...[
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  value: _penyedia,
                  decoration: const InputDecoration(
                    labelText: 'Penyedia Virtual Account',
                    helperText: 'Memindahkan merchant ke penyedia lain tidak '
                        'membatalkan VA yang sudah terbit — nomor lama tetap '
                        'bisa dibayar sampai kedaluwarsa',
                    helperMaxLines: 3,
                  ),
                  items: const [
                    DropdownMenuItem(
                        value: 'midtrans', child: Text('Midtrans')),
                    DropdownMenuItem(value: 'gdc', child: Text('GDCPay')),
                  ],
                  onChanged: (v) => setState(() => _penyedia = v ?? 'midtrans'),
                ),
                // GDCPay tidak mendukung semua bank yang didukung
                // Midtrans. Disebutkan DI SINI, saat penyedianya
                // dipilih — bukan dibiarkan muncul sebagai kegagalan di
                // depan orang resto yang sedang mau membayar.
                if (_penyedia == 'gdc')
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      'GDCPay hanya menerbitkan VA untuk BCA, Mandiri, BRI, '
                      'CIMB Niaga, dan Permata. BNI dan BSI tidak didukung — '
                      'merchant yang memilihnya tidak akan dapat nomor VA.',
                      style: TextStyle(
                        fontSize: 11.5,
                        height: 1.4,
                        color: KaataTheme.onTintOf(context, Colors.amber),
                      ),
                    ),
                  ),
              ],
              const SizedBox(height: 6),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _aktif,
                title: const Text('Billing aktif',
                    style: TextStyle(fontSize: 13.5)),
                subtitle: Text(
                  _aktif
                      ? 'Biaya layanan dipungut dan ditagihkan'
                      : 'Tidak memungut, tidak ditagih, tidak pernah terkunci',
                  style: TextStyle(
                      fontSize: 11.5, color: KaataTheme.mutedOf(context)),
                ),
                onChanged: (v) => setState(() => _aktif = v),
              ),
            ],
          ),
        ),
      ),
      actionsAlignment: MainAxisAlignment.center,
      actions: [
        // DialogActions, bukan dua tombol berjajar.
        //
        // Baris `actions` milik AlertDialog melipat jadi kolom begitu
        // labelnya tidak muat — dan saat melipat, urutannya mengikuti
        // daftar, jadi Batal berdiri di atas hal yang justru
        // didatangi orangnya.
        DialogActions(
          confirmLabel: 'Simpan',
          onConfirm: () => Navigator.pop(
            context,
            widget.awal.copyWith(
              // Harganya TIDAK ikut disimpan dari sini.
              //
              // Ia mengikuti harga paket yang berlaku, dan dua tempat
              // yang sama-sama boleh menentukan satu angka akan
              // berselisih — biasanya pada hari harga paketnya naik,
              // dan yang membayar harga lama adalah merchant yang
              // nilainya kebetulan pernah diketik tangan di sini.
              billingDay: _tanggalTagih,
              tanggalTerbitBerikutnya: _terbitBerikutnya,
              hapusTanggalTerbitBerikutnya: _terbitBerikutnya == null,
              graceDays:
                  (int.tryParse(_tenggang.text.trim()) ?? 1).clamp(0, 30),
              termDays:
                  (int.tryParse(_jatuhTempo.text.trim()) ?? 7).clamp(1, 60),
              tarifLayanan: _tarif,
              active: _aktif,
              caraTagih: _caraTagih,
              diverifikasi: _diverifikasi,
              penyediaTagihan: _penyedia,
            ),
          ),
        ),
      ],
    );
  }
}

class _DialogTolak extends StatefulWidget {
  const _DialogTolak();

  @override
  State<_DialogTolak> createState() => _DialogTolakState();
}

class _DialogTolakState extends State<_DialogTolak> {
  final _alasan = TextEditingController();

  @override
  void dispose() {
    _alasan.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: const Text('Tolak Bukti Bayar', style: TextStyle(fontSize: 16)),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Alasannya dibaca merchant. Tanpa alasan, yang ditolak tidak tahu '
            'apa yang harus diperbaiki — dan akan mengirim bukti yang sama '
            'lagi.',
            style: TextStyle(fontSize: 12, color: KaataTheme.mutedOf(context)),
          ),
          const SizedBox(height: 12),
          TextField(
            inputFormatters: batasPanjang(kNoteMaxLength),
            controller: _alasan,
            autofocus: true,
            decoration: InputDecoration(
              label: requiredLabel('Alasan'),
              hintText: 'Contoh: nominal tidak sesuai',
            ),
          ),
        ],
      ),
      actionsAlignment: MainAxisAlignment.center,
      actions: [
        DialogActions(
          confirmLabel: 'Tolak',
          destructive: true,
          onConfirm: () {
            final t = _alasan.text.trim();
            if (t.isEmpty) return;
            Navigator.pop(context, t);
          },
        ),
      ],
    );
  }
}

/// Dua paket berdampingan, dipilih salah satu.
///
/// Berdampingan, bukan bertumpuk: keduanya pilihan sederajat, dan dua
/// tombol lebar bertumpuk terbaca sebagai dua tindakan berurutan.

/// Setelan GDCPay: penanda dan alamat.
///
/// TIDAK ADA medan untuk Client Secret maupun private key RSA, dan itu
/// disengaja. Keduanya kunci sungguhan: yang memegang Client Secret
/// bisa menandatangani transaksi apa pun atas nama KaataGo, dan kunci
/// yang bisa dibaca kembali dari sebuah layar bukan lagi kunci.
/// Keduanya tinggal di Supabase Secrets.
class _DialogGdc extends StatefulWidget {
  final KonfigGdc awal;
  const _DialogGdc({required this.awal});

  @override
  State<_DialogGdc> createState() => _DialogGdcState();
}

class _DialogGdcState extends State<_DialogGdc> {
  late final _alamat = TextEditingController(text: widget.awal.baseUrl);
  late final _clientKey = TextEditingController(text: widget.awal.clientKey);
  late final _partnerId = TextEditingController(text: widget.awal.partnerId);
  late final _channelId = TextEditingController(text: widget.awal.channelId);
  String? _galatAlamat;

  @override
  void dispose() {
    _alamat.dispose();
    _clientKey.dispose();
    _partnerId.dispose();
    _channelId.dispose();
    super.dispose();
  }

  void _simpan() {
    final galat = KonfigGdc.galatAlamat(_alamat.text);
    if (galat != null) {
      setState(() => _galatAlamat = galat);
      return;
    }
    Navigator.pop(
      context,
      widget.awal.copyWith(
        baseUrl: _alamat.text.trim(),
        clientKey: _clientKey.text.trim(),
        partnerId: _partnerId.text.trim(),
        channelId: _channelId.text.trim(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final muted = KaataTheme.mutedOf(context);
    final sandbox = _alamat.text.contains('sandbox');

    return AlertDialog(
      title: const Text('Setelan GDCPay', style: TextStyle(fontSize: 17)),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          // Label medan pertama duduk di atas garis kotaknya, dan tanpa
          // jarak ini ia terpotong tepi atas area gulir.
          padding: const EdgeInsets.only(top: 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: _alamat,
                maxLength: kLinkMaxLength,
                decoration: InputDecoration(
                  counterText: '',
                  labelText: 'Alamat API',
                  errorText: _galatAlamat,
                  helperText: 'Hanya domain gdc.co.id. Sandbox: '
                      'neo-sandbox-api.gdc.co.id',
                  helperMaxLines: 2,
                ),
                onChanged: (_) => setState(() => _galatAlamat = null),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _clientKey,
                maxLength: kCodeMaxLength,
                decoration: const InputDecoration(
                    counterText: '', labelText: 'Client Key'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _partnerId,
                maxLength: kCodeMaxLength,
                decoration: const InputDecoration(
                    counterText: '', labelText: 'Partner ID'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _channelId,
                maxLength: kCodeMaxLength,
                decoration: const InputDecoration(
                    counterText: '', labelText: 'Channel ID'),
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: KaataTheme.tintOf(
                      context, sandbox ? Colors.amber : Colors.red),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  sandbox
                      ? 'Mode sandbox — tidak ada uang sungguhan yang '
                          'berpindah.'
                      : 'MODE PRODUKSI — VA yang terbit menagih uang '
                          'sungguhan.',
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.4,
                    fontWeight: FontWeight.w600,
                    color: KaataTheme.onTintOf(
                        context, sandbox ? Colors.amber : Colors.red),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Text(
                'Client Secret dan private key RSA tidak disetel di sini. '
                'Keduanya kunci penandatangan, dan kunci yang bisa dibaca '
                'kembali dari sebuah layar bukan lagi kunci — keduanya '
                'tinggal di Supabase Secrets.',
                style: TextStyle(fontSize: 11.5, height: 1.45, color: muted),
              ),
              if (widget.awal.updatedBy != null) ...[
                const SizedBox(height: 8),
                Text('Terakhir diubah ${widget.awal.updatedBy}',
                    style: TextStyle(fontSize: 11, color: muted)),
              ],
            ],
          ),
        ),
      ),
      actions: [
        DialogActions(confirmLabel: 'Simpan', onConfirm: _simpan),
      ],
    );
  }
}

/// Setelan Midtrans: bank mana yang ditawarkan.
///
/// Cuma itu, dan itu disengaja. Midtrans dalam pemakaian kita cuma punya
/// satu nilai — Server Key — dan ia kunci penagihan, bukan penanda.
/// Tempatnya Supabase Secrets.
class _DialogMidtrans extends StatefulWidget {
  final KonfigMidtrans awal;
  const _DialogMidtrans({required this.awal});

  @override
  State<_DialogMidtrans> createState() => _DialogMidtransState();
}

class _DialogMidtransState extends State<_DialogMidtrans> {
  late final Set<String> _bank = {...widget.awal.bankAktif};

  /// Melepas ceklis terakhir ditolak saat disentuh, bukan saat Simpan.
  ///
  /// Tanpa satu pun bank, merchant menekan minta VA dan tidak melihat
  /// satu pun pilihan — tanpa cara apa pun untuk tahu sebabnya.
  void _ubah(String bank, bool nyala) {
    if (!nyala && _bank.length <= 1) {
      showAppToast(
        context,
        'Minimal satu bank harus aktif — tanpa itu merchant tidak bisa '
        'meminta Virtual Account sama sekali.',
        isError: true,
      );
      return;
    }
    setState(() => nyala ? _bank.add(bank) : _bank.remove(bank));
  }

  @override
  Widget build(BuildContext context) {
    final muted = KaataTheme.mutedOf(context);

    return AlertDialog(
      title: const Text('Setelan Midtrans', style: TextStyle(fontSize: 17)),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          padding: const EdgeInsets.only(top: 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Bank yang ditawarkan ke merchant saat meminta Virtual '
                'Account tagihan.',
                style: TextStyle(fontSize: 12.5, height: 1.45, color: muted),
              ),
              const SizedBox(height: 6),
              for (final e in KonfigMidtrans.semuaBank.entries)
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  value: _bank.contains(e.key),
                  title: Text(e.value, style: const TextStyle(fontSize: 13.5)),
                  onChanged: (v) => _ubah(e.key, v ?? false),
                ),
              const SizedBox(height: 12),
              Text(
                'Server Key tidak disetel di sini. Ia kunci penagihan — '
                'yang memegangnya bisa menagih dan membatalkan atas nama '
                'KaataGo — jadi tempatnya Supabase Secrets.\n\n'
                'Mode sandbox atau produksi mengikuti Server Key itu '
                'sendiri: kunci yang diawali SB-Mid-server- berarti '
                'sandbox. Tidak ada saklar terpisah, dan itu disengaja — '
                'kunci sandbox tidak akan pernah menagih uang sungguhan '
                'karena ada yang salah menyetel mode.',
                style: TextStyle(fontSize: 11.5, height: 1.45, color: muted),
              ),
              if (widget.awal.updatedBy != null) ...[
                const SizedBox(height: 8),
                Text('Terakhir diubah ${widget.awal.updatedBy}',
                    style: TextStyle(fontSize: 11, color: muted)),
              ],
            ],
          ),
        ),
      ),
      actions: [
        DialogActions(
          confirmLabel: 'Simpan',
          onConfirm: () =>
              Navigator.pop(context, widget.awal.copyWith(bankAktif: _bank)),
        ),
      ],
    );
  }
}
