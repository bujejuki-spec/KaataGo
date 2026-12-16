import 'package:flutter/material.dart';
import '../widgets/tombol_menu_cangkang.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../db/cashier_shift_repository.dart';
import '../utils/akses_menu.dart';
import '../models/cash_variance.dart';
import '../models/cashier_shift.dart';
import '../providers/auth_provider.dart';
import '../theme.dart';
import '../utils/pesan_galat.dart';
import '../utils/shift_berjalan.dart';
import '../utils/id_time.dart';
import '../utils/rupiah_input.dart';
import '../widgets/app_toast.dart';
import '../widgets/dialog_actions.dart';
import '../widgets/responsive.dart';

/// Tutup Shift Kasir — satu momen yang berbunyi "uang di laci dihitung
/// sekarang, dan segini isinya".
///
/// Saldo Cash di layar Saldo & Pengeluaran sudah lama benar secara
/// pembukuan, tapi tidak seorang pun pernah membandingkannya dengan uang
/// yang benar-benar ada. Selisih baru ketahuan saat rekonsiliasi
/// bulanan, dan pada saat itu tidak ada lagi yang ingat hari mana,
/// apalagi siapa yang memegang lacinya.
class CashierShiftScreen extends StatefulWidget {
  const CashierShiftScreen({super.key});

  @override
  State<CashierShiftScreen> createState() => _CashierShiftScreenState();
}

class _CashierShiftScreenState extends State<CashierShiftScreen> {
  final _repo = CashierShiftRepository();

  CashierShift? _terbuka;

  /// Laci sedang dipegang, tapi bukan oleh orang yang sedang membuka
  /// layar ini — dan ia tidak berhak tahu oleh siapa.
  bool _dipegangOrangLain = false;

  /// Shift yang sedang berjalan dibuka oleh orang yang sedang masuk.
  ///
  /// Owner dan Admin bisa MELIHAT shift siapa pun — barisnya memang
  /// terbuka untuk mereka. Yang tidak boleh adalah menutupnya:
  /// menutup shift berarti menghitung uang laci dan menandatangani
  /// selisihnya, dan selisih itu tercatat atas nama kasirnya lalu jadi
  /// tagihan atas namanya. Yang menandatangani harus orang yang hadir
  /// saat uangnya dihitung.
  bool _shiftMilikSaya = false;

  /// Tanggal riwayat yang sedang dilihat. Bawaannya hari ini.
  DateTime _tanggalRiwayat = DateTime.now();
  List<CashierShift> _riwayat = const [];
  List<CashVariance> _selisih = const [];
  bool _memuat = true;
  bool _sibuk = false;

