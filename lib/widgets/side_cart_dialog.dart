import 'package:flutter/material.dart';

/// Lebar panel keranjang tetap di layar lebar.
///
/// Disebut sekali di sini dan dipakai bersama oleh tata letaknya maupun
/// popup di sebelahnya. Dua angka terpisah akan berpisah, dan yang
/// terlihat adalah popup yang menutupi keranjang sedikit — persis
/// cukup untuk menyembunyikan baris terakhirnya.
const kSideCartWidth = 360.0;

/// Membuka popup di tengah layar, selebar yang masih enak dibaca.
///
/// Dulu ia minggir ke kiri di layar lebar, supaya panel keranjang di
/// kanan tidak tertutup: kasir membacakan pesanan sambil pelanggan
/// menyebutkannya, dan keranjang itu yang sedang dibaca. Minggirnya
/// dicabut atas permintaan — popup yang berdiri jauh dari tengah layar
/// terbaca seperti salah tempat, dan itu terlihat pada tiap popup,
/// sementara keranjang yang tertutup cuma mengganggu saat sedang
/// dibaca.
///
/// Namanya ditahan, bukan dibuang bersama perilakunya. Ia dipanggil
/// dari beberapa layar, dan `kSideCartWidth` di bawah masih dipakai
/// tata letaknya; mengganti nama di tengah jalan cuma menambah riak
/// tanpa menambah kejelasan.
Future<T?> showDialogBesideCart<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
}) {
  return showDialog<T>(
    context: context,
    // Dialognya dibuka di navigator yang SAMA dengan yang
    // menutupnya. Lihat catatan di dialog_di_navigator_test.dart.
    useRootNavigator: false,
    barrierDismissible: barrierDismissible,
    builder: builder,
  );
}
