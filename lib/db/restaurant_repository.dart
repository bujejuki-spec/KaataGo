import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/restaurant.dart';
import 'logo_resto_repository.dart';

/// Kolom yang dibaca [Restaurant.fromMap] — TANPA `logo_base64`.
///
/// ── Kenapa disebut satu per satu ─────────────────────────────────────
///
/// `select()` polos mengambil seluruh baris, dan baris `restaurants`
/// rata-rata 16,5 kB — 71 kB di antaranya kolom `logo_base64` sendirian,
/// sisanya gabungan semua kolom lain kurang dari 300 byte.
///
/// Logonya sudah pindah ke tabel `resto_logo` dan disisipkan kembali
/// oleh [_lengkapiLogo]. Jadi tiap kali daftar merchant dibuka, 26 baris
/// x 71 kB diangkut lewat jaringan untuk kemudian DITIMPA oleh logo dari
/// tabel sebelah.
///
/// Diperiksa sebelum kolom ini ditinggalkan: tidak ada satu pun resto
/// yang logonya cuma ada di kolom lama (`hanya_di_kolom_lama: 0`).
/// Yang tersisa cuma satu kemungkinan sempit — merchant yang masih
/// memakai APK lama lalu MENGGANTI logonya, karena APK itu menulis ke
/// kolom lama. Logonya akan terbaca yang lama sampai ia memperbarui
/// aplikasinya.
const _kolomResto = 'id, name, address, phone, email, category, facilities, '
    'opening_hours, latitude, longitude, active, is_deleted, deleted_at, '
    'ppn_percent, service_percent, rounding_step, dine_in_enabled, '
    'take_away_enabled';

class RestaurantRepository {
  final _client = Supabase.instance.client;
  final _logo = LogoRestoRepository();

  Future<Restaurant?> getOnce(String id) async {
    final rows = await _client
        .from('restaurants')
        .select(_kolomResto)
        .eq('id', id)
        .limit(1);
    if (rows.isEmpty) return null;
    return _lengkapiLogo(Restaurant.fromMap(id, rows.first));
  }

  /// Menyisipkan logo dari tabelnya sendiri.
  ///
  /// Logonya tidak lagi ikut di baris `restaurants` — lihat
  /// [LogoRestoRepository]. Disisipkan di repositori, bukan diambil
  /// sendiri-sendiri oleh selusin layar yang memakainya: satu layar
  /// yang ketinggalan berarti satu struk tanpa logo, dan yang
  /// menemukannya pelanggan.
  ///
  /// Kolom lamanya dipakai lebih dulu kalau terisi — selama APK yang
  /// menulis ke sana belum habis, di sanalah yang paling baru.
  Future<Restaurant> _lengkapiLogo(Restaurant r) async {
    if (r.logoBase64?.isNotEmpty ?? false) return r;
    final logo = await _logo.satu(r.id);
    if (logo == null) return r;
    return r.denganLogo(logo);
  }

  /// Versi borongan, untuk daftar.
  ///
  /// Satu permintaan untuk semua logonya sekaligus. Memanggil
  /// [_lengkapiLogo] per baris berarti belasan permintaan berurutan
  /// tiap kali daftar resto dibuka — memindahkan masalahnya dari besar
  /// jadi banyak.
  Future<List<Restaurant>> _lengkapiLogoBanyak(List<Restaurant> daftar) async {
    final perlu = [
      for (final r in daftar)
        if (!(r.logoBase64?.isNotEmpty ?? false)) r.id,
    ];
    if (perlu.isEmpty) return daftar;
    final logo = await _logo.banyak(perlu);
    return [
      for (final r in daftar)
        if (logo[r.id] != null && !(r.logoBase64?.isNotEmpty ?? false))
          r.denganLogo(logo[r.id])
        else
          r,
    ];
  }

  /// All restaurants (active or not) — used by Super Admin screens
  /// (resto picker when adding an employee, restaurant list).
  /// Seluruh resto sungguhan.
  ///
  /// Penyewa platform (`is_platform`) disaring di sini, bukan di tiap
  /// layar pemanggilnya. KaataGo punya barisnya sendiri di tabel ini
  /// supaya bisa memakai mesin pembukuan yang sama dengan resto — dan
  /// baris itu tidak boleh pernah muncul sebagai pilihan resto di layar
  /// mana pun. Menyaringnya di satu tempat berarti tidak ada layar baru
  /// yang bisa lupa menyaringnya.
  Future<List<Restaurant>> getAll({bool includeDeleted = false}) async {
    var q = _client
        .from('restaurants')
        .select(_kolomResto)
        .eq('is_platform', false);
    if (!includeDeleted) q = q.eq('is_deleted', false);
    final rows = await q.order('name', ascending: true);
    return _lengkapiLogoBanyak(
        rows.map((r) => Restaurant.fromMap(r['id'] as String, r)).toList());
  }

