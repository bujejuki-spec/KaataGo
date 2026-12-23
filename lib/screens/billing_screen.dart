import '../models/bank_account.dart';
import '../utils/field_rules.dart';
import '../widgets/tombol_menu_cangkang.dart';
import '../utils/akses_menu.dart';
import '../db/bank_account_repository.dart';
import '../db/restaurant_repository.dart';
import '../utils/invoice_pdf.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../db/billing_repository.dart';
import '../models/billing.dart';
import '../utils/tax_calculator.dart';
import '../theme.dart';
import '../utils/photo_picker.dart';
import '../widgets/app_toast.dart';
import '../widgets/dialog_belum_tersedia.dart';
import '../widgets/responsive.dart';
import '../widgets/dialog_actions.dart';
import '../utils/gambar_unggah.dart';
import '../utils/pesan_galat.dart';
import '../db/resto_platform.dart';
import '../db/bukti_tagihan_repository.dart';
import '../db/midtrans_config_repository.dart';
import 'package:url_launcher/url_launcher.dart';

final _rupiah =
    NumberFormat.currency(locale: 'id_ID', symbol: 'Rp ', decimalDigits: 0);
final _tanggal = DateFormat('d MMMM yyyy', 'id_ID');

/// Tagihan KaataGo untuk sebuah resto.
///
/// Judul layarnya "Tagihan KaataGo", tapi KUNCI MENU-nya tetap
/// 'Tagihan Langganan'. Kunci itu tersimpan sebagai baris di tabel
/// `menu_access` untuk tiap merchant dan tiap peran — digantinya
/// berarti setiap setelan UAM yang menunjuk nama lama jadi menunjuk
/// menu yang tidak ada, dan merchant kehilangan akses yang pernah
/// diberikan tanpa satu pun galat yang menjelaskan sebabnya.
///
/// Dasarnya bukan langganan bulanan lagi, melainkan jumlah Biaya
/// Layanan Aplikasi dari pesanan-pesanan yang LUNAS selama satu
/// periode — lihat `supabase/biaya_layanan_aplikasi.sql`.
///
/// Dapat dibuka meski restonya sedang terkunci — inilah satu-satunya
/// jalan keluar dari penguncian, dan mengunci jalan keluarnya sendiri
/// akan meninggalkan resto yang sudah membayar tanpa cara memberi tahu
/// siapa pun.
class BillingScreen extends StatefulWidget {
  final String restoId;

  const BillingScreen({super.key, required this.restoId});

  @override
  State<BillingScreen> createState() => _BillingScreenState();
}

class _BillingScreenState extends State<BillingScreen> {
  final _repo = BillingRepository();

  RestoBilling? _setelan;

  /// Rekening KaataGo untuk merchant yang ditagih lewat transfer.
  ///
  /// Dibaca dari `bank_accounts` yang tertaut ke resto platform. Policy
  /// khusus membukanya untuk semua yang sudah masuk — inilah satu-
  /// satunya rekening yang boleh dilihat di luar restonya sendiri, dan
  /// tanpa itu merchant melihat kolom kosong lalu tidak punya nomor
  /// untuk mentransfer.
  BankAccount? _rekeningKaataGo;
  BillingState? _keadaan;
  String? _namaResto;
  List<BillingInvoice> _tagihan = const [];
  bool _memuat = true;
  String? _galat;

  /// Id tagihan yang VA-nya sedang diterbitkan.
  String? _menerbitkanVa;

  /// Id tagihan yang statusnya sedang ditanyakan ke Midtrans.
  String? _mengecek;

  /// Rincian per tagihan, sekali muat per tagihan.
  ///
  /// Dipisah dari `_tagihan` karena sumbernya lain -- satu RPC per
  /// tagihan -- dan gagalnya tidak boleh menjatuhkan daftar tagihannya.
  final _rincian = <String, RincianTagihan>{};

  /// Tagihan yang sudah diperiksa otomatis sekali di sesi layar ini.
  ///
  /// Pemeriksaannya sekali, bukan tiap kali daftarnya dimuat ulang:
  /// `_muat` dipanggil juga sesudah membayar, sesudah simulasi, dan
  /// tiap tarik-untuk-muat-ulang. Tanpa ini, satu tarikan jadi satu
  /// panggilan ke Midtrans untuk setiap tagihan terbuka.
  final _sudahDicek = <String>{};

  /// Penyedia pembayaran sedang memakai kunci uji.
  ///
  /// Dijawab server, bukan ditebak aplikasi. Menitipkannya ke penanda
  /// saat build berarti mengandalkan seseorang ingat mematikannya
  /// sebelum rilis — yang selalu gagal tepat pada rilis yang paling
  /// sibuk.
  bool _modeUji = false;

  @override
  void initState() {
    super.initState();
    _muat();
  }

  Future<void> _cetak(BillingInvoice t) async {
    try {
      await cetakInvoiceLangganan(
        invoice: t,
        restoName: _namaResto ?? widget.restoId,
        // Dimuat saat dicetak, bukan disimpan dari layarnya.
        //
        // Layar bisa dibuka lama dan rinciannya ikut berubah -- pesanan
        // dibatalkan, atau dilunasi terlambat. Dokumen yang dicetak
        // harus memuat angka saat dicetak, bukan angka saat layarnya
        // dibuka. Kalau selisihnya membuat rinciannya tidak lagi
        // berjumlah sama dengan tagihannya, tabelnya hilang sendiri dan
        // totalnya tetap benar.
        rincian: _rincian[t.id] ?? await _repo.rincianOf(t.id),
        // Harga daftar dan potongannya ditulis terpisah di dokumennya.
        // Netto tanpa rincian membuat bagian keuangan resto mengira
        // harganya berubah diam-diam.
        listPrice: t.amount + t.discountAmount,
        discountLabel: t.discountName,
      );
    } catch (e) {
      if (!mounted) return;
      AppToast.show(context, 'Gagal membuat PDF: ${pesanGalat(e)}',
          isError: true);
    }
  }

  /// Setelan Midtrans, dibaca untuk tahu jalur mana yang dipakai.
  ///
  /// Gagalnya diabaikan dan jatuh ke bawaan `core`: tanpa setelan ini
  /// layar tagihan masih berguna sepenuhnya, dan merchant yang tidak
  /// bisa melihat tagihannya karena satu tabel setelan tidak terbaca
  /// adalah kerugian yang jauh lebih besar daripada tombol yang
  /// labelnya keliru.
  KonfigMidtrans _konfigMidtrans = const KonfigMidtrans();

