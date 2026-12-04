import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:print_bluetooth_thermal/print_bluetooth_thermal.dart';

import '../theme.dart';
import '../utils/akses_menu.dart';
import '../utils/cetak_bluetooth.dart';
import '../widgets/app_toast.dart';
import '../widgets/tombol_menu_cangkang.dart';
import '../utils/pesan_galat.dart';

/// Memilih printer struk Bluetooth.
///
/// ── Kenapa ini ada ───────────────────────────────────────────────────
///
/// Sebelum ini struk dicetak lewat dialog cetak bawaan Android: kasir
/// menekan Cetak, lalu memilih printer, lalu menekan Cetak lagi di
/// dialog yang bukan milik aplikasi ini. Tiga ketukan dan satu layar
/// asing, untuk hal yang dilakukan puluhan kali sehari di depan antrean.
///
/// Dengan printer yang sudah dipilih sekali di sini, Cetak berarti
/// cetak.
class PrinterScreen extends StatefulWidget {
  const PrinterScreen({super.key});

  @override
  State<PrinterScreen> createState() => _PrinterScreenState();
}

class _PrinterScreenState extends State<PrinterScreen> {
  List<BluetoothInfo> _perangkat = const [];
  ({String mac, String nama, int lebarMm})? _terpilih;
  bool _memuat = true;
  bool _sibuk = false;
  String? _galat;
  int _lebarMm = 58;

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
      final tersimpan = await CetakBluetooth.tersimpan();

      // Izin diminta lebih dulu, dan hasilnya dikatakan.
      //
      // Tanpa ini daftar perangkatnya kembali kosong di Android 12 ke
      // atas — bukan karena tidak ada printer, melainkan karena
      // izinnya belum diberikan. Dua keadaan yang terlihat sama persis,
      // dan yang mengalaminya menyimpulkan printernya tidak terdeteksi.
      if (!await PrintBluetoothThermal.isPermissionBluetoothGranted) {
        // Dimintakan, bukan cuma ditanyakan.
        //
        // `isPermissionBluetoothGranted` hanya MEMERIKSA. Berhenti di
        // situ, ketukan pertama setiap kasir berakhir di petunjuk
        // membuka Setelan — padahal Android bersedia menampilkan
        // dialog izinnya sendiri di tempat, sekali ketuk.
        //
        // Petunjuk Setelan tetap ada di bawahnya, untuk yang pernah
        // menekan "Jangan izinkan": sesudah itu Android tidak pernah
        // menampilkan dialognya lagi, dan satu-satunya jalan memang
        // lewat Setelan.
        final hasil = await [
          Permission.bluetoothConnect,
          Permission.bluetoothScan,
        ].request();
        final diberikan =
            hasil.values.every((s) => s.isGranted || s.isLimited);
        if (!mounted) return;
        if (!diberikan) {
          setState(() {
            _memuat = false;
            _terpilih = tersimpan;
            _galat = 'Izin Bluetooth belum diberikan. Kalau dialog izinnya '
                'tidak muncul lagi, buka Setelan → Aplikasi → KaataGo → '
                'Izin, lalu nyalakan "Perangkat di sekitar".';
          });
          return;
        }
      }

      if (!await PrintBluetoothThermal.bluetoothEnabled) {
        setState(() {
          _memuat = false;
          _terpilih = tersimpan;
          _galat = 'Bluetooth sedang mati. Nyalakan dulu, lalu muat ulang.';
        });
        return;
      }

