import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/customer_order.dart';
import '../models/product.dart';

/// Mirrors the local product catalog into Supabase's `products` table so
/// the customer self-order app (a different device/install, no shared
/// local SQLite) can browse the same products and stock in real time.
///
/// Every row carries a `resto_id` so multiple restaurants can share this
/// same table without seeing each other's products.
///
/// The employee app remains the source of truth for writes — this is a
/// best-effort mirror, called after every local product/stock change.
///
/// (Class name kept as `FirestoreProductRepository` from the original
/// Firebase implementation to avoid touching every call site during the
/// Supabase migration — it's Postgres-backed now.)
/// Kolom baris produk yang diminta dari server — TANPA `photo_base64`.
///
/// Disebut satu per satu, bukan `select()` yang berarti "semua kolom".
///
/// Fotonya hidup di tabelnya sendiri (`product_photos`) dan diambil
/// terpisah oleh [FotoMenuRepository]. Tapi kolom lamanya masih ada di
/// baris produk, dan `select()` ikut membawanya — 1,37 MB sekali muat,
/// dibanding 22,8 KB tanpanya. Enam puluh kali lipat, dan dibayar ulang
/// tiap kali kasir membuka layar, pelanggan memindai QR, dan tiap kali
/// stok berubah karena aliran realtime mengirim barisnya lagi.
///
/// Itulah yang menghabiskan kuota egress merchant — bukan jumlah
/// pengunjungnya.
const _kolomProduk = 'id, resto_id, name, category, price, stock, '
    'description, photo_url, level_groups, level_prices, toppings, '
    'max_toppings, ppn_exempt, service_exempt, out_of_stock, badges';

class FirestoreProductRepository {
  final _client = Supabase.instance.client;

  Future<void> upsert(Product product, String restoId) async {
    await _client.from('products').upsert({
      ...product.toMap(),
      'resto_id': restoId,
    });
  }

  Future<void> delete(String id) async {
    await _client.from('products').delete().eq('id', id);
  }

  /// Berapa pesanan yang masih berjalan memakai produk ini.
  ///
  /// Penjaga yang SEBENARNYA adalah pemicu di server — ia berlaku
  /// untuk semua jalan masuk, termasuk yang belum ada. Angka ini
  /// cuma supaya layarnya bisa mengatakan BERAPA, dan mengatakannya
  /// sebelum orangnya menjawab "ya" pada pertanyaan yang jawabannya
  /// sudah pasti ditolak.
  Future<int> pesananBerjalanUntuk(String id) async {
    final n = await _client
        .rpc('pesanan_berjalan_untuk_produk', params: {'p_product_id': id});
    return (n as num?)?.toInt() ?? 0;
  }

  /// Menu resto ini, terus diperbarui.
  ///
  /// Aliran realtime TIDAK BISA memilih kolom: `.stream()` selalu
  /// mengirim baris utuh, dan payload perubahannya juga baris utuh.
  /// Jadi selama `products.photo_base64` masih berisi, tiap pengurangan
  /// stok — yaitu tiap pesanan masuk — mengirim ulang seluruh album ke
  /// setiap perangkat pelanggan yang sedang membuka menu.
  ///
  /// Itu sebabnya fotonya dipindahkan ke `product_photos` dan kolom
  /// lamanya dikosongkan. Sesudah itu baris produk jadi ringan, dan
  /// perubahan stok hanya membawa angka.
  ///
  /// Fotonya sendiri diambil [FotoMenuRepository] sekali per merchant,
  /// lalu diingat — lihat catatan di sana.
  Stream<List<Product>> watchAll(String restoId) {
    return _client
        .from('products')
        .stream(primaryKey: ['id'])
        .eq('resto_id', restoId)
        // Menaik, dan disebut tegas — aliran realtime bawaannya
        // menurun, jadi tanpa ini menunya berurut dari Z ke A.
        .order('name', ascending: true)
        .map((rows) => rows.map((r) => Product.fromMap(r)).toList());
  }