  Future<void> _muat() async {
    setState(() {
      _memuat = true;
      _galat = null;
    });
    try {
      final setelan = await _repo.settingsOf(widget.restoId);
      try {
        _konfigMidtrans = await MidtransConfigRepository().baca();
      } catch (_) {
        // Bawaannya sudah 'core'.
      }
      final tagihan = await _repo.invoicesOf(widget.restoId);
      final keadaan = await _repo.stateOf(widget.restoId);
      // Namanya untuk dicetak di invoice. Id resto di dokumen resmi
      // tidak berarti apa-apa bagi yang membacanya.
      final resto = await RestaurantRepository().getOnce(widget.restoId);
      // Dipisah dan gagalnya diabaikan: tanpa rekening KaataGo, tagihan
      // tetap terbaca — cuma tombol bayarnya tidak bisa menunjukkan ke
      // mana mentransfer, dan itu jauh lebih baik daripada layar yang
      // gagal terbuka sama sekali.
      BankAccount? rekening;
      if (setelan?.tagihLewatTransfer ?? false) {
        try {
          rekening =
              await BankAccountRepository().utama(await RestoPlatform.id());
        } catch (_) {}
      }
      if (!mounted) return;
      setState(() {
        _setelan = setelan;
        _rekeningKaataGo = rekening;
        _tagihan = tagihan;
        _keadaan = keadaan;
        _namaResto = resto?.name;
        _memuat = false;
      });
      // Sesudah setState, bukan di dalamnya: ia memanggil jaringan, dan
      // yang dipanggilnya memanggil `_muat` lagi kalau ada yang lunas.
      _cekOtomatis();
      _muatRincian(tagihan);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _galat = pesanGalat(e);
        _memuat = false;
      });
    }
  }

  /// Penyedia pembayarannya sudah siap menerbitkan Virtual Account.
  ///
  /// Sengaja getter, bukan `const`: dengan const, analyzer menandai
  /// seluruh sisa fungsinya sebagai kode mati dan satu-satunya cara
  /// meredamnya adalah menghapus kodenya. Yang dihapus harus ditulis
  /// ulang dari nol saat penyedianya siap — padahal ia sudah benar.
  ///
  /// Menyala sejak penyedianya pindah ke Midtrans. Yang membedakan uji
  /// dari sungguhan BUKAN sakelar ini, melainkan Server Key di server:
  /// kunci sandbox menerbitkan nomor VA yang tidak bisa dibayar di bank
  /// mana pun, dan itu diumumkan terang-terangan di kartunya —
  /// lihat [_KartuVa]. Nomor sandbox yang terlihat seperti nomor
  /// sungguhan adalah satu-satunya cara fitur ini bisa merugikan
  /// orang: tidak ada galat, merchant mencoba transfer berkali-kali,
  /// lalu menelepon.
  bool get _vaSiap => true;

  Future<void> _mintaVa(BillingInvoice inv) async {
    // Virtual Account ditahan selama penyedia pembayarannya belum siap.
    //
    // Ditahan SEBELUM pemilihan bank, bukan sesudahnya: menyuruh orang
    // memilih bank lebih dulu lalu memberitahunya tidak bisa adalah dua
    // langkah yang keduanya terbuang.
    //
    // Tombolnya sengaja tidak disembunyikan. Tagihan yang tidak punya
    // satu pun cara bayar terlihat seperti layar yang gagal dimuat, dan
    // yang membacanya menghubungi KaataGo Support untuk menanyakan hal
    // yang bisa dijawab layarnya sendiri.
    if (!_vaSiap) {
      await dialogBelumTersedia(context, nama: 'Virtual Account');
      return;
    }
    if (!mounted) return;

    // Di jalur tautan tidak ada bank yang perlu dipilih: halaman
    // Midtrans yang menawarkan metodenya kepada pembayar. Menanyakan
    // bank lebih dulu lalu mengabaikan jawabannya adalah langkah yang
    // seluruhnya terbuang.
    final bank = _konfigMidtrans.lewatTautan
        ? 'BNI'
        : await showDialog<String>(
      context: context,
      // Dialognya dibuka di navigator yang SAMA dengan yang
      // menutupnya. Lihat catatan di dialog_di_navigator_test.dart.
      useRootNavigator: false,
      builder: (_) => const _DialogPilihBank(),
    );
    if (bank == null || !mounted) return;

    setState(() => _menerbitkanVa = inv.id);
    try {
      final hasil = await _repo.requestVa(inv.id, bank: bank);
      if (!mounted) return;
      setState(() => _modeUji = hasil['test_mode'] == true);
      await _muat();

      // Tautannya langsung dibuka, bukan ditinggalkan di kartu untuk
      // disalin sendiri.
      //
      // Yang menekan "Bayar Sekarang" mau membayar; menerbitkan tautan
      // cuma hal yang harus terjadi dulu, bukan hasil yang ia minta.
      // Berhenti di sini berarti ia menyalin alamat dari layarnya
      // sendiri dan menempelkannya di peramban -- pekerjaan yang
      // seluruhnya milik aplikasi.
      final tautan = hasil['payment_url'] as String?;
      if (tautan != null && tautan.isNotEmpty && mounted) {
        await bukaTautanPembayaran(context, tautan);
      }
    } catch (e) {
      if (!mounted) return;
      final apa = _konfigMidtrans.lewatTautan
          ? 'halaman pembayaran'
          : 'Virtual Account';
      showAppToast(context, 'Gagal membuat $apa: ${pesanGalat(e)}',
          isError: true);
    } finally {
      if (mounted) setState(() => _menerbitkanVa = null);
    }
  }

  Future<void> _bayar(BillingInvoice inv) async {
    final hasil = await showDialog<_Bukti>(
      context: context,
      // Dialognya dibuka di navigator yang SAMA dengan yang
      // menutupnya. Lihat catatan di dialog_di_navigator_test.dart.
      useRootNavigator: false,
      builder: (_) => _DialogBayar(
        invoice: inv,
        rekeningKaataGo:
            (_setelan?.tagihLewatTransfer ?? false) ? _rekeningKaataGo : null,
      ),
    );
    if (hasil == null || !mounted) return;

    try {
      await _repo.submitPayment(
        inv.id,
        proofBase64: hasil.foto == null ? null : GambarUnggah.siapkan(hasil.foto!, sisiMaks: 1600, mutu: 82),
        note: hasil.catatan,
      );
      // Buktinya diingat sesi supaya tidak ditanyakan berulang. Bukti
      // yang BARU saja dikirim membuat ingatan itu basi — tanpa ini,
      // Super Admin di perangkat yang sama masih melihat yang lama.
      BuktiTagihanRepository.lupakan(inv.id);
      if (!mounted) return;
      showAppToast(context, 'Bukti terkirim. Menunggu diverifikasi KaataGo.');
      _muat();
    } catch (e) {
      if (!mounted) return;
      showAppToast(context, 'Gagal mengirim: ${pesanGalat(e)}', isError: true);
    }
  }

  /// Memuat rincian tiap tagihan, satu per satu.
  ///
  /// Gagalnya diabaikan di repo (mengembalikan kosong), dan kosong
  /// berarti rinciannya tidak ditampilkan. Totalnya tetap terbaca.
  Future<void> _muatRincian(List<BillingInvoice> tagihan) async {
    for (final t in tagihan) {
      if (_rincian.containsKey(t.id)) continue;
      final r = await _repo.rincianOf(t.id);
      if (!mounted) return;
      setState(() => _rincian[t.id] = r);
    }
  }

  /// Menanyakan ke Midtrans apakah pembayarannya sudah masuk.
  ///
  /// Yang melunasi jawaban Midtrans, bukan tombol ini. Kalau Midtrans
  /// bilang belum, tidak ada yang berubah.
  Future<void> _cekStatus(BillingInvoice inv, {bool diam = false}) async {
    if (_mengecek != null) return;
    setState(() => _mengecek = inv.id);
    try {
      final hasil = await _repo.checkVaPayment(inv.id);
      if (!mounted) return;
      setState(() => _mengecek = null);

      if (hasil['settled'] == true) {
        await _muat();
        if (!mounted) return;
        if (hasil['already'] != true) {
          showAppToast(context, 'Pembayaran diterima. Tagihan lunas.');
        }
        return;
      }

      // Tautannya sudah tidak ada di Midtrans -- dihapus dari dasbor.
      //
      // Dimuat ulang WALAU pemeriksaannya otomatis dan diam: yang
      // berubah bukan cuma kalimat di layar, tapi tombolnya sendiri.
      // Server sudah mengosongkan payment_url, jadi kartu tautannya
      // hilang dan tombolnya kembali jadi "Bayar Sekarang". Dibiarkan,
      // layar ini terus menawarkan membuka alamat yang sudah mati.
      if (hasil['tautan_hilang'] == true) {
        await _muat();
        if (!mounted || diam) return;
        showAppToast(context, '${hasil['pesan']}');
        return;
      }

      // Diam saat pemeriksaan otomatis.
      //
      // "Midtrans belum menerima pembayarannya" adalah jawaban yang
      // BENAR untuk hampir setiap tagihan yang baru dibuka — orangnya
      // memang belum bayar. Menyemburkannya tiap kali layar dibuka
      // membuat pesan yang sama muncul begitu sering sampai yang
      // sungguh penting ikut terabaikan.
      if (diam) return;
      showAppToast(context, '${hasil['pesan'] ?? 'Belum ada pembayaran.'}');
    } catch (e) {
      if (!mounted) return;
      setState(() => _mengecek = null);
      if (diam) return;
      showAppToast(context, 'Gagal: ${pesanGalat(e)}', isError: true);
    }
  }

  /// Memeriksa sendiri tagihan yang sudah punya VA tapi belum lunas.
  ///
  /// Inilah yang menolong merchant yang webhook-nya hilang: dia membuka
  /// layar tagihan untuk melihat kenapa pembayarannya belum tercatat,
  /// dan justru dengan membukanya ia tercatat. Tanpa ini ia menelepon,
  /// dan yang menerima telepon tidak punya tombol apa pun juga.
  Future<void> _cekOtomatis() async {
    for (final t in _tagihan) {
      if (!t.open || t.vaNumber == null) continue;
      if (!_sudahDicek.add(t.id)) continue;
      await _cekStatus(t, diam: true);
      if (!mounted) return;
    }
  }

  Future<void> _simulasi(BillingInvoice inv) async {
    try {
      final hasil = await _repo.simulateVaPayment(inv.id);
      if (!mounted) return;

      // Berhasil berarti Midtrans sendiri sudah bilang uangnya masuk,
      // bukan cuma halaman simulatornya. Jadi tidak ada lagi petunjuk
      // yang perlu dibaca — tagihannya sudah lunas saat dialog ini
      // muncul.
      if (hasil['settled'] == true) {
        _muat();
        showAppToast(
          context,
          hasil['already'] == true
              ? 'Tagihan ini sudah lunas.'
              : 'Pembayaran uji diterima. Tagihan lunas.',
        );
        return;
      }

      // Belum lunas, dan sebabnya ada dua yang sangat berbeda:
      // simulatornya tidak bisa ditekan dari server (manual: true, ada
      // alamat yang harus dibuka), atau sudah ditekan tapi Midtrans
      // belum mencatatnya. Keduanya tidak boleh berbunyi sama:
      // menyuruh orang membuka simulator yang baru saja berhasil
      // ditekan membuatnya membayar dua kali.
      final manual = hasil['manual'] == true;
      await showDialog<void>(
        context: context,
        useRootNavigator: false,
        builder: (_) => AlertDialog(
          title: Text(manual
              ? 'Bayar di simulator Midtrans'
              : 'Midtrans belum mencatatnya'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('${hasil['pesan'] ?? ''}\n'),
              if (manual) ...[
                // Kode biller ikut, kalau ada.
                //
                // Mandiri Bill Payment tidak punya nomor VA: ia
                // dikenali sepasang angka, kode perusahaan dan bill
                // key. Menampilkan satu saja berarti memberi orang
                // separuh dari yang dia butuhkan untuk membayar, tanpa
                // memberitahu bahwa itu separuh.
                if (hasil['biller_code'] != null)
                  SelectableText(
                    'Kode perusahaan  ${hasil['biller_code']}',
                    style: const TextStyle(
                        fontWeight: FontWeight.bold, fontSize: 16),
                  ),
                SelectableText(
                  '${hasil['bank'] ?? '-'}  ${hasil['account_number'] ?? '-'}',
                  style: const TextStyle(
                      fontWeight: FontWeight.bold, fontSize: 16),
                ),
                const SizedBox(height: 8),
                SelectableText('${hasil['simulator_url'] ?? ''}',
                    style: TextStyle(color: KaataTheme.mutedOf(context))),
              ] else
                SelectableText(
                  'Keadaan di Midtrans: '
                  '${hasil['transaction_status'] ?? 'tidak diketahui'}',
                  style: TextStyle(color: KaataTheme.mutedOf(context)),
                ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Tutup'),
            ),
          ],
        ),
      );
      if (mounted) _muat();
    } catch (e) {
      if (!mounted) return;
      showAppToast(context, 'Gagal: ${pesanGalat(e)}', isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    // Diurutkan di sini supaya yang terlihat tidak bergantung pada
    // urutan yang dikembalikan query -- lihat [urutanTagihanTerbaru].
    final terbuka = _tagihan.where((t) => t.open).toList()
      ..sort(urutanTagihanTerbaru);
    final lunas = _tagihan.where((t) => !t.open).toList()
      ..sort(urutanTagihanTerbaru);

    return berdasarkanAkses(
        context,
        'Tagihan KaataGo',
        Scaffold(
          backgroundColor: KaataTheme.backgroundOf(context),
          appBar: AppBar(
            leading: const TombolMenuCangkang(),
            title: const Text('Tagihan KaataGo'),
          ),
          body: _memuat
              ? const Center(child: CircularProgressIndicator())
              : _galat != null
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text('Gagal memuat: $_galat',
                            textAlign: TextAlign.center,
                            style:
                                TextStyle(color: KaataTheme.mutedOf(context))),
                      ),
                    )
                  : RefreshIndicator(
                      onRefresh: _muat,
                      child: ResponsiveCenter(
                        child: ListView(
                          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
                          children: [
                            _KartuPaket(
                              setelan: _setelan,
                              keadaan: _keadaan,
                              potongan: terbuka.isEmpty
                                  ? 0
                                  : terbuka.first.discountAmount,
                              berikutnya: _keadaan?.nextDueDate,
                              adaTunggakan: terbuka.isNotEmpty,
                              tagihanTerbuka:
                                  terbuka.fold<int>(0, (j, t) => j + t.amount),
                            ),
                            const SizedBox(height: 18),
                            if (terbuka.isNotEmpty) ...[
                              const _Judul('Perlu Dibayar'),
                              for (final t in terbuka)
                                _KartuTagihan(
                                  lewatTautan:
                                      _konfigMidtrans.lewatTautan,
                                  invoice: t,
                                  menerbitkanVa: _menerbitkanVa == t.id,
                                  // Null berarti tombolnya tidak
                                  // dipasang sama sekali, bukan
                                  // dipasang lalu dimatikan: tombol
                                  // mati yang tidak bisa dihidupkan
                                  // apa pun yang dilakukan merchant
                                  // cuma pertanyaan tanpa jawaban.
                                  // Dua syarat, dan keduanya harus
                                  // terpenuhi: IZIN dari KaataGo Admin
                                  // dan nominal minimumnya.
                                  //
                                  // Sebelumnya cuma nominal. Akibatnya
                                  // setelan Cara Penagihan di KaataGo
                                  // Admin praktis tidak berpengaruh —
                                  // merchant yang disetel transfer saja
                                  // tetap melihat tombol minta VA, dan
                                  // VA-nya benar-benar terbit.
                                  onMintaVa: (_setelan?.tagihLewatVa ?? true) &&
                                          t.bolehVa
                                      ? () => _mintaVa(t)
                                      : null,
                                  onBayar: bolehUbahDiSini(context)
                                      ? () => _bayar(t)
                                      : null,
                                  // Dari barisnya sendiri, bukan dari
                                  // ingatan sesi ini: layar yang dimuat
                                  // ulang tidak boleh kehilangan
                                  // peringatannya.
                                  modeUji: _modeUji || t.vaSandbox,
                                  onSimulasi:
                                      (_modeUji || t.vaSandbox) && t.vaHidup
                                          ? () => _simulasi(t)
                                          : null,
                                  rincian:
                                      _rincian[t.id] ?? RincianTagihan.kosong,
                                  onCekStatus: t.vaNumber == null
                                      ? null
                                      : () => _cekStatus(t),
                                  mengecek: _mengecek == t.id,
                                ),
                              const SizedBox(height: 18),
                            ],
                            const _Judul('Riwayat'),
                            if (lunas.isEmpty)
                              Padding(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 20),
                                child: Text('Belum ada tagihan yang selesai.',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                        color: KaataTheme.mutedOf(context))),
                              )
                            else
                              for (final t in lunas)
                                _KartuTagihan(
                                  lewatTautan:
                                      _konfigMidtrans.lewatTautan,
                                  invoice: t,
                                  onCetak: t.status == InvoiceStatus.paid
                                      ? () => _cetak(t)
                                      : null,
                                ),
                          ],
                        ),
                      ),
                    ),
        ));
  }
}

