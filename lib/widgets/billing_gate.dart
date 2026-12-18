import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../db/billing_repository.dart';
import '../models/billing.dart';
import '../providers/auth_provider.dart';
import '../screens/billing_screen.dart';
import '../screens/faq_screen.dart' show bukaWhatsAppKaataGo;
import '../widgets/support_fab.dart';
import '../theme.dart';
import '../utils/logout_confirm.dart';
import '../widgets/resto_switcher.dart';
import '../widgets/responsive.dart';

final _rupiah =
    NumberFormat.currency(locale: 'id_ID', symbol: 'Rp ', decimalDigits: 0);
final _tanggal = DateFormat('d MMMM yyyy', 'id_ID');

/// Membungkus layar utama tiap peran resto.
///
/// Tiga keadaan, dan urutannya menentukan apa yang dilihat orangnya:
///
///   terkunci   → seluruh layar diganti halaman tagihan
///   H-3        → pita pengingat di atas layarnya, isinya tetap dipakai
///   selain itu → tidak ada apa-apa
///
/// Yang tidak dilakukan di sini: menegakkan penguncian. Layar yang
/// terkunci hanyalah layar — penegakannya ada di kebijakan RLS, dan
/// gerbang ini cuma menerjemahkannya jadi sesuatu yang bisa dibaca
/// orang. Kalau keduanya sampai berbeda pendapat, yang menang database,
/// dan gejalanya adalah tombol yang bisa ditekan tapi tidak menyimpan
/// apa pun.
class BillingGate extends StatefulWidget {
  final Widget child;

  const BillingGate({super.key, required this.child});

  @override
  State<BillingGate> createState() => _BillingGateState();
}

class _BillingGateState extends State<BillingGate> {
  final _repo = BillingRepository();
  BillingState _state = BillingState.tenang;

  bool _sudahMemeriksa = false;

