import 'dart:async';

import 'package:flutter/widgets.dart';

/// Apakah aplikasinya sedang dilihat orang.
///
/// ── Kenapa ada ──────────────────────────────────────────────────────
///
/// Beberapa penanda angka bertanya berkala ke server. Di ponsel itu
/// berhenti sendiri saat aplikasinya ditutup. Di konsol web tidak:
/// satu tab yang dibiarkan terbuka semalaman terus bertanya sampai
/// pagi, kepada layar yang tidak ada seorang pun menatapnya.
///
/// Satu penanda Kotak Masuk yang bertanya tiap 40 detik menghabiskan
/// sekitar 300 MB sehari dengan cara itu. Jatah egress gratis Supabase
/// 5 GB sebulan.
///
/// ── Yang dijanjikan, dan yang tidak ────────────────────────────────
///
/// Yang dijanjikan: saat tab tersembunyi, perulangan berhenti di
/// [tunggu] dan tidak ada permintaan baru. Saat tab kembali terlihat,
/// perulangan langsung jalan lagi — tidak menunggu sisa jeda, supaya
/// angkanya sudah benar sebelum orangnya sempat melihat.
///
/// Yang TIDAK dijanjikan: ini bukan penjaga ketepatan. Angka yang
/// terlambat beberapa detik sesudah tab dibuka tidak merugikan siapa
/// pun; angka yang hilang akan dicari.
class TabTerlihat {
  TabTerlihat._() {
    _pendengar = AppLifecycleListener(
      onStateChange: (keadaan) {
        final kini = switch (keadaan) {
          AppLifecycleState.resumed => true,
          AppLifecycleState.inactive => true,
          // hidden dan paused: di web keduanya berarti tabnya tidak
          // terlihat — diminimalkan, atau tertutup tab lain.
          AppLifecycleState.hidden => false,
          AppLifecycleState.paused => false,
          AppLifecycleState.detached => false,
        };
        if (kini == _terlihat) return;
        _terlihat = kini;
        if (kini) _bangunkanSemua();
      },
    );
  }

  static final TabTerlihat instance = TabTerlihat._();

  // ignore: unused_field
  late final AppLifecycleListener _pendengar;

  bool _terlihat = true;
  final _penunggu = <Completer<void>>[];

  bool get terlihat => _terlihat;

  void _bangunkanSemua() {
    final daftar = List<Completer<void>>.from(_penunggu);
    _penunggu.clear();
    for (final c in daftar) {
      if (!c.isCompleted) c.complete();
    }
  }

  /// Selesai begitu tabnya terlihat. Langsung selesai kalau memang
  /// sedang terlihat.
  Future<void> tunggu() {
    if (_terlihat) return Future.value();
    final c = Completer<void>();
    _penunggu.add(c);
    return c.future;
  }

  /// Menunggu [jeda], tapi berhenti menghitung selama tab tersembunyi.
  ///
  /// Jadi tab yang tersembunyi dua jam tidak pulang membawa dua jam
  /// pertanyaan yang tertunda — ia bertanya sekali, lalu lanjut seperti
  /// biasa.
  Future<void> jedaLalu(Duration jeda) async {
    await Future<void>.delayed(jeda);
    await tunggu();
  }

  /// Hanya untuk tes.
  @visibleForTesting
  static void setUntukTes({required bool terlihat}) {
    instance._terlihat = terlihat;
    if (terlihat) instance._bangunkanSemua();
  }
}
