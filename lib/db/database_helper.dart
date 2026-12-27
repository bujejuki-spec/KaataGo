import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';

/// Handles all local (offline) SQLite storage.
/// This is the core of the "offline-first" design: every read/write in the
/// app goes through this local database first. A sync layer can be added
/// later to push/pull this data to a cloud backend without changing how
/// the rest of the app works.
class DatabaseHelper {
  DatabaseHelper._internal();
  static final DatabaseHelper instance = DatabaseHelper._internal();

  static Database? _db;

  Future<Database> get database async {
    if (_db != null) return _db!;
    _db = await _initDb();
    return _db!;
  }

  /// Basis data lokal yang sama, ditaruh di IndexedDB saat di web.
  ///
  /// Tanpa ini `getDatabasesPath()` melempar di web dan setiap layar yang
  /// menyentuh katalog — Kelola Produk, Kategori — gagal terbuka. Yang
  /// dipakai tetap SQLite: berkas wasm-nya dijalankan di dalam
  /// shared worker (`web/sqflite_sw.js`), jadi skema, versi, dan seluruh
  /// migrasinya di bawah ini berlaku apa adanya.
  ///
  /// Konsekuensinya perlu diingat: penyimpanan web terikat pada satu
  /// peramban di satu perangkat, dan bisa dihapus orangnya bersama data
  /// situs. Itu tidak apa-apa selama sisi web hanya dipakai peran meja
  /// kerja, yang datanya toh bersumber dari Supabase.
  Future<Database> _initDb() async {
    if (kIsWeb) {
      databaseFactory = databaseFactoryFfiWeb;
      return _openAt('pos_app.db');
    }
    final dbPath = await getDatabasesPath();
    return _openAt(join(dbPath, 'pos_app.db'));
  }