  static final _rp =
      NumberFormat.currency(locale: 'id_ID', symbol: 'Rp ', decimalDigits: 0);
  static final _waktu = DateFormat('d MMM yyyy, HH:mm', 'id_ID');
  static final _tanggalPendek = DateFormat('d MMM yyyy', 'id_ID');

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _muat());
  }

  String? get _restoId => context.read<AuthProvider>().restoId;

  Future<void> _muat() async {
    final restoId = _restoId;
    if (restoId == null) {
      setState(() => _memuat = false);
      return;
    }
    // Dibaca sebelum menunggu jaringan: sesudah await, context-nya
    // mungkin sudah tidak menempel ke pohon yang sama.
    final emailSaya = context.read<AuthProvider>().user?.email;
    try {
      final hasil = await Future.wait([
        _repo.terbuka(restoId),
        _repo.riwayat(restoId, tanggal: _tanggalRiwayat),
        _repo.selisih(restoId),
      ]);
      final ringkas = await _repo.ringkasTerbuka(restoId);
      // Penanda mengambangnya ikut disegarkan dari sini: layar ini
      // satu-satunya tempat shift dibuka dan ditutup, jadi keadaannya
      // paling mutakhir justru sesudah salah satu dari keduanya.
      final terbuka = hasil[0] as CashierShift?;
      if (terbuka != null &&
          ringkas.milikSaya &&
          emailSaya != null &&
          terbuka.employeeEmail.toLowerCase() == emailSaya.toLowerCase()) {
        ShiftBerjalan.instance.segarkan(restoId, emailSaya);
      } else if (!ringkas.milikSaya) {
        ShiftBerjalan.instance.tandaiTutup();
      }

      if (!mounted) return;
      setState(() {
        _terbuka = terbuka;
        _dipegangOrangLain = ringkas.ada && !ringkas.milikSaya;
        _shiftMilikSaya = ringkas.milikSaya;
        _riwayat = hasil[1] as List<CashierShift>;
        _selisih = hasil[2] as List<CashVariance>;
        _memuat = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _memuat = false);
      showAppToast(context, 'Gagal memuat shift: ${pesanGalat(e)}',
          isError: true);
    }
  }

  /// Selisih shift ini sudah dilunasi kasirnya.
  ///
  /// Shift tanpa barisnya sama sekali — yang uangnya memang pas — tidak
  /// dianggap selesai: tidak ada apa pun yang perlu diselesaikan di
  /// sana. Yang lebih punya barisnya sendiri sekarang, sama seperti
  /// yang kurang.
  CashVariance? _tagihanShift(String shiftId) {
    for (final v in _selisih) {
      if (v.shiftId == shiftId) return v;
    }
    return null;
  }

  /// Tagihan kurang yang masih terbuka, terbaru lebih dulu.
  List<CashVariance> get _belumLunas => [
        for (final v in _selisih)
          if (!v.lunas && !v.lebih) v
      ];

  /// Selisih lebih yang belum ditelusuri.
  ///
  /// Dipisah dari yang kurang karena keduanya menuntut hal yang berbeda.
  /// Yang kurang menunggu uang dari kasirnya; yang lebih menunggu
  /// seseorang mencari tahu uang siapa itu. Menaruh keduanya dalam satu
  /// daftar berjudul "Selisih Belum Dibayar" membuat separuhnya salah
  /// dibaca, dan tombol Bayar Selisih di sana pasti ditolak server.
  List<CashVariance> get _lebihBelumSelesai => [
        for (final v in _selisih)
          if (!v.lunas && v.lebih) v
      ];

  /// Kasir hanya melihat. Kalau ia boleh menutup tagihan atas namanya
  /// sendiri, angka yang menilai seseorang bisa dihapus oleh orang itu
  /// juga — dan seluruh gunanya hilang.
  ///
  /// Ditegakkan server juga; ini cuma supaya tombol yang pasti ditolak
  /// tidak dipajang di depan orang yang tidak berhak menekannya.
  bool get _bolehBayar {
    final auth = context.read<AuthProvider>();
    return auth.isOwner || auth.isFinance || auth.isAdmin;
  }

  /// Siapa yang boleh memegang laci.
  ///
  /// Finance sengaja tidak ada di sini. Finance memeriksa uang; yang
  /// memegangnya Kasir. Orang yang membuka lacinya sendiri lalu
  /// memeriksa selisihnya sendiri membuat pemeriksaannya tidak berarti.
  /// Membaca riwayat dan menutup selisih tetap boleh — yang dicabut
  /// hanya membukanya. Servernya menegakkan hal yang sama.
  bool get _bolehBukaShift {
    final auth = context.read<AuthProvider>();
    return auth.isOwner || auth.isAdmin || auth.isKasir;
  }

  /// Selisih kurang atas nama orang yang sedang masuk dan belum lunas.
  ///
  /// Miliknya sendiri, bukan milik merchant: kasir lain yang belum
  /// melunasi tanggungannya bukan alasan menahan orang ini.
  ///
  /// Selisih lebih tidak dihitung di sini. Uangnya ada di laci, bukan di
  /// tangan kasirnya, dan yang menelusurinya Finance — menahan kasir
  /// karena pekerjaan orang lain belum selesai adalah menghukum orang
  /// yang tidak melakukan apa-apa.
  int get _utangSendiri {
    final email = context.read<AuthProvider>().user?.email?.toLowerCase();
    if (email == null) return 0;
    return _selisih
        .where((v) =>
            !v.lebih && !v.lunas && v.employeeEmail.toLowerCase() == email)
        .fold(0, (jumlah, v) => jumlah + v.amount);
  }

  /// Sengaja lebih sempit daripada [_bolehBayar] — tanpa Admin.
  ///
  /// Mencatat kasir sudah membayar kekurangannya adalah pekerjaan
  /// operasional. Memutuskan uang yang tidak dikenal asalnya menjadi
  /// pendapatan adalah keputusan pembukuan, dan admin merchant bukan
  /// pemegang buku. Servernya menegakkan hal yang sama.
  bool get _bolehTelusuri {
    final auth = context.read<AuthProvider>();
    return auth.isOwner || auth.isFinance;
  }

  /// Menutup selisih lebih setelah ditelusuri.
  ///
  /// Dua jalan keluar, dan bedanya bukan soal tampilan: yang pertama
  /// hanya melepas titipannya, karena pendapatannya sudah tercatat
  /// lewat pesanan yang barusan dimasukkan. Yang kedua mengakuinya
  /// sebagai pendapatan lain-lain. Memilih yang kedua padahal
  /// penjualannya nanti diinput berarti uang yang sama terhitung dua
  /// kali.
  Future<void> _telusuriLebih(CashVariance v) async {
    final rp = _rp.format(v.amount);
    final cara = await showDialog<String>(
      context: context,
      // Dialognya dibuka di navigator yang SAMA dengan yang
      // menutupnya. Lihat catatan di dialog_di_navigator_test.dart.
      useRootNavigator: false,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Selisih Lebih'),
        content: Text(
          'Laci ${v.namaTampil} berlebih $rp. Uangnya ada, tapi belum '
          'jelas asalnya.\n\n'
          'Kalau penjualannya yang terlewat sudah dimasukkan, pilih yang '
          'pertama — pendapatannya sudah tercatat lewat pesanan itu. '
          'Pilih yang kedua hanya kalau sudah ditelusuri dan tidak '
          'ketemu.',
        ),
        actionsAlignment: MainAxisAlignment.center,
        actions: [
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () =>
                      Navigator.pop(dialogContext, 'input_penjualan'),
                  child: const Text('Penjualannya Sudah Diinput'),
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  onPressed: () => Navigator.pop(dialogContext, 'pendapatan'),
                  child: const Text('Akui Pendapatan Lain-lain'),
                ),
              ),
              const SizedBox(height: 4),
              SizedBox(
                width: double.infinity,
                child: TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('Batal'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
    if (cara == null || !mounted) return;

    setState(() => _sibuk = true);
    try {
      await _repo.selesaikanSelisihLebih(id: v.id, cara: cara);
      if (!mounted) return;
      showAppToast(
          context,
          cara == 'pendapatan'
              ? 'Selisih $rp diakui sebagai pendapatan lain-lain.'
              : 'Selisih $rp ditutup — penjualannya sudah diinput.');
      await _muat();
    } catch (e) {
      if (!mounted) return;
      showAppToast(context, pesanGalat(e), isError: true);
    } finally {
      if (mounted) setState(() => _sibuk = false);
    }
  }

  /// Tunai atau transfer, dan bedanya bukan sekadar catatan.
  ///
  /// Tunai: lembarannya kembali ke laci, Saldo Cash pulih. Transfer:
  /// lacinya tetap kurang selamanya — uang yang hilang dari laci tidak
  /// pernah kembali ke sana — dan yang bertambah rekening merchant.
  /// Menyamakan keduanya membuat Saldo Cash mengaku punya uang yang
  /// tidak ada di laci mana pun.
  Future<void> _bayarSelisih(CashVariance v) async {
    final rp = _rp.format(v.amount);
    final cara = await showDialog<String>(
      context: context,
      // Dialognya dibuka di navigator yang SAMA dengan yang
      // menutupnya. Lihat catatan di dialog_di_navigator_test.dart.
      useRootNavigator: false,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Bayar Selisih'),
        content: Text(
          '${v.namaTampil} melunasi $rp. Uangnya masuk ke mana?',
        ),
        actionsAlignment: MainAxisAlignment.center,
        actions: [
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  icon: const Icon(Icons.payments_outlined, size: 18),
                  onPressed: () => Navigator.pop(dialogContext, 'cash'),
                  label: const Text('Tunai — Masuk Laci'),
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.account_balance_outlined, size: 18),
                  onPressed: () => Navigator.pop(dialogContext, 'transfer'),
                  label: const Text('Transfer — Masuk Rekening'),
                ),
              ),
              const SizedBox(height: 4),
              SizedBox(
                width: double.infinity,
                child: TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('Batal'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
    if (cara == null || !mounted) return;

    setState(() => _sibuk = true);
    try {
      await _repo.bayarSelisih(id: v.id, cara: cara);
      if (!mounted) return;
      showAppToast(
          context,
          cara == 'transfer'
              ? 'Selisih $rp dilunasi lewat transfer — masuk Saldo Non Cash.'
              : 'Selisih $rp dilunasi tunai — masuk kembali ke laci.');
      await _muat();
    } catch (e) {
      if (!mounted) return;
      showAppToast(context, pesanGalat(e), isError: true);
    } finally {
      if (mounted) setState(() => _sibuk = false);
    }
  }

  Future<void> _buka() async {
    final restoId = _restoId;
    if (restoId == null) return;

    // Dihitung dulu, baru dibandingkan — dan pembandingnya Saldo Cash.
    //
    // Dulu yang jadi pembanding adalah uang tutup shift sebelumnya
    // ditambah penjualan sesudahnya. Angka itu berdiri di atas
    // `opening_cash` yang diketik kasir, jadi ia berpisah dari pembukuan
    // sejak ketikan pertama yang keliru dan tidak pernah bertemu lagi:
    // tiap shift membangun perkiraannya di atas ketikan sebelumnya.
    //
    // Saldo Cash dihitung dari pemasukan tunai merchant, setoran, petty
    // cash, dan selisih yang sudah tercatat. Ia tidak bisa digeser
    // ketikan siapa pun.
    ({int jumlah, String? catatan})? jawab;
    var awal = 0;

    while (true) {
      jawab = await _tanyaRupiah(
        judul: 'Buka Shift',
        keterangan: 'Hitung uang yang sudah ada di laci sekarang, lalu '
            'tulis jumlahnya. Biasanya uang kembalian yang ditinggal '
            'shift sebelumnya. Kosongkan kalau lacinya benar-benar '
            'kosong.',
        label: 'Modal Awal Laci',
        tombol: 'Lanjut',
        bolehNol: true,
        nilaiAwal: awal,
      );
      if (jawab == null || !mounted) return;

      int? saldo;
      try {
        saldo = await _repo.saldoCashLaci(restoId);
      } catch (_) {
        // Gagal mengambil pembandingnya bukan alasan menahan kasir
        // membuka shift di depan antrean. Tanpa pembanding, modal
        // awalnya diterima apa adanya.
        saldo = null;
      }
      if (!mounted) return;

      if (saldo == null || saldo == jawab.jumlah) break;

      final lanjut = await _konfirmasiSelisih(
        dihitung: jawab.jumlah,
        seharusnya: saldo,
        judul: 'Modal Awal Tidak Cocok',
        labelDihitung: 'Kamu hitung',
        tombolLanjut: 'Ya, Buka Shift',
        catatan: 'Isi laci berbeda dari Saldo Cash merchant. Periksa '
            'dulu hitungannya — kalau memang segitu isinya, lanjutkan '
            'saja dan selisih ini tercatat sebagai modal awal.',
      );
      if (lanjut == null || !mounted) return;
      if (lanjut) break;

      awal = jawab.jumlah;
    }

    setState(() => _sibuk = true);
    try {
      await _repo.buka(restoId: restoId, modalAwal: jawab.jumlah);
      if (!mounted) return;
      showAppToast(context, 'Shift dibuka.');
      await _muat();
    } catch (e) {
      if (!mounted) return;
      showAppToast(context, pesanGalat(e), isError: true);
    } finally {
      if (mounted) setState(() => _sibuk = false);
    }
  }

  Future<void> _tutup() async {
    final shift = _terbuka;
    if (shift == null) return;

    // Sengaja tidak menampilkan angka yang seharusnya.
    //
    // Kasir yang tahu lebih dulu "seharusnya Rp 1.240.000" akan
    // menghitung sampai ketemu angka itu, bukan menghitung apa adanya.
    // Selisih yang tidak pernah muncul bukan berarti tidak ada — ia cuma
    // pindah ke bulan depan, dan ke orang yang tidak melakukannya.
    // Ditanya, ditunjukkan selisihnya, lalu boleh diperbaiki — berulang
    // sampai kasirnya yakin.
    //
    // Salah ketik satu angka nol pada nominal yang dihitung akan
    // tercatat selamanya sebagai selisih jutaan rupiah atas nama orang
    // yang tidak melakukan apa-apa. Menutup shift tidak bisa dibatalkan,
    // jadi kesempatan memperbaikinya harus ada SEBELUM disimpan.
    ({int jumlah, String? catatan})? jawab;
    var awal = 0;

    while (true) {
      jawab = await _tanyaRupiah(
        judul: 'Tutup Shift',
        keterangan: 'Hitung semua uang di laci sekarang, lalu tulis '
            'jumlahnya apa adanya. Selisihnya ditunjukkan sesudah ini, '
            'dan masih bisa diperbaiki sebelum disimpan.',
        label: 'Uang di Laci',
        tombol: 'Lanjut',
        pakaiCatatan: true,
        nilaiAwal: awal,
      );
      if (jawab == null || !mounted) return;

      // Sama seperti saat membuka: Saldo Cash yang jadi pembandingnya,
      // bukan perkiraan yang berdiri di atas modal awal ketikan kasir.
      // Servernya memakai angka yang sama saat menghitung selisih, jadi
      // yang ditunjukkan di sini persis yang akan tercatat.
      final int perkiraan;
      try {
        perkiraan = await _repo.saldoCashLaci(shift.restoId);
      } catch (e) {
        if (!mounted) return;
        showAppToast(context, pesanGalat(e), isError: true);
        return;
      }
      if (!mounted) return;

      final lanjut = await _konfirmasiSelisih(
        dihitung: jawab.jumlah,
        seharusnya: perkiraan,
      );
      if (lanjut == null || !mounted) return;
      if (lanjut) break;

      // Diperbaiki — kolomnya dibuka lagi berisi angka tadi, bukan
      // kosong. Yang salah ketik satu digit tidak perlu mengetik ulang
      // seluruhnya.
      awal = jawab.jumlah;
    }

    setState(() => _sibuk = true);
    try {
      final hasil = await _repo.tutup(
        shiftId: shift.id,
        uangDihitung: jawab.jumlah,
        catatan: jawab.catatan,
      );
      if (!mounted) return;
      await _muat();
      if (!mounted) return;
      await _tampilkanHasil(hasil);
    } catch (e) {
      if (!mounted) return;
      showAppToast(context, pesanGalat(e), isError: true);
    } finally {
      if (mounted) setState(() => _sibuk = false);
    }
  }

  /// Menunjukkan selisihnya sebelum disimpan, dan menawarkan perbaikan.
  ///
  /// Mengembalikan true untuk lanjut menutup, false untuk memperbaiki
  /// nominalnya, dan null kalau dibatalkan sama sekali.
  Future<bool?> _konfirmasiSelisih({
    required int dihitung,
    required int seharusnya,
    String judul = 'Ada selisih',
    String labelDihitung = 'Kamu hitung',
    String tombolLanjut = 'Ya, Tutup Shift',
    String? catatan,
  }) async {
    final selisih = dihitung - seharusnya;
    final warna = selisih == 0
        ? const Color(0xFF10B981)
        : (selisih < 0 ? Colors.red : const Color(0xFFF59E0B));

    return showDialog<bool>(
      context: context,
      // Dialognya dibuka di navigator yang SAMA dengan yang
      // menutupnya. Lihat catatan di dialog_di_navigator_test.dart.
      useRootNavigator: false,
      builder: (dialogContext) => AlertDialog(
        title: Text(selisih == 0 ? 'Uangnya pas' : judul),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _BarisAngka(label: 'Seharusnya', nilai: seharusnya),
            _BarisAngka(label: labelDihitung, nilai: dihitung),
            const Divider(height: 20),
            _BarisAngka(
              label:
                  selisih < 0 ? 'Kurang' : (selisih > 0 ? 'Lebih' : 'Selisih'),
              nilai: selisih.abs(),
              tebal: true,
              warna: warna,
            ),
            const SizedBox(height: 12),
            Text(
              catatan ??
                  (selisih == 0
                      ? 'Setelah ditutup, shift ini tidak bisa dibuka lagi.'
                      : 'Periksa dulu nominalnya — salah ketik satu angka '
                          'nol akan tercatat selamanya sebagai selisih atas '
                          'namamu. Kalau memang segitu hitungannya, '
                          'lanjutkan saja.'),
              style: TextStyle(
                  fontSize: 12, color: KaataTheme.mutedOf(dialogContext)),
            ),
          ],
        ),
        actionsAlignment: MainAxisAlignment.center,
        actions: [
          DialogActions(
            confirmLabel: tombolLanjut,
            cancelLabel: 'Perbaiki Nominal',
            destructive: selisih != 0,
            onConfirm: () => Navigator.pop(dialogContext, true),
            onCancel: () => Navigator.pop(dialogContext, false),
          ),
        ],
      ),
    );
  }

  Future<void> _tampilkanHasil(CashierShift s) async {
    final selisih = s.difference ?? 0;
    await showDialog<void>(
      context: context,
      // Dialognya dibuka di navigator yang SAMA dengan yang
      // menutupnya. Lihat catatan di dialog_di_navigator_test.dart.
      useRootNavigator: false,
      builder: (dialogContext) => AlertDialog(
        title: Text(s.pas ? 'Uangnya pas' : 'Ada selisih'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _BarisAngka(label: 'Seharusnya', nilai: s.expectedCash ?? 0),
            _BarisAngka(label: 'Dihitung', nilai: s.countedCash ?? 0),
            const Divider(height: 20),
            _BarisAngka(
              label:
                  selisih < 0 ? 'Kurang' : (selisih > 0 ? 'Lebih' : 'Selisih'),
              nilai: selisih.abs(),
              tebal: true,
              warna: selisih == 0
                  ? const Color(0xFF10B981)
                  : (selisih < 0 ? Colors.red : const Color(0xFFF59E0B)),
            ),
            if (!s.pas) ...[
              const SizedBox(height: 12),
              Text(
                selisih < 0
                    ? 'Uangnya kurang dari yang tercatat. Laporkan ke '
                        'Finance hari ini juga, selagi masih ingat '
                        'transaksinya.'
                    : 'Uangnya lebih dari yang tercatat. Biasanya ada '
                        'penjualan yang belum diinput, atau kembalian '
                        'yang belum diberikan.',
                style: TextStyle(
                    fontSize: 12, color: KaataTheme.mutedOf(dialogContext)),
              ),
            ],
          ],
        ),
        // Tanpa tombol batal: hasilnya sudah tersimpan, dan tidak ada
        // yang bisa dibatalkan dari sini.
        actions: [
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Mengerti'),
            ),
          ),
        ],
      ),
    );
  }

  /// Satu kolom rupiah, dan — kalau [pakaiCatatan] — satu kolom catatan.
  ///
  /// Null berarti dibatalkan. Bertipe tegas, tidak `dynamic`: tombol
  /// Batal bawaan [DialogActions] menutup dialog dengan nilai `false`,
  /// dan pada tipe longgar nilai itu lolos sebagai jawaban — lalu jatuh
  /// jauh di dalam, sebagai "type 'bool' is not a subtype of type 'int'"
  /// yang tidak menyebut-nyebut tombol Batal sama sekali.
  Future<({int jumlah, String? catatan})?> _tanyaRupiah({
    required String judul,
    required String keterangan,
    required String label,
    required String tombol,
    bool bolehNol = false,
    bool pakaiCatatan = false,
    int nilaiAwal = 0,
  }) async {
    final ctrl = TextEditingController(
        text: nilaiAwal == 0 ? '' : formatRupiahInput(nilaiAwal));
    final catatan = TextEditingController();

    final hasil = await showDialog<({int jumlah, String? catatan})>(
      context: context,
      // Dialognya dibuka di navigator yang SAMA dengan yang
      // menutupnya. Lihat catatan di dialog_di_navigator_test.dart.
      useRootNavigator: false,
      builder: (dialogContext) => AlertDialog(
        title: Text(judul),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(keterangan,
                  style: TextStyle(
                      fontSize: 12.5,
                      color: KaataTheme.mutedOf(dialogContext))),
              const SizedBox(height: 14),
              TextField(
                controller: ctrl,
                autofocus: true,
                keyboardType: TextInputType.number,
                inputFormatters: [ThousandsInputFormatter()],
                decoration: InputDecoration(
                  labelText: label,
                  prefixText: 'Rp ',
                ),
              ),
              if (pakaiCatatan) ...[
                const SizedBox(height: 12),
                TextField(
                  controller: catatan,
                  maxLines: 2,
                  maxLength: 200,
                  decoration: const InputDecoration(
                    labelText: 'Catatan (opsional)',
                    hintText: 'Misal: ada pengembalian ke pelanggan',
                  ),
                ),
              ],
            ],
          ),
        ),
        actions: [
          DialogActions(
            confirmLabel: tombol,
            // Ditulis sendiri supaya membatalkan berarti null, bukan
            // `false` — lihat catatan di atas.
            onCancel: () => Navigator.pop(dialogContext),
            onConfirm: () {
              final n = parseRupiah(ctrl.text) ?? (bolehNol ? 0 : -1);
              if (n < 0) {
                showAppToast(dialogContext, 'Isi jumlahnya dulu.',
                    isError: true);
                return;
              }
              final tulisan = catatan.text.trim();
              Navigator.pop(dialogContext,
                  (jumlah: n, catatan: tulisan.isEmpty ? null : tulisan));
            },
          ),
        ],
        actionsAlignment: MainAxisAlignment.center,
      ),
    );

    ctrl.dispose();
    catatan.dispose();
    return hasil;
  }

  Future<void> _pilihTanggal() async {
    final dipilih = await showDatePicker(
      context: context,
      initialDate: _tanggalRiwayat,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
      helpText: 'Riwayat shift tanggal',
    );
    if (dipilih == null) return;
    setState(() => _tanggalRiwayat = dipilih);
    _muat();
  }

  bool get _riwayatHariIni {
    final kini = DateTime.now();
    return _tanggalRiwayat.year == kini.year &&
        _tanggalRiwayat.month == kini.month &&
        _tanggalRiwayat.day == kini.day;
  }

  @override
  Widget build(BuildContext context) {
    return berdasarkanAkses(
        context,
        'Shift Kasir',
        Scaffold(
          backgroundColor: KaataTheme.backgroundOf(context),
          appBar: AppBar(
            leading: const TombolMenuCangkang(),
            title: const Text('Shift Kasir'),
          ),
          body: _memuat
              ? const Center(child: CircularProgressIndicator())
              : RefreshIndicator(
                  onRefresh: _muat,
                  child: ResponsiveCenter(
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
                      children: [
                        _kartuShift(),
                        if (_belumLunas.isNotEmpty) ...[
                          const SizedBox(height: 20),
                          const Text('Selisih Kurang — Belum Dibayar',
                              style: TextStyle(
                                  fontWeight: FontWeight.bold, fontSize: 14)),
                          const SizedBox(height: 8),
                          for (final v in _belumLunas)
                            _KartuSelisih(
                              selisih: v,
                              bolehBayar: _bolehBayar,
                              onBayar: () => _bayarSelisih(v),
                            ),
                        ],
                        if (_lebihBelumSelesai.isNotEmpty) ...[
                          const SizedBox(height: 20),
                          const Text('Selisih Lebih — Belum Ditelusuri',
                              style: TextStyle(
                                  fontWeight: FontWeight.bold, fontSize: 14)),
                          const SizedBox(height: 8),
                          for (final v in _lebihBelumSelesai)
                            _KartuSelisih(
                              selisih: v,
                              bolehBayar: _bolehTelusuri,
                              onBayar: () => _telusuriLebih(v),
                            ),
                        ],
                        const SizedBox(height: 20),
                        // Judulnya sekaligus pemilih tanggalnya: tombol
                        // terpisah di tempat lain membuat orang mencarinya,
                        // dan yang dicari di sini cuma satu hal — hari mana.
                        Row(
                          children: [
                            const Expanded(
                              child: Text('Riwayat Shift',
                                  style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 14)),
                            ),
                            TextButton.icon(
                              onPressed: _pilihTanggal,
                              icon: const Icon(Icons.calendar_today_outlined,
                                  size: 16),
                              label: Text(
                                _riwayatHariIni
                                    ? 'Hari ini'
                                    : _tanggalPendek.format(_tanggalRiwayat),
                                style: const TextStyle(fontSize: 13),
                              ),
                              style: TextButton.styleFrom(
                                visualDensity: VisualDensity.compact,
                              ),
                            ),
                            // Jalan pulang ke hari ini, supaya yang terlanjur
                            // menengok ke belakang tidak perlu membuka
                            // kalender lagi untuk kembali.
                            if (!_riwayatHariIni)
                              IconButton(
                                tooltip: 'Kembali ke hari ini',
                                visualDensity: VisualDensity.compact,
                                icon:
                                    const Icon(Icons.today_outlined, size: 18),
                                onPressed: () {
                                  setState(
                                      () => _tanggalRiwayat = DateTime.now());
                                  _muat();
                                },
                              ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        if (_riwayat.isEmpty)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 24),
                            child: Center(
                              child: Text(
                                  _riwayatHariIni
                                      ? 'Belum ada shift yang ditutup hari ini.'
                                      : 'Tidak ada shift yang ditutup pada '
                                          '${_tanggalPendek.format(_tanggalRiwayat)}.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                      color: KaataTheme.mutedOf(context))),
                            ),
                          )
                        else
                          for (final s in _riwayat)
                            _BarisRiwayat(
                                shift: s, tagihan: _tagihanShift(s.id)),
                      ],
                    ),
                  ),
                ),
        ));
  }

  Widget _kartuShift() {
    final s = _terbuka;
    final muted = KaataTheme.mutedOf(context);

    // Kenapa lacinya belum boleh dibuka, kalau memang belum boleh.
    // Dijawab di kartunya, bukan lewat galat setelah tombolnya ditekan —
    // kasir yang berdiri di depan antrean tidak punya waktu menebak.
    final boleh = _bolehBukaShift;
    final utang = _utangSendiri;
    // Satu laci, satu shift. Yang kedua ditolak server, dan menahannya
    // di sini supaya penolakannya terbaca sebagai aturan — bukan sebagai
    // galat yang muncul entah kenapa.
    final terkunci = s == null && _dipegangOrangLain;
    final tertahan = s == null && (!boleh || utang > 0 || terkunci);
    final alasan = terkunci
        ? 'Masih ada shift yang belum ditutup di merchant ini. Shift '
            'berikutnya baru bisa dibuka setelah yang sekarang ditutup.'
        : !boleh
            ? 'Yang membuka laci adalah Kasir. Di sini kamu memantau '
                'riwayatnya dan menutup selisihnya.'
            : 'Selisih kurang ${_rp.format(utang)} atas namamu belum '
                'dilunasi. Lunasi dulu sebelum memegang laci lagi.';

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 18),
      decoration: BoxDecoration(
        color: KaataTheme.surfaceOf(context),
        border: Border.all(
          color: s == null
              ? KaataTheme.borderOf(context)
              : const Color(0xFF10B981),
          width: s == null ? 1 : 1.5,
        ),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                s == null ? Icons.lock_outline : Icons.point_of_sale,
                size: 18,
                color: s == null ? muted : const Color(0xFF10B981),
              ),
              const SizedBox(width: 8),
              Text(
                s == null
                    ? (terkunci
                        ? 'Laci sedang dipegang'
                        : 'Tidak ada shift terbuka')
                    : 'Shift sedang berjalan',
                style: const TextStyle(
                    fontWeight: FontWeight.bold, fontSize: 14.5),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (s == null)
            Text(
              tertahan
                  ? alasan
                  : 'Buka shift sebelum mulai melayani, supaya uang di '
                      'laci punya titik awal yang jelas.',
              style: TextStyle(
                fontSize: 12.5,
                color: tertahan && boleh && !terkunci
                    ? const Color(0xFFDC2626)
                    : muted,
              ),
            )
          else ...[
            Text(s.namaTampil,
                style: const TextStyle(
                    fontSize: 13.5, fontWeight: FontWeight.w600)),
            const SizedBox(height: 2),
            Text('Dibuka ${_waktu.format(s.openedAt.toWib())}',
                style: TextStyle(fontSize: 12, color: muted)),
            const SizedBox(height: 2),
            Text('Modal awal ${_rp.format(s.openingCash)}',
                style: TextStyle(fontSize: 12, color: muted)),
            // Kenapa tidak ada tombol tutup di sini, untuk yang memang
            // tidak boleh menekannya. Tanpa kalimat ini, Owner yang
            // membuka layar ini mengira tombolnya hilang karena rusak.
            if (!_shiftMilikSaya) ...[
              const SizedBox(height: 8),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.visibility_outlined, size: 15, color: muted),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Hanya ${s.namaTampil} yang bisa menutup shift ini — '
                      'selisihnya tercatat atas namanya.',
                      style: TextStyle(fontSize: 12, color: muted),
                    ),
                  ),
                ],
              ),
            ],
          ],
          // Tanpa hak membuka, tidak ada tombol sama sekali. Tombol mati
          // yang tidak akan pernah hidup cuma memajang pintu terkunci.
          // Tanpa hak membuka, tidak ada tombol sama sekali; begitu juga
          // saat yang sedang berjalan milik orang lain.
          if ((s == null && !boleh) || (s != null && !_shiftMilikSaya))
            const SizedBox.shrink()
          else ...[
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: s == null
                  ? FilledButton.icon(
                      onPressed: _sibuk || utang > 0 || terkunci ? null : _buka,
                      icon: const Icon(Icons.play_arrow, size: 18),
                      label: const Text('Buka Shift'),
                    )
                  : FilledButton.icon(
                      style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFFDC2626)),
                      onPressed: _sibuk ? null : _tutup,
                      icon: const Icon(Icons.stop_circle_outlined, size: 18),
                      label: const Text('Tutup Shift'),
                    ),
            ),
          ],
        ],
      ),
    );
  }
}

