import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:uuid/uuid.dart';

import '../providers/product_provider.dart';
import '../theme.dart';
import '../utils/impor_menu.dart';
import '../utils/pesan_galat.dart';
import '../widgets/app_toast.dart';
import '../widgets/dialog_actions.dart';
import '../widgets/responsive.dart';
import '../widgets/tombol_menu_cangkang.dart';

/// Impor menu borongan: satu ZIP berisi Excel dan folder fotonya.
///
/// ── Tiga langkah, dan yang kedua tidak boleh dilewati ────────────────
///
///   1. Unduh templat
///   2. Pilih ZIP → LIHAT laporannya
///   3. Simpan
///
/// Langkah kedua ada karena impor adalah operasi yang menulis 200 baris
/// sekaligus. Yang langsung menyimpan tanpa memperlihatkan apa yang akan
/// disimpan membuat merchant menemukan harga yang salah dari pelanggan
/// yang sudah membayar — dan 200 baris yang salah tidak bisa dibatalkan
/// dengan satu tombol.
///
/// Jadi layar ini menyiapkan, melaporkan, lalu MENUNGGU. Tidak ada jalan
/// yang menyimpan tanpa laporannya dilihat lebih dulu.
class ImporMenuScreen extends StatefulWidget {
  /// Diisi KaataGo Admin yang mengimpor UNTUK sebuah merchant. Null
  /// berarti merchant mengimpor untuk dirinya sendiri.
  final String? restoId;
  final String? namaResto;

  const ImporMenuScreen({super.key, this.restoId, this.namaResto});

  @override
  State<ImporMenuScreen> createState() => _ImporMenuScreenState();
}

class _ImporMenuScreenState extends State<ImporMenuScreen> {
  HasilImpor? _hasil;
  String? _namaBerkas;
  bool _sibuk = false;
  int _selesai = 0;
  int _totalSimpan = 0;

  Future<void> _unduhTemplat() async {
    try {
      final bita = ImporMenu.templat();
      await Share.shareXFiles(
        [
          XFile.fromData(bita,
              name: 'templat-menu-kaatago.xlsx',
              mimeType: 'application/vnd.openxmlformats-officedocument.'
                  'spreadsheetml.sheet'),
        ],
        text: 'Templat impor menu KaataGo',
      );
    } catch (e) {
      if (!mounted) return;
      showAppToast(context, 'Gagal membuat templat: ${pesanGalat(e)}',
          isError: true);
    }
  }

