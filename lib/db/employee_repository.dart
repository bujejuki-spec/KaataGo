import 'package:uuid/uuid.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/employee.dart';

/// Karyawan dan penempatannya — dua tabel, satu pintu.
///
/// `employees` menyimpan ORANGNYA: nama, email, NIP, peran, aktif atau
/// tidak. `employee_resto` menyimpan di merchant mana saja dia bekerja.
///
/// Dulu keduanya satu tabel, dan satu orang yang memegang tiga merchant
/// berarti tiga baris employees — tiga nama, tiga NIP, tiga peran, yang
/// bisa berbeda-beda tanpa ada yang menyadarinya. Memperbaiki namanya
/// berarti memperbaikinya tiga kali, dan yang lupa satu meninggalkan
/// orang yang sama dengan dua nama berbeda di dua cabang.
class EmployeeRepository {
  final _client = Supabase.instance.client;

  /// Penempatan tiap orang, dibaca sekali untuk seluruh daftar.
  ///
  /// Bukan satu panggilan per karyawan: daftar lima puluh orang akan
  /// jadi lima puluh perjalanan ke server, dan layarnya kosong selama
  /// itu.
  Future<Map<String, List<String>>> _penempatan(
      {Iterable<String>? employeeIds}) async {
    var q = _client
        .from('employee_resto')
        .select('employee_uuid, resto_uuid')
        .eq('is_delete', 0);
    if (employeeIds != null) {
      if (employeeIds.isEmpty) return {};
      q = q.inFilter('employee_uuid', employeeIds.toList());
    }
    final rows = await q;
    final peta = <String, List<String>>{};
    for (final r in rows) {
      final orang = r['employee_uuid'] as String?;
      final resto = r['resto_uuid'] as String?;
      if (orang == null || resto == null) continue;
      peta.putIfAbsent(orang, () => []).add(resto);
    }
    return peta;
  }

  Future<List<Employee>> getAll() async {
    final rows = await _client
        .from('employees')
        .select()
        .eq('is_delete', 0)
        .order('email', ascending: true);
    final peta = await _penempatan(
        employeeIds: rows.map((r) => r['id'] as String).toList());
    return [
      for (final r in rows)
        Employee.fromMap(r, restoIds: peta[r['id'] as String] ?? const []),
    ];
  }

  /// Karyawan satu merchant.
  ///
  /// Disaring lewat penempatannya, bukan lewat kolom di employees —
  /// kolom itu sudah tidak ada. Orang yang memegang dua merchant tetap
  /// muncul di keduanya, dengan nama dan peran yang sama persis, karena
  /// barisnya memang satu.
  Future<List<Employee>> getByResto(String restoId) async {
    final penempatan = await _client
        .from('employee_resto')
        .select('employee_uuid')
        .eq('resto_uuid', restoId)
        .eq('is_delete', 0);
    final ids = penempatan.map((r) => r['employee_uuid'] as String).toList();
    if (ids.isEmpty) return [];

    final rows = await _client
        .from('employees')
        .select()
        .inFilter('id', ids)
        .eq('is_delete', 0)
        .order('email', ascending: true);
    final peta = await _penempatan(employeeIds: ids);
    return [
      for (final r in rows)
        Employee.fromMap(r, restoIds: peta[r['id'] as String] ?? const []),
    ];
  }

  /// Menyimpan orangnya berikut penempatannya.
  ///
  /// Dibedakan lewat id barisnya, bukan emailnya. Kalau memakai email
  /// sebagai acuan, mengubah email akan tersimpan sebagai orang baru dan
  /// meninggalkan baris lamanya — dan itulah alasan kolomnya dulu
  /// terkunci saat mengedit.
  ///
  /// Mengembalikan id barisnya, supaya yang baru dibuat bisa langsung
  /// dipakai memasang penempatannya.
  Future<String> upsert(Employee employee) async {
    if (employee.id.isEmpty) {
      // Id ditentukan di sini, dan barisnya TIDAK dibaca balik.
      //
      // Dulu `.insert(...).select('id')`, dan itu selalu gagal untuk
      // owner: Postgres ikut menerapkan kebijakan BACA pada baris yang
      // dikembalikan RETURNING, dan kebijakan baca `employees` hanya
      // mengizinkan melihat orang yang sudah punya penempatan di resto
      // yang kita kelola. Penempatannya baru dipasang di baris
      // berikutnya — jadi pada saat dibaca balik, orang itu belum
      // terlihat oleh siapa pun kecuali dirinya sendiri.
      //
      // Yang muncul di layar: "Akun ini tidak punya akses ke data
      // tersebut" — padahal menulisnya tidak pernah ditolak. Yang
      // ditolak membacanya kembali.
      final id = const Uuid().v4();
      await _client.from('employees').insert({...employee.toMap(), 'id': id});
      await setPenempatan(id, employee.restoIds);
      return id;
    }
    await _client
        .from('employees')
        .update(employee.toMap())
        .eq('id', employee.id);
    await setPenempatan(employee.id, employee.restoIds);
    return employee.id;
  }

