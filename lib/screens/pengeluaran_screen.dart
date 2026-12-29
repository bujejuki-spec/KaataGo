import 'package:flutter/material.dart';
import '../widgets/tombol_menu_cangkang.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../db/bank_account_repository.dart';
import '../db/expense_gl_account_repository.dart';
import '../db/expense_repository.dart';
import '../utils/serah_berkas.dart' show serahkanBerkasLaluKabari, mimeXlsx;
import '../utils/saldo_merchant.dart';
import '../utils/xlsx.dart';
import '../models/expense.dart';
import '../models/expense_gl_account.dart';
import '../providers/auth_provider.dart';
import '../theme.dart';
import '../utils/akses_menu.dart';
import '../utils/id_time.dart';
import '../utils/pesan_galat.dart';
import '../widgets/app_toast.dart';
import '../widgets/bukti_nota.dart';
import '../widgets/dialog_actions.dart';
import '../widgets/dialog_pengeluaran.dart';
import '../widgets/responsive.dart';
import '../widgets/saringan_periode.dart';
import '../widgets/tombol_ekspor.dart';

/// Mencatat pengeluaran uang perusahaan — langsung, tanpa persetujuan.
///
/// ── Kenapa tanpa persetujuan ─────────────────────────────────────────
///
/// Petty cash punya alur pengajuan karena uangnya dipegang kasir:
/// yang membelanjakan dan yang mempertanggungjawabkan orang berbeda,
/// jadi ada yang harus menyetujui. Uang perusahaan tidak begitu — yang
/// membelanjakannya memang yang berwenang atasnya, dan meminta dirinya
/// sendiri menyetujui catatannya cuma menambah satu ketukan yang tidak
/// memutuskan apa pun.
///
/// Yang dijaga di sini bukan persetujuannya, melainkan jejaknya: tiap
/// baris menyebut dari kantong mana uangnya diambil, akun GL-nya, dan
/// siapa yang mencatatnya.
class PengeluaranScreen extends StatefulWidget {
  const PengeluaranScreen({super.key});

  @override
  State<PengeluaranScreen> createState() => _PengeluaranScreenState();
}

class _PengeluaranScreenState extends State<PengeluaranScreen> {
  bool _memuat = true;
  String? _galat;
  String _restoId = '';

  int _cash = 0;
  int _bank = 0;
  List<Expense> _pengeluaran = const [];
  List<ExpenseGlAccount> _akunBiaya = const [];

  /// Kantong yang sedang disaring. Null berarti semuanya.
  String? _saringan;

  /// Periode yang sedang disaring. Null berarti seluruh data.
  DateTimeRange? _periode;

