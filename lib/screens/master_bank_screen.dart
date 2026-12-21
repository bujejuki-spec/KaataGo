import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../db/bank_repository.dart';
import '../theme.dart';
import '../utils/pesan_galat.dart';
import '../widgets/app_toast.dart';
import '../widgets/dialog_actions.dart';
import '../widgets/kotak_cari.dart';
import '../widgets/required_label.dart';

/// Master Bank — daftar bank yang ditawarkan ke seluruh merchant.
///
/// ── Kenapa ada di sini, bukan di kode ────────────────────────────────
///
/// Daftar bank berubah karena merger, ganti nama, dan bank baru — bukan
/// karena aplikasinya berubah. Selama daftarnya tertanam di APK, satu
/// bank berganti nama berarti rilis baru, dan tiap merchant harus
/// memasang ulang sebelum bisa memilihnya.
///
/// ── Hapus aman, dan alurnya memang begitu ────────────────────────────
///
/// Rekening merchant menyimpan NAMA banknya, bukan tautan ke baris ini,
/// dan `daftarBankUntuk` menyisipkan nama tersimpan yang tidak ada di
/// daftar — jadi menyunting rekening lama tidak diam-diam mengganti
/// banknya. Mengosongkan master lalu menariknya ulang dengan Get Latest
/// adalah cara yang dimaksudkan untuk menyegarkan seluruh daftar.
///
/// Sakelar "ditawarkan" tetap ada untuk hal yang berbeda: bank yang
/// sudah tidak dilayani tapi masih ingin terlihat di master.
class MasterBankScreen extends StatefulWidget {
  const MasterBankScreen({super.key});

  @override
  State<MasterBankScreen> createState() => _MasterBankScreenState();
}

class _MasterBankScreenState extends State<MasterBankScreen> {
  final _repo = BankRepository();
  final _cari = TextEditingController();