class _Judul extends StatelessWidget {
  final String teks;
  const _Judul(this.teks);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(teks,
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
      );
}

/// Tarifnya sebagai bagian kalimat — "Rp 1.000 per transaksi".
String _tarifKalimat(RestoBilling s) => switch (s.tarifLayanan.mode) {
      ModeBiayaLayanan.tetap =>
        '${_rupiah.format(s.tarifLayanan.tetap)} per transaksi',
      ModeBiayaLayanan.persen =>
        '${formatPercent(s.tarifLayanan.persen)} dari subtotal tiap transaksi',
      ModeBiayaLayanan.mati => 'biaya layanan yang tidak aktif',
    };

class _KartuPaket extends StatelessWidget {
  final RestoBilling? setelan;

  /// Keadaan billing dari server — termasuk biaya yang sudah terkumpul
  /// di periode yang sedang berjalan.
  final BillingState? keadaan;

  /// Potongan pada tagihan yang sedang berjalan, kalau ada.
  final int potongan;

  /// Jatuh tempo tagihan berikutnya, dihitung server.
  final DateTime? berikutnya;

  /// Masih ada yang belum lunas.
  final bool adaTunggakan;

  /// Jumlah seluruh tagihan yang sudah terbit dan belum lunas.
  ///
  /// Dipisah dari akrual dengan sengaja. Keduanya angka yang berbeda
  /// dan bergerak sendiri-sendiri: akrual naik tiap transaksi lalu
  /// kembali nol tiap tanggal terbit, tagihan muncul sekali di tanggal
  /// itu lalu diam sampai dibayar. Digabung jadi satu angka, merchant
  /// yang menunggak melihat tagihannya seolah ikut membengkak tiap
  /// transaksi baru -- padahal yang bertambah adalah periode
  /// berikutnya, yang belum ditagihkan kepadanya.
  final int tagihanTerbuka;