  /// Merchant yang keadaannya sedang dipegang [_state].
  ///
  /// Tanpa ini, gerbangnya memeriksa sekali di initState dan tidak
  /// pernah lagi: berpindah dari merchant yang terkunci ke merchant
  /// yang lunas akan tetap menampilkan layar kunci milik merchant
  /// sebelumnya — dan sebaliknya, merchant yang menunggak terbuka
  /// lebar hanya karena yang dibuka pertama kali tadi lunas.
  String? _restoDiperiksa;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _periksa());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final sekarang = context.watch<AuthProvider>().restoId;
    if (sekarang == _restoDiperiksa) return;
    // Keadaan lama dibuang dulu. Dibiarkan, layar kunci merchant
    // sebelumnya tetap tergambar selama pemeriksaan berjalan.
    _state = BillingState.tenang;
    _sudahMemeriksa = false;
    WidgetsBinding.instance.addPostFrameCallback((_) => _periksa());
  }

  Future<void> _periksa() async {
    final auth = context.read<AuthProvider>();
    final restoId = auth.restoId;

    // Super Admin tidak pernah terkunci — dialah yang membuka kuncinya.
    _restoDiperiksa = restoId;
    if (restoId == null || auth.isSuperAdmin) {
      if (mounted) setState(() => _sudahMemeriksa = true);
      return;
    }

    try {
      // Keadaan paket tidak lagi dibaca di sini. Gerbangnya cuma
      // menjaga satu hal sekarang: tagihan yang lewat tenggang.
      final state = await _repo.stateOf(restoId);
      if (!mounted) return;
      setState(() {
        _state = state;
        _sudahMemeriksa = true;
      });
    } catch (_) {
      // Luring, atau gangguan sesaat. Membiarkan aplikasinya jalan lebih
      // baik daripada mengunci resto yang tagihannya mungkin lunas:
      // penguncian yang sebenarnya tetap dijaga database, jadi tidak ada
      // yang lolos karena kelonggaran di sini.
      if (mounted) setState(() => _sudahMemeriksa = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_sudahMemeriksa) return widget.child;

    final restoId = context.read<AuthProvider>().restoId;
    if (restoId == null) return widget.child;

    // Paket lebih dulu daripada tagihan bulanan.
    //
    // Merchant yang masa percobaannya habis belum punya tagihan sama
    // sekali — yang dia butuhkan adalah memilih paket, bukan membayar
    // tagihan yang tidak ada. Menaruh gerbang tagihan di depan akan
    // menyodorkan halaman kosong yang tidak bisa diapa-apakan.
    // Gerbang "pilih paket dulu" DIBUANG.
    //
    // Dulu merchant yang masa percobaannya habis dihadang layar
    // pemilihan paket sampai dia mengajukan salah satunya. Dengan
    // billing per transaksi tidak ada lagi yang bisa dia pilih:
    // tarifnya disetel KaataGo Admin, dan merchant yang tarifnya belum
    // disetel memang tidak punya apa pun untuk dibayar.
    //
    // Dibiarkan berdiri, layar itu akan menghadang merchant dengan
    // daftar paket yang pengajuannya tidak lagi diproses siapa pun —
    // pintu tertutup tanpa kunci yang cocok.
    //
    // Yang MASIH mengunci: tagihan yang lewat tenggang, di bawah ini.

    // Belum dicentang terverifikasi: merchant yang baru mendaftar dan
    // belum diperiksa KaataGo Admin.
    //
    // Dulu syaratnya "belum diberi paket maupun masa percobaan". Paket
    // sudah dibuang, jadi kolom itu tidak pernah diisi lagi — dan
    // SETIAP merchant, termasuk yang sudah disetel lengkap, berhenti di
    // sini selamanya. Sekarang kolomnya sendiri, dicentang dari KaataGo
    // Admin.
    //
    // Didahulukan daripada gerbang tagihan, dan itu penting: merchant
    // seperti ini tidak punya tagihan sama sekali, jadi gerbang tagihan
    // akan melewatkannya begitu saja dan membuka seluruh aplikasi untuk
    // warung yang belum diverifikasi siapa pun.
    //
    // Bedanya dengan terkunci karena menunggak: yang menunggak punya
    // jalan keluarnya sendiri — bayar. Yang ini tidak bisa diselesaikan
    // olehnya sama sekali, cuma oleh KaataGo. Jadi yang disodorkan
    // bukan tombol bayar, melainkan dua cara menghubungi orangnya.
    if (_state.belumDiverifikasi) {
      return const _LayarVerifikasi();
    }

    if (_state.locked) {
      return _LayarTerkunci(state: _state, restoId: restoId);
    }

    // Pita "masa percobaan hampir habis" juga dibuang bersamanya.
    //
    // Yang diperingatkannya adalah tenggat untuk memilih paket, dan
    // tenggat itu sudah tidak ada. Peringatan yang mengabarkan batas
    // waktu yang tidak berakibat apa-apa mengajari orang mengabaikan
    // peringatan berikutnya — termasuk yang soal tagihan sungguhan.

    if (!_state.perluDiingatkan) return widget.child;

    return Column(
      children: [
        _PitaPengingat(
          state: _state,
          onBuka: () async {
            await Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => BillingScreen(restoId: restoId),
            ));
            _periksa();
          },
        ),
        // Jarak aman atas dilepas untuk yang di bawah pita.
        //
        // Pitanya sendiri sudah memakai SafeArea, jadi ia yang duduk
        // di bawah bilah status. Tapi SafeArea cuma membuang padding
        // itu untuk anaknya sendiri, bukan untuk saudaranya: layar di
        // bawah pita masih membaca inset yang sama dari MediaQuery dan
        // menyisihkan ruang setinggi bilah status untuk kedua kalinya
        // -- padahal di atasnya sudah ada pita, bukan bilah status.
        //
        // Yang terlihat: lubang kosong setinggi bilah status antara
        // pita tagihan dan nama merchant.
        Expanded(
          child: MediaQuery.removePadding(
            context: context,
            removeTop: true,
            child: widget.child,
          ),
        ),
      ],
    );
  }
}