  /// Menyamakan penempatan seseorang dengan [restoIds].
  ///
  /// Yang hilang dicabut LEBIH DULU, baru yang baru dipasang. Urutan
  /// sebaliknya menolak perpindahan: memindahkan orang dari Warung A ke
  /// Kopi B, sementara seseorang baru saja dicabut dari Kopi B, akan
  /// bentrok dengan baris yang justru sedang menunggu dibuang.
  Future<void> setPenempatan(String employeeId, List<String> restoIds) async {
    final adaRows = await _client
        .from('employee_resto')
        .select('uuid, resto_uuid, is_delete')
        .eq('employee_uuid', employeeId);

    final hidup = <String, String>{}; // resto_uuid -> uuid baris
    final terhapus = <String, String>{};
    for (final r in adaRows) {
      final resto = r['resto_uuid'] as String;
      final uuid = r['uuid'] as String;
      if ((r['is_delete'] as num?)?.toInt() == 1) {
        terhapus[resto] = uuid;
      } else {
        hidup[resto] = uuid;
      }
    }

    for (final e in hidup.entries) {
      if (restoIds.contains(e.key)) continue;
      await _client
          .from('employee_resto')
          .update({'is_delete': 1}).eq('uuid', e.value);
    }

    for (final resto in restoIds) {
      if (hidup.containsKey(resto)) continue;
      // Pernah dicabut lalu dipasang lagi: barisnya dihidupkan kembali,
      // bukan dibuat baru — sejak kapan dia pertama di sana ikut
      // kembali bersamanya.
      final lama = terhapus[resto];
      if (lama != null) {
        await _client
            .from('employee_resto')
            .update({'is_delete': 0}).eq('uuid', lama);
      } else {
        await _client.from('employee_resto').insert({
          'employee_uuid': employeeId,
          'resto_uuid': resto,
        });
      }
    }
  }

  /// Menghapus seseorang — orangnya, bukan satu penempatannya.
  ///
  /// Mencabut dari satu merchant saja dilakukan lewat [setPenempatan]
  /// dengan daftar yang sudah dikurangi.
  Future<void> delete(String id) async {
    // Ditandai, bukan dibuang.
    //
    // Yang menghapus karyawan dari layar cukup sering salah orang, dan
    // dengan DELETE sungguhan satu-satunya perbaikan adalah
    // mendaftarkannya lagi dari nol — kehilangan sejak kapan dia
    // bekerja dan kapan terakhir masuk. Barisnya tetap ada, dan
    // [kembalikan] mengembalikannya utuh.
    await _client.from('employees').update({'is_delete': 1}).eq('id', id);
    await _client
        .from('employee_resto')
        .update({'is_delete': 1}).eq('employee_uuid', id);
  }

  /// Mengembalikan orang yang sudah ditandai terhapus, berikut seluruh
  /// penempatannya.
  ///
  /// Bisa gagal kalau emailnya sudah dipakai orang lain sejak itu —
  /// keunikannya hanya berlaku untuk baris yang hidup, jadi tempatnya
  /// sudah terisi. Galatnya dibiarkan naik: yang mengembalikan perlu
  /// tahu kenapa gagal.
  Future<void> kembalikan(String id) async {
    await _client.from('employees').update({'is_delete': 0}).eq('id', id);
    await _client
        .from('employee_resto')
        .update({'is_delete': 0}).eq('employee_uuid', id);
  }

  /// Baris yang pernah dihapus, untuk dikembalikan.
  Future<List<Employee>> yangTerhapus() async {
    final rows = await _client
        .from('employees')
        .select()
        .eq('is_delete', 1)
        .order('email', ascending: true);
    return rows.map((r) => Employee.fromMap(r)).toList();
  }

  /// Mencap waktu masuk terakhir.
  ///
  /// Kegagalannya ditelan: tidak ada satu pun alasan gagal mencatat
  /// jam masuk layak menghalangi orangnya masuk kerja.
  Future<void> capMasuk(String email) async {
    try {
      await _client
          .from('employees')
          .update({'last_login': DateTime.now().toUtc().toIso8601String()}).eq(
              'email', email.toLowerCase());
    } catch (_) {}
  }
}
