import 'package:supabase_flutter/supabase_flutter.dart';

/// Alamat konsol web KaataGo.
///
/// Dipakai sebagai isi QR meja, jadi mengubahnya membuat seluruh stiker
/// yang sudah tercetak menunjuk ke tempat yang salah. Kalau alamatnya
/// pindah, jalur lama harus tetap dilayani — bukan sekadar dialihkan
/// sekali lalu dilupakan.
/// ── Catatan untuk saat pindah ke kaatago.app nanti ───────────────────
///
/// Domainnya sudah dibeli dan DNS-nya sudah disiapkan, tapi pindahnya
/// ditunda. Tiga hal yang mahal dipelajari ulang:
///
/// 1. Berkas `CNAME` HARUS ditulis oleh `.github/workflows/web.yml`,
///    bukan dipasang sekali lewat UI GitHub. Langkah dorong di workflow
///    melakukan `git init` lalu `push --force` — ia mengganti seluruh
///    isi repo situs, jadi CNAME dari UI hilang pada deploy berikutnya
///    dan domainnya lepas tanpa satu pun galat.
///
/// 2. Sebaliknya, CNAME berisi domain yang DNS-nya belum siap membuat
///    Pages berhenti melayani alamat github.io dan mengalihkannya ke
///    domain yang belum hidup. Situsnya mati total, dan itu sudah
///    pernah terjadi. Jadi CNAME dan DNS harus siap bersamaan — bukan
///    CNAME dulu.
///
/// 3. Seluruh TLD `.app` ada di daftar HSTS preload peramban: tidak ada
///    `http://` sama sekali. Sebelum sertifikatnya jadi, alamatnya
///    tidak bisa dibuka — bukan terbuka tanpa kunci.
///
/// Dan pindahnya mengubah alamat landing page juga, karena situs proyek
/// dilayani di bawah domain situs pengguna — lihat
/// `SetelanPlatformRepository.tautanSitusBawaan`.
/// ── Kenapa dari lingkungan ──────────────────────────────────────────
///
/// Isinya tercetak ke stiker, dan stiker tidak bisa ditarik kembali.
/// Jadi yang menentukannya harus bisa diganti tanpa menyunting kode:
/// pindah ke kaatago.app nanti cukup satu variabel di Vercel.
///
/// Bawaannya `bujejuki-spec.github.io` — alamat yang dipakai stiker
/// yang SUDAH tertempel, dan yang karena itu harus tetap dilayani.
/// Build tanpa lingkungan apa pun menghasilkan QR yang menunjuk tempat
/// yang memang hidup, bukan tempat yang belum ada.
///
/// Sekarang disetel ke domain Vercel. Itu pilihan sementara dan ada
/// harganya: nama `*.vercel.app` ikut nama proyek, jadi mengganti nama
/// proyek, memindah akun, atau menghapus-lalu-membuat-ulang membuat
/// seluruh stiker yang dicetak selama masa ini mati. Yang
/// menanggungnya merchant yang mejanya mendadak tidak bisa dipindai.
const kAlamatWeb = String.fromEnvironment(
  'WEB_BASE_URL',
  defaultValue: 'https://bujejuki-spec.github.io/',
);

/// Isi QR meja: tautan, bukan teks biasa.
///
/// Bentuk lamanya `RESTO:<id>|TABLE:<n>` hanya berarti sesuatu bagi
/// pemindai di dalam aplikasi KaataGo. Dipindai kamera bawaan HP — yang
/// dipakai hampir semua orang yang belum memasang aplikasinya — hasilnya
/// cuma sebaris teks aneh tanpa satu pun tombol untuk melanjutkan.
///
/// Sebagai tautan, kamera bawaan menawarkan membukanya, dan yang membuka
/// langsung sampai di menu meja itu tanpa memasang apa pun.
String tautanMeja(String restoId, String meja) {
  final u = Uri.parse(kAlamatWeb);
  return u.replace(queryParameters: {
    ...u.queryParameters,
    'resto': restoId,
    'meja': meja,
  }).toString();
}

/// Membaca isi QR meja, bentuk baru maupun lama.
///
/// Bentuk lamanya tetap diterima selamanya. Stiker yang sudah tertempel
/// di meja tidak ikut berubah saat aplikasinya diperbarui, dan merchant
/// yang mencetaknya tahun lalu tidak punya alasan mencetak ulang —
/// menolaknya berarti membuat meja yang tadinya bisa dipakai jadi tidak
/// bisa, tanpa satu pun perubahan di meja itu.
({String restoId, String meja})? bacaTautanMeja(String mentah) {
  final teks = mentah.trim();

  final lama = RegExp(r'^RESTO:([^|]+)\|TABLE:(.+)$').firstMatch(teks);
  if (lama != null) {
    return (restoId: lama.group(1)!.trim(), meja: lama.group(2)!.trim());
  }

  final u = Uri.tryParse(teks);
  if (u == null || !u.hasScheme) return null;
  final resto = u.queryParameters['resto']?.trim();
  final meja = u.queryParameters['meja']?.trim();
  if (resto == null || resto.isEmpty || meja == null || meja.isEmpty) {
    return null;
  }
  return (restoId: resto, meja: meja);
}