  const _KartuPaket({
    this.setelan,
    this.keadaan,
    this.potongan = 0,
    this.berikutnya,
    this.adaTunggakan = false,
    this.tagihanTerbuka = 0,
  });

  @override
  Widget build(BuildContext context) {
    final s = setelan;
    final gratis = s == null || s.gratis || !s.active;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: gratis
              ? [const Color(0xFF10B981), const Color(0xFF047857)]
              : [KaataTheme.brand, KaataTheme.brandDark],
        ),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.workspace_premium_outlined,
                  color: Colors.white70, size: 18),
              const SizedBox(width: 8),
              Text(gratis ? 'Biaya Aplikasi' : 'Biaya Layanan Aplikasi',
                  style:
                      const TextStyle(color: Colors.white70, fontSize: 12.5)),
            ],
          ),
          const SizedBox(height: 8),
          // Angka besarnya adalah biaya yang SUDAH terkumpul periode
          // ini, bukan harga bulanan — harga bulanan sudah tidak ada.
          //
          // Yang ditampilkan sengaja yang sedang berjalan, bukan tarif
          // per transaksinya. "Rp 1.000 per transaksi" tidak bisa
          // dijawab oleh orang yang bertanya "bulan ini saya kena
          // berapa"; dia harus menghitung sendiri jumlah transaksinya,
          // dan dia tidak punya angkanya. Tarifnya tetap disebut, di
          // baris keterangan di bawah.
          if (gratis)
            const Text(
              'Gratis',
              style: TextStyle(
                  color: Colors.white,
                  fontSize: 26,
                  fontWeight: FontWeight.bold),
            )
          else
            // Dua angka, berdampingan, selalu keduanya -- termasuk saat
            // salah satunya nol.
            //
            // Menyembunyikan yang nol akan membuat kolomnya muncul dan
            // hilang mengikuti tanggal, dan orang yang melihatnya
            // sesekali tidak punya cara tahu apakah angkanya nol atau
            // kolomnya memang sedang tidak ada. Nol yang tertulis
            // adalah jawaban; kolom yang hilang adalah pertanyaan.
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: _Angka(
                    label: 'Berjalan',
                    nilai: _rupiah.format(keadaan?.berjalan ?? 0),
                    keterangan: 'belum ditagihkan',
                  ),
                ),
                Container(
                  width: 1,
                  height: 46,
                  margin: const EdgeInsets.symmetric(horizontal: 14),
                  color: Colors.white24,
                ),
                Expanded(
                  child: _Angka(
                    label: 'Tagihan',
                    nilai: _rupiah.format(tagihanTerbuka),
                    keterangan: tagihanTerbuka > 0
                        ? 'sudah terbit, belum dibayar'
                        : 'tidak ada yang belum dibayar',
                  ),
                ),
              ],
            ),
          const SizedBox(height: 10),
          Text(
            gratis
                ? 'Merchant ini belum dikenai Biaya Layanan Aplikasi.'
                : 'Berjalan terkumpul dari ${_tarifKalimat(s)} sejak '
                    'tanggal ${s.billingDay}. Tiap tanggal '
                    '${s.billingDay} angka itu pindah jadi Tagihan dan '
                    'mulai dihitung dari nol lagi — tempo ${s.termDays} '
                    'hari, tenggang ${s.graceDays} hari sesudahnya. '
                    'Tagihan yang belum dibayar tetap berdiri di sana '
                    'sementara Berjalan terus bergerak.'
                    // Merchant yang menanggung biayanya sendiri harus
                    // melihat itu tertulis. Tagihan untuk biaya yang
                    // tidak pernah dia pungut dari siapa pun adalah
                    // tagihan yang dia bantah — dan tanpa baris ini dia
                    // benar, karena tidak ada satu pun tempat di
                    // aplikasinya yang pernah menyebutkannya.
                    '${switch (s.tarifLayanan.penanggung) {
                    PenanggungBiaya.merchant =>
                      '\nBiaya ini ditanggung merchant: tidak '
                          'ditambahkan ke total pelanggan dan tidak '
                          'tercetak di struk.',
                    // Split perlu dua hal disebut sekaligus: bagian
                    // yang dipungut dari pelanggan, DAN bahwa yang
                    // ditagihkan di sini tetap utuh. Disebut cuma
                    // yang pertama, merchant mengira tagihannya ikut
                    // berkurang sebesar bagiannya.
                    PenanggungBiaya.split => '\nBiaya ini dibagi: '
                        '${formatPercent(s.tarifLayanan.bagianPelangganPersen)} '
                        'dipungut dari pelanggan di kasir, sisanya '
                        'ditanggung merchant. Yang ditagihkan di '
                        'sini tetap tarif penuhnya.',
                    PenanggungBiaya.pelanggan =>
                      '\nBiaya ini dipungut dari pelanggan tiap '
                          'pesanan, lalu ditagihkan kembali di sini.',
                  }}'
                    '${potongan > 0 ? '\nSudah termasuk potongan '
                        '${_rupiah.format(potongan)} pada tagihan berjalan.' : ''}',
            style: const TextStyle(color: Colors.white70, fontSize: 12),
          ),
          // Tanggal 31 tidak ada di setiap bulan, jadi menyebut
          // "tiap tanggal 31" saja membuat orang menunggu tanggal yang
          // tidak akan datang. Yang ditampilkan tanggal sungguhannya.
          if (!gratis && berikutnya != null) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.14),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  const Icon(Icons.event_outlined,
                      size: 15, color: Colors.white70),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      adaTunggakan
                          ? 'Setelah tagihan berjalan lunas, berikutnya '
                              '${_tanggal.format(berikutnya!)}.'
                          : 'Tagihan berikutnya '
                              '${_tanggal.format(berikutnya!)}.',
                      style:
                          const TextStyle(color: Colors.white, fontSize: 11.5),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Satu angka besar berikut namanya dan keterangannya.
