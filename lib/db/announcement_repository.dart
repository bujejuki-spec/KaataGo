import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/announcement.dart';

/// Kolom pengumuman TANPA `image_base64`.
///
/// Daftarnya mengambil seratus baris sekaligus, dan empat pengumuman
/// bergambar menyumbang 2,02 MB dari 2,15 MB seluruh tabel. Yang
/// dibawa di sini cuma `has_image` — satu boolean yang cukup untuk
/// memutuskan apakah thumbnail-nya digambar. Isinya diambil
/// [GambarPengumumanRepository] belakangan, sebanyak yang kelihatan.
const _kolomPengumuman = 'id, title, body, version, download_url, category, '
    'resto_id, audience, created_at, has_image';

class AnnouncementRepository {
  final _client = Supabase.instance.client;

  /// Sejak kapan orang ini dikenal aplikasi ini.
  ///
  /// Pengumuman yang terbit SEBELUM itu bukan miliknya. Yang baru
  /// mendaftar hari ini tidak perlu membuka kotak masuk berisi puluhan
  /// kabar tentang versi yang sudah lama terpasang, promo yang sudah
  /// lewat, dan gangguan yang sudah selesai sebelum dia mengenal
  /// aplikasi ini.
  ///
  /// ── Kenapa bukan umur akunnya saja ─────────────────────────────────
  ///
  /// Dulu memang begitu, dan itu runtuh saat KaataGo pindah proyek
  /// Supabase. Akun pengguna sengaja tidak ikut dipindahkan — orang
  /// cukup login Google lagi — tapi akibatnya akun semua orang
  /// terhitung dibuat HARI PINDAH. Seluruh pengumuman yang lebih tua
  /// tersaring habis, termasuk pengumuman tentang perpindahan itu
  /// sendiri. Kotak masuk semua merchant mendadak kosong, tanpa satu
  /// pun galat.
  ///
  /// Jadi yang dipakai sekarang jejak PALING AWAL email itu di basis
  /// data ini — umur akunnya, baris karyawannya, atau pesanan pertama
  /// yang dia buat. Ketiganya ikut pindah bersama datanya, jadi
  /// perpindahan proyek tidak lagi membuat orang lama terlihat baru.
  ///
  /// Null berarti tamu — tidak punya akun, jadi tidak ada yang
  /// disaring. Menyembunyikan semuanya dari tamu akan mengosongkan
  /// kotak masuk setiap pelanggan yang memang tidak login.
  DateTime? _sejakIngatan;
  String? _sejakUntukEmail;

  Future<DateTime?> _sejakDikenal() async {
    final pengguna = _client.auth.currentUser;
    final email = pengguna?.email?.toLowerCase();
    if (email == null) return null;
    if (_sejakUntukEmail == email) return _sejakIngatan;

    DateTime? paling(DateTime? a, DateTime? b) {
      if (a == null) return b;
      if (b == null) return a;
      return a.isBefore(b) ? a : b;
    }

    var sejak = DateTime.tryParse(pengguna!.createdAt)?.toUtc();

    // Dua jejak yang ikut pindah bersama datanya. Kegagalan membacanya
    // ditelan: jejak yang tidak terbaca paling jauh berarti satu kabar
    // lama ikut tampil, sementara galat yang naik mengosongkan seluruh
    // kotak masuknya.
    try {
      final k = await _client
          .from('employees')
          .select('created_date')
          .eq('email', email)
          .limit(1)
          .maybeSingle();
      sejak = paling(sejak, waktuTerbit({'created_at': k?['created_date']}));
    } catch (_) {}

    try {
      final o = await _client
          .from('orders')
          .select('created_at')
          .eq('customer_label', email)
          .order('created_at', ascending: true)
          .limit(1)
          .maybeSingle();
      sejak = paling(sejak, waktuTerbit(o ?? const {}));
    } catch (_) {}

    _sejakUntukEmail = email;
    _sejakIngatan = sejak;
    return sejak;
  }

  /// Menyaring pengumuman yang terbit sebelum akunnya ada.
  Future<List<Map<String, dynamic>>> _sejakDaftar(
          List<Map<String, dynamic>> rows) async =>
      saringSejakDaftar(rows, await _sejakDikenal());