  Future<void> _pilihBerkas() async {
    try {
      final pilih = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['zip'],
        withData: true,
      );
      final berkas = pilih?.files.firstOrNull;
      if (berkas == null) return;

      // `bytes` bisa null di desktop, yang memberi `path` saja. Di
      // Android dan web ia selalu ada karena withData: true.
      final bita = berkas.bytes;
      if (bita == null) {
        if (!mounted) return;
        showAppToast(context, 'Berkasnya tidak bisa dibaca.', isError: true);
        return;
      }

      setState(() {
        _namaBerkas = berkas.name;
        _hasil = ImporMenu.baca(bita);
      });
    } catch (e) {
      if (!mounted) return;
      showAppToast(context, 'Gagal membuka berkas: ${pesanGalat(e)}',
          isError: true);
    }
  }

  Future<void> _simpan() async {
    final hasil = _hasil;
    if (hasil == null) return;
    final siap = hasil.sah;
    if (siap.isEmpty) return;

    final lanjut = await showDialog<bool>(
      context: context,
      // Navigator yang bersarang, bukan yang akar: layar ini hidup di
      // dalam cangkang menu, dan dialog yang naik ke akar tidak bisa
      // ditutup oleh pop dari dalam cangkangnya.
      useRootNavigator: false,
      builder: (c) => AlertDialog(
        title: const Text('Simpan menu?'),
        content: Text(
          '${siap.length} menu akan ditambahkan ke katalog.'
          '${hasil.bermasalah.isEmpty ? '' : ' '
              '${hasil.bermasalah.length} baris bermasalah dilewati.'}'
          '${widget.namaResto == null ? '' : ' Ke merchant '
              '${widget.namaResto}.'}'
          '\n\nMenu yang namanya sama dengan yang sudah ada TIDAK '
          'ditimpa — ia ditambahkan sebagai menu kedua.',
        ),
        actions: [
          DialogActions(
            confirmLabel: 'Simpan',
            onConfirm: () => Navigator.pop(c, true),
          ),
        ],
      ),
    );
    if (lanjut != true || !mounted) return;

    setState(() {
      _sibuk = true;
      _selesai = 0;
      _totalSimpan = siap.length;
    });

    const uuid = Uuid();
    final produk = <dynamic>[];
    final foto = <String, Uint8List>{};
    for (final b in siap) {
      final id = uuid.v4();
      produk.add(ImporMenu.produk(b, id: id));
      if (b.fotoBita != null) foto[id] = b.fotoBita!;
    }

    try {
      final r = await context.read<ProductProvider>().simpanBorongan(
            produk.cast(),
            foto: foto,
            untukResto: widget.restoId,
            kabar: (s, t) {
              if (mounted) setState(() => _selesai = s);
            },
          );
      if (!mounted) return;
      setState(() {
        _sibuk = false;
        _hasil = null;
        _namaBerkas = null;
      });
      showAppToast(
        context,
        r.gagal.isEmpty
            ? '${r.berhasil} menu tersimpan.'
            : '${r.berhasil} menu tersimpan, ${r.gagal.length} bermasalah.',
        isError: r.gagal.isNotEmpty,
      );
      if (r.gagal.isNotEmpty) await _tampilkanGagal(r.gagal);
    } catch (e) {
      if (!mounted) return;
      setState(() => _sibuk = false);
      showAppToast(context, 'Gagal menyimpan: ${pesanGalat(e)}',
          isError: true);
    }
  }

  Future<void> _tampilkanGagal(List<String> gagal) => showDialog<void>(
        context: context,
        useRootNavigator: false,
        builder: (c) => AlertDialog(
          title: const Text('Yang bermasalah'),
          content: SizedBox(
            width: 420,
            child: ListView(
              shrinkWrap: true,
              children: [
                for (final g in gagal)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Text('• $g', style: const TextStyle(fontSize: 12.5)),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(c), child: const Text('Tutup')),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final hasil = _hasil;
    final muted = KaataTheme.mutedOf(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.namaResto == null
            ? 'Impor Menu'
            : 'Impor Menu — ${widget.namaResto}'),
        leading: TombolMenuCangkang.atau(context),
      ),
      body: SafeArea(
        child: ResponsiveCenter(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              _Langkah(
                nomor: 1,
                judul: 'Unduh templat',
                keterangan:
                    'Berisi judul kolom, dua baris contoh, dan keterangan '
                    'cara mengisi tiap kolomnya. Jangan mengganti nama '
                    'kolom di baris pertama — itu yang dipakai mengenali '
                    'isinya.',
                anak: OutlinedButton.icon(
                  onPressed: _sibuk ? null : _unduhTemplat,
                  icon: const Icon(Icons.download_outlined, size: 18),
                  label: const Text('Templat Excel'),
                ),
              ),
              _Langkah(
                nomor: 2,
                judul: 'Zip bersama fotonya',
                keterangan:
                    'Taruh foto menunya di folder foto/, tulis nama '
                    'berkasnya di kolom "foto", lalu zip folder itu '
                    'bersama berkas Excel-nya. Paling besar 2 MB per '
                    'foto.\n\nFotonya tidak bisa ditempel di dalam sel '
                    'Excel: gambar di dalam sel tidak terikat ke barisnya, '
                    'jadi satu baris yang disisipkan membuat fotonya '
                    'tertukar antar menu.',
                anak: OutlinedButton.icon(
                  onPressed: _sibuk ? null : _pilihBerkas,
                  icon: const Icon(Icons.folder_zip_outlined, size: 18),
                  label: Text(_namaBerkas ?? 'Pilih berkas ZIP'),
                ),
              ),
              if (hasil != null) ...[
                const SizedBox(height: 4),
                _Laporan(hasil: hasil),
                const SizedBox(height: 14),
                if (_sibuk) ...[
                  LinearProgressIndicator(
                      value: _totalSimpan == 0
                          ? null
                          : _selesai / _totalSimpan),
                  const SizedBox(height: 8),
                  Text('Menyimpan $_selesai dari $_totalSimpan…',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 12, color: muted)),
                ] else
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: hasil.sah.isEmpty ? null : _simpan,
                      icon: const Icon(Icons.save_outlined, size: 18),
                      label: Text(hasil.sah.isEmpty
                          ? 'Tidak ada yang bisa disimpan'
                          : 'Simpan ${hasil.sah.length} menu'),
                    ),
                  ),
              ],
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }
}