  /// Seluruh produk satu merchant, sekali ambil.
  ///
  /// Dipakai layar menu pelanggan sebagai pengganti [watchAll]. Dua
  /// alasan, dan keduanya nyata:
  ///
  /// 1. `.stream()` membuka WebSocket per pelanggan dan mengirim baris
  ///    utuh tiap kali apa pun berubah. Menu tidak butuh itu — yang
  ///    berubah di tengah makan cuma stok.
  /// 2. WebSocket yang gagal mematikan SELURUH menu. Sudah terjadi:
  ///    layanan realtime menolak sambungan, dan yang dilihat pelanggan
  ///    yang memindai QR bukan menu yang agak basi, melainkan
  ///    "Gagal memuat produk."
  ///
  /// Urutannya disebut tegas, sama seperti di [watchAll] — menu yang
  /// berurut dari Z ke A terlihat seperti kerusakan.
  Future<List<Product>> getAllOnce(String restoId) async {
    final rows = await _client
        .from('products')
        .select(_kolomProduk)
        .eq('resto_id', restoId)
        .order('name', ascending: true);
    return rows.map((r) => Product.fromMap(r)).toList();
  }

  /// Stok terkini saja, bukan seluruh menu.
  ///
  /// ── Kenapa ada selain [getAllOnce] ─────────────────────────────────
  ///
  /// Layar menu pelanggan menyegarkan dirinya berkala. Kalau tiap
  /// penyegaran mengambil seluruh baris produk, penyegaran itu LEBIH
  /// BOROS daripada aliran realtime yang digantikannya: aliran
  /// mengirim satu baris saat ada yang berubah, penyegaran mengirim
  /// seluruh menu tiap kali — berubah atau tidak.
  ///
  /// 47 produk: baris penuh ≈ 14 kB, tiga kolom ini ≈ 1,4 kB. Sepuluh
  /// kali lebih kecil, dan itu satu-satunya yang benar-benar berubah
  /// selama orang makan.
  ///
  /// Nama, harga, dan deskripsi tidak ikut. Keduanya memang berubah —
  /// tapi hitungan hari, bukan menit, dan layar yang dibuka ulang
  /// sudah mengambilnya lagi lewat [getAllOnce].
  Future<Map<String, ({int stock, bool outOfStock})>> stokTerkini(
      String restoId) async {
    final rows = await _client
        .from('products')
        .select('id, stock, out_of_stock')
        .eq('resto_id', restoId);
    return {
      for (final r in rows)
        r['id'].toString(): (
          stock: (r['stock'] as num?)?.toInt() ?? 0,
          outOfStock: r['out_of_stock'] as bool? ?? false,
        ),
    };
  }

  /// Mengambil stok untuk sebuah pesanan, dan boleh menolak.
  ///
  /// Menggantikan `decrement_stock`, yang tidak pernah menolak apa pun:
  /// ia memakai `greatest(stock - qty, 0)`, jadi tiga orang yang memesan
  /// barang terakhir bersamaan ketiganya berhasil dan angkanya cuma
  /// berhenti di nol — tanpa satu pun jejak bahwa kelebihannya terjadi.
  ///
  /// Yang di sini memeriksa dan mengambil dalam satu perintah, di server,
  /// jadi yang tercepat menang dan sisanya dilempar galat berisi nama
  /// barangnya. Semua atau tidak sama sekali: pesanan berisi lima barang
  /// yang satu di antaranya habis tidak boleh masuk separuh.
  ///
  /// Produk yang stoknya `null` tidak dihitung dan tidak pernah ditolak —
  /// itu seluruh alasan angka stok dulu dilepas.
  Future<void> ambilStok(String restoId, List<CustomerOrderItem> items) async {
    if (items.isEmpty) return;
    await _client.rpc('ambil_stok', params: {
      'p_resto_id': restoId,
      'p_items': [for (final i in items) i.toMap()],
    });
  }

  /// Mengembalikan stok pesanan yang batal di tengah jalan.
  ///
  /// Dipakai saat pesanannya sudah mengambil stok tapi barisnya gagal
  /// dibuat. Tanpa ini, kegagalan menyimpan pesanan menelan stoknya dan
  /// barang yang ada di rak berhenti bisa dijual.
  Future<void> kembalikanStok(
      String restoId, List<CustomerOrderItem> items) async {
    if (items.isEmpty) return;
    await _client.rpc('kembalikan_stok', params: {
      'p_resto_id': restoId,
      'p_items': [for (final i in items) i.toMap()],
    });
  }

  /// Pengurangan lama yang tidak pernah menolak.
  ///
  /// Disisakan untuk kasir: yang berdiri di meja kasir memegang
  /// barangnya di tangan, dan menolak penjualan karena angka di basis
  /// data memindahkan masalah pencatatan menjadi pelanggan yang tidak
  /// jadi dilayani.
  Future<void> decrementStockForOrder(
      Map<String, int> productIdToQuantity) async {
    for (final entry in productIdToQuantity.entries) {
      await _client.rpc('decrement_stock',
          params: {'p_id': entry.key, 'qty': entry.value});
    }
  }
}
