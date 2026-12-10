import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../db/firestore_product_repository.dart';
import '../db/product_repository.dart';
import '../db/foto_menu_repository.dart';
import '../models/product.dart';
import '../utils/pesan_galat.dart';

class ProductProvider extends ChangeNotifier {
  final _repo = ProductRepository();
  final _firestoreRepo = FirestoreProductRepository();
  final _uuid = const Uuid();

  /// Which restaurant this device's employee belongs to — set once by the
  /// POS screen from [AuthProvider.restoId] before any Firestore sync
  /// happens. Every product mirrored to/pulled from Firestore is scoped
  /// to this id so multiple restaurants sharing the app never see each
  /// other's catalogs.
  String? restoId;

  List<Product> _products = [];
  List<Product> get products => _products;

  /// Di web tidak ada salinan lokal — Supabase langsung sumbernya.
  ///
  /// Salinan lokal di web akan tersimpan di IndexedDB satu peramban di
  /// satu perangkat, terpisah dari basis data di HP. Artinya produk yang
  /// dibuat lewat aplikasi tidak akan pernah muncul di web, dan
  /// sebaliknya — dua katalog berbeda yang mengaku katalog yang sama.
  ///
  /// Yang hilang dengan ini cuma kemampuan bekerja offline, dan itu
  /// memang bukan alasan orang membuka konsol web.
  bool get _tanpaSalinanLokal => kIsWeb;

  Future<void> load() async {
    if (_tanpaSalinanLokal) {
      if (restoId == null) {
        _products = [];
      } else {
        _products = await _firestoreRepo.getAllOnce(restoId!);
        // Fotonya diambil di sini juga, bukan cuma di jalur bawah.
        //
        // Dulu jalur ini langsung `return` — dan jalur ini adalah MENU
        // PELANGGAN, karena stiker QR di meja membuka aplikasi web.
        // Jadi satu-satunya orang yang benar-benar melihat menunya
        // justru satu-satunya yang tidak pernah mengambil fotonya.
        //
        // Dulu tidak terlihat karena pelanggan menggambarnya dari
        // `photo_url` di baris produk. Begitu foto pindah ke
        // product_photos, form produk mengosongkan photo_url dan
        // photo_base64 — benar, supaya salinan keduanya tidak ikut
        // terkirim tiap baris berubah — dan ketiga sumber di FotoMenu
        // kosong serentak. Merchant mengganti foto, melihatnya baik-baik
        // saja di aplikasinya sendiri, lalu pelanggannya melihat kotak
        // kosong.
        await _muatFoto();
      }
      notifyListeners();
      return;
    }
    _products = await _repo.getAll(restoId);
    await _muatFoto();
    notifyListeners();
  }

  /// Foto menu, diambil terpisah dari baris produknya.
  ///
  /// Sekali per merchant lalu diingat — lihat FotoMenuRepository untuk
  /// alasannya.
  Future<void> _muatFoto() async {
    if (restoId == null) return;
    try {
      await FotoMenuRepository().muat(restoId!);
    } catch (e) {
      // Menu tanpa gambar masih bisa dipesan; menu yang gagal dimuat
      // seluruhnya tidak.
      //
      // Ditelan, TAPI dicatat. Kegagalan di sini tidak terlihat sebagai
      // galat di mana pun — yang terlihat cuma menu tanpa gambar, yang
      // persis sama dengan menu yang memang belum diberi foto. Tanpa
      // satu baris log, dua keadaan yang sangat berbeda itu tidak bisa
      // dibedakan dari luar.
      debugPrint('[Galat] foto menu gagal dimuat: ${e.runtimeType}: $e');
    }
  }

  /// Points this provider at a restaurant and brings the local catalog in
  /// line with the server: load what's cached, pull down stock and any
  /// products this device hasn't seen, then push up anything only it
  /// knows about.
  ///
  /// Every screen that shows or edits products must call this, not just
  /// the cashier screen. Two things break otherwise, and both fail
  /// quietly: a device with an empty local database shows no products at
  /// all, and — because [restoId] gates the mirror — products created
  /// there never reach the server, so nobody else ever sees them.
  Future<void> syncWithResto(String? restoId) async {
    this.restoId = restoId;
    // Di web tidak ada apa pun untuk disamakan: yang dibaca dan yang
    // ditulis sama-sama Supabase, jadi memuatnya sekali sudah cukup.
    if (_tanpaSalinanLokal) {
      await load();
      return;
    }
    // Produk warisan (dibuat sebelum aplikasi mengenal banyak resto)
    // diakui sebagai milik resto ini sekali saja, supaya resto kedua
    // tidak ikut menariknya ke dalam katalognya sendiri.
    if (restoId != null) await _repo.claimUnassigned(restoId);
    await load();
    await pullStockFromFirestore();
    await pullNewProductsFromFirestore();
    await syncAllToFirestore();
  }

