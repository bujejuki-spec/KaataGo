import 'package:flutter/material.dart';
import '../utils/field_rules.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../db/nomor_pks_repository.dart';
import '../db/restaurant_repository.dart';
import '../models/nomor_pks.dart';
import '../models/restaurant.dart';
import '../theme.dart';
import '../utils/pesan_galat.dart';
import '../widgets/app_toast.dart';
import '../widgets/dialog_actions.dart';
import '../widgets/kotak_cari.dart';
import '../widgets/responsive.dart';

/// Penomoran PKS (Perjanjian Kerja Sama), milik KaataGo Admin.
///
/// ── Kenapa nomornya didaftar, bukan cuma dibuat ─────────────────────
///
/// Tombol yang cuma mengeluarkan nomor lalu melupakannya membuat
/// pertanyaan "PKS Kopi Maman nomornya berapa" tidak punya jawaban di
/// dalam aplikasi — dan yang menjawabnya kemudian menebak dari folder
/// berkas, atau menerbitkan nomor kedua untuk perjanjian yang sama.
///
/// ── Dan kenapa tidak ada tombol hapus ───────────────────────────────
///
/// Nomor yang sudah keluar dari aplikasi mungkin sudah tertulis di
/// dokumen, sudah dikirim, sudah ditandatangani. Yang salah terbit
/// dibatalkan — tercatat, berikut alasannya — dan nomornya tidak dipakai
/// ulang. Dipakai ulang, dua perjanjian berbeda berbagi satu nomor.
class SuperAdminPksScreen extends StatefulWidget {
  const SuperAdminPksScreen({super.key});

  @override
  State<SuperAdminPksScreen> createState() => _SuperAdminPksScreenState();
}

class _SuperAdminPksScreenState extends State<SuperAdminPksScreen> {
  final _repo = NomorPksRepository();
  final _cari = TextEditingController();

  List<NomorPks> _daftar = const [];
  List<Restaurant> _merchant = const [];
  bool _memuat = true;
  String? _galat;
  String _kata = '';

  @override
  void initState() {
    super.initState();
    _muat();
  }

  @override
  void dispose() {
    _cari.dispose();
    super.dispose();
  }

