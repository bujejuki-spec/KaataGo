import 'package:flutter/material.dart';

import '../theme.dart';
import 'package:intl/intl.dart';

import '../models/customer_order.dart';
import '../models/order_type.dart';
import '../utils/id_time.dart';
import '../models/metode_bayar.dart';

/// Nama metode bayar yang layak dibaca orang.
///
/// Daftarnya dulu ditulis di sini — 'cash', 'qris', 'transfer — dan
/// tidak ikut ditambahi saat QRIS Statis lahir. Kodenya lolos apa
/// adanya, jadi kartunya memamerkan chip bertuliskan "qris_static" di
/// sebelah "Tunai" dan "Transfer": istilah basis data bocor ke layar
/// kasir.
///
/// [MetodeBayar.labelDari] sudah menanganinya, termasuk kode warisan,
/// dan tetap memulangkan kode mentah untuk yang benar-benar asing —
/// struk lama tidak boleh berubah jadi kosong hanya karena kodenya
/// sudah tidak dipakai.
String _paymentMethodLabel(String raw) => MetodeBayar.labelDari(raw);

/// Shared order-detail card used by both the Admin's and Chef's
/// "Pesanan Masuk" views: customer/kasir label, table number, payment
/// status, source (Kasir sale vs self-order), itemized list, and total.
///
/// [actions], if provided, renders below the total — the Chef view uses
/// this slot for its "Mulai Masak" / "Selesai" buttons.
class OrderCard extends StatefulWidget {
  final CustomerOrder order;
  final Widget? actions;

  /// Terbuka saat pertama digambar. Layar dapur membiarkannya terbuka —
  /// isinya justru yang harus dibaca; layar Pesanan Masuk memulainya
  /// tertutup karena di sana orang mencari satu pesanan di antara
  /// puluhan.
  final bool initiallyExpanded;

  /// Kepala kartu yang menonjolkan nomor antrean, lama penyiapan, dan
  /// berapa item yang sudah siap.
  ///
  /// Dipakai layar Status Pesanan, yang dibaca sambil berjalan membawa
  /// piring. Nomor sebesar chip 12 piksel terbaca kalau kartunya
  /// dipegang di tangan; tidak kalau layarnya tergeletak di meja antar
  /// dan dilirik dari samping.
  ///
  /// Mati di tempat lain: Pesanan Masuk dan Riwayat ditelusuri sambil
  /// duduk, dan di sana yang dicari nama atau tanggal — bukan nomor
  /// yang harus terbaca dari jauh.
  final bool nomorBesar;

  const OrderCard({
    super.key,
    required this.order,
    this.actions,
    this.initiallyExpanded = true,
    this.nomorBesar = false,
  });

  @override
  State<OrderCard> createState() => _OrderCardState();
}

class _OrderCardState extends State<OrderCard> {
  late bool _expanded = widget.initiallyExpanded;