class _Angka extends StatelessWidget {
  final String label;
  final String nilai;
  final String keterangan;

  const _Angka({
    required this.label,
    required this.nilai,
    required this.keterangan,
  });

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label,
              style: const TextStyle(color: Colors.white70, fontSize: 11.5)),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              nilai,
              maxLines: 1,
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: 23,
                  fontWeight: FontWeight.bold),
            ),
          ),
          const SizedBox(height: 2),
          Text(keterangan,
              style: const TextStyle(color: Colors.white60, fontSize: 10.5)),
        ],
      );
}

class _KartuTagihan extends StatelessWidget {
  final BillingInvoice invoice;
  final VoidCallback? onBayar;
  final VoidCallback? onMintaVa;

  /// Rincian periode itu: berapa transaksi, dibebani berapa.
  ///
  /// Kosong berarti tidak ditampilkan — entah belum selesai dimuat,
  /// atau tagihannya warisan model langganan bulanan yang rinciannya
  /// tidak berjumlah sama dengannya.
  final RincianTagihan rincian;

  final VoidCallback? onSimulasi;

  /// Menanyakan ke Midtrans apakah pembayarannya sudah masuk.
  ///
  /// Null kalau tagihannya belum punya VA: tidak ada yang bisa
  /// ditanyakan, dan tombol yang pasti menjawab "belum ada Virtual
  /// Account" lebih buruk daripada tombol yang tidak ada.
  final VoidCallback? onCekStatus;

  final bool mengecek;

  /// Nomor VA-nya dari sandbox, bukan dari bank sungguhan.
  final bool modeUji;

  /// Akunnya menerbitkan tautan pembayaran, bukan nomor VA.
  ///
  /// Hanya mengubah kata-kata di tombol. Yang menentukan jalurnya tetap
  /// server: aplikasi tidak boleh jadi satu-satunya yang tahu, karena
  /// yang memanggil fungsinya belum tentu aplikasi.
  final bool lewatTautan;
  final VoidCallback? onCetak;
  final bool menerbitkanVa;

  const _KartuTagihan({
    required this.invoice,
    this.lewatTautan = false,
    this.onBayar,
    this.onMintaVa,
    this.rincian = RincianTagihan.kosong,
    this.onSimulasi,
    this.onCekStatus,
    this.mengecek = false,
    this.modeUji = false,
    this.onCetak,
    this.menerbitkanVa = false,
  });

