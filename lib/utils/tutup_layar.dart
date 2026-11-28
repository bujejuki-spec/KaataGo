import 'package:flutter/material.dart';

/// Menutup layar ini — kalau memang ada yang bisa ditutup.
///
/// ── Kenapa perlu diperiksa ───────────────────────────────────────────
///
/// Layar yang selesai menyimpan biasanya menutup dirinya sendiri dengan
/// `Navigator.pop()`. Itu benar selama ia memang DIDORONG ke atas
/// sesuatu.
///
/// Konsol web tidak mendorongnya: `WebShellScreen` menaruh layar yang
/// dipilih langsung di `body`-nya. Di sana `pop()` mencabut satu-satunya
/// rute yang ada, dan yang tersisa Navigator kosong — digambar PUTIH.
/// Yang terlihat orang: menekan Kirim membuat seluruh aplikasinya jadi
/// halaman putih yang tidak bisa diapa-apakan.
///
/// Hal yang sama berlaku di dalam cangkang menu: layar menu MENGGANTI
/// beranda, jadi tidak ada rute di bawahnya.
///
/// Memeriksa lebih dulu tidak pernah salah: menutup sesuatu yang tidak
/// bisa ditutup bukan maksud siapa pun.
void tutupLayar(BuildContext context, [Object? hasil]) {
  final nav = Navigator.of(context);
  if (nav.canPop()) nav.pop(hasil);
}

/// Bentuk yang sama untuk NavigatorState yang sudah dipegang.
///
/// Dipakai sesudah `await`, saat context-nya sudah tidak boleh dibaca
/// lagi.
void tutupLayarDari(NavigatorState nav, [Object? hasil]) {
  if (nav.canPop()) nav.pop(hasil);
}