  /// One-time (per app open) backfill: pushes every locally-known product
  /// to Firestore. Needed because products created before the customer
  /// self-order feature existed were never mirrored — without this the
  /// customer app's catalog stays empty even though the cashier has a
  /// full product list locally.
  Future<void> syncAllToFirestore() async {
    if (restoId == null) return;
    for (final product in _products) {
      _salinDiamDiam(product);
    }
  }

  /// Menyalin tanpa menunggu dan tanpa memberi tahu siapa pun.
  ///
  /// Dipakai penyalinan BORONGAN — pengisian ulang saat aplikasi
  /// dibuka dan impor menu — yang menyentuh ratusan produk sekaligus.
  /// Di sana satu pesan per produk bukan kabar, melainkan dinding
  /// pesan yang membuat orang berhenti membacanya. Keduanya sudah
  /// punya cara melaporkan hasilnya sendiri.
  void _salinDiamDiam(Product product) {
    if (restoId == null) return;
    _firestoreRepo.upsert(product, restoId!).catchError((Object e) {
      debugPrint('[Produk] gagal menyalin ke server: $e');
    });
  }

  /// Pulls current stock numbers and availability down from Firestore
  /// into the local
  /// database. Needed because customer self-orders decrement stock
  /// directly in Firestore — without this, the cashier's local copy would
  /// drift and keep showing stale (higher) stock for items customers
  /// already bought.
  Future<void> pullStockFromFirestore() async {
    if (restoId == null) return;
    try {
      final remoteProducts = await _firestoreRepo.getAllOnce(restoId!);
      final localIds = _products.map((p) => p.id).toSet();
      for (final remote in remoteProducts) {
        if (localIds.contains(remote.id)) {
          await _repo.setStock(remote.id, remote.stock);
          // Penanda habis ikut ditarik. Yang menandainya sering
          // perangkat lain — admin dari HP-nya, sementara kasir memakai
          // tablet — dan penanda yang tidak sampai berarti kasir terus
          // menjual barang yang sudah dinyatakan habis.
          await _repo.setOutOfStock(remote.id, remote.outOfStock);
        }
      }
      await load();
    } catch (_) {
      // Offline or Firestore unreachable — keep using local numbers.
    }
  }

  /// Pulls down any products that exist in Firestore but not yet in this
  /// device's local database — e.g. ones seeded directly via SQL/another
  /// device — so the cashier's product list picks them up automatically.
  Future<void> pullNewProductsFromFirestore() async {
    if (restoId == null) return;
    try {
      final remoteProducts = await _firestoreRepo.getAllOnce(restoId!);
      final localIds = _products.map((p) => p.id).toSet();
      for (final remote in remoteProducts) {
        if (!localIds.contains(remote.id)) {
          await _repo.insert(remote, restoId);
        }
      }
      await load();
    } catch (_) {
      // Offline or Firestore unreachable — nothing new to pull in.
    }
  }