      final daftar = await PrintBluetoothThermal.pairedBluetooths;
      if (!mounted) return;
      setState(() {
        _perangkat = daftar;
        _terpilih = tersimpan;
        _lebarMm = tersimpan?.lebarMm ?? 58;
        _memuat = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _memuat = false;
        _galat = 'Gagal membaca daftar printer: ${pesanGalat(e)}';
      });
    }
  }

  Future<void> _pilih(BluetoothInfo p) async {
    setState(() => _sibuk = true);
    try {
      final tersambung =
          await CetakBluetooth.pastikanTersambung(p.macAdress);
      if (!mounted) return;
      if (!tersambung) {
        showAppToast(context, 'Tidak bisa menyambung ke ${p.name}. Pastikan printernya '
            'menyala dan tidak sedang dipakai perangkat lain.',
            isError: true);
        return;
      }
      await CetakBluetooth.simpan(
          mac: p.macAdress, nama: p.name, lebarMm: _lebarMm);
      if (!mounted) return;
      setState(() =>
          _terpilih = (mac: p.macAdress, nama: p.name, lebarMm: _lebarMm));
      showAppToast(context, '${p.name} dipakai untuk mencetak struk.');
    } finally {
      if (mounted) setState(() => _sibuk = false);
    }
  }

  Future<void> _lepas() async {
    await CetakBluetooth.lupakan();
    try {
      await PrintBluetoothThermal.disconnect;
    } catch (_) {}
    if (!mounted) return;
    setState(() => _terpilih = null);
    showAppToast(context, 'Printer dilepas. Struk akan dicetak lewat dialog bawaan '
        'Android.');
  }

  Future<void> _ujiCetak() async {
    setState(() => _sibuk = true);
    try {
      final galat = await CetakBluetooth.cetakUji();
      if (!mounted) return;
      if (galat == null) {
        showAppToast(context, 'Struk uji terkirim. Periksa kertasnya.');
      } else {
        showAppToast(context, galat, isError: true);
      }
    } finally {
      if (mounted) setState(() => _sibuk = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final muted = KaataTheme.mutedOf(context);

    return berdasarkanAkses(
      context,
      'Printer',
      Scaffold(
        appBar: AppBar(
          leading: const TombolMenuCangkang(),
          title: const Text('Printer'),
          actions: [
            IconButton(
              icon: const Icon(Icons.refresh),
              tooltip: 'Muat ulang',
              onPressed: _memuat || _sibuk ? null : _muat,
            ),
          ],
        ),
        body: _memuat
            ? const Center(child: CircularProgressIndicator())
            : RefreshIndicator(
                onRefresh: _muat,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
                  children: [
                    if (_galat != null) _kartuGalat(_galat!),
                    if (_terpilih != null) _kartuTerpilih(_terpilih!, muted),
                    const SizedBox(height: 8),
                    Text('Printer yang sudah dipasangkan',
                        style: TextStyle(
                            fontWeight: FontWeight.bold, color: muted)),
                    const SizedBox(height: 8),
                    if (_perangkat.isEmpty)
                      _kartuKosong(muted)
                    else
                      ..._perangkat.map((p) => _baris(p, muted)),
                    const SizedBox(height: 16),
                    _pemilihLebar(muted),
                    const SizedBox(height: 16),
                    _catatanPemasangan(muted),
                  ],
                ),
              ),
      ),
    );
  }

  Widget _kartuGalat(String pesan) {
    // Tombolnya cuma untuk galat izin.
    //
    // "Bluetooth sedang mati" dan "gagal membaca daftar" tidak
    // diselesaikan di layar izin aplikasi, dan tombol yang membawa
    // orang ke tempat yang tidak menyelesaikan masalahnya lebih buruk
    // daripada tidak ada tombol.
    final keIzin = pesan.startsWith('Izin Bluetooth');
    return Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.orange.withOpacity(0.12),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.orange.withOpacity(0.35)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.info_outline,
                    size: 19, color: Colors.orange.shade800),
                const SizedBox(width: 10),
                Expanded(
                    child: Text(pesan, style: const TextStyle(fontSize: 13))),
              ],
            ),
            if (keIzin) ...[
              const SizedBox(height: 10),
              Align(
                alignment: Alignment.centerRight,
                child: OutlinedButton.icon(
                  onPressed: openAppSettings,
                  icon: const Icon(Icons.settings_outlined, size: 17),
                  label: const Text('Buka Setelan Izin'),
                ),
              ),
            ],
          ],
        ),
      );
  }

  Widget _kartuTerpilih(
          ({String mac, String nama, int lebarMm}) p, Color muted) =>
      Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: KaataTheme.brandOf(context).withOpacity(0.10),
          borderRadius: BorderRadius.circular(12),
          border:
              Border.all(color: KaataTheme.brandOf(context).withOpacity(0.35)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.print, size: 19, color: KaataTheme.brandOf(context)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(p.nama,
                      style: const TextStyle(
                          fontWeight: FontWeight.bold, fontSize: 15)),
                ),
              ],
            ),
            const SizedBox(height: 2),
            Text('${p.mac} · kertas ${p.lebarMm} mm',
                style: TextStyle(fontSize: 12, color: muted)),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  onPressed: _sibuk ? null : _ujiCetak,
                  icon: const Icon(Icons.receipt_long_outlined, size: 17),
                  label: const Text('Cetak Struk Uji'),
                ),
                OutlinedButton.icon(
                  onPressed: _sibuk ? null : _lepas,
                  icon: const Icon(Icons.link_off, size: 17),
                  label: const Text('Lepas'),
                ),
              ],
            ),
          ],
        ),
      );

  Widget _kartuKosong(Color muted) => Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          border: Border.all(color: KaataTheme.borderOf(context)),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(
          'Belum ada printer yang dipasangkan di perangkat ini.',
          style: TextStyle(color: muted),
        ),
      );

  Widget _baris(BluetoothInfo p, Color muted) {
    final iniYangDipakai = _terpilih?.mac == p.macAdress;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: KaataTheme.surfaceOf(context),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: KaataTheme.borderOf(context)),
      ),
      child: ListTile(
        leading: Icon(iniYangDipakai ? Icons.print : Icons.print_outlined,
            color: iniYangDipakai ? KaataTheme.brandOf(context) : muted),
        title: Text(p.name.isEmpty ? p.macAdress : p.name,
            style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text(p.macAdress, style: TextStyle(fontSize: 12, color: muted)),
        trailing: iniYangDipakai
            ? Icon(Icons.check, color: KaataTheme.brandOf(context))
            : const Icon(Icons.chevron_right),
        onTap: _sibuk || !bolehUbahDiSini(context) ? null : () => _pilih(p),
      ),
    );
  }

  Widget _pemilihLebar(Color muted) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Lebar kertas',
              style: TextStyle(fontWeight: FontWeight.bold, color: muted)),
          const SizedBox(height: 4),
          // Disebut tegas, bukan ditebak dari printernya.
          //
          // Printer tidak memberi tahu lebar kertasnya, dan salah tebak
          // tidak terlihat sebagai galat: struk 80 mm yang dikirim ke
          // printer 58 mm tercetak terpotong di kanan, dan yang
          // sebaliknya tercetak kurus di tengah kertas.
          Text('Salah pilih membuat struk terpotong atau kurus di tengah.',
              style: TextStyle(fontSize: 12, color: muted)),
          const SizedBox(height: 8),
          SegmentedButton<int>(
            segments: const [
              ButtonSegment(value: 58, label: Text('58 mm')),
              ButtonSegment(value: 80, label: Text('80 mm')),
            ],
            selected: {_lebarMm},
            onSelectionChanged: _sibuk || !bolehUbahDiSini(context)
                ? null
                : (pilihan) async {
                    setState(() => _lebarMm = pilihan.first);
                    final t = _terpilih;
                    if (t != null) {
                      await CetakBluetooth.simpan(
                          mac: t.mac, nama: t.nama, lebarMm: _lebarMm);
                      if (mounted) {
                        setState(() => _terpilih =
                            (mac: t.mac, nama: t.nama, lebarMm: _lebarMm));
                      }
                    }
                  },
          ),
        ],
      );

  Widget _catatanPemasangan(Color muted) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: KaataTheme.softFillOf(context),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Printernya belum ada di daftar?',
                style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                    color: KaataTheme.textOf(context))),
            const SizedBox(height: 6),
            // Pemasangan dilakukan di setelan Android, bukan di sini.
            //
            // Printer termal hampir semuanya Bluetooth Classic, dan
            // menyambungkannya memang menuntut pemasangan lebih dulu —
            // lengkap dengan PIN yang diminta sistem. Dikerjakan di
            // dalam aplikasi, yang muncul tetap dialog Android yang
            // sama; jadi lebih jujur menunjuk ke sana daripada
            // berpura-pura mengerjakannya sendiri.
            Text(
              'Nyalakan printernya, lalu pasangkan dulu lewat Setelan → '
              'Bluetooth di HP ini. PIN bawaannya biasanya 0000 atau 1234. '
              'Sesudah terpasang, tekan tombol muat ulang di atas.',
              style: TextStyle(fontSize: 12.5, color: muted, height: 1.45),
            ),
          ],
        ),
      );
}