  Future<void> _muat() async {
    setState(() {
      _memuat = true;
      _galat = null;
    });
    try {
      // Daftar merchant dimuat sekalian: dialog terbitkan
      // membutuhkannya, dan memuatnya di sana berarti dialog yang
      // terbuka dengan daftar kosong selama sedetik — tepat saat orang
      // sudah siap memilih.
      final hasil = await _repo.semua();
      final resto = await RestaurantRepository().getAllActive();
      if (!mounted) return;
      setState(() {
        _daftar = hasil;
        _merchant = resto;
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

  List<NomorPks> get _terlihat {
    final k = _kata.trim().toLowerCase();
    if (k.isEmpty) return _daftar;
    return [
      for (final n in _daftar)
        if (n.nomor.toLowerCase().contains(k) ||
            n.namaMerchant.toLowerCase().contains(k) ||
            (n.catatan ?? '').toLowerCase().contains(k))
          n,
    ];
  }

  /// Nomor yang AKAN terbit berikutnya, diperagakan.
  ///
  /// Diturunkan dari daftar yang sudah ada, bukan dengan memanggil
  /// server: memanggil server untuk memperagakannya berarti dua
  /// pertanyaan untuk satu layar, dan yang kedua mudah dikira sudah
  /// menerbitkan nomornya.
  ///
  /// Yang batal ikut dihitung. Nomornya sudah pernah keluar.
  String get _berikutnya {
    final tahun = DateTime.now().year;
    var urut = 0;
    var global = 0;
    for (final n in _daftar) {
      if (n.tahun == tahun && n.urut > urut) urut = n.urut;
      if (n.urutGlobal > global) global = n.urutGlobal;
    }
    final a = (urut + 1).toString().padLeft(4, '0');
    final b = (global + 1).toString().padLeft(4, '0');
    return '$a/PKS-KTG/$b/$tahun';
  }

  Future<void> _salin(String nomor) async {
    await Clipboard.setData(ClipboardData(text: nomor));
    if (!mounted) return;
    AppToast.show(context, 'Nomor $nomor disalin.');
  }

  Future<void> _terbitkan() async {
    if (_merchant.isEmpty) {
      AppToast.show(context, 'Daftar merchant belum termuat.', isError: true);
      return;
    }
    final hasil = await showDialog<NomorPks>(
      context: context,
      useRootNavigator: false,
      builder: (_) => _DialogTerbitkan(merchant: _merchant, repo: _repo),
    );
    if (hasil == null || !mounted) return;
    setState(() => _daftar = [hasil, ..._daftar]);
    await _tampilkanHasil(hasil);
  }

  /// Nomor yang baru terbit, ditampilkan besar dengan tombol salin.
  ///
  /// Nomor PKS dipakai dengan cara diketik ke dokumen. Ditampilkan
  /// sebagai satu baris toast yang hilang tiga detik kemudian, yang
  /// menerbitkannya harus mencarinya lagi di daftar — dan empat belas
  /// karakter bergaris miring adalah hal yang paling mudah salah
  /// diketik ulang.
  Future<void> _tampilkanHasil(NomorPks n) async {
    await showDialog<void>(
      context: context,
      useRootNavigator: false,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Nomor PKS terbit', style: TextStyle(fontSize: 16)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SelectableText(
              n.nomor,
              style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  fontFamily: 'monospace'),
            ),
            const SizedBox(height: 8),
            Text('untuk ${n.namaMerchant}',
                style: TextStyle(
                    fontSize: 12.5, color: KaataTheme.mutedOf(dialogContext))),
          ],
        ),
        actionsAlignment: MainAxisAlignment.center,
        actions: [
          DialogActions(
            confirmLabel: 'Salin nomor',
            onConfirm: () {
              Navigator.pop(dialogContext);
              _salin(n.nomor);
            },
            cancelLabel: 'Tutup',
          ),
        ],
      ),
    );
  }

  Future<void> _batalkan(NomorPks n) async {
    final alasan = TextEditingController();
    final jadi = await showDialog<bool>(
      context: context,
      useRootNavigator: false,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title:
            Text('Batalkan ${n.nomor}?', style: const TextStyle(fontSize: 16)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Nomornya tetap tercatat dan TIDAK dipakai ulang — nomor '
              'yang sudah keluar mungkin sudah tertulis di dokumen. '
              'Nomor PKS berikutnya tetap melanjutkan urutannya.',
              style: TextStyle(fontSize: 12.5, height: 1.4),
            ),
            const SizedBox(height: 12),
            TextField(
              inputFormatters: batasPanjang(kNoteMaxLength),
              controller: alasan,
              autofocus: true,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Alasan pembatalan',
                hintText: 'Salah merchant, PKS tidak dilanjutkan, …',
              ),
            ),
          ],
        ),
        actionsAlignment: MainAxisAlignment.center,
        actions: [
          DialogActions(
            confirmLabel: 'Batalkan nomor',
            destructive: true,
            onConfirm: () => Navigator.pop(dialogContext, true),
          ),
        ],
      ),
    );
    final teks = alasan.text.trim();
    alasan.dispose();
    if (jadi != true || !mounted) return;
    if (teks.isEmpty) {
      AppToast.show(context, 'Alasan pembatalan harus diisi.', isError: true);
      return;
    }
    try {
      final baru = await _repo.batalkan(n.id, teks);
      if (!mounted) return;
      setState(() => _daftar = [
            for (final x in _daftar) x.id == baru.id ? baru : x,
          ]);
      AppToast.show(context, '${baru.nomor} dibatalkan.');
    } catch (e) {
      if (!mounted) return;
      AppToast.show(context, pesanGalat(e), isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final muted = KaataTheme.mutedOf(context);
    return Scaffold(
      backgroundColor: KaataTheme.backgroundOf(context),
      appBar: AppBar(title: const Text('Nomor PKS')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _memuat ? null : _terbitkan,
        icon: const Icon(Icons.add),
        label: const Text('Terbitkan'),
      ),
      body: RefreshIndicator(
        onRefresh: _muat,
        child: ResponsiveCenter(
          child: Column(
            children: [
              // Nomor berikutnya dipajang di atas, bukan disimpan
              // sebagai kejutan di dalam dialog. Yang menyiapkan
              // dokumen sering perlu tahu nomornya sebelum
              // menerbitkannya.
              Container(
                width: double.infinity,
                margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: KaataTheme.borderOf(context)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Nomor berikutnya',
                        style: TextStyle(fontSize: 11.5, color: muted)),
                    const SizedBox(height: 4),
                    SelectableText(
                      _memuat ? '…' : _berikutnya,
                      style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                          fontFamily: 'monospace'),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Belum diterbitkan — baru keluar setelah Terbitkan '
                      'ditekan dan merchantnya dipilih.',
                      style:
                          TextStyle(fontSize: 11, color: muted, height: 1.35),
                    ),
                  ],
                ),
              ),
              KotakCari(
                controller: _cari,
                petunjuk: 'Cari nomor, merchant, atau catatan',
                onUbah: (v) => setState(() => _kata = v),
              ),
              Expanded(child: _isi()),
            ],
          ),
        ),
      ),
    );
  }

  Widget _isi() {
    if (_memuat) return const Center(child: CircularProgressIndicator());
    if (_galat != null) {
      return ListView(
        padding: const EdgeInsets.all(24),
        children: [Text(_galat!, textAlign: TextAlign.center)],
      );
    }
    final daftar = _terlihat;
    if (daftar.isEmpty) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(24, 40, 24, 24),
        children: [
          Text(
            _daftar.isEmpty
                ? 'Belum ada nomor PKS yang diterbitkan.'
                : 'Tidak ada yang cocok dengan pencarian itu.',
            textAlign: TextAlign.center,
            style: TextStyle(color: KaataTheme.mutedOf(context), fontSize: 13),
          ),
        ],
      );
    }
    final tanggal = DateFormat('dd MMM yyyy, HH:mm', 'id_ID');
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
      itemCount: daftar.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (context, i) {
        final n = daftar[i];
        final muted = KaataTheme.mutedOf(context);
        return Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: KaataTheme.borderOf(context)),
          ),
          child: ListTile(
            title: Text(
              n.nomor,
              style: TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.bold,
                fontFamily: 'monospace',
                // Yang batal dicoret, bukan disembunyikan. Disembunyikan,
                // nomor yang melompat di daftar terlihat seperti nomor
                // yang hilang.
                decoration: n.batal ? TextDecoration.lineThrough : null,
                color: n.batal ? muted : null,
              ),
            ),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 2),
                Text(n.namaMerchant, style: const TextStyle(fontSize: 12.5)),
                Text(
                  '${tanggal.format(n.diterbitkanPada)}'
                  '${n.diterbitkanOleh == null ? '' : ' · ${n.diterbitkanOleh}'}',
                  style: TextStyle(fontSize: 11, color: muted),
                ),
                if (n.catatan != null)
                  Text(n.catatan!,
                      style: TextStyle(fontSize: 11, color: muted)),
                if (n.batal)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text('Dibatalkan — ${n.alasanBatal}',
                        style: const TextStyle(
                            fontSize: 11, color: Color(0xFFDC2626))),
                  ),
              ],
            ),
            trailing: PopupMenuButton<String>(
              itemBuilder: (_) => [
                const PopupMenuItem(value: 'salin', child: Text('Salin nomor')),
                if (!n.batal)
                  const PopupMenuItem(
                      value: 'batal', child: Text('Batalkan nomor')),
              ],
              onSelected: (v) {
                if (v == 'salin') _salin(n.nomor);
                if (v == 'batal') _batalkan(n);
              },
            ),
          ),
        );
      },
    );
  }
}

