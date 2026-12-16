import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

import '../models/product.dart';
import 'xlsx_ringkas.dart';

/// Satu baris hasil baca, beserta apa yang salah padanya.
class BarisImpor {
  /// Nomor baris di Excel-nya, seperti yang dilihat merchant — 1-berbasis
  /// dan sudah termasuk baris judul. Dipakai di pesan galat: "baris 7"
  /// harus menunjuk baris 7 yang dia lihat di layarnya, bukan indeks
  /// internal yang cuma berarti bagi yang menulis kodenya.
  final int nomor;

  final String nama;
  final String kategori;
  final int harga;
  final int stok;
  final String? deskripsi;
  final List<String> levelGroups;
  final Map<String, Map<String, int>> levelPrices;
  final List<Topping> toppings;
  final int maxToppings;
  final bool ppnExempt;
  final bool serviceExempt;

  /// Nama berkas foto yang disebut baris ini, apa adanya.
  final String? namaFoto;

  /// Bita foto yang BERHASIL ditemukan di dalam ZIP.
  ///
  /// Bita mentah, bukan base64, karena jalur penyimpanannya
  /// ([FotoMenuRepository.simpan]) yang mengecilkan dan mengubahnya jadi
  /// JPG. Dikecilkan di sini, impor akan menyimpan foto 3000 piksel ke
  /// `product_photos` sementara foto yang diunggah satu-satu dikecilkan
  /// ke 800 — dua jalur, dua hasil, dan yang kedua yang benar.
  final Uint8List? fotoBita;

  /// Apa yang salah. Kosong berarti baris ini siap disimpan.
  final List<String> galat;

  const BarisImpor({
    required this.nomor,
    required this.nama,
    required this.kategori,
    required this.harga,
    this.stok = 0,
    this.deskripsi,
    this.levelGroups = const [],
    this.levelPrices = const {},
    this.toppings = const [],
    this.maxToppings = 0,
    this.ppnExempt = false,
    this.serviceExempt = false,
    this.namaFoto,
    this.fotoBita,
    this.galat = const [],
  });

  bool get sah => galat.isEmpty;

  /// Peringatan, bukan galat: menu tanpa foto tetap bisa dijual.
  bool get fotonyaTidakKetemu =>
      (namaFoto ?? '').isNotEmpty && fotoBita == null;
}

/// Hasil membaca satu berkas impor.
class HasilImpor {
  final List<BarisImpor> baris;

  /// Kalau terisi, seluruh berkasnya tidak bisa dibaca dan [baris]
  /// kosong — bukan sebagian baris yang gagal.
  final String? gagalTotal;

  /// Foto di dalam ZIP yang tidak disebut baris mana pun.
  ///
  /// Dilaporkan, bukan didiamkan: foto yang namanya salah ketik satu
  /// huruf akan muncul di sini, dan tanpa daftar ini merchant cuma
  /// melihat menunya tidak bergambar tanpa tahu sebabnya.
  final List<String> fotoTakTerpakai;

  const HasilImpor({
    this.baris = const [],
    this.gagalTotal,
    this.fotoTakTerpakai = const [],
  });

  List<BarisImpor> get sah => [
        for (final b in baris)
          if (b.sah) b
      ];
  List<BarisImpor> get bermasalah => [
        for (final b in baris)
          if (!b.sah) b
      ];
  bool get adaIsinya => baris.isNotEmpty;
}

/// Membaca berkas impor menu borongan.
///
/// ── Bentuk berkasnya ─────────────────────────────────────────────────
///
/// Satu ZIP berisi:
///
///   menu.xlsx          (atau .csv — nama apa pun, yang penting
///                       ekstensinya; dicari di seluruh isi ZIP)
///   foto/ayam.jpg      (nama berkasnya disebut di kolom "foto")
///   foto/es-teh.jpg
///
/// ── Kenapa ZIP, bukan foto di dalam sel Excel ───────────────────────
///
/// Gambar yang ditempel di dalam sel Excel TIDAK terikat ke barisnya.
/// Ia mengapung di atas lembarnya pada koordinat, dan satu baris yang
/// disisipkan menggeser semua barisnya sementara gambarnya tetap di
/// tempat. Hasilnya foto ayam geprek terpasang di es teh — dan itu
/// tidak terlihat sebagai galat, cuma sebagai menu yang fotonya
/// tertukar, yang baru ditemukan oleh pelanggan.
///
/// Nama berkas di dalam sebuah kolom tidak bisa bergeser.
class ImporMenu {
  ImporMenu._();