class _BarisAngka extends StatelessWidget {
  final String label;
  final int nilai;
  final bool tebal;
  final Color? warna;

  const _BarisAngka({
    required this.label,
    required this.nilai,
    this.tebal = false,
    this.warna,
  });

  @override
  Widget build(BuildContext context) {
    final rp =
        NumberFormat.currency(locale: 'id_ID', symbol: 'Rp ', decimalDigits: 0);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label,
              style: TextStyle(
                  fontSize: tebal ? 14 : 13,
                  fontWeight: tebal ? FontWeight.bold : FontWeight.normal)),
          Text(
            rp.format(nilai),
            style: TextStyle(
              fontSize: tebal ? 15 : 13,
              fontWeight: FontWeight.bold,
              color: warna,
            ),
          ),
        ],
      ),
    );
  }
}

class _BarisRiwayat extends StatelessWidget {
  final CashierShift shift;

  /// Tagihan selisih shift ini, kalau ada. Null berarti tidak pernah
  /// lahir tagihan — uangnya pas, atau justru lebih.
  final CashVariance? tagihan;

  const _BarisRiwayat({required this.shift, this.tagihan});

  @override
  Widget build(BuildContext context) {
    final muted = KaataTheme.mutedOf(context);
    final rp =
        NumberFormat.currency(locale: 'id_ID', symbol: 'Rp ', decimalDigits: 0);
    final tgl = DateFormat('d MMM, HH:mm', 'id_ID');
    final selisih = shift.difference ?? 0;
    final lunas = tagihan?.lunas ?? false;
    // Yang sudah dilunasi dianggap beres: lacinya sudah cocok lagi, dan
    // tanda merah yang menetap selamanya membuat shift yang sudah
    // dibereskan terus terlihat seperti masalah yang belum selesai.
    //
    // Angkanya tidak ikut dihapus. Riwayat yang menyembunyikan bahwa
    // pernah ada selisih adalah riwayat yang tidak bisa dipakai
    // menelusuri apa pun — jadi barisnya tetap menyebut berapa yang
    // kurang dan bahwa itu sudah dibayar.
    final beres = selisih == 0 || lunas;

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: KaataTheme.surfaceOf(context),
        border: Border.all(color: KaataTheme.borderOf(context)),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(shift.namaTampil,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontWeight: FontWeight.bold, fontSize: 13.5)),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: (beres
                          ? const Color(0xFF10B981)
                          : (selisih < 0
                              ? Colors.red
                              : const Color(0xFFF59E0B)))
                      .withOpacity(0.13),
                  borderRadius: BorderRadius.circular(7),
                ),
                child: Text(
                  beres
                      ? 'Pas'
                      : '${selisih < 0 ? 'Kurang' : 'Lebih'} '
                          '${rp.format(selisih.abs())}',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: beres
                        ? const Color(0xFF047857)
                        : (selisih < 0
                            ? Colors.red.shade700
                            : const Color(0xFFB45309)),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '${tgl.format(shift.openedAt.toWib())} — '
            '${shift.closedAt == null ? '' : tgl.format(shift.closedAt!.toWib())}',
            style: TextStyle(fontSize: 11.5, color: muted),
          ),
          const SizedBox(height: 3),
          Text(
            'Seharusnya ${rp.format(shift.expectedCash ?? 0)} • '
            'Dihitung ${rp.format(shift.countedCash ?? 0)}',
            style: TextStyle(fontSize: 11.5, color: muted),
          ),
          if (lunas && selisih != 0) ...[
            const SizedBox(height: 8),
            _RincianPelunasan(shift: shift, tagihan: tagihan!),
          ],
          if ((shift.note ?? '').isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(shift.note!,
                style: const TextStyle(fontSize: 12, height: 1.3)),
          ],
        ],
      ),
    );
  }
}