  /// Inbox seseorang: seluruh pengumuman yang belum dia hapus.
  ///
  /// Penghapusan dicatat per orang, bukan dengan membuang pengumumannya —
  /// satu orang membersihkan inbox-nya tidak boleh menghilangkan
  /// pengumuman itu dari orang lain.
  ///
  /// [restoId] menyaring pengumuman milik resto lain. Disaring di sini,
  /// bukan di query, karena penyaringannya berupa "milik semua resto ATAU
  /// milik resto saya" — dan baris untuk semua resto adalah yang
  /// resto_id-nya kosong, yang paling mudah terlewat kalau ditulis
  /// sebagai kondisi SQL.
  /// Berapa pengumuman yang belum dibaca — dihitung di server.
  ///
  /// Dipakai penanda angka di sidebar, yang bertanya berkala. Memanggil
  /// [inboxFor] untuk itu berarti mengunduh SELURUH kotak masuk dengan
  /// semua kolom, menyaringnya di sini, menghitungnya jadi satu angka,
  /// lalu membuang sisanya — ~139 kB tiap 40 detik, ~300 MB sehari,
  /// untuk satu bilangan di sebelah kata "Kotak Masuk".
  ///
  /// `sejak` tetap dihitung di sini lalu dioper: aturannya menggabung
  /// beberapa jejak, dan dua tempat yang harus setuju selamanya akan
  /// berselisih suatu saat — lalu penandanya menyebut angka yang
  /// berbeda dari isi layarnya sendiri.
  Future<int> hitungBelumDibaca(String email, {String? restoId}) async {
    final sejak = await _sejakDikenal();
    final hasil = await _client.rpc('hitung_inbox_belum_dibaca', params: {
      'p_email': email,
      'p_resto_id': restoId,
      'p_sejak': sejak?.toIso8601String(),
    });
    return (hasil as num?)?.toInt() ?? 0;
  }

  Future<List<Announcement>> inboxFor(String email, {String? restoId}) async {
    final rows = await _sejakDaftar(await _client
        .from('app_announcements')
        .select(_kolomPengumuman)
        .order('created_at', ascending: false));

    final states =
        await _client.from('inbox_states').select().eq('email', email);

    final deleted = <String>{};
    final read = <String>{};
    for (final s in states) {
      final id = s['announcement_id'] as String;
      if (s['deleted_at'] != null) deleted.add(id);
      if (s['read_at'] != null) read.add(id);
    }

    return rows
        .where((r) => !deleted.contains(r['id'] as String))
        .map((r) =>
            Announcement.fromMap(r, read: read.contains(r['id'] as String)))
        .where((a) => a.visibleToEmployee(restoId))
        .toList();
  }

  /// Kotak masuk pelanggan.
  ///
  /// Bedanya dengan [inboxFor] ada dua, dan keduanya lahir dari satu
  /// kenyataan: pelanggan tidak punya "resto sendiri".
  ///
  /// Pertama, jangkauannya. Yang dipakai bukan satu resto, tapi seluruh
  /// resto yang pernah dia pesan — promo dari warung langganannya harus
  /// tetap sampai walau dia sedang membuka menu resto lain. Menyaring
  /// dengan resto yang sedang terbuka berarti promo cuma sampai ke
  /// orang yang sudah berada di sana, yaitu orang yang paling tidak
  /// membutuhkannya.
  ///
  /// Kedua, nama pengirimnya ikut dibawa. "Diskon 20% hari ini" tanpa
  /// nama resto adalah kabar yang tidak bisa dipakai.
  Future<List<Announcement>> customerInbox({
    String? email,
    required Set<String> restoIds,
  }) async {
    final rows = await _sejakDaftar(await _client
        .from('app_announcements')
        .select(_kolomPengumuman)
        .order('created_at', ascending: false)
        .limit(100));

    // Tamu tidak punya email, jadi tidak punya penanda sudah dibaca.
    // Bukan alasan untuk menyembunyikan pengumumannya — sebagian besar
    // pelanggan resto memang tidak login.
    final deleted = <String>{};
    final read = <String>{};
    if (email != null) {
      final states =
          await _client.from('inbox_states').select().eq('email', email);
      for (final s in states) {
        final id = s['announcement_id'] as String;
        if (s['deleted_at'] != null) deleted.add(id);
        if (s['read_at'] != null) read.add(id);
      }
    }

    final items = rows
        .where((r) => !deleted.contains(r['id'] as String))
        .map((r) =>
            Announcement.fromMap(r, read: read.contains(r['id'] as String)))
        .where((a) => a.visibleToCustomer(restoIds))
        .toList();

    // Nama restonya diambil sekali untuk seluruh daftar, bukan per
    // baris: sepuluh pengumuman dari resto yang sama tidak boleh jadi
    // sepuluh panggilan jaringan.
    final ids = {
      for (final a in items)
        if (a.restoId != null) a.restoId!,
    };
    if (ids.isEmpty) return items;

    try {
      final restos = await _client
          .from('restaurants')
          .select('id, name')
          .inFilter('id', ids.toList());
      final names = {
        for (final r in restos) r['id'] as String: r['name'] as String,
      };
      return [
        for (final a in items)
          a.restoId == null ? a : a.copyWith(restoName: names[a.restoId]),
      ];
    } catch (_) {
      // Nama restonya gagal diambil — pengumumannya tetap ditampilkan.
      return items;
    }
  }