  @override
  Widget build(BuildContext context) {
    final (warna, ikon) = switch (invoice.status) {
      InvoiceStatus.paid => (Colors.green, Icons.check_circle_outline),
      InvoiceStatus.waived => (Colors.blueGrey, Icons.card_giftcard_outlined),
      InvoiceStatus.review => (Colors.orange, Icons.hourglass_top_outlined),
      InvoiceStatus.unpaid => (Colors.red, Icons.error_outline),
      // Jadwal tagihnya berubah sebelum jatuh tempo.
      InvoiceStatus.cancelled => (Colors.grey, Icons.block_outlined),
    };
    final sisa = invoice.dueDate.difference(DateTime.now()).inDays;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: KaataTheme.surfaceOf(context),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: KaataTheme.borderOf(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(ikon, size: 17, color: warna),
              const SizedBox(width: 7),
              Text(kInvoiceStatusLabels[invoice.status]!,
                  style: TextStyle(
                      fontSize: 12, fontWeight: FontWeight.bold, color: warna)),
              const Spacer(),
              Text(invoice.id,
                  style: TextStyle(
                      fontSize: 11, color: KaataTheme.mutedOf(context))),
            ],
          ),
          const SizedBox(height: 8),
          // Rincian ditampilkan hanya kalau memang ada potongannya.
          // Nominal akhir tanpa penjelasan terbaca sebagai salah hitung,
          // dan yang menjelaskannya nanti adalah orang yang menerima
          // telepon.
          if (invoice.discountAmount > 0) ...[
            _Rincian(
              label: 'Harga langganan',
              nilai: invoice.grossAmount ?? invoice.amount,
            ),
            _Rincian(
              label: invoice.discountName ?? 'Diskon',
              nilai: -invoice.discountAmount,
              warna: Colors.green,
            ),
            const Divider(height: 14),
          ],
          Text(_rupiah.format(invoice.amount),
              style:
                  const TextStyle(fontSize: 19, fontWeight: FontWeight.bold)),
          const SizedBox(height: 3),
          Text(
            'Periode ${_tanggal.format(invoice.periodStart)} – '
            '${_tanggal.format(invoice.periodEnd)}',
            style:
                TextStyle(fontSize: 11.5, color: KaataTheme.mutedOf(context)),
          ),
          if (rincian.cocokDengan(invoice.grossAmount ?? invoice.amount))
            _RincianBiaya(rincian: rincian),
          Text(
            'Jatuh tempo ${_tanggal.format(invoice.dueDate)}'
            '${invoice.open && sisa < 0 ? ' — lewat ${-sisa} hari' : ''}',
            style: TextStyle(
              fontSize: 11.5,
              color: invoice.open && sisa < 0
                  ? Colors.red
                  : KaataTheme.mutedOf(context),
              fontWeight: invoice.open && sisa < 0
                  ? FontWeight.bold
                  : FontWeight.normal,
            ),
          ),
          if (invoice.rejectReason != null &&
              invoice.rejectReason!.isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(9),
              decoration: BoxDecoration(
                color: Colors.red.withOpacity(0.08),
                borderRadius: BorderRadius.circular(9),
              ),
              child: Text('Bukti ditolak: ${invoice.rejectReason}',
                  style: const TextStyle(fontSize: 11.5, color: Colors.red)),
            ),
          ],
          if (invoice.status == InvoiceStatus.review) ...[
            const SizedBox(height: 8),
            Text(
              'Bukti sudah diterima dan sedang diperiksa. Merchant tetap bisa '
              'dipakai selama pemeriksaan.',
              style:
                  TextStyle(fontSize: 11.5, color: KaataTheme.mutedOf(context)),
            ),
          ],
          if (invoice.tautanHidup) ...[
            const SizedBox(height: 12),
            _KartuTautan(invoice: invoice),
          ],
          if (invoice.vaHidup) ...[
            const SizedBox(height: 12),
            _KartuVa(invoice: invoice, modeUji: modeUji),
          ],
          if (onCetak != null) ...[
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: onCetak,
                icon: const Icon(Icons.picture_as_pdf_outlined, size: 17),
                label: const Text('Unduh Invoice PDF'),
              ),
            ),
          ],
          // Di ATAS tombol simulasi, dan itu urutan yang disengaja:
          // tombol ini yang dipakai merchant sungguhan, tombol simulasi
          // cuma ada di mode uji.
          if (onCekStatus != null) ...[
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: mengecek ? null : onCekStatus,
                icon: mengecek
                    ? const SizedBox(
                        width: 15,
                        height: 15,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.sync, size: 17),
                label: Text(mengecek
                    ? 'Memeriksa\u2026'
                    : 'Sudah bayar? Periksa sekarang'),
              ),
            ),
          ],
          if (onSimulasi != null) ...[
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: onSimulasi,
                icon: const Icon(Icons.science_outlined, size: 17),
                label: const Text('Simulasikan Pembayaran'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.orange,
                  side: const BorderSide(color: Colors.orange),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                'Mode uji — tombol ini menekan sendiri simulator Midtrans, '
                'lalu menanyakan hasilnya ke Midtrans. Hilang sendiri saat '
                'kunci produksi dipasang.',
                style:
                    TextStyle(fontSize: 11, color: KaataTheme.mutedOf(context)),
              ),
            ),
          ],
          // Kenapa VA tidak ditawarkan, ditulis di tempat tombolnya
          // seharusnya berdiri.
          //
          // Tanpa kalimat ini yang terlihat cuma tombol yang hilang,
          // dan merchant yang kemarin memakainya akan mengira
          // aplikasinya rusak. Jalur transfernya disebut sekalian:
          // yang kehilangan satu jalan perlu tahu jalan mana yang
          // masih ada.
          if (onMintaVa == null && !invoice.bolehVa && !invoice.vaHidup) ...[
            const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.info_outline,
                    size: 15, color: KaataTheme.mutedOf(context)),
                const SizedBox(width: 7),
                Expanded(
                  child: Text(
                    'Virtual Account mulai dari '
                    '${_rupiah.format(BillingInvoice.minimalVa)}. '
                    'Tagihan sekecil ini dibayar lewat transfer manual.',
                    style: TextStyle(
                        fontSize: 11.5, color: KaataTheme.mutedOf(context)),
                  ),
                ),
              ],
            ),
          ],
          if (onMintaVa != null) ...[
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              // Tautan yang hidup: tombol ini MEMBUKA halamannya, bukan
              // menerbitkan ulang.
              //
              // Yang menekannya mau membayar. Menerbitkan ulang adalah
              // hal yang sesekali perlu -- tautan terhapus, atau
              // kedaluwarsa -- dan ia turun jadi tombol kecil di
              // bawahnya. Terbalik, tiap orang yang mau membayar harus
              // membuat tautan baru dulu lalu menyalin alamatnya
              // sendiri.
              child: FilledButton.icon(
                onPressed: menerbitkanVa || !bolehUbahDiSini(context)
                    ? null
                    : (lewatTautan && invoice.tautanHidup
                        ? () => bukaTautanPembayaran(
                            context, invoice.paymentUrl!)
                        : onMintaVa),
                icon: menerbitkanVa
                    ? const SizedBox(
                        width: 15,
                        height: 15,
                        child: CircularProgressIndicator(strokeWidth: 2))
                    : Icon(
                        lewatTautan
                            ? (invoice.tautanHidup
                                ? Icons.open_in_new
                                : Icons.payments_outlined)
                            : Icons.account_balance_outlined,
                        size: 18),
                // Yang menekan tombol ini pemilik merchant yang mau
                // membayar tagihannya sendiri. Tautan pembayaran cuma
                // CARA-nya, bukan tujuannya -- "Buat Tautan Pembayaran"
                // menyuruhnya memikirkan mekanisme yang bukan
                // urusannya. Jalur VA tetap menyebut banknya, karena di
                // sana nomor rekeninglah yang harus disalin, dan itu
                // memang hal yang berbeda.
                //
                // Kalau tautannya masih hidup, kartu di atas sudah
                // punya "Buka Halaman"; tombol ini turun pangkat jadi
                // penerbit ulang, dan di situ "Buat Ulang Tautan" justru
                // jujur -- yang ditekan memang mengganti tautannya.
                label: Text(lewatTautan
                    ? (invoice.tautanHidup
                        ? 'Buka Halaman Pembayaran'
                        : 'Bayar Sekarang')
                    : (invoice.vaHidup ? 'Ganti Bank' : 'Buat Virtual Account')),
              ),
            ),
            // Penerbitan ulang: dipakai saat tautannya terhapus dari
            // dasbor Midtrans atau macet. Kecil dan di bawah, karena
            // bukan ini yang dicari orang yang membuka layar tagihan.
            if (lewatTautan && invoice.tautanHidup) ...[
              const SizedBox(height: 2),
              SizedBox(
                width: double.infinity,
                child: TextButton.icon(
                  onPressed:
                      menerbitkanVa || !bolehUbahDiSini(context) ? null : onMintaVa,
                  icon: const Icon(Icons.refresh, size: 16),
                  label: const Text('Tautannya bermasalah? Buat ulang'),
                ),
              ),
            ],
          ],
          if (onBayar != null) ...[
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              // Jalur cadangan. Transfer manual masih terjadi — resto
              // yang terlanjur mengirim ke rekening lain, atau VA yang
              // ditolak banknya — dan menutup jalur ini berarti uang
              // yang sudah masuk tidak punya cara diakui.
              child: TextButton.icon(
                onPressed: onBayar,
                icon: const Icon(Icons.upload_file_outlined, size: 17),
                label: Text(invoice.status == InvoiceStatus.review
                    ? 'Ganti Bukti Transfer Manual'
                    : 'Sudah transfer manual? Kirim bukti'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Nomor Virtual Account, bagian yang paling sering disalin di seluruh
/// layar ini.
///
/// Nomornya dibuat besar dan bertombol salin karena itulah satu-satunya
/// hal yang harus berpindah tanpa salah satu digit pun — dan angka
/// panjang yang harus dibaca bolak-balik dari layar ke aplikasi bank
/// adalah tempat kesalahan ketik paling sering terjadi.
/// Rincian tagihan di kartunya: berapa transaksi, dibebani berapa.
///
/// Tagihan per transaksi yang cuma menampilkan satu angka total adalah
/// tagihan yang tidak bisa dibantah. Merchant tidak punya cara memeriksa
/// apakah Rp 120.000 itu 120 transaksi kali Rp 1.000 atau 80 transaksi
/// kali Rp 1.500 — dan yang menerima teleponnya juga tidak.
class _RincianBiaya extends StatelessWidget {
  final RincianTagihan rincian;

  const _RincianBiaya({required this.rincian});

  @override
  Widget build(BuildContext context) {
    final muted = KaataTheme.mutedOf(context);

    // Satu baris untuk kasus yang biasa, daftar untuk yang tidak.
    //
    // Tarifnya seragam sepanjang periode pada hampir semua tagihan, dan
    // di situ "Rp 1.000 × 120" terbaca sekali lihat. Yang tidak seragam
    // — tarif persen, atau tarif tetap yang berubah di tengah periode —
    // TIDAK diringkas jadi rata-rata: angka rata-rata di kolom "Biaya"
    // tidak pernah dibebankan kepada satu transaksi pun, dan merchant
    // yang mengalikannya dengan jumlah transaksi akan mendapat angka
    // yang bukan totalnya.
    if (rincian.seragam) {
      return Padding(
        padding: const EdgeInsets.only(top: 3),
        child: Text(
          'Biaya Layanan Aplikasi '
          '${_rupiah.format(rincian.biayaSeragam)} × '
          '${rincian.transaksi} transaksi',
          style: TextStyle(fontSize: 11.5, color: muted),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(top: 5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Biaya Layanan Aplikasi — ${rincian.transaksi} transaksi',
            style: TextStyle(fontSize: 11.5, color: muted),
          ),
          for (final b in rincian.baris)
            Padding(
              padding: const EdgeInsets.only(top: 1, left: 10),
              child: Text(
                '${_rupiah.format(b.biaya)} × ${b.jumlah} = '
                '${_rupiah.format(b.subtotal)}',
                style: TextStyle(fontSize: 11, color: muted),
              ),
            ),
        ],
      ),
    );
  }
}

class _KartuVa extends StatelessWidget {
  final BillingInvoice invoice;

  /// Nomor ini dari sandbox Midtrans, bukan dari bank sungguhan.
  final bool modeUji;

  const _KartuVa({required this.invoice, this.modeUji = false});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: KaataTheme.brandOf(context).withOpacity(0.07),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: KaataTheme.brandOf(context).withOpacity(0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.account_balance_outlined,
                  size: 16, color: KaataTheme.brandOf(context)),
              const SizedBox(width: 7),
              Text('Virtual Account ${invoice.vaBank}',
                  style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: KaataTheme.brandOf(context))),
            ],
          ),
          // Peringatan ditaruh DI ATAS nomornya, bukan di bawah.
          //
          // Nomor VA sandbox bentuknya sama persis dengan yang
          // sungguhan — bisa disalin, bisa diketik di aplikasi bank,
          // dan ditolak tanpa penjelasan apa pun. Yang membacanya
          // setelah terlanjur menyalin nomornya sudah terlambat.
          if (modeUji) ...[
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
              decoration: BoxDecoration(
                color: Colors.orange.withOpacity(0.15),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.orange),
              ),
              child: const Row(
                children: [
                  Icon(Icons.science_outlined, size: 15, color: Colors.orange),
                  SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'MODE UJI — nomor ini dari sandbox dan TIDAK bisa '
                      'dibayar lewat bank. Pakai tombol simulasi di bawah.',
                      style: TextStyle(
                          fontSize: 11,
                          height: 1.3,
                          fontWeight: FontWeight.w600,
                          color: Colors.orange),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: SelectableText(
                  invoice.vaNumber!,
                  style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 1.2),
                ),
              ),
              IconButton(
                tooltip: 'Salin nomor',
                icon: const Icon(Icons.copy, size: 18),
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: invoice.vaNumber!));
                  showAppToast(context, 'Nomor VA disalin.');
                },
              ),
            ],
          ),
          Text(
            'Transfer tepat ${_rupiah.format(invoice.amount)}. Nominal yang '
            'kurang tidak melunasi tagihan.',
            style:
                TextStyle(fontSize: 11.5, color: KaataTheme.mutedOf(context)),
          ),
          if (invoice.vaExpiresAt != null) ...[
            const SizedBox(height: 3),
            Text('Berlaku sampai ${_tanggal.format(invoice.vaExpiresAt!)}',
                style: TextStyle(
                    fontSize: 11.5, color: KaataTheme.mutedOf(context))),
          ],
          const SizedBox(height: 6),
          Text(
            'Begitu transfernya masuk, tagihan lunas sendiri — tidak perlu '
            'mengirim bukti apa pun.',
            style: TextStyle(
                fontSize: 11.5,
                color: KaataTheme.brandOf(context),
                fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}

/// Tautan pembayaran Midtrans untuk satu tagihan.
///
/// Dipakai pada akun yang Core API-nya belum dibuka, yang menolak
/// setiap kanal VA. Bedanya dengan [_KartuVa] bukan cuma tampilan:
/// tidak ada nomor yang diketik ulang di aplikasi bank, dan metodenya
/// dipilih pembayar di halaman Midtrans, bukan di sini.
///
/// Tautannya tetap bisa disalin, bukan hanya dibuka. Merchant yang
/// membayar dari perangkat lain -- atau yang menyerahkannya ke bagian
/// keuangan -- tidak bisa menekan tombol di ponsel orang lain.
/// Membuka halaman pembayaran di peramban.
///
/// Gagalnya dikatakan, tidak ditelan: peramban yang tidak mau terbuka
/// meninggalkan orang menatap tombol yang sudah ditekannya dan tidak
/// melakukan apa-apa, dan dugaan pertamanya pasti "aplikasinya rusak".
Future<void> bukaTautanPembayaran(BuildContext context, String tautan) async {
  try {
    final jadi = await launchUrl(
      Uri.parse(tautan),
      mode: LaunchMode.externalApplication,
    );
    if (!jadi && context.mounted) {
      showAppToast(
          context,
          'Peramban tidak bisa dibuka. Salin tautannya, lalu tempel di '
          'peramban.',
          isError: true);
    }
  } catch (_) {
    if (context.mounted) {
      showAppToast(
          context,
          'Peramban tidak bisa dibuka. Salin tautannya, lalu tempel di '
          'peramban.',
          isError: true);
    }
  }
}

class _KartuTautan extends StatelessWidget {
  final BillingInvoice invoice;

  const _KartuTautan({required this.invoice});

  @override
  Widget build(BuildContext context) {
    final tautan = invoice.paymentUrl ?? '';
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: KaataTheme.softFillOf(context),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: KaataTheme.borderOf(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.link_outlined, size: 17),
              SizedBox(width: 6),
              Text('Halaman Pembayaran',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
            ],
          ),
          const SizedBox(height: 6),
          // Alamatnya TIDAK ditampilkan mentah-mentah.
          //
          // Alamat Payment Link panjang dan acak
          // (…/payment-links/17b4b151-468e-…-RO4kadP9); dipajang utuh
          // ia memenuhi kartu, tidak terbaca siapa pun, dan membuat
          // layarnya terasa seperti menyuruh orang menyalin sendiri --
          // padahal tombol di bawah kartu ini sudah membuka halamannya
          // sekali tekan. Yang tersisa di sini cuma "Salin tautan",
          // untuk saat alamatnya memang perlu DIKIRIM ke orang lain.
          Text(
            'Metode pembayarannya dipilih di halaman itu — transfer bank, '
            'GoPay, atau QRIS.',
            style: TextStyle(fontSize: 11.5, color: KaataTheme.mutedOf(context)),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              if (invoice.vaExpiresAt != null)
                Expanded(
                  child: Text(
                    'Berlaku sampai '
                    '${DateFormat('d MMM yyyy, HH:mm', 'id').format(invoice.vaExpiresAt!)}',
                    style: TextStyle(
                        fontSize: 11, color: KaataTheme.mutedOf(context)),
                  ),
                )
              else
                const Spacer(),
              TextButton.icon(
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  visualDensity: VisualDensity.compact,
                ),
                onPressed: tautan.isEmpty
                    ? null
                    : () {
                        Clipboard.setData(ClipboardData(text: tautan));
                        showAppToast(context, 'Tautan disalin');
                      },
                icon: const Icon(Icons.copy, size: 15),
                label: const Text('Salin tautan',
                    style: TextStyle(fontSize: 12)),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _DialogPilihBank extends StatelessWidget {
  const _DialogPilihBank();

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: const Text('Pilih Bank', style: TextStyle(fontSize: 17)),
      content: SizedBox(
        width: 320,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Nomor Virtual Account dibuat khusus untuk tagihan ini.',
              style:
                  TextStyle(fontSize: 12, color: KaataTheme.mutedOf(context)),
            ),
            const SizedBox(height: 10),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final b in kBankVA)
                    ListTile(
                      dense: true,
                      title: Text(b),
                      trailing: const Icon(Icons.chevron_right, size: 18),
                      onTap: () => Navigator.pop(context, b),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Batal'),
        ),
      ],
    );
  }
}

