/// Mirrors a row in Postgres `employees` — an account allowed to sign in
/// as staff (rather than falling through to the customer flow), scoped
/// to one restaurant (except `super_admin`, which isn't scoped at all).
class Employee {
  /// Identitas baris, bukan identitas orangnya.
  ///
  /// Dulu emailnya sendiri yang menjadi kunci, sehingga memperbaiki
  /// alamat yang salah ketik berarti membuat baris baru dan
  /// meninggalkan yang lama. Dengan id tersendiri, email kembali
  /// menjadi data biasa yang boleh diperbaiki.
  ///
  /// Kosong berarti barisnya belum pernah disimpan.
  final String id;

  final String email;
  final String name;
  final String? nip; // Nomor Induk Pegawai — internal employee ID number
  final String role; // 'super_admin' | 'admin' | 'kasir' | 'chef' | 'finance'
  final String? restoId;
  final bool active;

  /// Kapan barisnya dibuat dan terakhir diubah, dan kapan orangnya
  /// terakhir masuk. Ketiganya diisi database, tidak pernah dikirim
  /// dari sini — lihat [toMap].
  final DateTime? createdDate;
  final DateTime? updatedDate;
  final DateTime? lastLogin;

  /// Dihapus dari layar, tapi barisnya masih ada.
  ///
  /// Yang menghapus karyawan sering salah orang; barisnya disimpan
  /// supaya bisa dikembalikan beserta sejak kapan dia bekerja.
  final bool isDeleted;

  Employee({
    this.id = '',
    required this.email,
    required this.name,
    this.nip,
    required this.role,
    required this.restoId,
    this.active = true,
    this.createdDate,
    this.updatedDate,
    this.lastLogin,
    this.isDeleted = false,
  });

  Map<String, dynamic> toMap() => {
        'email': email,
        'name': name,
        'nip': nip,
        'role': role,
        'resto_id': restoId,
        'active': active,
        'is_delete': isDeleted ? 1 : 0,
        // created_date, updated_date, dan last_login sengaja TIDAK
        // dikirim. Ketiganya milik database: created_date punya
        // default, updated_date diisi trigger, dan last_login dicap
        // saat orangnya masuk. Mengirimnya dari sini berarti jam
        // perangkat pengirim yang menentukan — dan ponsel yang jamnya
        // mundur akan menulis riwayat di masa lalu.
      };

  factory Employee.fromMap(Map<String, dynamic> map) {
    return Employee(
      id: map['id'] as String? ?? '',
      email: map['email'] as String,
      name: map['name'] as String? ?? '',
      nip: map['nip'] as String?,
      role: map['role'] as String,
      restoId: map['resto_id'] as String?,
      active: map['active'] as bool? ?? true,
      createdDate: _waktu(map['created_date']),
      updatedDate: _waktu(map['updated_date']),
      lastLogin: _waktu(map['last_login']),
      // Baris dari sebelum kolomnya ada terbaca null — dan baris lama
      // adalah baris yang masih hidup, bukan yang terhapus.
      isDeleted: (map['is_delete'] as num?)?.toInt() == 1,
    );
  }
}

/// Waktu dari Postgres, yang datang sebagai teks ISO.
DateTime? _waktu(Object? nilai) {
  if (nilai == null) return null;
  if (nilai is DateTime) return nilai;
  return DateTime.tryParse(nilai.toString())?.toLocal();
}