  /// Kolom yang dikenali, dalam urutan templat.
  static const kolom = <String>[
    'nama',
    'kategori',
    'harga',
    'stok',
    'deskripsi',
    'level',
    'topping',
    'maks_topping',
    'bebas_ppn',
    'bebas_service',
    'foto',
  ];

  static const _maksBarisnya = 2000;

  /// Batas ukuran satu foto, 2 MB.
  ///
  /// Fotonya disimpan sebagai base64 di dalam baris produknya, jadi
  /// ukurannya ikut terkirim tiap kali menu dimuat. Foto 8 MB dari
  /// kamera ponsel akan membuat daftar menu 30 item berbobot ratusan
  /// megabita — yang gagal dimuat di tempat yang jaringannya justru
  /// paling butuh menu ini.
  static const maksFotoBita = 2 * 1024 * 1024;

  /// Membaca ZIP-nya. Tidak menyimpan apa pun.
  static HasilImpor baca(Uint8List bita) {
    Archive zip;
    try {
      zip = ZipDecoder().decodeBytes(bita);
    } catch (_) {
      return const HasilImpor(
          gagalTotal: 'Berkasnya bukan ZIP, atau isinya rusak. '
              'Pastikan yang dipilih berkas .zip hasil dari templat.');
    }

    // Lembar datanya dicari di SELURUH isi ZIP, bukan dipatok di akar.
    //
    // Yang me-zip sebuah folder di Windows mendapat ZIP berisi
    // "Menu Saya/menu.xlsx", bukan "menu.xlsx". Dipatok di akar, berkas
    // yang isinya benar ditolak sebagai "Excel tidak ditemukan" — dan
    // merchant tidak punya cara menduga bahwa masalahnya cara dia
    // menekan Compress.
    ArchiveFile? lembar;
    for (final f in zip.files) {
      if (!f.isFile) continue;
      final n = f.name.toLowerCase();
      if (n.contains('__macosx')) continue;
      if (n.endsWith('.xlsx') || n.endsWith('.csv')) {
        lembar = f;
        break;
      }
    }
    if (lembar == null) {
      return const HasilImpor(
          gagalTotal: 'Tidak ada berkas Excel (.xlsx) atau .csv di dalam '
              'ZIP-nya. Unduh templatnya dulu, isi, lalu zip bersama '
              'folder fotonya.');
    }

    List<List<String>> tabel;
    try {
      final isi = Uint8List.fromList(lembar.content as List<int>);
      tabel = lembar.name.toLowerCase().endsWith('.csv')
          ? _bacaCsv(utf8.decode(isi, allowMalformed: true))
          : XlsxRingkas.baca(isi);
    } catch (e) {
      return HasilImpor(
          gagalTotal: 'Lembar datanya tidak bisa dibaca (${e.runtimeType}). '
              'Kalau berkasnya dibuat di aplikasi selain Excel atau Google '
              'Sheets, simpan ulang sebagai .xlsx atau .csv.');
    }

    if (tabel.length < 2) {
      return const HasilImpor(
          gagalTotal: 'Lembarnya cuma berisi baris judul, belum ada menu.');
    }

    // Foto dikumpulkan dengan kunci nama berkasnya saja, tanpa foldernya
    // dan tanpa beda huruf besar-kecil. Merchant menulis "Ayam.JPG" di
    // Excel dan menyimpan berkasnya sebagai "ayam.jpg"; menuntut
    // keduanya sama persis berarti menolak pekerjaan yang sudah benar.
    final foto = <String, ArchiveFile>{};
    for (final f in zip.files) {
      if (!f.isFile) continue;
      final n = f.name;
      if (n.toLowerCase().contains('__macosx')) continue;
      final nama = n.split('/').last.toLowerCase();
      if (nama.startsWith('.')) continue;
      if (!_gambar(nama)) continue;
      foto[nama] = f;
    }

    final petaKolom = _petakan(tabel.first);
    if (!petaKolom.containsKey('nama') || !petaKolom.containsKey('harga')) {
      return const HasilImpor(
          gagalTotal: 'Baris judulnya tidak punya kolom "nama" dan "harga". '
              'Jangan mengganti nama kolom di baris pertama templat — '
              'itu yang dipakai mengenali isinya.');
    }

    final hasil = <BarisImpor>[];
    final terpakai = <String>{};

    for (var i = 1; i < tabel.length && i <= _maksBarisnya; i++) {
      final baris = tabel[i];
      String sel(String nama) {
        final k = petaKolom[nama];
        if (k == null || k >= baris.length) return '';
        return baris[k].trim();
      }

      // Baris yang seluruhnya kosong dilewati tanpa jadi galat. Excel
      // menyimpan ratusan baris kosong di bawah data kalau pernah
      // disentuh, dan laporan berisi 400 "nama wajib diisi" membuat
      // galat sungguhannya tidak terbaca.
      if (baris.every((s) => s.trim().isEmpty)) continue;

      final galat = <String>[];
      final nama = sel('nama');
      if (nama.isEmpty) galat.add('nama menu wajib diisi');

      final hargaTeks = sel('harga');
      final harga = _angka(hargaTeks);
      if (hargaTeks.isEmpty) {
        galat.add('harga wajib diisi');
      } else if (harga == null) {
        galat.add('harga "$hargaTeks" bukan angka');
      } else if (harga < 0) {
        galat.add('harga tidak boleh minus');
      }

      final kategori = sel('kategori');
      if (kategori.isEmpty) galat.add('kategori wajib diisi');

      final stokTeks = sel('stok');
      final stok = stokTeks.isEmpty ? 0 : _angka(stokTeks);
      if (stok == null) galat.add('stok "$stokTeks" bukan angka');

      final (levelGroups, levelPrices, galatLevel) = _level(sel('level'));
      galat.addAll(galatLevel);

      final (toppings, galatTopping) = _topping(sel('topping'));
      galat.addAll(galatTopping);

      final maksTeks = sel('maks_topping');
      final maks = maksTeks.isEmpty ? 0 : _angka(maksTeks);
      if (maks == null) galat.add('maks_topping "$maksTeks" bukan angka');

      final namaFoto = sel('foto');
      Uint8List? bitaFoto;
      if (namaFoto.isNotEmpty) {
        final f = foto[namaFoto.split('/').last.toLowerCase()];
        if (f != null) {
          terpakai.add(namaFoto.split('/').last.toLowerCase());
          final isi = f.content as List<int>;
          if (isi.length > maksFotoBita) {
            galat.add('foto "$namaFoto" terlalu besar '
                '(${(isi.length / 1048576).toStringAsFixed(1)} MB, '
                'batasnya 2 MB)');
          } else {
            bitaFoto = Uint8List.fromList(isi);
          }
        }
      }

      hasil.add(BarisImpor(
        nomor: i + 1,
        nama: nama,
        kategori: kategori,
        harga: harga ?? 0,
        stok: stok ?? 0,
        deskripsi: sel('deskripsi').isEmpty ? null : sel('deskripsi'),
        levelGroups: levelGroups,
        levelPrices: levelPrices,
        toppings: toppings,
        maxToppings: maks ?? 0,
        ppnExempt: _ya(sel('bebas_ppn')),
        serviceExempt: _ya(sel('bebas_service')),
        namaFoto: namaFoto.isEmpty ? null : namaFoto,
        fotoBita: bitaFoto,
        galat: galat,
      ));
    }

    // Nama yang sama dua kali di satu berkas: yang kedua akan menimpa
    // atau menduplikasi yang pertama, dan keduanya buruk tanpa
    // diberitahukan lebih dulu.
    final hitung = <String, int>{};
    for (final b in hasil) {
      final k = b.nama.toLowerCase();
      if (k.isEmpty) continue;
      hitung[k] = (hitung[k] ?? 0) + 1;
    }
    final akhir = [
      for (final b in hasil)
        if ((hitung[b.nama.toLowerCase()] ?? 0) > 1)
          BarisImpor(
            nomor: b.nomor,
            nama: b.nama,
            kategori: b.kategori,
            harga: b.harga,
            stok: b.stok,
            deskripsi: b.deskripsi,
            levelGroups: b.levelGroups,
            levelPrices: b.levelPrices,
            toppings: b.toppings,
            maxToppings: b.maxToppings,
            ppnExempt: b.ppnExempt,
            serviceExempt: b.serviceExempt,
            namaFoto: b.namaFoto,
            fotoBita: b.fotoBita,
            galat: [...b.galat, 'nama "${b.nama}" muncul lebih dari sekali'],
          )
        else
          b,
    ];

    return HasilImpor(
      baris: akhir,
      fotoTakTerpakai: [
        for (final k in foto.keys)
          if (!terpakai.contains(k)) k,
      ]..sort(),
    );
  }