  Future<Database> _openAt(String path) {
    return openDatabase(
      path,
      version: 22,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE products (
            id TEXT PRIMARY KEY,
            name TEXT NOT NULL,
            category TEXT NOT NULL,
            price INTEGER NOT NULL,
            stock INTEGER NOT NULL,
            description TEXT,
            photo_base64 TEXT,
            photo_url TEXT,
            level_groups TEXT,
            level_prices TEXT,
            toppings TEXT,
            max_toppings INTEGER NOT NULL DEFAULT 0,
            ppn_exempt INTEGER NOT NULL DEFAULT 0,
            service_exempt INTEGER NOT NULL DEFAULT 0,
            out_of_stock INTEGER NOT NULL DEFAULT 0,
            badges TEXT,
            -- Katalog milik resto mana. Tanpa kolom ini, akun yang
            -- memegang dua cabang akan melihat produk keduanya bercampur
            -- di satu daftar — dan sinkronisasi akan mendorong produk
            -- cabang yang satu ke cabang yang lain.
            resto_id TEXT
          )
        ''');

        await db.execute('''
          CREATE TABLE transactions (
            id TEXT PRIMARY KEY,
            createdAt TEXT NOT NULL,
            paymentMethod TEXT NOT NULL,
            total INTEGER NOT NULL,
            orderType TEXT NOT NULL DEFAULT 'dine_in',
            customerName TEXT,
            cashierName TEXT,
            cashReceived INTEGER,
            baseAmount INTEGER,
            serviceAmount INTEGER,
            ppnAmount INTEGER,
            appFeeAmount INTEGER,
            roundingAmount INTEGER,
            discountAmount INTEGER,
            discountName TEXT,
            orderNo INTEGER,
            tableNumber TEXT
          )
        ''');

        await db.execute('''
          CREATE TABLE transaction_items (
            transactionId TEXT NOT NULL,
            productId TEXT NOT NULL,
            productName TEXT NOT NULL,
            price INTEGER NOT NULL,
            quantity INTEGER NOT NULL,
            notes TEXT,
            FOREIGN KEY (transactionId) REFERENCES transactions (id)
          )
        ''');

        await db.execute('''
          CREATE TABLE categories (
            id TEXT PRIMARY KEY,
            name TEXT NOT NULL,
            resto_id TEXT
          )
        ''');

        // Salinan foto menu di perangkat ini.
        //
        // Tanpa ini, tiap kali aplikasinya dibuka seluruh foto menu
        // diunduh lagi — ~1,3 MB per merchant, tiap sesi, tiap
        // perangkat. Dengan updated_at sebagai pembanding, yang
        // diunduh hanya foto yang benar-benar berubah.
        await db.execute('''
        CREATE TABLE IF NOT EXISTS foto_menu (
            product_id TEXT PRIMARY KEY,
            updated_at TEXT NOT NULL,
            base64 TEXT NOT NULL,
            resto_id TEXT
          )
        ''');
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await db.execute('''
            CREATE TABLE IF NOT EXISTS categories (
              id TEXT PRIMARY KEY,
              name TEXT NOT NULL
            )
          ''');
        }
        if (oldVersion < 3) {
          await db.execute('ALTER TABLE products ADD COLUMN description TEXT');
          await db.execute('ALTER TABLE products ADD COLUMN photo_base64 TEXT');
        }
        if (oldVersion < 4) {
          await db.execute('ALTER TABLE products ADD COLUMN level_groups TEXT');
          await db
              .execute('ALTER TABLE transaction_items ADD COLUMN notes TEXT');
        }
        if (oldVersion < 5) {
          await db.execute('ALTER TABLE products ADD COLUMN level_prices TEXT');
        }
        if (oldVersion < 6) {
          await db.execute(
              "ALTER TABLE transactions ADD COLUMN orderType TEXT NOT NULL DEFAULT 'dine_in'");
        }
        if (oldVersion < 7) {
          await db
              .execute('ALTER TABLE transactions ADD COLUMN customerName TEXT');
        }
        if (oldVersion < 8) {
          await db
              .execute('ALTER TABLE transactions ADD COLUMN cashierName TEXT');
        }
        if (oldVersion < 9) {
          await db.execute(
              'ALTER TABLE transactions ADD COLUMN cashReceived INTEGER');
        }
        if (oldVersion < 10) {
          await db.execute(
              'ALTER TABLE products ADD COLUMN ppn_exempt INTEGER NOT NULL DEFAULT 0');
          await db.execute(
              'ALTER TABLE products ADD COLUMN service_exempt INTEGER NOT NULL DEFAULT 0');
          await db.execute(
              'ALTER TABLE transactions ADD COLUMN baseAmount INTEGER');
          await db.execute(
              'ALTER TABLE transactions ADD COLUMN serviceAmount INTEGER');
          await db
              .execute('ALTER TABLE transactions ADD COLUMN ppnAmount INTEGER');
        }
        if (oldVersion < 11) {
          // Produk lama tidak tahu miliknya resto mana. Dibiarkan NULL
          // dan diperlakukan sebagai milik resto mana pun yang pertama
          // kali membukanya setelah pembaruan ini — satu-satunya
          // kemungkinan yang benar, karena sampai sekarang memang cuma
          // ada satu resto per perangkat.
          await db.execute('ALTER TABLE products ADD COLUMN resto_id TEXT');
          await db.execute('ALTER TABLE categories ADD COLUMN resto_id TEXT');
        }
        if (oldVersion < 12) {
          // Ketersediaan pindah dari angka stok ke penanda ini. Produk
          // lama dianggap tersedia — termasuk yang stoknya 0, yang
          // sampai kemarin tersembunyi. Sebagian memang habis, tapi
          // sebagian lagi cuma tidak pernah diisi angkanya, dan resto
          // lebih cepat menandai yang benar-benar habis daripada
          // menemukan menunya diam-diam menghilang.
          await db.execute(
              'ALTER TABLE products ADD COLUMN out_of_stock INTEGER NOT NULL DEFAULT 0');
        }
        if (oldVersion < 13) {
          // Topping: daftar pilihannya berikut harga masing-masing, dan
          // batas berapa yang boleh dipilih sekaligus. Nol berarti tanpa
          // batas — menu lama tidak menawarkan topping sama sekali, jadi
          // batasnya tidak pernah terpakai.
          await db.execute('ALTER TABLE products ADD COLUMN toppings TEXT');
          await db.execute(
              'ALTER TABLE products ADD COLUMN max_toppings INTEGER NOT NULL DEFAULT 0');
        }

        if (oldVersion < 14) {
          // Nomor antrean harian, disalin dari baris `orders` yang
          // dicerminkan ke server. Struk lama tetap tanpa nomor — dan
          // itu benar: nomornya memang belum ada saat struk itu dicetak.
          await db
              .execute('ALTER TABLE transactions ADD COLUMN orderNo INTEGER');
        }

        if (oldVersion < 15) {
          // Label menu — BARU, TERLARIS, REKOMENDASI — sebagai teks JSON
          // di satu kolom. Menu lama tidak berlabel, dan kolom kosong
          // memang berarti itu.
          await db.execute('ALTER TABLE products ADD COLUMN badges TEXT');
        }

        if (oldVersion < 16) {
          // Tautan foto di Supabase Storage. Menggantikan photo_base64,
          // yang dipertahankan dulu sebagai cadangan selama masa
          // peralihan — menu tanpa gambar lebih buruk daripada satu
          // kolom yang belum sempat dibersihkan.
          await db.execute('ALTER TABLE products ADD COLUMN photo_url TEXT');
        }
        if (oldVersion < 17) {
          await db.execute('''
        CREATE TABLE IF NOT EXISTS foto_menu (
            product_id TEXT PRIMARY KEY,
            updated_at TEXT NOT NULL,
            base64 TEXT NOT NULL
          )
          ''');
        }
        if (oldVersion < 19) {
          // Pemilik fotonya ikut dicatat.
          //
          // Tanpa kolom ini, pembersihan di FotoMenuRepository.muat()
          // tidak bisa membedakan foto merchant yang sedang dibuka dari
          // foto merchant lain yang dipegang orang yang sama — dan ia
          // menghapus yang kedua.
          //
          // Baris lama dibiarkan null: null berarti "belum diketahui
          // punya siapa", dan yang tidak diketahui tidak dihapus.
          try {
            await db.execute('ALTER TABLE foto_menu ADD COLUMN resto_id TEXT');
          } catch (_) {
            // Pemasangan baru sudah punya kolomnya dari onCreate.
          }
        }
        if (oldVersion < 18) {
          // Biaya Layanan Aplikasi, bagian KaataGo yang ditampung
          // merchant. Disimpan lokal juga karena struk yang dicetak
          // langsung sesudah pembayaran dibangun dari baris ini —
          // dibaca ulang dari server, struk pertama akan kehilangan
          // barisnya tepat saat jaringannya sedang lambat.
          await db.execute(
              'ALTER TABLE transactions ADD COLUMN appFeeAmount INTEGER');
        }
        if (oldVersion < 20) {
          // Pembulatan total. Disimpan lokal untuk alasan yang sama
          // dengan appFeeAmount: struk yang dicetak langsung sesudah
          // pembayaran dibangun dari baris ini, dan struk yang
          // kehilangan baris Pembulatan tidak lagi berjumlah sama
          // dengan uang yang diterima kasir.
          try {
            await db.execute(
                'ALTER TABLE transactions ADD COLUMN roundingAmount INTEGER');
          } catch (_) {}
        }
        if (oldVersion < 21) {
          // Potongan diskon. Alasannya persis sama dengan pembulatan di
          // atas — dan kalimat itu sudah tertulis di sana satu versi
          // sebelumnya, cuma tidak terbaca sebagai berlaku untuk diskon
          // juga.
          //
          // Akibatnya lebih buruk daripada pembulatan: pembulatan paling
          // besar beberapa ratus rupiah, sedangkan diskon bisa puluhan
          // ribu. Struk yang kehilangan barisnya merinci barang yang
          // berjumlah jauh lebih besar daripada totalnya, dan yang
          // memegangnya membaca itu sebagai salah hitung.
          //
          // Penjualan lama tidak bisa diperbaiki surut: angkanya tidak
          // pernah disimpan, jadi tidak ada yang bisa dipulihkan. Yang
          // bisa dijamin cuma penjualan sejak versi ini.
          for (final kolom in const [
            'ALTER TABLE transactions ADD COLUMN discountAmount INTEGER',
            'ALTER TABLE transactions ADD COLUMN discountName TEXT',
          ]) {
            try {
              await db.execute(kolom);
            } catch (_) {}
          }
        }
        if (oldVersion < 22) {
          // Nomor meja. Alasannya sama dengan diskon dan pembulatan di
          // atas, tapi yang hilang di sini bukan angka melainkan
          // keterangan: cermin pesanan di server menyimpan mejanya,
          // baris lokal ini tidak, jadi struk yang baru dicetak
          // menyebut "Dine In" sementara cetak ulangnya menyebut
          // "Dine In - Meja 103".
          //
          // Dua lembar dari satu penjualan yang tidak menyebut tempat
          // yang sama. Yang memegangnya tidak punya cara tahu mana
          // yang benar.
          try {
            await db.execute(
                'ALTER TABLE transactions ADD COLUMN tableNumber TEXT');
          } catch (_) {}
        }
      },
    );
  }
}