  /// Pengumuman terbaru, tanpa perlu login — dipakai layar tamu untuk
  /// memberi tahu bahwa ada versi yang lebih baru.
  Future<Announcement?> latest() async {
    final rows = await _client
        .from('app_announcements')
        .select(_kolomPengumuman)
        .eq('category', 'update')
        .isFilter('resto_id', null)
        .not('version', 'is', null)
        .order('created_at', ascending: false)
        .limit(1);
    // Yang baru memasang aplikasinya hari ini sudah memegang versi
    // terbaru — memberitahunya ada versi baru hanya membuatnya mencari
    // pembaruan yang tidak ada.
    final segar = await _sejakDaftar(rows);
    return segar.isEmpty ? null : Announcement.fromMap(segar.first);
  }

  Future<void> markRead(String email, String announcementId) async {
    await _client.from('inbox_states').upsert({
      'email': email,
      'announcement_id': announcementId,
      'read_at': DateTime.now().toUtc().toIso8601String(),
    }, onConflict: 'email,announcement_id');
  }

  /// Menandai banyak pesan sekaligus sudah dibaca.
  ///
  /// Ditulis dalam satu perintah, bukan satu per satu: menandai dua
  /// puluh pesan berarti dua puluh perjalanan bolak-balik ke server, dan
  /// yang menekan "tandai semua" justru sedang membereskan tumpukan yang
  /// banyak.
  Future<void> markManyRead(String email, List<String> announcementIds) async {
    if (announcementIds.isEmpty) return;
    final now = DateTime.now().toUtc().toIso8601String();
    await _client.from('inbox_states').upsert([
      for (final id in announcementIds)
        {'email': email, 'announcement_id': id, 'read_at': now},
    ], onConflict: 'email,announcement_id');
  }

  Future<void> deleteForUser(String email, List<String> announcementIds) async {
    if (announcementIds.isEmpty) return;
    final now = DateTime.now().toUtc().toIso8601String();
    await _client.from('inbox_states').upsert([
      for (final id in announcementIds)
        {
          'email': email,
          'announcement_id': id,
          'read_at': now,
          'deleted_at': now
        },
    ], onConflict: 'email,announcement_id');
  }

  /// Menerbitkan pengumuman.
  ///
  /// Pemberitahuan versi hanya boleh dari Super Admin; pengumuman umum
  /// boleh juga dari Admin resto untuk restonya sendiri. Keduanya
  /// ditegakkan RLS, bukan di sini — layar cuma menyembunyikan
  /// tombolnya.
  Future<void> publish({
    required String title,
    required String body,
    required AnnouncementCategory category,
    String? version,
    String? downloadUrl,
    String? restoId,
    String? imageBase64,
    AnnouncementAudience audience = AnnouncementAudience.all,
    required String createdBy,
  }) async {
    await _client.from('app_announcements').insert({
      'title': title,
      'body': body,
      'category': category.dbValue,
      if (version != null) 'version': version,
      if (downloadUrl != null) 'download_url': downloadUrl,
      if (restoId != null) 'resto_id': restoId,
      if (imageBase64 != null) 'image_base64': imageBase64,
      'audience': audience.dbValue,
      'created_by': createdBy,
    });
  }
}

/// Membuang pengumuman yang terbit sebelum [sejak].
///
/// Berdiri di luar kelasnya supaya bisa diuji tanpa Supabase — aturan
/// siapa melihat apa adalah hal yang paling tidak boleh ditebak-tebak,
/// dan satu-satunya cara memastikannya adalah menjalankannya.
///
/// [sejak] null berarti tamu: tidak punya akun, jadi tidak ada yang
/// disaring.
List<Map<String, dynamic>> saringSejakDaftar(
  List<Map<String, dynamic>> rows,
  DateTime? sejak,
) {
  if (sejak == null) return rows;
  return [
    for (final r in rows)
      // Baris tanpa waktu terbit dianggap selalu terlihat.
      // Menyembunyikannya diam-diam lebih buruk daripada menampilkan
      // satu kabar lama: yang hilang tidak akan pernah dicari.
      if (waktuTerbit(r)?.isBefore(sejak) != true) r,
  ];
}

/// Kapan satu baris pengumuman terbit.
DateTime? waktuTerbit(Map<String, dynamic> row) {
  final nilai = row['created_at'];
  if (nilai == null) return null;
  return DateTime.tryParse(nilai.toString())?.toUtc();
}