  /// Templat .xlsx yang dibagikan ke merchant: judul kolom, satu baris
  /// contoh, dan keterangan cara mengisinya.
  static Uint8List templat() => XlsxRingkas.tulis([
        kolom,
        [
          'Ayam Geprek',
          'Makanan',
          '25000',
          '50',
          'Ayam goreng sambal bawang',
          'Level Pedas: Tidak Pedas, Pedas, Pedas Banget+2000',
          'Keju:5000, Telur:4000',
          '2',
          'tidak',
          'tidak',
          'ayam-geprek.jpg',
        ],
        [
          'Es Teh Manis',
          'Minuman',
          '8000',
          '0',
          '',
          '',
          '',
          '',
          'tidak',
          'ya',
          'es-teh.jpg',
        ],
        const [],
        const ['CARA MENGISI — baris ini dan di bawahnya akan diabaikan'],
        const [
          'nama',
          'Wajib. Nama menu seperti yang dilihat pelanggan.',
        ],
        const ['kategori', 'Wajib. Mis. Makanan, Minuman, Snack.'],
        const [
          'harga',
          'Wajib. Angka saja, tanpa titik dan tanpa "Rp". 25000, bukan '
              'Rp 25.000.',
        ],
        const ['stok', 'Kosongkan kalau tidak dihitung stoknya.'],
        const ['deskripsi', 'Boleh dikosongkan.'],
        const [
          'level',
          'Format: "Nama Grup: Pilihan1, Pilihan2+harga". Tambahan harga '
              'pakai +. Beberapa grup dipisah titik koma (;). Contoh: '
              '"Level Pedas: Tidak Pedas, Pedas+2000; Ukuran: Reguler, '
              'Jumbo+5000"',
        ],
        const [
          'topping',
          'Format: "Nama:harga" dipisah koma. Contoh: "Keju:5000, '
              'Telur:4000"',
        ],
        const [
          'maks_topping',
          'Paling banyak berapa topping yang boleh dipilih. Kosong atau 0 '
              'berarti tanpa batas.',
        ],
        const ['bebas_ppn', 'ya / tidak. Kosong dianggap tidak.'],
        const ['bebas_service', 'ya / tidak. Kosong dianggap tidak.'],
        const [
          'foto',
          'Nama berkas fotonya, mis. ayam-geprek.jpg. Taruh fotonya di '
              'folder foto/ lalu zip bersama berkas ini. Paling besar 2 MB '
              'per foto. Boleh dikosongkan.',
        ],
      ]);

