import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/customer_order.dart';
import '../models/metode_bayar.dart';
import '../theme.dart';
import '../utils/id_time.dart';
import 'rincian_pungutan.dart';

/// Nama metode bayar yang sama di mana pun ia ditampilkan.
///
/// Baris lama menyimpan label tampilan ('QRIS'), yang baru menyimpan
/// kuncinya ('qris'). Dibaca mentah, satu hari bisa menampilkan dua
/// baris "QRIS" dan "qris" sebagai dua metode berbeda.
String labelMetodeBayar(CustomerOrder o) => labelMetodeDari(o.paymentMethod);

/// Sama, tapi dari nilai mentahnya — dipakai hasil agregat server yang
/// mengembalikan `payment_method` apa adanya.
///
/// Daftarnya TIDAK ditulis ulang di sini. Sebelumnya fungsi ini punya
/// switch-nya sendiri yang cuma mengenal 'qris' dan 'transfer', dengan
/// `default` mengembalikan 'Tunai' — jadi 'qris_static', metode yang
/// sudah dipakai belasan merchant, terbaca sebagai uang di laci kasir.
/// Saldo non-tunai jadi nol, dan saldo tunai naik sebesar QRIS statis
/// yang tidak pernah masuk laci.
///
/// `default` yang menebak itulah bentuk galatnya: metode baru mana pun
/// akan diam-diam jadi tunai lagi. [MetodeBayar] satu-satunya daftar
/// metode, dan kode yang tidak ada di sana ditampilkan apa adanya —
/// terlihat aneh, dan memang harus terlihat.
String labelMetodeDari(String? metode) =>
    metode == null ? 'Belum dibayar' : MetodeBayar.labelDari(metode);

/// Satu daftar riwayat pesanan — dipakai Riwayat Pesanan maupun Total
/// Saldo.
///
/// Ditulis sekali, bukan dua kali. Dua daftar yang menampilkan hal yang
/// sama akan berbeda suatu saat: satu mendapat kolom meja, satunya
/// tidak — dan yang membacanya di layar yang salah menyimpulkan datanya
/// memang tidak ada.
class DaftarRiwayatPesanan extends StatelessWidget {
  final List<CustomerOrder> pesanan;

  /// Kalimat saat daftarnya kosong.
  ///
  /// Dioper, bukan ditetapkan di sini: di Riwayat Pesanan yang kosong
  /// berarti "tidak ada pada tanggal ini", di Total Saldo yang tidak
  /// punya tanggal berarti "belum ada sama sekali". Satu kalimat untuk
  /// keduanya pasti salah di salah satunya.
  final String kosong;

  /// Dipanggil saat sebuah pesanan diketuk — biasanya membuka struknya.
  final void Function(CustomerOrder)? onKetuk;

  const DaftarRiwayatPesanan({
    super.key,
    required this.pesanan,
    this.onKetuk,
    this.kosong = 'Belum ada pesanan.',
  });

  @override
  Widget build(BuildContext context) {
    if (pesanan.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 40),
        child: Center(
          child: Text(kosong,
              style: TextStyle(color: KaataTheme.mutedOf(context))),
        ),
      );
    }

    return Column(
      children: [
        for (final o in pesanan) _KartuPesanan(pesanan: o, onKetuk: onKetuk),
      ],
    );
  }
}

/// Separuh tinggi subjudul: ukuran huruf 12 × tinggi baris bawaan 1,2,
/// ditambah 3 piksel jaraknya dari judul, lalu dibagi dua.
///
/// Diturunkan sebanyak ini, harganya duduk tepat di tengah blok dua
/// barisnya — sejajar dengan panah di sebelahnya.
const double _turunHarga = (12 * 1.2 + 3) / 2;

class _KartuPesanan extends StatelessWidget {
  final CustomerOrder pesanan;
  final void Function(CustomerOrder)? onKetuk;

  const _KartuPesanan({required this.pesanan, this.onKetuk});