class _PitaPengingat extends StatelessWidget {
  final BillingState state;
  final VoidCallback onBuka;

  const _PitaPengingat({required this.state, required this.onBuka});

  @override
  Widget build(BuildContext context) {
    final sisa = state.daysLeft ?? 0;
    final nada = state.nadaTagihan;

    // Kata-katanya menyebut tenggatnya, bukan cuma bahwa ada tagihan.
    //
    // "Ada tagihan belum dibayar" tanpa angka memaksa orang membuka
    // layarnya untuk tahu apakah ini perlu dikerjakan hari ini atau
    // minggu depan. Pita yang harus dibuka dulu untuk dinilai bukan
    // pita, ia cuma tombol.
    final pesan = switch (nada) {
      NadaTagihan.diperiksa => 'Bukti bayar sedang diperiksa KaataGo.',
      NadaTagihan.mendesak =>
        'Tagihan lewat ${-sisa} hari. Merchant terkunci kalau belum dibayar.',
      NadaTagihan.dekat => sisa == 0
          ? 'Tagihan jatuh tempo hari ini.'
          : 'Tagihan jatuh tempo $sisa hari lagi.',
      NadaTagihan.kabar =>
        'Ada tagihan belum dibayar, jatuh tempo $sisa hari lagi.',
    };

    final warna = switch (nada) {
      NadaTagihan.diperiksa => Colors.blue,
      NadaTagihan.mendesak => Colors.red,
      NadaTagihan.dekat => Colors.orange,
      NadaTagihan.kabar => Colors.orange,
    };

    // Yang mendesak dibuat lebih pekat, bukan cuma berbeda warna.
    //
    // Merah di atas latar 12% opasitas terbaca sebagai hiasan. Yang
    // membedakan "bayar minggu ini" dari "restonya terkunci besok"
    // harus terlihat dari seberapa jauh orangnya memegang HP-nya,
    // sebelum satu kata pun terbaca.
    final pekat = nada == NadaTagihan.mendesak;

    return Material(
      color: warna.withOpacity(pekat ? 0.22 : 0.12),
      child: InkWell(
        onTap: onBuka,
        child: SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 9, 10, 9),
            child: Row(
              children: [
                Icon(
                  switch (nada) {
                    NadaTagihan.diperiksa => Icons.hourglass_top_outlined,
                    NadaTagihan.mendesak => Icons.warning_amber_rounded,
                    _ => Icons.receipt_long_outlined,
                  },
                  size: pekat ? 19 : 17,
                  color: warna,
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(pesan,
                          style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.bold,
                              color: warna)),
                      if (state.amount != null)
                        Text(
                          '${_rupiah.format(state.amount)}'
                          '${state.dueDate == null ? '' : ' · '
                              'jatuh tempo ${_tanggal.format(state.dueDate!)}'}',
                          style: TextStyle(
                              fontSize: 11, color: KaataTheme.mutedOf(context)),
                        ),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right, size: 18, color: warna),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Halaman yang menggantikan seluruh isi aplikasi saat resto terkunci.
///
/// Dua tombol saja, dan keduanya harus ada: membuka tagihan supaya bisa
/// membayar, dan keluar akun supaya perangkat yang dipinjam tidak
/// tersangkut di layar ini.
/// Jalan keluar dari layar yang terkunci, selain Keluar.
///
/// Yang memegang dua merchant dan salah satunya terkunci dulu
/// terperangkap di sini: layar kunci menggantikan SELURUH layar, jadi
/// tidak ada sidebar, tidak ada header, dan satu-satunya tombol yang
/// tersisa adalah Keluar. Masuk lagi pun mendarat di merchant yang sama,
/// karena pilihan terakhirnya tersimpan. Satu merchant yang belum
/// dibayar menyandera merchant lain yang lunas.
class _JalanKeluarMerchant extends StatelessWidget {
  const _JalanKeluarMerchant();

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    if (!auth.hasMultipleRestos) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Column(
        children: [
          Text(
            'Merchant lain yang kamu pegang tetap bisa dibuka.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: KaataTheme.mutedOf(context)),
          ),
          const SizedBox(height: 8),
          // diAtasGradien: false — latarnya permukaan biasa di sini,
          // dan putih-di-atas-putih berarti tidak terlihat sama sekali.
          const RestoSwitcher(diAtasGradien: false),
        ],
      ),
    );
  }
}

/// Merchant yang belum dicentang terverifikasi oleh KaataGo Admin.
///
/// ── Kenapa layarnya berbeda dari layar terkunci ──────────────────────
///
/// Keduanya sama-sama menutup aplikasi, tapi yang bisa dilakukan
/// orangnya berlawanan. Yang menunggak bisa membayar; yang ini tidak
/// bisa berbuat apa-apa sendiri — centangnya ada di KaataGo Admin, dan
/// sampai itu terjadi tidak ada satu pun tombol di aplikasi ini yang
/// akan mengubah keadaannya.
///
/// Jadi tidak ada tombol yang menjanjikan penyelesaian. Yang ada dua
/// cara menghubungi orang yang memang bisa menyelesaikannya, dan
/// keduanya nyata: WhatsApp membuka percakapan dengan nomor KaataGo
/// Admin, tiket Support masuk ke antrean yang memang dibaca.
///
/// Pintu tertutup tanpa kunci yang cocok adalah hal yang sudah pernah
/// terjadi di aplikasi ini — layar pilih paket yang pengajuannya tidak
/// lagi diproses siapa pun. Yang membedakannya: di sini kuncinya
/// memang ada di tangan orang lain, dan layarnya menunjukkan cara
/// menghubungi orang itu alih-alih berpura-pura kuncinya ada di sini.
class _LayarVerifikasi extends StatelessWidget {
  const _LayarVerifikasi();