  List<Map<String, dynamic>> _daftar = const [];
  bool _memuat = true;
  bool _menyegarkan = false;
  String? _galat;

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
      final rows = await _repo.semua();
      if (!mounted) return;
      setState(() {
        _daftar = rows;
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

  List<Map<String, dynamic>> get _terlihat {
    final kata = _cari.text.trim().toLowerCase();
    if (kata.isEmpty) return _daftar;
    return _daftar.where((b) {
      final nama = (b['nama'] as String? ?? '').toLowerCase();
      final sandi = (b['sandi'] as String? ?? '').toLowerCase();
      final bic = (b['bic'] as String? ?? '').toLowerCase();
      return nama.contains(kata) || sandi.contains(kata) || bic.contains(kata);
    }).toList();
  }

  /// Menarik daftar terbaru dari sumber luar.
  ///
  /// Bank Indonesia dan OJK tidak menyediakan API — sumber resminya
  /// spreadsheet OJK yang diunduh orang. Yang dipanggil di sini adalah
  /// sumber yang menyalin daftar itu, dan alamatnya bisa diganti lewat
  /// rahasia BANK_SOURCE_URL tanpa menyentuh aplikasi.
  ///
  /// Tidak pernah menghapus. Yang tidak ada lagi di sumber dilaporkan,
  /// tidak dibuang — sumber yang sedang rusak akan terbaca sebagai
  /// "bank-bank ini hilang", dan menurutinya berarti membuang bank yang
  /// masih dipakai rekening merchant yang berjalan.
  Future<void> _getLatest() async {
    setState(() => _menyegarkan = true);
    final toast = AppToast.of(context);
    try {
      final res = await Supabase.instance.client.functions
          .invoke('sync-bank-codes', body: const {});
      final data = Map<String, dynamic>.from(res.data as Map);

      if (data['error'] != null) {
        toast.show('Gagal: ${data['error']}', isError: true);
        return;
      }

      final ditambah = (data['ditambah'] as List?) ?? const [];
      final diperbarui = (data['diperbarui'] as List?) ?? const [];
      final hilang = (data['tak_ada_di_sumber'] as List?) ?? const [];

      await _muat();
      if (!mounted) return;
      await _tampilkanRingkasan(
        dibaca: data['dibaca'] as int? ?? 0,
        ditambah: ditambah.map((e) => e.toString()).toList(),
        diperbarui: diperbarui.map((e) => Map<String, dynamic>.from(e as Map)).toList(),
        hilang: hilang.map((e) => e.toString()).toList(),
        sumber: data['sumber'] as String? ?? '-',
      );
    } catch (e) {
      toast.show(pesanGalat(e), isError: true);
    } finally {
      if (mounted) setState(() => _menyegarkan = false);
    }
  }

  Future<void> _tampilkanRingkasan({
    required int dibaca,
    required List<String> ditambah,
    required List<Map<String, dynamic>> diperbarui,
    required List<String> hilang,
    required String sumber,
  }) async {
    await showDialog<void>(
      context: context,
      useRootNavigator: false,
      builder: (ctx) => AlertDialog(
        title: const Text('Hasil Get Latest'),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('$dibaca bank terbaca dari sumber.'),
                const SizedBox(height: 10),
                _blok('Ditambahkan (${ditambah.length})', ditambah),
                _blok(
                  'Kodenya diperbarui (${diperbarui.length})',
                  diperbarui
                      .map((d) => '${d['nama']}: ${d['dari']} → ${d['jadi']}')
                      .toList(),
                ),
                // Dilaporkan, bukan dihapus — sengaja.
                _blok('Ada di master tapi tidak di sumber (${hilang.length})',
                    hilang),
                const SizedBox(height: 10),
                Text('Sumber: $sumber',
                    style: TextStyle(
                        fontSize: 11, color: KaataTheme.mutedOf(ctx))),
              ],
            ),
          ),
        ),
        // Satu tombol saja: ini pemberitahuan, bukan pilihan. Tidak
        // lewat DialogActions — ia selalu menggambar tombol kedua, dan
        // label kosong jadi tombol kosong yang bisa diketuk.
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Tutup')),
        ],
      ),
    );
  }

  Widget _blok(String judul, List<String> isi) {
    if (isi.isEmpty) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text('$judul — tidak ada',
            style: TextStyle(fontSize: 12, color: KaataTheme.mutedOf(context))),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(judul,
              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12)),
          for (final b in isi)
            Padding(
              padding: const EdgeInsets.only(left: 8, top: 2),
              child: Text('• $b', style: const TextStyle(fontSize: 12)),
            ),
        ],
      ),
    );
  }

  Future<void> _sunting([Map<String, dynamic>? ada]) async {
    final nama = TextEditingController(text: ada?['nama'] as String? ?? '');
    final sandi = TextEditingController(text: ada?['sandi'] as String? ?? '');
    final bic = TextEditingController(text: ada?['bic'] as String? ?? '');
    var aktif = ada?['aktif'] as bool? ?? true;
    final formKey = GlobalKey<FormState>();

    final simpan = await showDialog<bool>(
      context: context,
      useRootNavigator: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text(ada == null ? 'Tambah Bank' : 'Ubah Bank'),
          content: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: nama,
                  decoration: InputDecoration(label: requiredLabel('Nama')),
                  maxLength: 60,
                  validator: (v) => (v == null || v.trim().isEmpty)
                      ? 'Namanya wajib diisi'
                      : null,
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: sandi,
                  decoration: const InputDecoration(
                    labelText: 'Sandi (3 digit, boleh kosong)',
                    helperText: 'Kosongkan kalau belum terverifikasi',
                  ),
                  keyboardType: TextInputType.number,
                  maxLength: 3,
                  validator: (v) {
                    final s = v?.trim() ?? '';
                    if (s.isEmpty) return null;
                    return RegExp(r'^[0-9]{3}$').hasMatch(s)
                        ? null
                        : 'Sandi bank tepat 3 angka';
                  },
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: bic,
                  decoration: const InputDecoration(
                      labelText: 'BIC / SWIFT (boleh kosong)'),
                  maxLength: 11,
                  textCapitalization: TextCapitalization.characters,
                ),
                const SizedBox(height: 6),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Ditawarkan ke merchant'),
                  value: aktif,
                  onChanged: (v) => setLocal(() => aktif = v),
                ),
              ],
            ),
          ),
          actionsAlignment: MainAxisAlignment.center,
          actions: [
            DialogActions(
              confirmLabel: 'Simpan',
              onConfirm: () {
                if (formKey.currentState!.validate()) Navigator.pop(ctx, true);
              },
            ),
          ],
        ),
      ),
    );

    if (simpan != true || !mounted) return;
    final toast = AppToast.of(context);
    try {
      await _repo.simpan(
        id: ada?['id'] as String?,
        nama: nama.text,
        sandi: sandi.text,
        bic: bic.text,
        aktif: aktif,
      );
      await _muat();
      toast.show('Tersimpan');
    } catch (e) {
      toast.show(pesanGalat(e), isError: true);
    }
  }

  Future<void> _hapus(Map<String, dynamic> b) async {
    final nama = b['nama'] as String? ?? '-';
    final yakin = await showDialog<bool>(
      context: context,
      useRootNavigator: false,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus bank?'),
        content: Text(
          '$nama dihapus dari master dan berhenti ditawarkan ke semua '
          'merchant.\n\nRekening yang sudah terlanjur memakai bank ini '
          'tidak rusak dan tetap bisa disunting.',
        ),
        actionsAlignment: MainAxisAlignment.center,
        actions: [
          DialogActions(
            confirmLabel: 'Hapus',
            destructive: true,
            onConfirm: () => Navigator.pop(ctx, true),
          ),
        ],
      ),
    );
    if (yakin != true || !mounted) return;

    final toast = AppToast.of(context);
    try {
      await _repo.hapus(b['id'] as String);
      await _muat();
      toast.show('$nama dihapus');
    } catch (e) {
      toast.show(pesanGalat(e), isError: true);
    }
  }

  /// Mengosongkan seluruh master, biasanya tepat sebelum Get Latest.
  ///
  /// Dikonfirmasi berikut jumlahnya: yang mengetuk ikon tong sampah di
  /// app bar belum tentu bermaksud menghapus empat puluh lima baris
  /// sekaligus.
  Future<void> _kosongkan() async {
    final yakin = await showDialog<bool>(
      context: context,
      useRootNavigator: false,
      builder: (ctx) => AlertDialog(
        title: const Text('Kosongkan master?'),
        content: Text(
          '${_daftar.length} bank dihapus. Sampai Get Latest dijalankan, '
          'merchant TIDAK bisa memilih bank di layar rekening — tidak ada '
          'daftar cadangan di aplikasi.\n\nRekening yang sudah ada tidak '
          'rusak.',
        ),
        actionsAlignment: MainAxisAlignment.center,
        actions: [
          DialogActions(
            confirmLabel: 'Kosongkan',
            destructive: true,
            onConfirm: () => Navigator.pop(ctx, true),
          ),
        ],
      ),
    );
    if (yakin != true || !mounted) return;

    final toast = AppToast.of(context);
    try {
      final n = await _repo.kosongkan();
      await _muat();
      toast.show('$n bank dihapus — jalankan Get Latest untuk mengisinya');
    } catch (e) {
      toast.show(pesanGalat(e), isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final aktif = _daftar.where((b) => b['aktif'] == true).length;
    final berkode =
        _daftar.where((b) => (b['sandi'] as String? ?? '').isNotEmpty).length;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Master Bank'),
        actions: [
          // Get Latest ikut ke sini, bukan berdampingan dengan kotak
          // cari.
          //
          // Sebagai tombol berlabel di sebelah kotak cari, ia memakan
          // hampir seluruh baris: di layar 360px medan carinya tinggal
          // 83px — cukup untuk ikon kacanya saja, teks petunjuknya
          // terpotong habis — dan di layar yang lebih sempit tombolnya
          // sendiri terdorong keluar sampai tidak terlihat sama sekali.
          //
          // Tidak ada galat yang muncul untuk itu: Row memang mengecilkan
          // yang bisa dikecilkan lebih dulu, dan yang hilang paling akhir
          // justru yang paling dicari orang.
          IconButton(
            tooltip: 'Get Latest — tarik daftar terbaru',
            icon: _menyegarkan
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.cloud_download_outlined),
            onPressed: _menyegarkan ? null : _getLatest,
          ),
          IconButton(
            tooltip: 'Tambah bank',
            icon: const Icon(Icons.add),
            onPressed: () => _sunting(),
          ),
          IconButton(
            tooltip: 'Kosongkan master',
            icon: const Icon(Icons.delete_sweep_outlined),
            onPressed: _daftar.isEmpty ? null : _kosongkan,
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            // Lebar penuh, tidak berbagi baris dengan apa pun.
            //
            // Kotak cari yang berbagi baris dengan sebuah tombol selalu
            // kalah: Row mengecilkan yang bisa dikecilkan, dan yang
            // bisa dikecilkan adalah medan teksnya.
            KotakCari(
              controller: _cari,
              petunjuk: 'Cari nama, sandi, atau BIC',
              onUbah: (_) => setState(() {}),
              padding: EdgeInsets.zero,
            ),
            const SizedBox(height: 6),
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                '${_daftar.length} bank · $aktif ditawarkan · $berkode bersandi',
                style:
                    TextStyle(fontSize: 11.5, color: KaataTheme.mutedOf(context)),
              ),
            ),
            const SizedBox(height: 8),
            Expanded(child: _isi()),
          ],
        ),
      ),
    );
  }

  Widget _isi() {
    if (_memuat) return const Center(child: CircularProgressIndicator());
    if (_galat != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Gagal memuat.\n$_galat', textAlign: TextAlign.center),
            const SizedBox(height: 8),
            OutlinedButton(onPressed: _muat, child: const Text('Coba lagi')),
          ],
        ),
      );
    }

    if (_daftar.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Master Bank kosong.'),
            const SizedBox(height: 4),
            Text(
              'Selama kosong, merchant tidak bisa memilih bank.',
              style:
                  TextStyle(fontSize: 12, color: KaataTheme.mutedOf(context)),
            ),
            const SizedBox(height: 10),
            FilledButton.icon(
              onPressed: _menyegarkan ? null : _getLatest,
              icon: const Icon(Icons.cloud_download_outlined),
              label: const Text('Get Latest'),
            ),
          ],
        ),
      );
    }

    final rows = _terlihat;
    if (rows.isEmpty) return const Center(child: Text('Tidak ada yang cocok.'));

    return RefreshIndicator(
      onRefresh: _muat,
      child: ListView.separated(
        itemCount: rows.length,
        separatorBuilder: (_, __) => const Divider(height: 1),
        itemBuilder: (_, i) {
          final b = rows[i];
          final sandi = b['sandi'] as String? ?? '';
          final bic = b['bic'] as String? ?? '';
          final hidup = b['aktif'] == true;
          return ListTile(
            dense: true,
            title: Text(
              b['nama'] as String? ?? '-',
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: hidup ? null : KaataTheme.mutedOf(context),
              ),
            ),
            subtitle: Text(
              [
                sandi.isEmpty ? 'sandi belum ada' : 'Kode $sandi',
                if (bic.isNotEmpty) bic,
                if (!hidup) 'tidak ditawarkan',
              ].join(' · '),
              style: const TextStyle(fontSize: 11.5),
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Switch(
                  value: hidup,
                  onChanged: (v) async {
                    final toast = AppToast.of(context);
                    try {
                      await _repo.setAktif(b['id'] as String, v);
                      await _muat();
                    } catch (e) {
                      toast.show(pesanGalat(e), isError: true);
                    }
                  },
                ),
                IconButton(
                  icon: const Icon(Icons.edit_outlined, size: 20),
                  onPressed: () => _sunting(b),
                ),
                IconButton(
                  icon: const Icon(Icons.delete_outline, size: 20),
                  onPressed: () => _hapus(b),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
