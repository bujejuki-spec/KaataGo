import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../db/announcement_repository.dart';
import '../providers/auth_provider.dart';
import '../screens/customer_inbox_screen.dart';
import '../screens/inbox_screen.dart';
import 'hub_menu_tile.dart';

/// Pintu masuk kotak pesan di setiap hub, lengkap dengan jumlah pesan
/// yang belum dibaca.
///
/// Angkanya dimuat sekali saat hub dibuka. Memantaunya terus-menerus
/// berarti satu koneksi realtime lagi hanya demi sebuah titik merah —
/// mahal untuk sesuatu yang isinya berubah beberapa kali sebulan.
class InboxTile extends StatefulWidget {
  /// Kotak masuk pelanggan, bukan karyawan.
  ///
  /// Isinya lahir dari aturan yang berbeda: pelanggan tidak punya
  /// "resto sendiri", yang dia punya adalah daftar resto yang pernah
  /// dia datangi. Memakai kotak masuk karyawan untuknya berarti promo
  /// resto tidak pernah muncul — yang sampai cuma kabar versi baru.
  final bool forCustomer;

  const InboxTile({super.key, this.forCustomer = false});

  @override
  State<InboxTile> createState() => _InboxTileState();
}

/// Jumlah pesan belum dibaca, terlepas dari kartunya.
///
/// Diangkat keluar dari State supaya sidebar cangkang bisa memakai
/// angka yang sama. Tanpa ini, satu-satunya tempat angka itu hidup
/// adalah di dalam [_InboxTileState] — dan sidebar, yang tidak merender
/// kartunya, tidak punya cara apa pun mendapatkannya.
Future<int> jumlahBelumDibaca(
  BuildContext context, {
  bool forCustomer = false,
}) async {
  final auth = context.read<AuthProvider>();
  final email = auth.user?.email;
  if (email == null && !forCustomer) return 0;
  final restoIds =
      forCustomer ? await customerRestoIds(context) : const <String>{};
  try {
    final items = forCustomer
        ? await AnnouncementRepository()
            .customerInbox(email: email, restoIds: restoIds)
        : await AnnouncementRepository()
            .inboxFor(email!, restoId: auth.restoId);
    return items.where((i) => !i.read).length;
  } catch (_) {
    // Offline — jangan menampilkan galat untuk sesuatu sesepele
    // penanda jumlah.
    return 0;
  }
}

class _InboxTileState extends State<InboxTile> {
  int _unread = 0;

  @override
  void initState() {
    super.initState();
    _loadUnread();
  }

  Future<void> _loadUnread() async {
    final jumlah =
        await jumlahBelumDibaca(context, forCustomer: widget.forCustomer);
    if (!mounted) return;
    setState(() => _unread = jumlah);
  }

  @override
  Widget build(BuildContext context) {
    return HubMenuTile(
      icon: Icons.inbox_outlined,
      title: 'Kotak Masuk',
      subtitle: _unread > 0
          ? '$_unread pesan belum dibaca'
          : widget.forCustomer
              ? 'Promo merchant & info versi terbaru'
              : 'Pengumuman & info versi terbaru KaataGo',
      color: const Color(0xFF0EA5E9),
      // Angkanya pindah dari judul ke penanda merah. Sebagai tulisan
      // "(3 baru)" ia terbaca sebagai bagian dari nama menunya dan ikut
      // luput bersama seluruh baris; sebagai bulatan merah ia satu-
      // satunya benda berwarna itu di layar.
      badgeCount: _unread,
      onTap: () async {
        await Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => widget.forCustomer
                ? const CustomerInboxScreen()
                : const InboxScreen(),
          ),
        );
        _loadUnread();
      },
    );
  }
}