/// Satu tagihan selisih yang belum dilunasi.
///
/// Tampil untuk semua peran, termasuk kasir. Kasir berhak melihat
/// tagihan atas namanya sendiri — tagihan yang hanya bisa dilihat
/// atasannya adalah tuduhan yang tidak bisa dijawab. Yang membedakan
/// cuma tombolnya.
class _KartuSelisih extends StatelessWidget {
  final CashVariance selisih;
  final bool bolehBayar;
  final VoidCallback onBayar;

  const _KartuSelisih({
    required this.selisih,
    required this.bolehBayar,
    required this.onBayar,
  });

  @override
  Widget build(BuildContext context) {
    final muted = KaataTheme.mutedOf(context);
    final rp =
        NumberFormat.currency(locale: 'id_ID', symbol: 'Rp ', decimalDigits: 0);
    final tgl = DateFormat('d MMM yyyy, HH:mm', 'id_ID');

    // Kelebihan bukan kabar buruk, jadi tidak diberi warna kabar buruk.
    //
    // Merah dipakai untuk yang kurang karena di sana memang ada uang
    // yang hilang dan seseorang menanggungnya. Yang lebih cuma belum
    // ketahuan asalnya — memberinya merah membuat kasir yang lacinya
    // berlebih merasa sedang dituduh.
    final lebih = selisih.lebih;
    final warna = lebih ? const Color(0xFF0EA5E9) : Colors.red;

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      decoration: BoxDecoration(
        color: KaataTheme.surfaceOf(context),
        border: Border.all(color: warna.withOpacity(0.45)),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(lebih ? Icons.help_outline : Icons.warning_amber_rounded,
                  size: 17, color: warna),
              const SizedBox(width: 7),
              Expanded(
                child: Text(selisih.namaTampil,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontWeight: FontWeight.bold, fontSize: 13.5)),
              ),
              Text('${lebih ? '+' : '−'}${rp.format(selisih.amount)}',
                  style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 14.5,
                      color: lebih
                          ? const Color(0xFF0369A1)
                          : Colors.red.shade700)),
            ],
          ),
          const SizedBox(height: 4),
          Text('Shift ${tgl.format(selisih.createdAt.toWib())}',
              style: TextStyle(fontSize: 11.5, color: muted)),
          if ((selisih.note ?? '').isNotEmpty) ...[
            const SizedBox(height: 3),
            Text(selisih.note!,
                style: const TextStyle(fontSize: 12, height: 1.3)),
          ],
          const SizedBox(height: 10),
          if (bolehBayar)
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: onBayar,
                icon: Icon(lebih ? Icons.search : Icons.payments_outlined,
                    size: 17),
                label: Text(lebih ? 'Telusuri Selisih' : 'Bayar Selisih'),
              ),
            )
          else
            Text(
              lebih
                  ? 'Menunggu ditelusuri. Yang menyelesaikannya Owner '
                      'atau Finance.'
                  : 'Menunggu dilunasi. Yang mencatat pembayarannya Owner, '
                      'Finance, atau Admin.',
              style: TextStyle(fontSize: 11.5, color: muted),
            ),
        ],
      ),
    );
  }
}