/// Memilih merchant, lalu menerbitkan nomornya di server.
class _DialogTerbitkan extends StatefulWidget {
  final List<Restaurant> merchant;
  final NomorPksRepository repo;

  const _DialogTerbitkan({required this.merchant, required this.repo});

  @override
  State<_DialogTerbitkan> createState() => _DialogTerbitkanState();
}

class _DialogTerbitkanState extends State<_DialogTerbitkan> {
  String? _restoId;
  final _catatan = TextEditingController();
  bool _sibuk = false;

  @override
  void dispose() {
    _catatan.dispose();
    super.dispose();
  }

  Future<void> _simpan() async {
    final id = _restoId;
    if (id == null) return;
    setState(() => _sibuk = true);
    try {
      final hasil = await widget.repo.terbitkan(
        restoId: id,
        catatan: _catatan.text.trim().isEmpty ? null : _catatan.text.trim(),
      );
      if (!mounted) return;
      Navigator.pop(context, hasil);
    } catch (e) {
      if (!mounted) return;
      setState(() => _sibuk = false);
      AppToast.show(context, pesanGalat(e), isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final urut = [...widget.merchant]
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: const Text('Terbitkan nomor PKS', style: TextStyle(fontSize: 16)),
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
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              DropdownButtonFormField<String>(
                value: _restoId,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Merchant'),
                items: [
                  for (final r in urut)
                    DropdownMenuItem(
                        value: r.id,
                        child: Text(r.name, overflow: TextOverflow.ellipsis)),
                ],
                onChanged: _sibuk ? null : (v) => setState(() => _restoId = v),
              ),
              const SizedBox(height: 12),
              TextField(
                inputFormatters: batasPanjang(kNoteMaxLength),
                controller: _catatan,
                enabled: !_sibuk,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Catatan (opsional)',
                  hintText: 'Perpanjangan, addendum, …',
                ),
              ),
              const SizedBox(height: 10),
              Text(
                'Nomornya dibuat server saat tombol ini ditekan, dan '
                'langsung terpakai. Tidak ada tombol hapus — yang salah '
                'terbit dibatalkan, dan nomornya tidak dipakai ulang.',
                style: TextStyle(
                    fontSize: 11,
                    height: 1.4,
                    color: KaataTheme.mutedOf(context)),
              ),
            ],
          ),
        ),
      ),
      actionsAlignment: MainAxisAlignment.center,
      actions: [
        DialogActions(
          confirmLabel: 'Terbitkan',
          busy: _sibuk,
          onConfirm: _restoId == null ? null : _simpan,
        ),
      ],
    );
  }
}