/// Satu baris rincian tagihan.
class _Rincian extends StatelessWidget {
  final String label;
  final int nilai;
  final Color? warna;

  const _Rincian({required this.label, required this.nilai, this.warna});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 3),
        child: Row(
          children: [
            Expanded(
              child: Text(label,
                  style: TextStyle(
                      fontSize: 12, color: KaataTheme.mutedOf(context)),
                  overflow: TextOverflow.ellipsis),
            ),
            Text(
              '${nilai < 0 ? '−' : ''}${_rupiah.format(nilai.abs())}',
              style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: warna ?? KaataTheme.mutedOf(context)),
            ),
          ],
        ),
      );
}

class _Bukti {
  final Uint8List? foto;
  final String? catatan;
  const _Bukti(this.foto, this.catatan);
}

/// Rekening KaataGo, untuk merchant yang ditagih lewat transfer.
///
/// Nomornya bisa disalin satu ketukan. Nomor rekening yang harus
/// diketik ulang dari layar ke aplikasi bank adalah tempat paling
/// sering lahirnya transfer ke rekening yang salah — dan yang
/// menanggungnya merchant yang uangnya sudah keluar.
class _KartuRekeningKaataGo extends StatelessWidget {
  final BankAccount rekening;
  final int nominal;

  const _KartuRekeningKaataGo({
    required this.rekening,
    required this.nominal,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: KaataTheme.softFillOf(context),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: KaataTheme.borderOf(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Transfer ke Rekening KaataGo',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
          const SizedBox(height: 8),
          _salin(context, 'Bank', rekening.bankName, salin: false),
          _salin(context, 'Nomor Rekening', rekening.accountNumber),
          _salin(context, 'Atas Nama', rekening.accountHolder, salin: false),
          _salin(context, 'Nominal', _rupiah.format(nominal),
              nilaiSalin: '$nominal'),
          const SizedBox(height: 4),
          Text(
            'Transfer tepat sejumlah di atas supaya mudah dicocokkan.',
            style: TextStyle(fontSize: 11, color: KaataTheme.mutedOf(context)),
          ),
        ],
      ),
    );
  }

  Widget _salin(BuildContext context, String label, String nilai,
      {bool salin = true, String? nilaiSalin}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          SizedBox(
            width: 110,
            child: Text(label,
                style: TextStyle(
                    fontSize: 12, color: KaataTheme.mutedOf(context))),
          ),
          Expanded(
            child: Text(nilai,
                style: const TextStyle(
                    fontSize: 13.5, fontWeight: FontWeight.bold)),
          ),
          if (salin)
            IconButton(
              visualDensity: VisualDensity.compact,
              tooltip: 'Salin',
              icon: const Icon(Icons.copy, size: 16),
              onPressed: () {
                Clipboard.setData(ClipboardData(text: nilaiSalin ?? nilai));
                showAppToast(context, '$label disalin.');
              },
            ),
        ],
      ),
    );
  }
}