/// Menerjemahkan id resto dari QR lama ke uuid yang berlaku sekarang.
///
/// ── Kenapa ini ada ───────────────────────────────────────────────────
///
/// Stiker QR meja yang sudah tercetak menyimpan id resto LAMA — slug
/// seperti `kopi-mamen`. Sejak id resto jadi uuid, slug itu tidak
/// menunjuk merchant mana pun, dan gagalnya diam: halamannya tetap
/// terbuka, menunya saja yang kosong. Yang memindainya tidak punya cara
/// tahu apa yang salah, dan merchantnya baru tahu saat ada yang
/// mengeluh.
///
/// Alternatifnya meminta tiap merchant mencetak ulang seluruh
/// stikernya. Sebagian akan mengerjakannya, sebagian lupa — dan yang
/// lupa itulah yang menanggung akibatnya.
///
/// Petanya tersimpan permanen di tabel `resto_id_lama`, dibuat saat
/// migrasi uuid berjalan.
class PetaRestoLama {
  PetaRestoLama._();

  /// Hasil yang sudah pernah ditanyakan, supaya satu meja yang dipindai
  /// berkali-kali tidak jadi berkali-kali perjalanan ke server.
  static final Map<String, String?> _ingatan = {};

  /// Bentuk uuid: 8-4-4-4-12 heksadesimal.
  static final _polaUuid = RegExp(
      r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-'
      r'[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$');

  static bool sudahUuid(String id) => _polaUuid.hasMatch(id);

  /// Slug untuk dipakai DI DALAM QR, kebalikan dari [terjemahkan].
  ///
  /// ── Kenapa QR tidak berisi uuid ────────────────────────────────────
  ///
  /// Uuid resto bukan rahasia — yang memindai QR meja memang harus
  /// bisa melihat menu resto itu, dan yang menjaga sisanya RLS. Tapi
  /// ia identitas internal basis data, dan stiker di meja umum bukan
  /// tempatnya.
  ///
  /// `?resto=kopi-maman&meja=3` juga lebih pendek, yang berarti kode QR
  /// dengan kotak lebih besar — dan kotak yang lebih besar terbaca
  /// kamera murah di ruangan remang.
  ///
  /// ── Mengembalikan uuid-nya kalau slugnya belum ada ────────────────
  ///
  /// Resto yang belum punya slug tetap menghasilkan QR yang BEKERJA,
  /// cuma isinya uuid seperti sebelumnya. Stiker yang gagal dicetak
  /// jauh lebih buruk daripada stiker yang isinya kurang rapi.
  ///
  /// Slugnya diisi `supabase/slug_resto_untuk_qr.sql`.
  static final Map<String, String> _slug = {};

  static Future<String> slugUntuk(String uuid) async {
    final ingat = _slug[uuid];
    if (ingat != null) return ingat;
    try {
      // untuk_qr dulu: satu resto bisa punya beberapa slug, dan yang
      // lain adalah id warisan yang sengaja dibiarkan hidup supaya
      // stiker QR yang sudah tercetak tetap bisa dipindai. Tanpa
      // urutan ini, QR baru bisa memuat `a` atau `220896`.
      final baris = await Supabase.instance.client
          .from('resto_id_lama')
          .select('slug')
          .eq('uuid_baru', uuid)
          .order('untuk_qr', ascending: false)
          .limit(1)
          .maybeSingle();
      final slug = (baris?['slug'] as String?)?.trim();
      if (slug == null || slug.isEmpty) return uuid;
      _slug[uuid] = slug;
      return slug;
    } catch (_) {
      // Gagal bertanya bukan alasan gagal mencetak.
      return uuid;
    }
  }

  /// Hanya untuk tes.
  static void kosongkanSlug() => _slug.clear();

  /// Mengembalikan uuid merchantnya, atau [id] apa adanya kalau ia
  /// memang sudah uuid.
  ///
  /// Mengembalikan null hanya kalau slugnya benar-benar tidak dikenal —
  /// bukan kalau jaringannya gagal. Gagal menanyakan dikembalikan
  /// sebagai id aslinya: membiarkan alur berikutnya yang menolak jauh
  /// lebih baik daripada memastikan ia gagal di sini.
  static Future<String?> terjemahkan(String id) async {
    if (sudahUuid(id)) return id;
    if (_ingatan.containsKey(id)) return _ingatan[id];

    try {
      final baris = await Supabase.instance.client
          .from('resto_id_lama')
          .select('uuid_baru')
          .eq('slug', id)
          .maybeSingle();
      final uuid = baris?['uuid_baru'] as String?;
      _ingatan[id] = uuid;
      return uuid;
    } catch (_) {
      return id;
    }
  }
}
