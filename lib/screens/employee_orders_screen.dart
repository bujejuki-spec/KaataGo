import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../db/order_repository.dart';
import '../utils/akses_menu.dart';
import '../models/customer_order.dart';
import '../providers/auth_provider.dart';
import '../widgets/grouped_order_list.dart';
import '../utils/pesan_galat.dart';

/// Live list of incoming orders for this Admin's restaurant — from both
/// Employee Kasir sales and customer self-orders — with their payment
/// status. Grouped by date (newest first), then by Dine In / Take Away
/// within each date, so a busy day doesn't turn into one long
/// undifferentiated list. Reachable by Admin via the app bar icon on the
/// main POS screen.
class EmployeeOrdersScreen extends StatefulWidget {
  const EmployeeOrdersScreen({super.key});

  @override
  State<EmployeeOrdersScreen> createState() => _EmployeeOrdersScreenState();
}

class _EmployeeOrdersScreenState extends State<EmployeeOrdersScreen> {
  final _repo = OrderRepository();

  /// Langganan pesanannya dibuat SEKALI, bukan di dalam build().
  ///
  /// `watchAktif()` mengembalikan stream baru tiap kali dipanggil, jadi
  /// memanggilnya dari build membuat StreamBuilder memutus dan
  /// menyambung langganannya tiap pembangunan ulang — kembali ke
  /// cuplikan awal, dan membakar kuota koneksi realtime tanpa ada yang
  /// bertambah. Lihat catatan panjangnya di chef_home_screen.dart.
  Stream<List<CustomerOrder>>? _aliran;
  String? _restoAliran;

  Stream<List<CustomerOrder>> _aliranUntuk(String restoId) {
    if (_restoAliran != restoId) {
      _restoAliran = restoId;
      _aliran = _repo.watchAktif(restoId);
    }
    return _aliran!;
  }

  @override
  Widget build(BuildContext context) {
    final restoId = context.watch<AuthProvider>().restoId!;

    return berdasarkanAkses(
        context,
        'Pesanan Masuk',
        Scaffold(
          appBar: AppBar(title: const Text('Pesanan Masuk')),
          body: StreamBuilder<List<CustomerOrder>>(
            stream: _aliranUntuk(restoId),
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snapshot.hasError) {
                return Center(
                  child: Text(
                      'Gagal memuat pesanan.\n${pesanGalat(snapshot.error)}',
                      textAlign: TextAlign.center),
                );
              }
              // Pesanan yang dibatalkan atau hangus tidak ikut ditampilkan.
              //
              // Layar dapur sudah membuangnya sejak awal, layar ini belum —
              // dan karena kartunya membaca status bayar sebagai "lunas atau
              // bukan", pesanan yang ditarik pelanggannya muncul di sini
              // dengan label Menunggu Pembayaran. Yang membacanya wajar
              // menyiapkan makanannya.
              final orders =
                  (snapshot.data ?? []).where((o) => !o.isVoid).toList();
              if (orders.isEmpty) {
                return const Center(child: Text('Belum ada pesanan masuk.'));
              }
              return GroupedOrderList(
                key: ValueKey(Theme.of(context).brightness),
                orders: orders,
                expandItems: false,
                collapsibleDays: true,
                // Tidak ada lagi tombol "Mulai Disiapkan" di sini.
                //
                // Yang menyatakan sebuah pesanan mulai dikerjakan sekarang
                // pembayarannya sendiri: pemicu
                // `trg_lunas_langsung_disiapkan` memindahkannya ke Diproses
                // begitu `payment_status` jadi 'paid'
                // (`supabase/lunas_langsung_disiapkan.sql`).
                //
                // Jadi tidak ada satu pun pesanan yang bisa berada di
                // keadaan yang dulu dilayani tombol itu — lunas tapi masih
                // menunggu. Tombol yang tidak pernah bisa muncul lebih
                // buruk daripada tombol yang tidak ada: ia tetap dibaca,
                // diuji, dan dipelihara oleh orang yang mengira ia bekerja.
              );
            },
          ),
        ));
  }
}