  /// Only active restaurants — used by the customer's "Pilih Resto" list,
  /// so a deactivated resto can't be picked to order from.
  Future<List<Restaurant>> getAllActive() async {
    final rows = await _client
        .from('restaurants')
        .select(_kolomResto)
        .eq('active', true)
        .eq('is_platform', false)
        .eq('is_deleted', false)
        .order('name', ascending: true);
    return _lengkapiLogoBanyak(
        rows.map((r) => Restaurant.fromMap(r['id'] as String, r)).toList());
  }

  /// Menghapus resto dari daftar — atau mengembalikannya.
  ///
  /// Lewat RPC, bukan update langsung: penandanya ikut mencatat siapa
  /// dan kapan. Penghapusan tanpa jejak pelakunya adalah pertanyaan yang
  /// tidak akan pernah terjawab saat ada yang menanyakannya enam bulan
  /// kemudian.
  Future<void> setDeleted(String id, bool deleted) async {
    await _client.rpc('set_resto_deleted', params: {
      'p_resto_id': id,
      'p_deleted': deleted,
    });
  }

  Future<void> setActive(String id, bool active) async {
    await _client.from('restaurants').update({'active': active}).eq('id', id);
  }

  Stream<Restaurant?> watch(String id) {
    return _client
        .from('restaurants')
        .stream(primaryKey: ['id'])
        .eq('id', id)
        // asyncMap, bukan map: logonya dari tabel lain. Hampir selalu
        // dari ingatan, jadi tidak menambah permintaan — tapi aliran
        // restonya sendiri tidak lagi membawa logo tiap kali ada
        // perubahan sekecil apa pun padanya.
        .asyncMap((rows) async => rows.isEmpty
            ? null
            : _lengkapiLogo(Restaurant.fromMap(id, rows.first)));
  }

  /// Creates or replaces a restaurant. Insert is super_admin-only under
  /// RLS, so an Admin editing their own resto must use [update] instead:
  /// an upsert is an INSERT ... ON CONFLICT, and Postgres checks the
  /// insert policy first — which rejects them before the update policy
  /// is ever consulted.
  /// Menyimpan merchant, dan mengembalikan id-nya.
  ///
  /// Merchant baru ([Restaurant.id] kosong) TIDAK membawa id: sejak id
  /// resto jadi uuid, database yang membuatnya. Dibuat dari sisi
  /// aplikasi, dua merchant yang didaftarkan bersamaan bisa menerima
  /// nilai yang sama — dan yang kedua menimpa yang pertama tanpa
  /// satu pun galat.
  Future<String> save(Restaurant restaurant) async {
    if (restaurant.id.isEmpty) {
      final baris = await _client
          .from('restaurants')
          .insert(restaurant.toMap())
          .select('id')
          .single();
      final id = baris['id'] as String;
      // Sesudah insert: idnya baru ada di sini. Resto baru tanpa logo
      // tidak menulis apa-apa, jadi tidak ada baris kosong yang
      // menumpuk.
      await _logo.simpan(id, restaurant.logoBase64);
      return id;
    }
    await _logo.simpan(restaurant.id, restaurant.logoBase64);
    await _client.from('restaurants').upsert({
      'id': restaurant.id,
      ...restaurant.toMap(),
    });
    return restaurant.id;
  }

  /// Edits an existing restaurant. Allowed for that resto's Admin as
  /// well as super_admin.
  Future<void> update(Restaurant restaurant) async {
    // Logonya ke tabelnya sendiri, dan untuk sementara ke kolom lama
    // juga lewat toMap(): APK yang sudah terpasang membacanya dari
    // sana. Kolom lamanya dikosongkan nanti, lewat
    // logo_resto_kosongkan_kolom_lama.sql.
    await _logo.simpan(restaurant.id, restaurant.logoBase64);
    await _client
        .from('restaurants')
        .update(restaurant.toMap())
        .eq('id', restaurant.id);
  }

  /// Sets the PPN and service rates. Goes through an RPC rather than a
  /// plain update so Finance can change these two columns without being
  /// granted write access to the rest of the restaurant row.
  Future<void> setTaxRates(
    String restoId, {
    required double ppnPercent,
    required double servicePercent,
  }) async {
    await _client.rpc('set_tax_rates', params: {
      'p_resto_id': restoId,
      'p_ppn_percent': ppnPercent,
      'p_service_percent': servicePercent,
    });
  }

  /// Kelipatan pembulatan total. Lewat RPC definer, bukan UPDATE
  /// langsung — alasannya sama dengan [setTaxRates]: melebarkan
  /// kebijakan UPDATE di `restaurants` juga akan mengizinkan mengganti
  /// nama resto, alamatnya, atau mematikannya.
  Future<void> setRoundingStep(String restoId, int step) async {
    await _client.rpc('set_rounding_step', params: {
      'p_resto_id': restoId,
      'p_step': step,
    });
  }
}