  @override
  Widget build(BuildContext context) {
    final rp =
        NumberFormat.currency(locale: 'id_ID', symbol: 'Rp ', decimalDigits: 0);
    final muted = KaataTheme.mutedOf(context);
    final jam = DateFormat('HH:mm').format(pesanan.createdAt.toWib());

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: KaataTheme.surfaceOf(context),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: KaataTheme.borderOf(context)),
      ),
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        // Pemisahnya dibuang lewat `shape`, bukan Theme pembungkus:
        // Theme yang dirakit dari tema induk memaku tema lama di
        // seluruh anaknya begitu ia dibangun di subtree yang tidak ikut
        // dibangun ulang saat temanya berganti.
        shape: const Border(),
        collapsedShape: const Border(),
        title: Row(
          children: [
            Expanded(
              child: Text(
                // Nomor antreannya kalau ada; kalau tidak — baris
                // lama sebelum penomoran dipasang — potongan id-nya,
                // supaya tiap kartu tetap punya penyebut.
                pesanan.punyaNomor
                    ? pesanan.nomorTampil
                    : '#${pesanan.id.substring(0, 8).toUpperCase()}',
                style:
                    const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
              ),
            ),
            // Diturunkan setinggi separuh subjudulnya.
            //
            // Harganya duduk di dalam `title`, jadi ia rata dengan
            // BARIS JUDUL saja — sementara yang terlihat orang adalah
            // blok dua baris, judul berikut subjudulnya. Hasilnya
            // harganya tampak terlalu tinggi, tidak sejajar dengan
            // panah di sebelahnya yang memang terpusat ke seluruh
            // kartu.
            //
            // Transform, bukan Padding: padding akan menambah tinggi
            // barisnya, dan judul di sebelah kiri ikut turun mengejar
            // tengah yang baru — persis yang sedang diperbaiki, cuma
            // pindah ke sebelah.
            Transform.translate(
              offset: const Offset(0, _turunHarga),
              child: Text(rp.format(pesanan.total),
                  style: const TextStyle(fontWeight: FontWeight.bold)),
            ),
          ],
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 3),
          child: Text(
            // Empat hal yang membuat sebuah baris riwayat bisa dicari
            // orang: jam, siapa, meja mana, dibayar pakai apa. Tanpa
            // salah satunya, mencocokkan satu pesanan dengan keluhan
            // pelanggan jadi menebak.
            '$jam · ${_siapa(pesanan)}'
            '${pesanan.tableNumber != null ? ' · Meja ${pesanan.tableNumber}' : ''}'
            ' · ${labelMetodeBayar(pesanan)}',
            style: TextStyle(fontSize: 12, color: muted),
          ),
        ),
        childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
        children: [
          for (final i in pesanan.items)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 34,
                    child: Text('${i.quantity}×',
                        style: const TextStyle(fontWeight: FontWeight.w600)),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(i.productName),
                        if (i.notes != null && i.notes!.isNotEmpty)
                          Text(i.notes!,
                              style: TextStyle(fontSize: 11.5, color: muted)),
                      ],
                    ),
                  ),
                  Text(rp.format(i.subtotal),
                      style: TextStyle(fontSize: 12.5, color: muted)),
                ],
              ),
            ),
          // Rincian dari harga barang sampai yang dibayar. Tanpa ini,
          // daftar barang dan totalnya berdiri bersebelahan tanpa
          // penjelasan apa pun untuk selisihnya.
          RincianPungutan(pesanan: pesanan),
          if (onKetuk != null) ...[
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: OutlinedButton.icon(
                onPressed: () => onKetuk!(pesanan),
                icon: const Icon(Icons.receipt_long_outlined, size: 18),
                label: const Text('Cetak ulang struk'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Siapa yang memesan, untuk baris riwayat.
///
/// Dulu baris ini memakai `customerLabel` — dan itu bukan sekadar
/// kepanjangan, melainkan orang yang salah. Untuk pesanan kasir,
/// `customerLabel` berisi email AKUN KASIRNYA, bukan pelanggannya.
/// Jadi barisnya memakan separuh lebarnya untuk memberitahu siapa yang
/// mengetik, bukan siapa yang memesan — sementara nama yang diketik
/// kasir ("Udin", "TyrexKacang") tersimpan di `customerName` dan tidak
/// ditampilkan sama sekali.
///
/// Email juga tidak layak dipajang di sini. Alasannya sudah tertulis di
/// order_card.dart: layar ini dibaca sambil lalu oleh siapa pun yang
/// lewat meja kasir.
///
/// Kalau benar-benar tidak ada nama, yang tersisa dipakai seadanya —
/// dan kalau itu sebuah email, cuma bagian sebelum @-nya. Baris riwayat
/// tanpa penanda siapa pun membuat satu keluhan pelanggan mustahil
/// dicocokkan dengan pesanannya.
String _siapa(CustomerOrder pesanan) {
  final nama = pesanan.customerName?.trim();
  if (nama != null && nama.isNotEmpty) return nama;

  final label = pesanan.customerLabel.trim();
  final at = label.indexOf('@');
  return at > 0 ? label.substring(0, at) : label;
}
