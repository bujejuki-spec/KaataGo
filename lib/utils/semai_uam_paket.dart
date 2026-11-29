import '../db/menu_access_repository.dart';
import '../db/paket_menu_access_repository.dart';
import '../models/menu_access.dart';
import 'katalog_menu.dart';

/// Mengisi UAM sebuah merchant dari UAM paketnya.
///
/// ── Peran keduanya ───────────────────────────────────────────────────
///
/// UAM per paket adalah NILAI AWAL, bukan batas atas. Ia menjawab
/// "merchant yang membeli paket ini mulai dengan apa".
///
/// UAM per merchant adalah yang BERLAKU. Sesudah disemai, KaataGo Admin
/// boleh melonggarkan maupun memperketatnya per merchant — satu
/// merchant Basic yang memang dijanjikan satu fitur Premium diatur di
/// sana, tanpa mengubah isi paketnya untuk semua orang.
///
/// ── Kenapa tidak menimpa ─────────────────────────────────────────────
///
/// Baris yang sudah ada dibiarkan apa adanya, kecuali diminta
/// sebaliknya. Penyemaian yang menimpa akan menghapus setiap
/// pengecualian yang pernah dibuat seseorang — dan yang membuatnya
/// tidak akan tahu sampai merchantnya menelepon.
///
/// ── Kenapa di Dart, bukan di basis data ──────────────────────────────
///
/// Penyemaiannya butuh [katalogMenu]: menu mana milik peran mana.
/// Katalog itu tinggal di aplikasi, dan menyalinnya ke SQL berarti dua
/// daftar yang akan berbeda suatu saat — lalu peran mendapat baris
/// untuk menu yang memang tidak pernah dimilikinya.
class SemaiUamPaket {
  final _paketRepo = PaketMenuAccessRepository();
  final _uamRepo = MenuAccessRepository();

  /// Menyemai, lalu mengembalikan berapa baris yang ditulis.
  ///
  /// [timpa] true berarti pengaturan yang sudah ada ikut diganti —
  /// dipakai hanya saat seseorang memintanya secara sadar.
  Future<int> semai({
    required String restoId,
    required String paketKode,
    bool timpa = false,
    String? oleh,
  }) async {
    final dariPaket = await _paketRepo.untukPaket(paketKode);
    if (dariPaket.isEmpty) return 0;

    final sudahAda = <String>{
      for (final a in await _uamRepo.untukResto(restoId)) '${a.role}|${a.menuKey}',
    };

    var ditulis = 0;
    for (final peran in katalogMenu.keys) {
      for (final menu in katalogMenu[peran]!) {
        final tingkat = dariPaket[menu];
        // Yang tidak dibatasi paket tidak perlu barisnya: tabel yang
        // isinya hanya pembatasan bisa dibaca sebagai daftar.
        if (tingkat == null || tingkat == TingkatAkses.ubah) continue;
        if (!timpa && sudahAda.contains('$peran|$menu')) continue;

        await _uamRepo.simpan(
          MenuAccess(
            restoId: restoId,
            role: peran,
            menuKey: menu,
            tingkat: tingkat,
          ),
          oleh: oleh,
        );
        ditulis++;
      }
    }
    return ditulis;
  }
}