  /// Baris impor yang sudah lolos, jadi produk siap simpan.
  static Product produk(BarisImpor b, {required String id}) => Product(
        id: id,
        name: b.nama,
        category: b.kategori,
        price: b.harga,
        stock: b.stok,
        description: b.deskripsi,
        // photoBase64 TIDAK diisi: fotonya hidup di `product_photos`,
        // disimpan terpisah sesudah produknya ada. Salinan kedua di
        // baris produk akan ikut terkirim tiap kali barisnya berubah.
        levelGroups: b.levelGroups,
        levelPrices: b.levelPrices,
        toppings: b.toppings,
        maxToppings: b.maxToppings,
        ppnExempt: b.ppnExempt,
        serviceExempt: b.serviceExempt,
      );

  // ── Penolong ───────────────────────────────────────────────────────

  static bool _gambar(String nama) =>
      nama.endsWith('.jpg') ||
      nama.endsWith('.jpeg') ||
      nama.endsWith('.png') ||
      nama.endsWith('.webp');

  static Map<String, int> _petakan(List<String> judul) {
    final peta = <String, int>{};
    for (var i = 0; i < judul.length; i++) {
      final k = judul[i]
          .toLowerCase()
          .trim()
          .replaceAll(' ', '_')
          .replaceAll('-', '_');
      if (kolom.contains(k) && !peta.containsKey(k)) peta[k] = i;
    }
    return peta;
  }