  Future<void> addProduct({
    required String name,
    required String category,
    required int price,
    required int stock,
    String? description,
    String? photoBase64,
    List<String> levelGroups = const [],
    Map<String, Map<String, int>> levelPrices = const {},
    List<Topping> toppings = const [],
    int maxToppings = 0,
    bool ppnExempt = false,
    bool serviceExempt = false,
    bool outOfStock = false,
    List<String> badges = const [],
    // Ditentukan pemanggil kalau fotonya sudah diunggah lebih dulu:
    // berkas di Storage dinamai menurut id produknya, jadi id-nya harus
    // sudah ada sebelum unggahannya, bukan sesudah.
    String? id,
    String? photoUrl,
  }) async {
    final product = Product(
      id: id ?? _uuid.v4(),
      name: name,
      category: category,
      price: price,
      stock: stock,
      description: description,
      photoBase64: photoBase64,
      photoUrl: photoUrl,
      levelGroups: levelGroups,
      levelPrices: levelPrices,
      toppings: toppings,
      maxToppings: maxToppings,
      ppnExempt: ppnExempt,
      serviceExempt: serviceExempt,
      outOfStock: outOfStock,
      badges: badges,
    );
    if (_tanpaSalinanLokal) {
      if (restoId == null) return;
      // Ditunggu, tidak dikirim lalu dilupakan seperti di HP. Di sana
      // penulisan lokalnya sudah berhasil lebih dulu, jadi kiriman yang
      // gagal cuma tertunda. Di web tidak ada yang berhasil lebih dulu —
      // kiriman yang gagal berarti produknya tidak pernah ada.
      await _firestoreRepo.upsert(product, restoId!);
      await load();
      return;
    }
    // ── Server dulu, baru HP ────────────────────────────────────
    //
    // Kebalikan dari seluruh aplikasi ini, dan disengaja.
    //
    // Di tempat lain HP yang lebih dulu, karena kasir yang melayani
    // antrean tidak boleh berhenti gara-gara sinyal. Menambah menu
    // bukan pekerjaan itu — ia pekerjaan MENYIAPKAN, dilakukan sekali
    // di awal, dan produk yang cuma ada di satu HP tidak berguna bagi
    // siapa pun: pelanggan tidak melihatnya, kasir lain tidak
    // melihatnya, dan pemiliknya mengira menunya sudah terpasang.
    //
    // Sate Marwadi tiga produk di HP pemiliknya, nol di server,
    // selama berminggu-minggu. Dengan urutan ini keadaan itu tidak
    // bisa terjadi: yang ditolak server tidak pernah jadi produk sama
    // sekali, dan penolakannya muncul di layar saat itu juga.
    //
    // Harganya jujur: menambah menu sekarang menuntut sinyal.
    //
    // Tanpa resto tidak ada tujuan kiriman — produk warisan dari masa
    // sebelum aplikasi ini mengenal banyak resto. Itu satu-satunya
    // jalan yang tetap lokal.
    if (restoId != null) {
      // Dua puluh detik, bukan delapan. Ini SATU-SATUNYA penyimpanan
      // yang terjadi: menyerah terlalu cepat berarti menolak menu
      // yang sebenarnya diterima server. Mengulanginya aman — upsert
      // memakai id yang sama, jadi percobaan kedua menimpa, bukan
      // menggandakan.
      await _firestoreRepo
          .upsert(product, restoId!)
          .timeout(const Duration(seconds: 20));
    }
    await _repo.insert(product, restoId);
    await load();
  }

  /// Menyimpan banyak produk sekaligus — impor menu borongan.
  ///
  /// ── Kenapa tidak memanggil [addProduct] berulang kali ────────────
  ///
  /// [addProduct] memanggil `load()` di ujungnya, dan itu benar untuk
  /// satu produk: layarnya harus langsung memperlihatkan yang baru
  /// ditambahkan. Dipanggil 200 kali, ia memuat ulang seluruh katalog
  /// 200 kali — termasuk mengambil seluruh fotonya dari server tiap
  /// kali. Impor 200 menu akan memakan waktu beberapa menit dan
  /// menimbun ratusan permintaan jaringan yang hasilnya langsung
  /// dibuang.
  ///
  /// Mengembalikan jumlah yang benar-benar tersimpan. Yang gagal
  /// DILEWATI, bukan membatalkan sisanya: merchant yang 198 menunya
  /// berhasil lebih baik daripada merchant yang harus mengulang
  /// semuanya karena dua baris bermasalah.
  /// [untukResto] dipakai KaataGo Admin yang mengimpor UNTUK sebuah
  /// merchant. Diisi, produknya ditulis HANYA ke server — tidak ke
  /// salinan lokal perangkat ini.
  ///
  /// Salinan lokal itu milik perangkat merchantnya, bukan milik yang
  /// mengimpor. Ditulis ke sini juga, katalog merchant lain menumpuk di
  /// perangkat KaataGo Admin — dan pada perangkat yang pernah memegang
  /// satu merchant, menu merchant lain ikut muncul di daftarnya.
  Future<({int berhasil, List<String> gagal})> simpanBorongan(
    List<Product> produk, {
    Map<String, Uint8List> foto = const {},
    void Function(int selesai, int total)? kabar,
    String? untukResto,
  }) async {
    final resto = untukResto ?? restoId;
    final hanyaServer = untukResto != null;
    final gagal = <String>[];
    var berhasil = 0;

    for (var i = 0; i < produk.length; i++) {
      final p = produk[i];
      try {
        if (_tanpaSalinanLokal || hanyaServer) {
          if (resto == null) throw StateError('resto belum dipilih');
          await _firestoreRepo.upsert(p, resto);
        } else {
          await _repo.insert(p, resto);
          _salinDiamDiam(p);
        }

        // Fotonya SESUDAH produknya, dan kegagalannya tidak
        // menggagalkan produknya. Menu tanpa gambar tetap bisa dijual;
        // menu yang tidak ada sama sekali tidak.
        final bita = foto[p.id];
        if (bita != null && resto != null) {
          try {
            await FotoMenuRepository()
                .simpan(restoId: resto, productId: p.id, bytes: bita);
          } catch (e) {
            gagal.add('${p.name}: fotonya gagal diunggah '
                '(${pesanGalat(e)}) — menunya tersimpan');
          }
        }
        berhasil++;
      } catch (e) {
        gagal.add('${p.name}: ${pesanGalat(e)}');
      }
      kabar?.call(i + 1, produk.length);
    }

    // Sekali, di ujung. Inilah seluruh alasan metode ini ada.
    //
    // Dilewati saat mengimpor untuk merchant lain: `load()` memuat
    // katalog resto YANG SEDANG DIBUKA, dan memanggilnya di sini cuma
    // memuat ulang hal yang tidak berubah.
    if (!hanyaServer) await load();
    return (berhasil: berhasil, gagal: gagal);
  }