class _Langkah extends StatelessWidget {
  final int nomor;
  final String judul;
  final String keterangan;
  final Widget anak;

  const _Langkah({
    required this.nomor,
    required this.judul,
    required this.keterangan,
    required this.anak,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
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
              Container(
                width: 22,
                height: 22,
                alignment: Alignment.center,
                decoration: const BoxDecoration(
                    color: KaataTheme.brand, shape: BoxShape.circle),
                child: Text('$nomor',
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.bold)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(judul,
                    style: const TextStyle(
                        fontSize: 14, fontWeight: FontWeight.bold)),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(keterangan,
              style: TextStyle(
                  fontSize: 12,
                  height: 1.4,
                  color: KaataTheme.mutedOf(context))),
          const SizedBox(height: 12),
          anak,
        ],
      ),
    );
  }
}

/// Apa yang akan disimpan, dan apa yang tidak.
///
/// Baris bermasalah disebut satu per satu BESERTA nomor barisnya di
/// Excel. "12 baris bermasalah" tanpa menyebut yang mana berarti
/// merchant membuka Excel-nya dan membandingkan 200 baris sendiri.
class _Laporan extends StatelessWidget {
  final HasilImpor hasil;

  const _Laporan({required this.hasil});

  @override
  Widget build(BuildContext context) {
    final muted = KaataTheme.mutedOf(context);

    if (hasil.gagalTotal case final pesan?) {
      return _kotak(
        context,
        warna: Colors.red,
        ikon: Icons.error_outline,
        judul: 'Berkasnya tidak bisa dibaca',
        isi: [Text(pesan, style: const TextStyle(fontSize: 12.5))],
      );
    }

    final sah = hasil.sah;
    final rusak = hasil.bermasalah;
    final tanpaFoto = [for (final b in sah) if (b.fotonyaTidakKetemu) b];
    final berfoto = sah.where((b) => b.fotoBita != null).length;

    return Column(
      children: [
        _kotak(
          context,
          warna: sah.isEmpty ? Colors.red : Colors.green,
          ikon: sah.isEmpty ? Icons.error_outline : Icons.check_circle_outline,
          judul: '${sah.length} menu siap disimpan',
          isi: [
            Text(
              '$berfoto di antaranya berfoto.',
              style: TextStyle(fontSize: 12, color: muted),
            ),
          ],
        ),
        if (rusak.isNotEmpty)
          _kotak(
            context,
            warna: Colors.red,
            ikon: Icons.report_outlined,
            judul: '${rusak.length} baris dilewati',
            isi: [
              for (final b in rusak)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Text(
                    'Baris ${b.nomor}'
                    '${b.nama.isEmpty ? '' : ' (${b.nama})'}: '
                    '${b.galat.join('; ')}',
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
            ],
          ),
        if (tanpaFoto.isNotEmpty)
          _kotak(
            context,
            warna: Colors.orange,
            ikon: Icons.image_not_supported_outlined,
            judul: '${tanpaFoto.length} foto tidak ditemukan di ZIP',
            isi: [
              Text(
                'Menunya tetap tersimpan, tanpa gambar. Periksa ejaan nama '
                'berkasnya.',
                style: TextStyle(fontSize: 12, color: muted),
              ),
              const SizedBox(height: 6),
              for (final b in tanpaFoto)
                Text('Baris ${b.nomor}: ${b.namaFoto}',
                    style: const TextStyle(fontSize: 12)),
            ],
          ),
        if (hasil.fotoTakTerpakai.isNotEmpty)
          _kotak(
            context,
            warna: Colors.orange,
            ikon: Icons.help_outline,
            judul: '${hasil.fotoTakTerpakai.length} foto tidak dipakai',
            isi: [
              Text(
                'Ada di ZIP tapi tidak disebut baris mana pun. Biasanya '
                'nama berkasnya salah ketik satu huruf.',
                style: TextStyle(fontSize: 12, color: muted),
              ),
              const SizedBox(height: 6),
              Text(hasil.fotoTakTerpakai.join(', '),
                  style: const TextStyle(fontSize: 12)),
            ],
          ),
      ],
    );
  }

  Widget _kotak(
    BuildContext context, {
    required Color warna,
    required IconData ikon,
    required String judul,
    required List<Widget> isi,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: warna.withOpacity(0.07),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: warna.withOpacity(0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(ikon, size: 17, color: warna),
              const SizedBox(width: 8),
              Expanded(
                child: Text(judul,
                    style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                        color: warna)),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ...isi,
        ],
      ),
    );
  }
}