  /// "25000", "25.000", "Rp 25.000", "25000.00" — semuanya 25000.
  ///
  /// Excel dan Google Sheets memformat angka begitu selnya dijadikan
  /// mata uang, dan merchant yang rapi JUSTRU yang berkasnya ditolak
  /// kalau formatnya tidak dibersihkan di sini.
  static int? _angka(String teks) {
    if (teks.isEmpty) return 0;
    var s = teks.replaceAll(RegExp(r'[Rr][Pp]\.?'), '').trim();
    s = s.replaceAll(RegExp(r'[^0-9,.\-]'), '');
    if (s.isEmpty) return null;

    // Pemisah desimal dibedakan dari pemisah ribuan dengan MENGHITUNG
    // angka di belakangnya, bukan dari tandanya.
    //
    // Versi pertama membuang apa pun yang cocok `[.,]0+$`, dan
    // "25.000" — tulisan rupiah yang paling lazim — terbaca 25.
    // Harganya masuk ke katalog sebagai dua puluh lima rupiah, tanpa
    // satu pun galat, dan yang menemukannya pelanggan pertama yang
    // memesan menu itu.
    //
    // Satu atau dua angka di belakang pemisah terakhir berarti sen;
    // tiga berarti ribuan. Rupiah memang tidak punya sen, tapi Excel
    // menuliskannya begitu begitu selnya diformat mata uang.
    final desimal = RegExp(r'^-?\d+[.,]\d{1,2}$');
    if (desimal.hasMatch(s)) {
      s = s.substring(0, s.lastIndexOf(RegExp(r'[.,]')));
    }
    s = s.replaceAll('.', '').replaceAll(',', '');
    return int.tryParse(s);
  }

  static bool _ya(String teks) {
    final s = teks.toLowerCase().trim();
    return s == 'ya' || s == 'y' || s == 'true' || s == '1' || s == 'iya';
  }

  /// "Level Pedas: Tidak Pedas, Pedas+2000; Ukuran: Reguler, Jumbo+5000"
  static (List<String>, Map<String, Map<String, int>>, List<String>) _level(
      String teks) {
    if (teks.trim().isEmpty) return (const [], const {}, const []);
    final grup = <String>[];
    final harga = <String, Map<String, int>>{};
    final galat = <String>[];

    for (final bagian in teks.split(';')) {
      final isi = bagian.trim();
      if (isi.isEmpty) continue;
      final pisah = isi.indexOf(':');
      if (pisah < 0) {
        galat.add('level "$isi" tidak punya tanda titik dua — formatnya '
            '"Nama Grup: Pilihan1, Pilihan2"');
        continue;
      }
      final namaGrup = isi.substring(0, pisah).trim();
      if (namaGrup.isEmpty) {
        galat.add('ada grup level tanpa nama');
        continue;
      }
      final pilihan = <String, int>{};
      for (final p in isi.substring(pisah + 1).split(',')) {
        final satu = p.trim();
        if (satu.isEmpty) continue;
        final tambah = satu.lastIndexOf('+');
        if (tambah > 0) {
          final label = satu.substring(0, tambah).trim();
          final n = _angka(satu.substring(tambah + 1).trim());
          if (n == null) {
            galat.add('tambahan harga level "$satu" bukan angka');
            continue;
          }
          pilihan[label] = n;
        } else {
          pilihan[satu] = 0;
        }
      }
      if (pilihan.isEmpty) {
        galat.add('grup level "$namaGrup" tidak punya satu pun pilihan');
        continue;
      }
      grup.add(namaGrup);
      // Hanya yang berharga disimpan: nol untuk semuanya membuat baris
      // produknya membawa peta yang tidak mengubah apa pun.
      final berharga = {
        for (final e in pilihan.entries)
          if (e.value != 0) e.key: e.value
      };
      if (berharga.isNotEmpty) harga[namaGrup] = berharga;
    }
    return (grup, harga, galat);
  }