  /// Menandai produk habis atau tersedia lagi, tanpa membuka
  /// formulirnya.
  ///
  /// Yang menandai habis biasanya sedang berdiri di dapur atau di depan
  /// antrean, dan jaraknya ke tombol menentukan apakah penandaan itu
  /// benar-benar terjadi. Formulir produk berisi belasan kolom yang
  /// tidak ada hubungannya dengan "ayamnya habis".
  Future<void> setOutOfStock(Product product, bool value) async {
    await updateProduct(product.copyWith(outOfStock: value));
  }

  Future<void> updateProduct(Product product) async {
    if (_tanpaSalinanLokal) {
      if (restoId == null) return;
      await _firestoreRepo.upsert(product, restoId!);
      await load();
      return;
    }
    // Server dulu, sama seperti [addProduct]. Lihat alasannya di
    // sana.
    //
    // Mengubah menu dulu tetap boleh tanpa sinyal, karena yang diubah
    // sudah ada di server. Tapi itu meninggalkan dua kebenaran yang
    // berbeda — harga di HP kasir dan harga yang dilihat pelanggan —
    // dan yang menemukannya adalah pelanggan yang membayar lebih
    // mahal daripada yang tertulis di layarnya.
    if (restoId != null) {
      await _firestoreRepo
          .upsert(product, restoId!)
          .timeout(const Duration(seconds: 20));
    }
    await _repo.update(product, restoId);
    await load();
  }

  /// Menyimpan tautan foto Storage, dan MENUNGGU sampai server
  /// menerimanya.
  ///
  /// Tidak lewat [updateProduct], dan itu justru intinya. Di HP,
  /// updateProduct menulis ke basis data lokal lalu mengirim salinannya
  /// ke server tanpa ditunggu — sengaja, supaya kasir yang sedang offline
  /// tidak tertahan. Untuk penyuntingan satu produk itu benar.
  ///
  /// Untuk pemindahan foto berpuluh produk berturut-turut itu keliru:
  /// perulangannya selesai jauh sebelum kirimannya sampai, puluhan
  /// permintaan berebut sekaligus, dan sebagian besar tidak pernah
  /// mendarat. Yang terlihat sesudahnya adalah laporan "berhasil"
  /// sementara di server cuma satu produk yang benar-benar punya
  /// tautannya.
  ///
  /// Di sini servernya yang jadi sumber kebenaran, jadi ia ditunggu.
  Future<void> simpanTautanFoto(Product product, String url) async {
    final resto = restoId;
    if (resto == null) return;
    final baru = product.copyWith(photoUrl: url);
    await _firestoreRepo.upsert(baru, resto);
    if (!_tanpaSalinanLokal) await _repo.update(baru, resto);
  }

  Future<void> deleteProduct(String id) async {
    if (_tanpaSalinanLokal) {
      await _firestoreRepo.delete(id);
      await load();
      return;
    }
    // Server dulu, sama seperti menyimpan.
    //
    // Pemicu di server menahan produk yang masih dipakai pesanan
    // berjalan. Kalau HP dihapus lebih dulu, penahanan itu
    // meninggalkan keadaan yang paling buruk dari keduanya: produknya
    // lenyap dari layar kasir dan tetap ada di server, jadi pelanggan
    // masih bisa memesannya sementara kasirnya tidak melihatnya lagi.
    await _firestoreRepo.delete(id).timeout(const Duration(seconds: 20));
    await _repo.delete(id);
    await load();
  }

  /// Berapa pesanan berjalan yang memakai produk ini.
  ///
  /// Nol berarti boleh dihapus. Gagal bertanya juga mengembalikan nol:
  /// yang menjawab pertanyaan ini sesungguhnya adalah pemicu di
  /// server, dan menahan penghapusan karena pertanyaannya tidak
  /// terjawab cuma akan membuat orang yang offline tidak bisa
  /// membereskan menunya tanpa tahu sebabnya.
  Future<int> pesananBerjalanUntuk(String id) async {
    try {
      return await _firestoreRepo
          .pesananBerjalanUntuk(id)
          .timeout(const Duration(seconds: 8));
    } catch (e) {
      debugPrint('[Produk] gagal menghitung pesanan berjalan: $e');
      return 0;
    }
  }
}
