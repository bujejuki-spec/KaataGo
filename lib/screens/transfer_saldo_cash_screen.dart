import '../utils/field_rules.dart';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../db/cash_transfer_repository.dart';
import '../models/cash_transfer.dart';
import '../providers/auth_provider.dart';
import '../theme.dart';
import '../utils/akses_menu.dart';
import '../utils/id_time.dart';
import '../utils/lebar_web.dart';
import '../utils/gambar_unggah.dart';
import '../utils/pesan_galat.dart';
import '../utils/photo_picker.dart';
import '../utils/rupiah_input.dart';
import '../utils/saldo_merchant.dart';
import '../widgets/app_toast.dart';
import '../widgets/dialog_actions.dart';
import '../widgets/gambar_tersimpan.dart';
import '../widgets/required_label.dart';
import '../widgets/responsive.dart';
import '../widgets/tombol_menu_cangkang.dart';

/// Memindahkan uang tunai merchant ke rekening.
///
/// ── Kenapa ini bukan pengeluaran ─────────────────────────────────────
///
/// Uang yang disetor ke rekening tidak hilang: jumlah uang merchant
/// tidak berubah sepeser pun, cuma tempatnya yang pindah. Mencatatnya
/// sebagai pengeluaran akan menurunkan total saldonya untuk uang yang
/// masih utuh — dan yang membaca angkanya akan mengira ada uang yang
/// keluar.
///
/// Jadi ia dicatat apa adanya, dan Total Saldo mengurangkannya dari
/// kantong tunai lalu menambahkannya ke kantong non-tunai.
class TransferSaldoCashScreen extends StatefulWidget {
  const TransferSaldoCashScreen({super.key});

  @override
  State<TransferSaldoCashScreen> createState() =>
      _TransferSaldoCashScreenState();
}

class _TransferSaldoCashScreenState extends State<TransferSaldoCashScreen> {
  final _repo = CashTransferRepository();

  bool _memuat = true;
  String? _galat;
  String _restoId = '';

  SaldoMerchant _saldo = (
    cash: 0,
    nonCash: 0,
    masuk: 0,
    keluar: 0,
    keluarCash: 0,
    keluarNonCash: 0,
    perMetode: const {}
  );
  List<CashTransfer> _riwayat = const [];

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
      final saldo = await saldoMerchant(restoId);
      final riwayat = await _repo.untukResto(restoId);
      if (!mounted) return;
      setState(() {
        _saldo = saldo;
        _riwayat = riwayat;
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

  Future<void> _pindahkan() async {
    if (_restoId.isEmpty) return;
    final hasil = await showDialog<bool>(
      context: context,
      // Dialognya dibuka di navigator yang SAMA dengan yang
      // menutupnya. Lihat catatan di dialog_di_navigator_test.dart.
      useRootNavigator: false,
      builder: (_) =>
          DialogTransferSaldo(restoId: _restoId, saldoCash: _saldo.cash),
    );
    if (hasil == true) await _muat();
  }

  Future<void> _hapus(CashTransfer t) async {
    final rp =
        NumberFormat.currency(locale: 'id_ID', symbol: 'Rp ', decimalDigits: 0);
    final yakin = await showDialog<bool>(
      context: context,
      // Dialognya dibuka di navigator yang SAMA dengan yang
      // menutupnya. Lihat catatan di dialog_di_navigator_test.dart.
      useRootNavigator: false,
      builder: (d) => AlertDialog(
        title: const Text('Batalkan perpindahan?'),
        content: Text(
          '${rp.format(t.amount)} akan kembali dihitung sebagai saldo cash.',
        ),
        actions: [
          DialogActions(
            confirmLabel: 'Batalkan',
            destructive: true,
            onConfirm: () => Navigator.pop(d, true),
          ),
        ],
      ),
    );
    if (yakin != true) return;
    try {
      await _repo.hapus(t.id);
      await _muat();
    } catch (e) {
      if (mounted) showAppToast(context, pesanGalat(e), isError: true);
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
      'Transfer Saldo Cash',
      Scaffold(
        backgroundColor: KaataTheme.backgroundOf(context),
        appBar: AppBar(
          leading: const TombolMenuCangkang(),
          title: const Text('Transfer Saldo Cash'),
        ),
        floatingActionButton: bolehUbah
            ? FloatingActionButton.extended(
                onPressed: _memuat ? null : _pindahkan,
                icon: const Icon(Icons.swap_horiz),
                label: const Text('Pindahkan'),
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
                          // Arah perpindahannya digambar, bukan cuma
                          // ditulis: dua kotak dan satu panah di
                          // antaranya menjawab "dari mana ke mana"
                          // tanpa perlu dibaca.
                          Row(
                            children: [
                              Expanded(
                                child: _Kantong(
                                  judul: 'Saldo Cash',
                                  nilai: rp.format(_saldo.cash),
                                  warna: const Color(0xFF10B981),
                                ),
                              ),
                              Padding(
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 8),
                                child: Icon(Icons.arrow_forward,
                                    size: 18, color: muted),
                              ),
                              Expanded(
                                child: _Kantong(
                                  judul: 'Saldo Non-Cash',
                                  nilai: rp.format(_saldo.nonCash),
                                  warna: const Color(0xFF6366F1),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Text(
                            'Memindahkan uang tidak mengubah total saldo — '
                            'hanya tempatnya.',
                            style: TextStyle(fontSize: 12, color: muted),
                          ),
                          const SizedBox(height: 20),
                          Text('Riwayat',
                              style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.bold,
                                  color: muted)),
                          const SizedBox(height: 10),
                          if (_riwayat.isEmpty)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 40),
                              child: Center(
                                child: Text(
                                  'Belum ada perpindahan yang dicatat.',
                                  style: TextStyle(color: muted),
                                ),
                              ),
                            )
                          else
                            for (final t in _riwayat)
                              _BarisTransfer(
                                transfer: t,
                                onHapus: bolehUbah ? () => _hapus(t) : null,
                              ),
                        ],
                      ),
                    ),
                  ),
      ),
    );
  }
}