  bool _mengekspor = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _muat());
  }

  Future<void> _muat() async {
    final restoId = context.read<AuthProvider>().restoId;
    if (restoId == null) {
      setState(() => _memuat = false);
      return;
    }
    _restoId = restoId;
    setState(() {
      _memuat = true;
      _galat = null;
    });
    try {
      // Dari uang merchant seluruhnya, bukan dari saldo perusahaan —
      // perhitungan yang sama persis dengan yang dipakai Total Saldo.
      // Dua perhitungan terpisah akan berpisah suatu saat, dan yang
      // terlihat cuma formulir yang menolak angka yang baru saja
      // terbaca cukup di layar sebelah.
      final saldo = await saldoMerchant(restoId);
      final biaya = await ExpenseRepository().getForResto(restoId);
      final akun = await ExpenseGlAccountRepository().getForResto(restoId);
      if (!mounted) return;
      setState(() {
        _cash = saldo.cash;
        _bank = saldo.nonCash;
        // Yang dibayar dari petty cash tidak ikut: itu punya alur
        // persetujuannya sendiri di layar Saldo & Pengeluaran, dan
        // menampilkannya di sini membuat satu pengeluaran terbaca dua
        // kali di dua tempat.
        _pengeluaran = [
          for (final e in biaya)
            if (e.fundSource == 'cash' || e.fundSource == 'bank') e,
        ];
        _akunBiaya = akun;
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

  List<Expense> get _terlihat => [
        for (final e in _pengeluaran)
          if ((_saringan == null || e.fundSource == _saringan) &&
              dalamPeriode(e.createdAt.toWib(), _periode))
            e,
      ];

  /// Mengekspor APA YANG TERLIHAT, bukan seluruh riwayat.
  ///
  /// Berkas yang isinya berbeda dari layarnya adalah jebakan: yang
  /// menyaring satu bulan lalu menekan ekspor berharap mendapat bulan
  /// itu, dan yang mendapat tiga tahun tidak akan memeriksanya baris
  /// per baris sebelum mengirimkannya ke orang lain.
  Future<void> _ekspor({required bool pdf}) async {
    if (_mengekspor) return;
    setState(() => _mengekspor = true);
    try {
      final baris = <List<SelXlsx>>[
        const [
          SelXlsx.teks('Tanggal'),
          SelXlsx.teks('Keterangan'),
          SelXlsx.teks('Sumber Dana'),
          SelXlsx.teks('Akun GL'),
          SelXlsx.teks('Dicatat Oleh'),
          SelXlsx.teks('Nominal'),
        ],
        for (final e in _terlihat)
          [
            SelXlsx.teks(
                DateFormat('dd/MM/yyyy HH:mm').format(e.createdAt.toWib())),
            SelXlsx.teks(e.description),
            SelXlsx.teks(e.labelSumberDana),
            SelXlsx.teks(e.glCode ?? ''),
            SelXlsx.teks(e.createdBy),
            SelXlsx.angka(e.amount),
          ],
        [
          const SelXlsx.kosong(),
          const SelXlsx.teks('TOTAL'),
          const SelXlsx.kosong(),
          const SelXlsx.kosong(),
          const SelXlsx.kosong(),
          SelXlsx.angka(_total),
        ],
      ];

      final bytes = susunXlsx([
        LembarXlsx(
          nama: 'Pengeluaran',
          baris: baris,
          lebarKolom: const [18, 40, 22, 12, 28, 16],
        ),
      ]);
      await serahkanBerkasLaluKabari(
        context,
        bytes: bytes,
        nama: 'pengeluaran-${namaPeriode(_periode)}.xlsx',
        tipe: mimeXlsx,
      );
    } catch (e) {
      if (mounted) showAppToast(context, pesanGalat(e), isError: true);
    } finally {
      if (mounted) setState(() => _mengekspor = false);
    }
  }

  int get _total => _terlihat.fold(0, (a, e) => a + e.amount);

  Future<void> _tambah() async {
    if (_restoId.isEmpty) return;
    final rekening = await () async {
      try {
        return await BankAccountRepository().untukResto(_restoId);
      } catch (_) {
        return const [];
      }
    }();
    if (!mounted) return;
    if (rekening.isEmpty && _bank <= 0 && _cash <= 0) {
      showAppToast(context, 'Belum ada saldo perusahaan untuk dibelanjakan.');
      return;
    }
    final hasil = await showDialog<bool>(
      context: context,
      // Dialognya dibuka di navigator yang SAMA dengan yang
      // menutupnya. Lihat catatan di dialog_di_navigator_test.dart.
      useRootNavigator: false,
      builder: (_) => DialogPengeluaran(
        restoId: _restoId,
        akunBiaya: _akunBiaya,
        saldoCash: _cash,
        saldoBank: _bank,
      ),
    );
    if (hasil == true) await _muat();
  }

  Future<void> _hapus(Expense e) async {
    final rp =
        NumberFormat.currency(locale: 'id_ID', symbol: 'Rp ', decimalDigits: 0);
    final yakin = await showDialog<bool>(
      context: context,
      // Dialognya dibuka di navigator yang SAMA dengan yang
      // menutupnya. Lihat catatan di dialog_di_navigator_test.dart.
      useRootNavigator: false,
      builder: (d) => AlertDialog(
        title: const Text('Hapus pengeluaran?'),
        content: Text(
          '${e.description}\n${rp.format(e.amount)} · ${e.labelSumberDana}\n\n'
          'Jurnalnya ikut dibalik, dan saldonya kembali.',
        ),
        actions: [
          DialogActions(
            confirmLabel: 'Hapus',
            destructive: true,
            onConfirm: () => Navigator.pop(d, true),
          ),
        ],
      ),
    );
    if (yakin != true) return;
    try {
      await ExpenseRepository().delete(e.id);
      await _muat();
    } catch (err) {
      if (mounted) {
        showAppToast(context, pesanGalat(err), isError: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final rp =
        NumberFormat.currency(locale: 'id_ID', symbol: 'Rp ', decimalDigits: 0);
    final muted = KaataTheme.mutedOf(context);
    final bolehUbah = bolehUbahDiSini(context);

    return berdasarkanAkses(
      context,
      'Pengeluaran',
      Scaffold(
        backgroundColor: KaataTheme.backgroundOf(context),
        appBar: AppBar(
          leading: const TombolMenuCangkang(),
          title: const Text('Pengeluaran'),
          actions: [
            if (!_memuat && _galat == null)
              TombolEkspor(
                onEkspor: _ekspor,
                sedangBekerja: _mengekspor,
                adaPdf: false,
              ),
          ],
        ),
        floatingActionButton: bolehUbah
            ? FloatingActionButton.extended(
                onPressed: _memuat ? null : _tambah,
                icon: const Icon(Icons.remove_circle_outline),
                label: const Text('Catat Pengeluaran'),
              )
            : null,
        body: _memuat
            ? const Center(child: CircularProgressIndicator())
            : _galat != null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(_galat!, textAlign: TextAlign.center),
                    ),
                  )
                : RefreshIndicator(
                    onRefresh: _muat,
                    child: ResponsiveCenter(
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(16, 14, 16, 90),
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: _KartuSaldo(
                                  judul: 'Saldo Cash',
                                  nilai: rp.format(_cash),
                                  warna: const Color(0xFF10B981),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: _KartuSaldo(
                                  judul: 'Saldo Non-Cash',
                                  nilai: rp.format(_bank),
                                  warna: const Color(0xFF6366F1),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          SaringanPeriode(
                            periode: _periode,
                            onGanti: (p) => setState(() => _periode = p),
                          ),
                          const SizedBox(height: 10),
                          // Saringannya menyebut nama kantong yang sama
                          // dengan kartu saldo di atasnya. Dua nama
                          // untuk satu kantong ("Bank" di sini, "Non-
                          // Cash" di atas) membuat orang mengira itu
                          // dua uang yang berbeda.
                          Wrap(
                            spacing: 8,
                            children: [
                              for (final (label, nilai) in [
                                ('Semua', null),
                                ('Cash', 'cash'),
                                ('Non-Cash', 'bank'),
                              ])
                                ChoiceChip(
                                  label: Text(label),
                                  selected: _saringan == nilai,
                                  onSelected: (_) =>
                                      setState(() => _saringan = nilai),
                                ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text('${_terlihat.length} pengeluaran',
                                  style: TextStyle(fontSize: 13, color: muted)),
                              Text('- ${rp.format(_total)}',
                                  style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      color: Color(0xFFEF4444))),
                            ],
                          ),
                          const SizedBox(height: 10),
                          if (_terlihat.isEmpty)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 40),
                              child: Center(
                                child: Text(
                                  'Belum ada pengeluaran yang dicatat.',
                                  style: TextStyle(color: muted),
                                ),
                              ),
                            )
                          else
                            for (final e in _terlihat)
                              _BarisPengeluaran(
                                biaya: e,
                                onHapus: bolehUbah ? () => _hapus(e) : null,
                              ),
                        ],
                      ),
                    ),
                  ),
      ),
    );
  }
}

class _KartuSaldo extends StatelessWidget {
  final String judul;
  final String nilai;
  final Color warna;

  const _KartuSaldo(
      {required this.judul, required this.nilai, required this.warna});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: KaataTheme.surfaceOf(context),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: warna.withOpacity(0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(judul,
              style:
                  TextStyle(fontSize: 12, color: KaataTheme.mutedOf(context))),
          const SizedBox(height: 4),
          Text(nilai,
              style: TextStyle(
                  fontSize: 16, fontWeight: FontWeight.bold, color: warna)),
        ],
      ),
    );
  }
}