  /// "Keju:5000, Telur:4000"
  static (List<Topping>, List<String>) _topping(String teks) {
    if (teks.trim().isEmpty) return (const [], const []);
    final hasil = <Topping>[];
    final galat = <String>[];
    for (final bagian in teks.split(',')) {
      final isi = bagian.trim();
      if (isi.isEmpty) continue;
      final pisah = isi.lastIndexOf(':');
      if (pisah < 0) {
        // Topping tanpa harga diterima sebagai gratis, bukan ditolak.
        // Topping gratis memang ada — sambal, kerupuk, es batu.
        hasil.add(Topping(name: isi, price: 0));
        continue;
      }
      final nama = isi.substring(0, pisah).trim();
      final n = _angka(isi.substring(pisah + 1).trim());
      if (nama.isEmpty) {
        galat.add('ada topping tanpa nama');
        continue;
      }
      if (n == null) {
        galat.add('harga topping "$isi" bukan angka');
        continue;
      }
      hasil.add(Topping(name: nama, price: n));
    }
    return (hasil, galat);
  }

  /// CSV secukupnya: tanda kutip dan koma di dalamnya dihormati.
  ///
  /// Deskripsi menu memuat koma lebih sering daripada tidak, dan
  /// pembaca yang cuma memecah pada koma akan menggeser seluruh kolom
  /// di sebelah kanannya — termasuk harga.
  static List<List<String>> _bacaCsv(String teks) {
    // Pemisahnya ditentukan dari baris JUDUL, bukan diterima keduanya.
    //
    // Excel versi Indonesia menyimpan CSV dengan titik koma. Diterima
    // keduanya sekaligus, kolom `level` — yang memang memisahkan grupnya
    // dengan titik koma — akan pecah jadi beberapa kolom, dan seluruh
    // kolom di sebelah kanannya bergeser. Harga ikut bergeser, dan
    // merchant berjualan dengan harga yang salah.
    final judul = teks.split('\n').first;
    final pemisah = judul.contains(';') && !judul.contains(',') ? ';' : ',';

    final hasil = <List<String>>[];
    var baris = <String>[];
    var sel = StringBuffer();
    var dalamKutip = false;

    for (var i = 0; i < teks.length; i++) {
      final c = teks[i];
      if (dalamKutip) {
        if (c == '"') {
          if (i + 1 < teks.length && teks[i + 1] == '"') {
            sel.write('"');
            i++;
          } else {
            dalamKutip = false;
          }
        } else {
          sel.write(c);
        }
        continue;
      }
      if (c == '"') {
        dalamKutip = true;
      } else if (c == pemisah) {
        baris.add(sel.toString());
        sel = StringBuffer();
      } else if (c == '\n') {
        baris.add(sel.toString());
        sel = StringBuffer();
        hasil.add(baris);
        baris = <String>[];
      } else if (c != '\r') {
        sel.write(c);
      }
    }
    if (sel.isNotEmpty || baris.isNotEmpty) {
      baris.add(sel.toString());
      hasil.add(baris);
    }
    return hasil;
  }
}
