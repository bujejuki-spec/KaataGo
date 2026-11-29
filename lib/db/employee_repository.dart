import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/employee.dart';

/// CRUD for the `employees` table — used by the Super Admin's "Kelola
/// Karyawan" screen. Regular Admins don't get a UI for this yet (out of
/// scope for now); only Super Admin can add/edit/deactivate employees
/// across any restaurant, enforced both here and by RLS.
class EmployeeRepository {
  final _client = Supabase.instance.client;

  Future<List<Employee>> getAll() async {
    final rows = await _client
        .from('employees')
        .select()
        .eq('is_delete', 0)
        .order('email');
    return rows.map((r) => Employee.fromMap(r)).toList();
  }

  Future<List<Employee>> getByResto(String restoId) async {
    final rows = await _client
        .from('employees')
        .select()
        .eq('resto_id', restoId)
        .eq('is_delete', 0)
        .order('email');
    return rows.map((r) => Employee.fromMap(r)).toList();
  }

  /// Menyimpan karyawan baru, atau memperbarui yang sudah ada.
  ///
  /// Dibedakan lewat id barisnya, bukan emailnya. Kalau memakai email
  /// sebagai acuan, mengubah email akan tersimpan sebagai orang baru dan
  /// meninggalkan baris lamanya — dan itulah alasan kolomnya dulu
  /// terkunci saat mengedit.
  Future<void> upsert(Employee employee) async {
    if (employee.id.isEmpty) {
      await _client.from('employees').insert(employee.toMap());
      return;
    }
    await _client
        .from('employees')
        .update(employee.toMap())
        .eq('id', employee.id);
  }

  /// Menghapus satu baris keanggotaan — bukan seluruh akunnya.
  ///
  /// Satu email bisa terdaftar di beberapa resto sekaligus, jadi
  /// menghapus berdasarkan email akan mengeluarkan orang itu dari semua
  /// cabang, termasuk yang tidak sedang diurus.
  Future<void> delete(String id) async {
    // Ditandai, bukan dibuang.
    //
    // Yang menghapus karyawan dari layar cukup sering salah orang, dan
    // dengan DELETE sungguhan satu-satunya perbaikan adalah
    // mendaftarkannya lagi dari nol — kehilangan sejak kapan dia
    // bekerja dan kapan terakhir masuk. Barisnya tetap ada, dan
    // [kembalikan] mengembalikannya utuh.
    await _client.from('employees').update({'is_delete': 1}).eq('id', id);
  }

  /// Mengembalikan baris yang sudah ditandai terhapus.
  ///
  /// Bisa gagal kalau orang lain sudah didaftarkan di resto yang sama
  /// dengan email yang sama — keunikannya hanya berlaku untuk baris
  /// yang hidup, jadi tempatnya sudah terisi. Galatnya dibiarkan naik:
  /// yang mengembalikan perlu tahu kenapa gagal.
  Future<void> kembalikan(String id) async {
    await _client.from('employees').update({'is_delete': 0}).eq('id', id);
  }

  /// Baris yang pernah dihapus, untuk dikembalikan.
  Future<List<Employee>> yangTerhapus({String? restoId}) async {
    var q = _client.from('employees').select().eq('is_delete', 1);
    if (restoId != null) q = q.eq('resto_id', restoId);
    final rows = await q.order('email');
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
          .update({'last_login': DateTime.now().toUtc().toIso8601String()})
          .eq('email', email.toLowerCase());
    } catch (_) {}
  }
}