class _Kantong extends StatelessWidget {
  final String judul;
  final String nilai;
  final Color warna;

  const _Kantong(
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
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(nilai,
                style: TextStyle(
                    fontSize: 16, fontWeight: FontWeight.bold, color: warna)),
          ),
        ],
      ),
    );
  }
}

class _BarisTransfer extends StatelessWidget {
  final CashTransfer transfer;
  final VoidCallback? onHapus;

  const _BarisTransfer({required this.transfer, this.onHapus});

  @override
  Widget build(BuildContext context) {
    final rp =
        NumberFormat.currency(locale: 'id_ID', symbol: 'Rp ', decimalDigits: 0);
    final muted = KaataTheme.mutedOf(context);
    final adaBukti =
        transfer.proofBase64 != null && transfer.proofBase64!.isNotEmpty;

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: KaataTheme.surfaceOf(context),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: KaataTheme.borderOf(context)),
      ),
      child: ListTile(
        leading: const Icon(Icons.swap_horiz),
        title: Text(rp.format(transfer.amount),
            style: const TextStyle(fontWeight: FontWeight.bold)),
        // Siapa yang memindahkan disebut di tiap baris, bukan
        // disembunyikan di balik ketukan: itu satu-satunya hal yang
        // dicari orang saat membuka riwayat ini.
        subtitle: Text(
          '${DateFormat('dd/MM/yyyy HH:mm').format(transfer.createdAt.toWib())}'
          ' • ${transfer.createdBy}'
          '${transfer.note != null && transfer.note!.isNotEmpty ? '\n${transfer.note}' : ''}'
          '${adaBukti ? '' : '\nTanpa bukti transfer'}',
          style: TextStyle(fontSize: 11.5, color: muted),
        ),
        isThreeLine: true,
        trailing: adaBukti
            ? SizedBox(
                width: 44,
                height: 44,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: GambarTersimpan(
                    base64: transfer.proofBase64,
                    ember: 'cash-transfers',
                    fit: BoxFit.cover,
                    kosong: '',
                  ),
                ),
              )
            : null,
        onLongPress: onHapus,
      ),
    );
  }
}

/// Formulir pemindahan — publik supaya bisa diuji sendiri.
///
/// Dibuat publik setelah baris bukti transfernya dilaporkan "tidak
/// ada" padahal terpasang di kode: di build rilis, widget yang melempar
/// saat dibangun digambar sebagai kotak kosong, dan tidak ada cara
/// membedakannya dari widget yang memang tidak ditulis kecuali dengan
/// merendernya di dalam tes.
class DialogTransferSaldo extends StatefulWidget {
  final String restoId;
  final int saldoCash;

  const DialogTransferSaldo(
      {super.key, required this.restoId, required this.saldoCash});

  @override
  State<DialogTransferSaldo> createState() => _DialogTransferState();
}

class _DialogTransferState extends State<DialogTransferSaldo> {
  final _formKey = GlobalKey<FormState>();
  final _nominal = TextEditingController();
  final _catatan = TextEditingController();
  Uint8List? _bukti;
  bool _menyimpan = false;

  @override
  void dispose() {
    _nominal.dispose();
    _catatan.dispose();
    super.dispose();
  }

  Future<void> _ambilBukti() async {
    final dipilih = await pickProofPhoto(context);
    if (dipilih != null && mounted) setState(() => _bukti = dipilih);
  }