/// Rincian shift yang selisihnya sudah dilunasi.
///
/// Lencananya sudah berbunyi "Pas", dan itu yang dicari sekilas. Tapi
/// yang membuka riwayat berbulan-bulan kemudian mencari hal lain: berapa
/// yang dihitung waktu itu, berapa kurangnya, siapa yang menanggungnya,
/// dan siapa yang mencatat pelunasannya. Empat pertanyaan itu tidak bisa
/// dijawab lencana.
class _RincianPelunasan extends StatelessWidget {
  final CashierShift shift;
  final CashVariance tagihan;

  const _RincianPelunasan({required this.shift, required this.tagihan});

  @override
  Widget build(BuildContext context) {
    const hijau = Color(0xFF047857);
    final rp =
        NumberFormat.currency(locale: 'id_ID', symbol: 'Rp ', decimalDigits: 0);
    final tgl = DateFormat('d MMM yyyy, HH:mm', 'id_ID');
    final muted = KaataTheme.mutedOf(context);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(10, 9, 10, 10),
      decoration: BoxDecoration(
        color: hijau.withOpacity(0.08),
        borderRadius: BorderRadius.circular(9),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.verified_outlined, size: 15, color: hijau),
              const SizedBox(width: 6),
              Text(
                  tagihan.lebih
                      ? 'Selisih lebih sudah ditelusuri'
                      : 'Selisih sudah dibayar',
                  style: const TextStyle(
                      fontSize: 12, fontWeight: FontWeight.bold, color: hijau)),
            ],
          ),
          const SizedBox(height: 7),
          _Rincian(
              label: 'Modal awal laci', nilai: rp.format(shift.openingCash)),
          _Rincian(
              label: 'Diinput kasir', nilai: rp.format(shift.countedCash ?? 0)),
          _Rincian(
              label: 'Seharusnya', nilai: rp.format(shift.expectedCash ?? 0)),
          _Rincian(
            label: tagihan.lebih ? 'Selisih lebih' : 'Selisih kurang',
            nilai: rp.format(tagihan.amount),
            tebal: true,
          ),
          const SizedBox(height: 5),
          // Yang membuka riwayat berbulan-bulan kemudian perlu tahu
          // bagaimana uangnya diselesaikan, bukan sekadar bahwa ia
          // selesai. "Diakui pendapatan" dan "penjualannya diinput"
          // adalah dua hal yang sangat berbeda di pembukuan.
          Text(
            tagihan.lebih
                ? '${tagihan.caraSelesai}'
                    '${tagihan.settledAt == null ? '' : ' pada '
                        '${tgl.format(tagihan.settledAt!.toWib())}'}.'
                : '${tagihan.caraSelesai} oleh ${tagihan.namaTampil}'
                    '${tagihan.settledAt == null ? '' : ' pada '
                        '${tgl.format(tagihan.settledAt!.toWib())}'}.',
            style: TextStyle(fontSize: 11.5, color: muted, height: 1.35),
          ),
          if ((tagihan.settledBy ?? '').isNotEmpty)
            Text(
              'Dicatat oleh ${tagihan.settledBy}.',
              style: TextStyle(fontSize: 11.5, color: muted, height: 1.35),
            ),
        ],
      ),
    );
  }
}

class _Rincian extends StatelessWidget {
  final String label;
  final String nilai;
  final bool tebal;

  const _Rincian(
      {required this.label, required this.nilai, this.tebal = false});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1.5),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label,
              style: TextStyle(
                  fontSize: 11.5, color: KaataTheme.mutedOf(context))),
          Text(nilai,
              style: TextStyle(
                  fontSize: 12,
                  fontWeight: tebal ? FontWeight.bold : FontWeight.w600)),
        ],
      ),
    );
  }
}
