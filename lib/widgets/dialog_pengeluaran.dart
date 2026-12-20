import '../utils/field_rules.dart';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../db/expense_repository.dart';
import '../models/expense.dart';
import '../models/expense_gl_account.dart';
import '../providers/auth_provider.dart';
import '../theme.dart';
import '../utils/gambar_unggah.dart';
import '../utils/pesan_galat.dart';
import '../widgets/app_toast.dart';
import '../widgets/dialog_actions.dart';
import '../utils/lebar_web.dart';
import '../utils/photo_picker.dart';
import '../utils/rupiah_input.dart';
import '../widgets/required_label.dart';

/// Dialog pencatat pengeluaran uang perusahaan — satu, dipakai bersama.
///
/// Dulu ia tinggal di dalam saldo_perusahaan_screen.dart sebagai kelas
/// privat. Menu Pengeluaran yang berdiri sendiri butuh dialog yang sama
/// persis, dan menyalinnya berarti dua formulir yang akan berbeda suatu
/// saat — satu mendapat kolom baru, satunya tidak, dan yang memakai
/// pintu yang salah tidak punya cara tahu kolom itu ada.

/// Mencatat pengeluaran yang dibayar dari uang perusahaan.
///
/// Kantongnya dipilih lebih dulu, sebelum nominalnya: batas nominal
/// mengikuti kantongnya, dan kotak yang berubah aturannya sesudah diisi
/// memaksa orang mengetik ulang.
///
/// Akun biayanya diambil dari daftar GL Pengeluaran milik restonya —
/// daftar yang sama dengan yang dipakai pengeluaran petty cash, supaya
/// laporan per akun tidak terbelah menurut dari kantong mana uangnya
/// diambil.
class DialogPengeluaran extends StatefulWidget {
  final String restoId;
  final List<ExpenseGlAccount> akunBiaya;
  final int saldoCash;
  final int saldoBank;

  const DialogPengeluaran({
    super.key,
    required this.restoId,
    required this.akunBiaya,
    required this.saldoCash,
    required this.saldoBank,
  });

  @override
  State<DialogPengeluaran> createState() => DialogPengeluaranState();
}

class DialogPengeluaranState extends State<DialogPengeluaran> {
  final _formKey = GlobalKey<FormState>();
  final _nominal = TextEditingController();
  final _keterangan = TextEditingController();
  final _repo = ExpenseRepository();

  /// 'cash' atau 'bank'. Tidak ada 'petty' di sini: kas kecil kasir
  /// dibelanjakan dari layar Saldo & Pengeluaran.
  String _sumber = 'bank';
  String? _glCode;
  Uint8List? _nota;
  bool _menyimpan = false;

  @override
  void initState() {
    super.initState();
    _glCode = widget.akunBiaya.isEmpty ? null : widget.akunBiaya.first.glCode;
  }

  @override
  void dispose() {
    _nominal.dispose();
    _keterangan.dispose();
    super.dispose();
  }

  int get _tersedia => _sumber == 'cash' ? widget.saldoCash : widget.saldoBank;

  String get _namaSumber => _sumber == 'cash' ? 'Saldo Cash' : 'Saldo Non-Cash';