  Future<void> _simpan() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _menyimpan = true);
    try {
      await CashTransferRepository().buat(CashTransfer(
        id: '',
        restoId: widget.restoId,
        amount: parseRupiah(_nominal.text)!,
        note: _catatan.text.trim(),
        proofBase64: _bukti == null
            ? null
            : GambarUnggah.siapkan(_bukti!, sisiMaks: 1600, mutu: 82),
        createdBy:
            context.read<AuthProvider>().user?.email ?? 'Tidak diketahui',
        createdAt: DateTime.now(),
      ));
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      showAppToast(context, pesanGalat(e), isError: true);
      setState(() => _menyimpan = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final rp =
        NumberFormat.currency(locale: 'id_ID', symbol: 'Rp ', decimalDigits: 0);
    final muted = KaataTheme.mutedOf(context);

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      insetPadding: insetDialogWeb(context),
      // Lebarnya dipatok, supaya isinya tidak melebar mengikuti teks
      // terpanjang di dalamnya.
      child: SizedBox(
        width: 340,
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Form(
            key: _formKey,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Transfer Saldo Cash',
                      style:
                          TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
                  const SizedBox(height: 4),
                  Text('Dari Saldo Cash ke Saldo Non-Cash',
                      style: TextStyle(fontSize: 12.5, color: muted)),
                  const SizedBox(height: 16),
                  Text('Saldo Cash: ${rp.format(widget.saldoCash)}',
                      style: TextStyle(fontSize: 12.5, color: muted)),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: _nominal,
                    keyboardType: TextInputType.number,
                    inputFormatters: [ThousandsInputFormatter()],
                    decoration: InputDecoration(
                      label: requiredLabel('Nominal'),
                      prefixText: 'Rp ',
                    ),
                    validator: (v) {
                      final n = parseRupiah(v ?? '');
                      if (n == null || n <= 0) return 'Wajib diisi, angka > 0';
                      // Memindahkan lebih dari yang dipegang akan membuat
                      // saldo tunai berbunyi minus — angka yang tidak
                      // mungkin, dan yang membacanya akan mengira
                      // aplikasinya rusak.
                      if (n > widget.saldoCash) {
                        return 'Melebihi Saldo Cash '
                            '(maks ${rp.format(widget.saldoCash)})';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 14),
                  // Bukti transfer DI ATAS kolom catatan.
                  //
                  // Di bawahnya ia terdorong keluar layar begitu papan
                  // ketik terbuka di ponsel — dan yang tidak terlihat
                  // sama saja dengan tidak ada. Tombolnya memang sudah
                  // terpasang sejak awal, cuma di bawah lipatan.
                  //
                  // Opsionalnya ditulis terang-terangan: tombol tanpa
                  // keterangan membuat orang mengira ia wajib, lalu
                  // membatalkan pencatatan karena belum sempat memfoto.
                  // Wrap, BUKAN Row.
                  //
                  // Di dalam Row, tombolnya melempar "BoxConstraints
                  // forces an infinite width" saat tata letak — dan di
                  // build rilis widget yang melempar digambar sebagai
                  // KOTAK KOSONG. Barisnya terpasang di kode sejak
                  // awal, tapi yang terlihat orang cuma ruang kosong,
                  // dan bukti transfernya dilaporkan "tidak ada" dua
                  // kali sebelum penyebabnya ketemu.
                  //
                  // Wrap juga yang benar di sini: pada dialog sempit,
                  // pratinjau + tombol + keterangan turun ke baris
                  // kedua alih-alih meluber.
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 10,
                    runSpacing: 8,
                    children: [
                      if (_bukti != null) ...[
                        ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: Image.memory(_bukti!,
                              width: 44, height: 44, fit: BoxFit.cover),
                        ),
                        const SizedBox(width: 10),
                      ],
                      OutlinedButton.icon(
                        onPressed: _menyimpan ? null : _ambilBukti,
                        icon: const Icon(Icons.attach_file, size: 18),
                        label: Text(
                            _bukti == null ? 'Bukti transfer' : 'Ganti bukti'),
                      ),
                      Text(
                        _bukti == null ? 'Opsional' : 'Terlampir',
                        style: TextStyle(fontSize: 12, color: muted),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    inputFormatters: batasPanjang(kNoteMaxLength),
                    controller: _catatan,
                    decoration: const InputDecoration(
                      labelText: 'Catatan (opsional)',
                      hintText: 'mis. setor ke BCA 1234',
                    ),
                  ),
                  const SizedBox(height: 16),
                  DialogActions(
                    confirmLabel: _menyimpan ? 'Menyimpan…' : 'Pindahkan',
                    onConfirm: _menyimpan ? null : _simpan,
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