  @override
  Widget build(BuildContext context) {
    final order = widget.order;
    final actions = widget.actions;
    final currency = NumberFormat.currency(
      locale: 'id_ID',
      symbol: 'Rp ',
      decimalDigits: 0,
    );
    final dateFmt = DateFormat('dd MMM, HH:mm', 'id_ID');
    // Status bayar diambil dari nilainya sendiri, bukan dari "lunas atau
    // bukan". Dengan dua nilai saja, pesanan yang dibatalkan jatuh ke
    // sisi "bukan" dan terbaca **Menunggu Pembayaran** — kartu yang
    // menagih uang untuk pesanan yang sudah ditarik.
    final (String labelBayar, MaterialColor warnaBayar) =
        switch (order.paymentStatus) {
      OrderPaymentStatus.paid => ('Sudah Dibayar', Colors.green),
      OrderPaymentStatus.pending => ('Menunggu Pembayaran', Colors.orange),
      OrderPaymentStatus.cancelled => ('Dibatalkan', Colors.red),
      OrderPaymentStatus.expired => ('Hangus', Colors.grey),
    };

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: KaataTheme.surfaceOf(context),
        borderRadius: BorderRadius.circular(14),
        // Garis tepi, bukan sekadar bayangan: dengan banyak pesanan
        // beruntun, bayangan tipis membuat batas antar kartu nyaris tak
        // terlihat dan dua pesanan mudah terbaca sebagai satu.
        border: Border.all(color: KaataTheme.borderOf(context)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (widget.nomorBesar) ...[
              _KepalaAntrean(order: order),
              const SizedBox(height: 12),
            ],
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Row(
                    children: [
                      // Nomor antreannya paling depan: itu yang
                      // diteriakkan ke ruangan, dan yang dicari mata
                      // kasir saat pelanggan menyebutnya.
                      // Disembunyikan saat kepala antrean menyala.
                      //
                      // Kepala itu sudah memuat nomor, nama, dan
                      // tempatnya — besar, dan di baris paling atas.
                      // Mengulanginya sebagai chip kecil tepat di
                      // bawahnya membuat satu pesanan menyebut nomornya
                      // dua kali dengan ukuran berbeda, dan yang
                      // membacanya sambil membawa piring harus
                      // memastikan dulu keduanya memang sama.
                      if (order.punyaNomor && !widget.nomorBesar) ...[
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: KaataTheme.brand.withOpacity(0.14),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            order.nomorTampil,
                            style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                color: KaataTheme.brand),
                          ),
                        ),
                        const SizedBox(width: 8),
                      ],
                      if (order.tableNumber != null && !widget.nomorBesar) ...[
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: KaataTheme.tintOf(context, Colors.blueGrey),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            'Meja ${order.tableNumber}',
                            style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                color: Colors.blueGrey),
                          ),
                        ),
                        const SizedBox(width: 8),
                      ] else if (!widget.nomorBesar &&
                          order.orderType == OrderType.takeAway &&
                          order.customerName != null &&
                          order.customerName!.isNotEmpty) ...[
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: KaataTheme.tintOf(context, Colors.amber),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            'a.n. ${order.customerName}',
                            style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                color:
                                    KaataTheme.onTintOf(context, Colors.amber)),
                          ),
                        ),
                        const SizedBox(width: 8),
                      ],
                      Flexible(
                        child: Text(
                          '#${order.id.substring(0, 8).toUpperCase()}',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: KaataTheme.tintOf(context, warnaBayar),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    labelBayar,
                    style: TextStyle(
                      color: KaataTheme.onTintOf(context, warnaBayar),
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: order.source == OrderSource.kasir
                        ? KaataTheme.tintOf(context, Colors.indigo)
                        : KaataTheme.tintOf(context, Colors.purple),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    order.source == OrderSource.kasir
                        ? 'Kasir${order.paymentMethod != null ? ' • ${_paymentMethodLabel(order.paymentMethod!)}' : ''}'
                        : 'Pesanan Mandiri',
                    style: TextStyle(
                      fontSize: 11,
                      color: order.source == OrderSource.kasir
                          ? Colors.indigo
                          : Colors.purple,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: order.orderType == OrderType.takeAway
                        ? KaataTheme.tintOf(context, Colors.amber)
                        : KaataTheme.tintOf(context, Colors.teal),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        order.orderType == OrderType.takeAway
                            ? Icons.shopping_bag_outlined
                            : Icons.restaurant_outlined,
                        size: 12,
                        color: order.orderType == OrderType.takeAway
                            ? KaataTheme.onTintOf(context, Colors.amber)
                            : KaataTheme.onTintOf(context, Colors.teal),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        kOrderTypeLabels[order.orderType]!,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: order.orderType == OrderType.takeAway
                              ? KaataTheme.onTintOf(context, Colors.amber)
                              : KaataTheme.onTintOf(context, Colors.teal),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Text(dateFmt.format(order.createdAt.toWib()),
                    style: const TextStyle(color: Colors.grey, fontSize: 12)),
              ],
            ),
            const Divider(height: 16),
            InkWell(
              onTap: () => setState(() => _expanded = !_expanded),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  children: [
                    Icon(_expanded ? Icons.expand_less : Icons.expand_more,
                        size: 18, color: KaataTheme.mutedOf(context)),
                    const SizedBox(width: 6),
                    Text(
                      '${order.items.fold<int>(0, (sum, i) => sum + i.quantity)} item',
                      style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: KaataTheme.mutedOf(context)),
                    ),
                    const Spacer(),
                    if (!_expanded)
                      Text(
                        'Lihat rincian',
                        style: TextStyle(
                            fontSize: 12, color: KaataTheme.mutedOf(context)),
                      ),
                  ],
                ),
              ),
            ),
            if (_expanded) ...[
              const SizedBox(height: 6),
              ...order.items.map(
                (item) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                              child: Text(
                                  '${item.productName} x${item.quantity}')),
                          Text(currency.format(item.subtotal)),
                        ],
                      ),
                      if (item.notes != null && item.notes!.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 1),
                          child: Text(
                            item.notes!,
                            style: TextStyle(
                                fontSize: 12,
                                color: KaataTheme.mutedOf(context)),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ],
            const Divider(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('Total',
                    style: TextStyle(fontWeight: FontWeight.bold)),
                Text(currency.format(order.total),
                    style: const TextStyle(fontWeight: FontWeight.bold)),
              ],
            ),
            if (actions != null) ...[
              const SizedBox(height: 12),
              actions,
            ],
          ],
        ),
      ),
    );
  }
}