class _DialogBayar extends StatefulWidget {
  final BillingInvoice invoice;

  /// Rekening KaataGo, kalau merchant ini ditagih lewat transfer.
  ///
  /// Null saat ditagih lewat VA — nomornya sudah tertera di kartu
  /// tagihannya sendiri, dan menampilkan dua nomor sekaligus adalah cara
  /// tercepat membuat orang mentransfer ke yang salah.
  final BankAccount? rekeningKaataGo;

  const _DialogBayar({required this.invoice, this.rekeningKaataGo});

  @override
  State<_DialogBayar> createState() => _DialogBayarState();
}

class _DialogBayarState extends State<_DialogBayar> {
  final _catatan = TextEditingController();
  Uint8List? _foto;

  @override
  void dispose() {
    _catatan.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: const Text('Kirim Bukti Bayar', style: TextStyle(fontSize: 17)),
      content: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '${widget.invoice.id} · ${_rupiah.format(widget.invoice.amount)}',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 10),
            if (widget.rekeningKaataGo != null) ...[
              const SizedBox(height: 10),
              _KartuRekeningKaataGo(
                rekening: widget.rekeningKaataGo!,
                nominal: widget.invoice.amount,
              ),
            ],
            const SizedBox(height: 10),
            Text(
              'Lampirkan bukti transfer. KaataGo memeriksanya lebih dulu '
              'sebelum tagihan dinyatakan lunas.',
              style:
                  TextStyle(fontSize: 12, color: KaataTheme.mutedOf(context)),
            ),
            const SizedBox(height: 14),
            OutlinedButton.icon(
              onPressed: () async {
                final f = await pickProofPhoto(context);
                if (f != null) setState(() => _foto = f);
              },
              icon: const Icon(Icons.attach_file, size: 18),
              label: Text(_foto == null ? 'Pilih Bukti' : 'Ganti Bukti'),
            ),
            if (_foto != null) ...[
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: Image.memory(_foto!, height: 150, fit: BoxFit.cover),
              ),
            ],
            const SizedBox(height: 12),
            TextField(
              inputFormatters: batasPanjang(kNoteMaxLength),
              controller: _catatan,
              decoration: const InputDecoration(
                labelText: 'Catatan (opsional)',
                hintText: 'Contoh: transfer dari BCA a.n. …',
              ),
            ),
          ],
        ),
      ),
      actionsAlignment: MainAxisAlignment.center,
      actions: [
        // Bukti yang tidak dilampirkan membuat pemeriksanya harus
        // menebak — dan yang menanggung tebakan itu adalah resto yang
        // menunggu kuncinya dibuka.
        DialogActions(
          confirmLabel: 'Kirim',
          onConfirm: _foto == null
              ? null
              : () =>
                  Navigator.pop(context, _Bukti(_foto, _catatan.text.trim())),
        ),
      ],
    );
  }
}