class _BarisPengeluaran extends StatelessWidget {
  final Expense biaya;
  final VoidCallback? onHapus;

  const _BarisPengeluaran({required this.biaya, this.onHapus});

  @override
  Widget build(BuildContext context) {
    final rp =
        NumberFormat.currency(locale: 'id_ID', symbol: 'Rp ', decimalDigits: 0);
    final muted = KaataTheme.mutedOf(context);

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: KaataTheme.surfaceOf(context),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: KaataTheme.borderOf(context)),
      ),
      child: ListTile(
        // Notanya terlihat di sini, bukan cuma tersimpan.
        //
        // Dulu layar ini menggambar ikon yang sama untuk semua
        // pengeluaran, berbukti atau tidak — notanya terlihat di dialog
        // sebelum disimpan, lalu lenyap selamanya begitu tersimpan.
        // Yang memeriksa pengeluaran tidak punya cara melihatnya tanpa
        // membuka layar Saldo Finance.
        leading: biaya.receiptBase64 == null
            ? const Icon(Icons.receipt_long_outlined)
            : GestureDetector(
                onTap: () => bukaBuktiNota(
                    context, biaya.receiptBase64!, biaya.description),
                child: BuktiNotaThumb(base64Image: biaya.receiptBase64!),
              ),
        title: Text(biaya.description),
        subtitle: Text(
          '${DateFormat('dd/MM/yyyy HH:mm').format(biaya.createdAt.toWib())}'
          ' • ${biaya.labelSumberDana}'
          '${biaya.glCode != null ? ' • GL ${biaya.glCode}' : ''}'
          '${biaya.receiptBase64 != null ? ' • ada bukti' : ''}'
          '\n${biaya.createdBy}',
          style: TextStyle(fontSize: 11.5, color: muted),
        ),
        isThreeLine: true,
        trailing: Text('- ${rp.format(biaya.amount)}',
            style: const TextStyle(
                color: Color(0xFFEF4444), fontWeight: FontWeight.w600)),
        onLongPress: onHapus,
      ),
    );
  }
}