  Future<void> _simpan() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _menyimpan = true);
    try {
      await _repo.create(Expense(
        id: '',
        restoId: widget.restoId,
        amount: parseRupiah(_nominal.text)!,
        description: _keterangan.text.trim(),
        glCode: _glCode,
        // Dikecilkan dulu, seperti tiap unggahan lain di aplikasi ini.
        //
        // Dialog ini dulu memanggil `base64Encode` mentah — satu-satunya
        // jalur yang melewatkannya. Foto kamera 12 MP masuk apa adanya,
        // lalu membengkak sepertiga lagi karena base64, dan ikut terbawa
        // tiap kali daftar pengeluaran dibaca.
        //
        // 1600 piksel, mutu 82: sama dengan bukti transfer, karena
        // tuntutannya sama — angka di nota harus tetap terbaca oleh mata
        // orang yang memeriksanya nanti.
        receiptBase64:
            _nota == null ? null : GambarUnggah.siapkan(_nota!, sisiMaks: 1600, mutu: 82),
        fundSource: _sumber,
        createdBy: context.read<AuthProvider>().user?.email ?? 'Finance',
        createdAt: DateTime.now(),
      ));
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on GambarDitolak catch (e) {
      // Kalimatnya memang ditulis untuk dibaca orang yang memegang
      // HP-nya — "Pakai JPG atau PNG" bisa ditindaklanjuti, sedangkan
      // "Terjadi gangguan sesaat" tidak.
      if (!mounted) return;
      showAppToast(context, e.pesan, isError: true);
      setState(() => _menyimpan = false);
    } catch (e) {
      if (!mounted) return;
      showAppToast(context, 'Gagal menyimpan: ${pesanGalat(e)}', isError: true);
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
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Catat Pengeluaran Perusahaan',
                          style: TextStyle(
                              fontSize: 17, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 4),
                      Text(
                        'Dipotong dari kantong yang dipilih, dan tercatat di '
                        'akun GL Pengeluaran yang disebut.',
                        style: TextStyle(fontSize: 12.5, color: muted),
                      ),
                      const SizedBox(height: 14),
                      DropdownButtonFormField<String>(
                        value: _sumber,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Sumber Dana',
                          isDense: true,
                        ),
                        items: [
                          // "Saldo Cash" dan "Saldo Non-Cash" — nama
                          // yang sama dengan di Total Saldo.
                          //
                          // Dulu "Saldo Bank Perusahaan" dan "Saldo
                          // Cash Perusahaan", sementara layar yang
                          // menampilkan angkanya menyebut keduanya
                          // "Saldo Cash" dan "Saldo Non-Cash". Dua nama
                          // untuk satu kantong membuat orang mengira
                          // itu dua uang yang berbeda.
                          DropdownMenuItem(
                            value: 'cash',
                            child: Text('Saldo Cash — '
                                '${rp.format(widget.saldoCash)}'),
                          ),
                          DropdownMenuItem(
                            value: 'bank',
                            child: Text('Saldo Non-Cash — '
                                '${rp.format(widget.saldoBank)}'),
                          ),
                        ],
                        onChanged: (v) => setState(() {
                          _sumber = v ?? 'bank';
                          // Nominalnya diperiksa ulang terhadap batas
                          // yang baru, bukan dibiarkan lolos dari
                          // pemeriksaan kantong sebelumnya.
                          _formKey.currentState?.validate();
                        }),
                      ),
                      const SizedBox(height: 12),
                      if (widget.akunBiaya.isEmpty)
                        const Text(
                          'Belum ada akun GL Pengeluaran. Tambahkan dulu di '
                          'Mapping GL Account.',
                          style: TextStyle(
                              fontSize: 12.5, color: Color(0xFFDC2626)),
                        )
                      else
                        DropdownButtonFormField<String>(
                          value: _glCode,
                          isExpanded: true,
                          decoration: InputDecoration(
                            label: requiredLabel('Akun Pengeluaran'),
                            isDense: true,
                          ),
                          items: [
                            for (final a in widget.akunBiaya)
                              DropdownMenuItem(
                                value: a.glCode,
                                child: Text('${a.glCode} — ${a.glName}',
                                    overflow: TextOverflow.ellipsis),
                              ),
                          ],
                          onChanged: (v) => setState(() => _glCode = v),
                          validator: (v) =>
                              v == null ? 'Pilih akun pengeluarannya' : null,
                        ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _nominal,
                        decoration: InputDecoration(
                          label: requiredLabel('Jumlah'),
                          prefixText: 'Rp ',
                        ),
                        keyboardType: TextInputType.number,
                        inputFormatters: [ThousandsInputFormatter()],
                        style: const TextStyle(fontWeight: FontWeight.bold),
                        validator: (v) {
                          final n = parseRupiah(v ?? '');
                          if (n == null || n <= 0) {
                            return 'Wajib diisi, angka > 0';
                          }
                          // Membelanjakan lebih dari yang dipegang
                          // membuat saldonya minus — angka yang tidak
                          // berarti apa-apa.
                          if (n > _tersedia) {
                            return 'Melebihi $_namaSumber '
                                '(maks ${rp.format(_tersedia)})';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        inputFormatters: batasPanjang(kNoteMaxLength),
                        controller: _keterangan,
                        decoration:
                            InputDecoration(label: requiredLabel('Keterangan')),
                        textCapitalization: TextCapitalization.sentences,
                        validator: (v) => (v ?? '').trim().isEmpty
                            ? 'Sebutkan pengeluarannya'
                            : null,
                      ),
                      const SizedBox(height: 14),
                      Text('Nota (opsional)',
                          style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: muted)),
                      const SizedBox(height: 8),
                      if (_nota == null)
                        OutlinedButton.icon(
                          onPressed: () async {
                            final dipilih = await pickProofPhoto(context);
                            if (dipilih != null && mounted) {
                              setState(() => _nota = dipilih);
                            }
                          },
                          icon:
                              const Icon(Icons.add_a_photo_outlined, size: 18),
                          label: const Text('Ambil Foto Nota'),
                        )
                      else
                        Row(
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: Image.memory(_nota!,
                                  width: 58, height: 58, fit: BoxFit.cover),
                            ),
                            const SizedBox(width: 10),
                            TextButton(
                              onPressed: () => setState(() => _nota = null),
                              child: const Text('Ganti'),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 18),
              DialogActions(
                confirmLabel: 'Simpan',
                busy: _menyimpan,
                onConfirm: _simpan,
                onCancel: () => Navigator.of(context).pop(false),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