  @override
  Widget build(BuildContext context) {
    final muted = KaataTheme.mutedOf(context);
    return Scaffold(
      backgroundColor: KaataTheme.backgroundOf(context),
      body: SafeArea(
        child: ResponsiveCenter(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: Colors.blue.withOpacity(0.1),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.verified_user_outlined,
                      size: 44, color: Colors.blue),
                ),
                const SizedBox(height: 22),
                const Text(
                  'Menunggu Verifikasi',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 10),
                Text(
                  'Merchant anda masih dalam proses Verifikasi, silahkan '
                  'hubungi KaataGo Admin, terima kasih.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13.5, height: 1.45, color: muted),
                ),
                const SizedBox(height: 24),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: () => bukaWhatsAppKaataGo(
                      context,
                      pesan: 'Halo KaataGo, merchant saya masih dalam proses '
                          'verifikasi. Mohon dibantu ya, terima kasih.',
                    ),
                    icon: const Icon(Icons.chat_outlined, size: 18),
                    label: const Text('Chat WhatsApp KaataGo Admin'),
                  ),
                ),
                const SizedBox(height: 10),
                // Pintu Support yang SAMA dengan yang ada di beranda,
                // bukan formulir tiket baru.
                //
                // Versi pertama layar ini mendorong langsung ke
                // SupportNewTicketScreen. Tiketnya terkirim dan dibalas
                // KaataGo Admin — tapi merchantnya tidak punya satu pun
                // jalan untuk membuka percakapannya lagi. Beranda yang
                // biasanya memuat tombol Support justru layar inilah
                // yang menggantikannya, jadi sesudah tiketnya terkirim
                // dia kembali ke layar ini dan tidak ada apa pun yang
                // berubah.
                //
                // Yang dia lihat: pengaduannya hilang. Yang sebenarnya
                // terjadi: balasannya ada, di tempat yang pintunya tidak
                // pernah dipasang. Dan karena yang membalas tidak tahu
                // pesannya tidak terbaca, keduanya menunggu satu sama
                // lain.
                //
                // SupportFab membawa daftar tiketnya, penanda belum
                // dibaca, dan chat bebas — semuanya sudah ada, cuma
                // tidak terpasang di sini.
                const _KotakSupport(),
                const SizedBox(height: 18),
                // Merchant lain yang dia pegang tetap bisa dibuka.
                // Tanpa ini, satu merchant baru yang belum diverifikasi
                // mengunci orangnya dari cabang yang sudah berjalan.
                const _JalanKeluarMerchant(),
                const SizedBox(height: 6),
                TextButton.icon(
                  onPressed: () async {
                    if (!await confirmLogout(context)) return;
                    if (!context.mounted) return;
                    await context.read<AuthProvider>().signOut();
                    if (!context.mounted) return;
                    Navigator.of(context).popUntil((r) => r.isFirst);
                  },
                  icon: const Icon(Icons.logout, size: 17),
                  label: const Text('Keluar'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _LayarTerkunci extends StatelessWidget {
  final BillingState state;
  final String restoId;

  const _LayarTerkunci({required this.state, required this.restoId});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: KaataTheme.backgroundOf(context),
      body: SafeArea(
        child: ResponsiveCenter(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: Colors.red.withOpacity(0.1),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.lock_outline,
                      size: 44, color: Colors.red),
                ),
                const SizedBox(height: 22),
                const Text(
                  'Aplikasi Terkunci Sementara',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 10),
                Text(
                  'Tagihan langganan KaataGo belum lunas. Merchant ini bisa '
                  'dipakai lagi begitu pembayarannya diterima.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      fontSize: 13, color: KaataTheme.mutedOf(context)),
                ),
                const SizedBox(height: 20),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: KaataTheme.surfaceOf(context),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: KaataTheme.borderOf(context)),
                  ),
                  child: Column(
                    children: [
                      if (state.amount != null)
                        Text(_rupiah.format(state.amount),
                            style: const TextStyle(
                                fontSize: 24, fontWeight: FontWeight.bold)),
                      if (state.dueDate != null) ...[
                        const SizedBox(height: 4),
                        Text(
                          'Jatuh tempo ${_tanggal.format(state.dueDate!)}',
                          style: TextStyle(
                              fontSize: 12, color: KaataTheme.mutedOf(context)),
                        ),
                      ],
                      if (state.invoiceId != null) ...[
                        const SizedBox(height: 2),
                        Text(state.invoiceId!,
                            style: TextStyle(
                                fontSize: 11,
                                color: KaataTheme.mutedOf(context))),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 22),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => BillingScreen(restoId: restoId),
                      ),
                    ),
                    icon: const Icon(Icons.receipt_long_outlined, size: 18),
                    label: const Text('Lihat & Bayar Tagihan'),
                  ),
                ),
                const SizedBox(height: 16),
                const _JalanKeluarMerchant(),
                const SizedBox(height: 6),
                TextButton.icon(
                  onPressed: () async {
                    if (!await confirmLogout(context)) return;
                    if (!context.mounted) return;
                    await context.read<AuthProvider>().signOut();
                    if (!context.mounted) return;
                    Navigator.of(context).popUntil((r) => r.isFirst);
                  },
                  icon: const Icon(Icons.logout, size: 17),
                  label: const Text('Keluar'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Pintu KaataGo Support di layar verifikasi, berbingkai seperti tombol.
///
/// Isinya [SupportFab] dalam bentuk barisnya — pintu yang sama dengan
/// yang duduk di beranda, lengkap dengan daftar tiket dan penanda belum
/// dibaca. Yang dibungkus cuma tampilannya: di layar ini ia berdiri
/// sendiri di antara dua tombol, dan satu baris tanpa bingkai di tengah
/// kolom tidak terbaca sebagai sesuatu yang bisa diketuk.
class _KotakSupport extends StatelessWidget {
  const _KotakSupport();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: KaataTheme.borderOf(context)),
      ),
      child: const SupportFab(sebagaiBaris: true),
    );
  }
}
