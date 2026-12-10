import 'package:flutter/material.dart';
import '../utils/field_rules.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../db/setelan_platform_repository.dart';
import '../providers/auth_provider.dart';
import '../theme.dart';
import '../utils/pesan_galat.dart';
import '../widgets/app_toast.dart';
import '../widgets/responsive.dart';
import '../widgets/tombol_menu_cangkang.dart';

/// KaataGo Admin menyetel tautan situs yang dibuka dari Tentang KaataGo.
///
/// Tautannya disimpan di basis data supaya bisa diganti tanpa merilis
/// APK — dan yang paling diuntungkan justru HP yang belum memperbarui,
/// karena merekalah yang akan terus membuka alamat lama selamanya kalau
/// tautannya tertulis mati di dalam aplikasi.
class TautanSitusScreen extends StatefulWidget {
  const TautanSitusScreen({super.key});

  @override
  State<TautanSitusScreen> createState() => _TautanSitusScreenState();
}

class _TautanSitusScreenState extends State<TautanSitusScreen> {
  final _repo = SetelanPlatformRepository();
  final _tautan = TextEditingController();
  final _wa = TextEditingController();

  bool _memuat = true;
  bool _menyimpan = false;

  @override
  void initState() {
    super.initState();
    _muat();
  }

  @override
  void dispose() {
    _tautan.dispose();
    _wa.dispose();
    super.dispose();
  }

  Future<void> _muat() async {
    final t = await _repo.tautanSitus();
    final w = await _repo.nomorWhatsApp();
    if (!mounted) return;
    setState(() {
      _tautan.text = t;
      _wa.text = w;
      _memuat = false;
    });
  }

  String get _waRapi => SetelanPlatformRepository.rapikanNomor(_wa.text);

  bool get _waSah => SetelanPlatformRepository.nomorSah(_waRapi);

  Future<void> _simpanWa() async {
    setState(() => _menyimpan = true);
    try {
      await _repo.simpanNomorWhatsApp(
        _wa.text,
        oleh: context.read<AuthProvider>().user?.email,
      );
      if (!mounted) return;
      // Nomornya dirapikan saat disimpan; kolomnya ikut menunjukkan
      // bentuk akhirnya, supaya tidak ada yang mengira 08… tersimpan
      // apa adanya.
      setState(() => _wa.text = _waRapi);
      showAppToast(context, 'Nomor WhatsApp disimpan.');
    } catch (e) {
      if (mounted) showAppToast(context, pesanGalat(e), isError: true);
    } finally {
      if (mounted) setState(() => _menyimpan = false);
    }
  }

  bool get _sah => SetelanPlatformRepository.tautanSah(_tautan.text.trim());

  Future<void> _simpan() async {
    setState(() => _menyimpan = true);
    try {
      await _repo.simpanTautanSitus(
        _tautan.text,
        oleh: context.read<AuthProvider>().user?.email,
      );
      if (!mounted) return;
      showAppToast(context, 'Tautan situs disimpan.');
    } catch (e) {
      if (mounted) showAppToast(context, pesanGalat(e), isError: true);
    } finally {
      if (mounted) setState(() => _menyimpan = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final muted = KaataTheme.mutedOf(context);

    return Scaffold(
      backgroundColor: KaataTheme.backgroundOf(context),
      appBar: AppBar(
        leading: const TombolMenuCangkang(),
        title: const Text('Tautan & Kontak KaataGo'),
      ),
      body: _memuat
          ? const Center(child: CircularProgressIndicator())
          : ResponsiveCenter(
              child: ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  Text(
                    'Dibuka dari tombol "Situs KaataGo" di layar Tentang '
                    'KaataGo — termasuk dari halaman login, oleh orang yang '
                    'belum punya akun. Perubahan berlaku di semua HP tanpa '
                    'perlu memperbarui aplikasi.',
                    style: TextStyle(fontSize: 13, height: 1.5, color: muted),
                  ),
                  const SizedBox(height: 18),
                  TextField(
                    inputFormatters: batasPanjang(kLinkMaxLength),
                    controller: _tautan,
                    keyboardType: TextInputType.url,
                    autocorrect: false,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      labelText: 'Tautan',
                      hintText: 'https://…',
                      border: const OutlineInputBorder(),
                      // Ditolak sebelum menyimpan, dengan kalimat yang
                      // bisa dibaca — basis datanya juga menolak, tapi
                      // penolakan dari sana datang sebagai galat.
                      errorText: _tautan.text.trim().isEmpty || _sah
                          ? null
                          : 'Harus diawali https:// dan tanpa spasi.',
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          icon: const Icon(Icons.open_in_new, size: 17),
                          label: const Text('Coba Buka'),
                          // Dicoba dulu sebelum disimpan. Tautan yang
                          // salah ketik satu huruf baru ketahuan dari
                          // calon merchant yang mendarat di halaman 404.
                          onPressed: _sah
                              ? () => launchUrl(Uri.parse(_tautan.text.trim()),
                                  mode: LaunchMode.externalApplication)
                              : null,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: FilledButton(
                          onPressed: _sah && !_menyimpan ? _simpan : null,
                          child: _menyimpan
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                      strokeWidth: 2, color: Colors.white),
                                )
                              : const Text('Simpan'),
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 28),
                  Divider(color: KaataTheme.borderOf(context)),
                  const SizedBox(height: 18),

                  // ── Nomor WhatsApp KaataGo Admin ──────────────────
                  //
                  // Dulu ditulis mati di dalam kode. Menggantinya
                  // berarti merilis versi baru dan menunggu tiap
                  // merchant memperbaruinya — sementara pesan yang
                  // dikirim dari aplikasi lama tetap mendarat di nomor
                  // yang sudah tidak dibaca siapa pun.
                  Text(
                    'Nomor tujuan tombol "Chat KaataGo Admin" di layar '
                    'Bantuan. Boleh ditulis 08… atau +62…; disimpan '
                    'sebagai 62… karena itu yang dimengerti WhatsApp.',
                    style: TextStyle(fontSize: 13, height: 1.5, color: muted),
                  ),
                  const SizedBox(height: 18),
                  TextField(
                    inputFormatters: batasPanjang(kPhoneMaxLength),
                    controller: _wa,
                    keyboardType: TextInputType.phone,
                    autocorrect: false,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      labelText: 'Nomor WhatsApp',
                      hintText: '6281316090867',
                      border: const OutlineInputBorder(),
                      helperText: _waSah && _waRapi != _wa.text.trim()
                          ? 'Akan disimpan sebagai $_waRapi'
                          : null,
                      errorText: _wa.text.trim().isEmpty || _waSah
                          ? null
                          : 'Harus angka saja dan diawali 62.',
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          icon: const Icon(Icons.chat_outlined, size: 17),
                          label: const Text('Coba Chat'),
                          // Dicoba dulu sebelum disimpan — nomor salah
                          // satu digit baru ketahuan dari merchant yang
                          // pesannya tidak pernah dibalas.
                          onPressed: _waSah
                              ? () => launchUrl(
                                  Uri.parse('https://wa.me/$_waRapi'),
                                  mode: LaunchMode.externalApplication)
                              : null,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: FilledButton(
                          onPressed: _waSah && !_menyimpan ? _simpanWa : null,
                          child: const Text('Simpan Nomor'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
    );
  }
}