/// Kepala kartu untuk layar Status Pesanan.
///
/// Tiga hal yang benar-benar dipakai orang yang mengantar makanan:
/// nomor antreannya, sudah berapa lama disiapkan, dan berapa item yang
/// sudah siap.
///
/// Lamanya dihitung dari pesanan dibuat, bukan dari saat ia mulai
/// disiapkan — kolom untuk itu tidak ada, dan menambahkannya berarti
/// migrasi tersendiri. Angkanya tetap menjawab pertanyaan yang sama:
/// mana yang paling lama menunggu.
/// Siapa pesanan ini, dalam satu baris.
///
/// Namanya lebih dulu kalau ada, lalu tempatnya. Tanpa nama, tempatnya
/// berdiri sendiri — "Meja 4" sudah cukup untuk mengantar, dan
/// "Tamu · Meja 4" cuma menambah satu kata yang tidak memberi tahu apa
/// pun.
///
/// `customerLabel` sengaja TIDAK dipakai sebagai cadangan: isinya email
/// atau kata "Tamu", dan email orang di layar yang dibaca sambil lalu
/// oleh siapa pun yang lewat bukan hal yang perlu ditampilkan.
String _siapa(CustomerOrder order) {
  final nama = order.customerName?.trim();
  final tempat = order.tableNumber != null && order.tableNumber!.isNotEmpty
      ? 'Meja ${order.tableNumber}'
      : 'Take Away';
  if (nama == null || nama.isEmpty) return tempat;
  return '$nama · $tempat';
}

class _KepalaAntrean extends StatelessWidget {
  final CustomerOrder order;

  const _KepalaAntrean({required this.order});

  @override
  Widget build(BuildContext context) {
    final muted = KaataTheme.mutedOf(context);
    final menit = DateTime.now().difference(order.createdAt).inMinutes;

    // Di atas 20 menit barulah warnanya berubah.
    //
    // Penanda yang menyala sejak menit pertama berhenti berarti apa-apa:
    // semua kartu merah sama saja dengan tidak ada kartu merah.
    final lama = menit >= 20;

    final siap = order.itemsDone.length;
    final total = order.items.length;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Container(
          // Lebarnya dipatok supaya nomor satu digit dan tiga digit
          // tetap sejajar antar kartu; TINGGINYA tidak — tinggi yang
          // dipatok mati meluber begitu pemakainya membesarkan ukuran
          // teks di setelan HP-nya, dan yang muncul garis belang
          // kuning-hitam di tengah daftar pesanan.
          constraints: const BoxConstraints(minWidth: 58),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [KaataTheme.brand, KaataTheme.brandDark],
            ),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                order.punyaNomor ? order.nomorTampil.replaceAll('#', '') : '—',
                style: const TextStyle(
                  fontSize: 22,
                  height: 1,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                  letterSpacing: 0.5,
                ),
              ),
              const SizedBox(height: 2),
              const Text('ANTREAN',
                  style: TextStyle(
                      fontSize: 7.5,
                      letterSpacing: 0.8,
                      fontWeight: FontWeight.bold,
                      color: Colors.white70)),
            ],
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Siapa, lebih dulu daripada sudah berapa lama.
              //
              // Yang memegang layar ini mengantar makanan ke orangnya,
              // bukan mengawasi jam. Nomor antrean dipakai memanggil,
              // namanya dipakai memastikan — dan tanpa nama, yang
              // mengantar harus menyebut nomor ke seluruh ruangan dan
              // menunggu ada yang mengangkat tangan.
              Row(
                children: [
                  Icon(
                    order.orderType == OrderType.takeAway
                        ? Icons.shopping_bag_outlined
                        : Icons.table_restaurant_outlined,
                    size: 14,
                    color: muted,
                  ),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Text(
                      _siapa(order),
                      style: const TextStyle(
                          fontSize: 14.5, fontWeight: FontWeight.bold),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 5),
              Row(
                children: [
                  Icon(Icons.schedule,
                      size: 14, color: lama ? const Color(0xFFB45309) : muted),
                  const SizedBox(width: 5),
                  Text(
                    menit < 1 ? 'Baru saja' : '$menit menit',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: lama ? FontWeight.bold : FontWeight.w600,
                      color: lama ? const Color(0xFFB45309) : muted,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              if (total > 0)
                Row(
                  children: [
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: siap / total,
                          minHeight: 6,
                          backgroundColor: KaataTheme.softFillOf(context),
                          valueColor:
                              const AlwaysStoppedAnimation(Color(0xFF10B981)),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text('$siap/$total siap',
                        style: TextStyle(fontSize: 11.5, color: muted)),
                  ],
                ),
            ],
          ),
        ),
      ],
    );
  }
}
