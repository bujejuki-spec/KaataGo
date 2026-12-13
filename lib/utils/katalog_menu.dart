/// Menu apa saja yang bisa diatur KaataGo Admin, per peran.
///
/// Kuncinya adalah judul menunya sendiri, apa adanya. Bukan kode
/// tersendiri — kode berarti dua nama untuk satu hal, dan yang kedua
/// selalu tertinggal saat yang pertama diganti. Judul yang diganti di
/// aplikasi memang mengembalikan menunya ke akses penuh, dan itu arah
/// yang benar untuk gagal: yang terkunci karena salah nama tidak punya
/// cara menebak apa yang terjadi.
///
/// Super Admin tidak ada di sini. Ia yang mengatur; peran yang bisa
/// mengunci dirinya sendiri dari layar pengaturannya adalah pintu yang
/// kuncinya tertinggal di dalam.
///
/// Tampilan dan Keluar juga tidak ada. Keduanya bukan pekerjaan, dan
/// menutup jalan keluar dari akun bukan pembatasan melainkan jebakan.
const katalogMenu = <String, List<String>>{
  'kasir': [
    'Absensi',
    'Status Pesanan',
    'Shift Kasir',
    'Kasir / Input Pesanan',
    'Layar Pelanggan',
    'Pending Payment',
    'Riwayat Pesanan',
    'Saldo & Pengeluaran',
    'Pemasukan',
    'Total Saldo',
    'Pengeluaran',
    'Setor Saldo Cash',
    'Diskon',
    'Printer',
  ],
  'admin': [
    'Pengaturan',
    'Absensi',
    'Absensi Karyawan',
    'Shift Kasir',
    'Kasir / Input Pesanan',
    'Layar Pelanggan',
    'Pending Payment',
    'Riwayat Pesanan',
    'Laporan Penjualan',
    'Saldo & Pengeluaran',
    'Pemasukan',
    'Total Saldo',
    'Pengeluaran',
    'Setor Saldo Cash',
    'Tutup Buku',
    'Kelola Produk',
    'Kelola Karyawan',
    'Diskon',
    'Kirim Pengumuman',
    'Kategori',
    'Level',
    'Info Merchant',
    'QR Meja',
    'Pengaturan Pembayaran',
    'Printer',
  ],
  'finance': [
    'Absensi',
    'Absensi Karyawan',
    'Payroll',
    'Shift Kasir',
    'Pemasukan',
    'Total Saldo',
    'Pengeluaran',
    'Saldo & Pengeluaran',
    'Setor Saldo Cash',
    'Terima Cash Pickup',
    'Saldo Perusahaan',
    'Pembayaran dari KaataGo',
    'Periksa Pembukuan',
    'Tutup Buku',
    'Rekonsiliasi Bank',
    'Mapping GL Account',
    'Jurnal GL',
    'Laporan Transaksi',
    'Pencairan Gateway',
    'Tagihan Langganan',
    'Pengaturan Pembayaran',
    'Rekening Perusahaan',
  ],
  'owner': [
    'Pengaturan',
    'Total Saldo',
    'Transfer Saldo Cash',
    'Pengeluaran',
    'Absensi',
    'Absensi Karyawan',
    'Payroll',
    'Shift Kasir',
    'Kasir / Input Pesanan',
    'Layar Pelanggan',
    'Status Pesanan',
    'Pending Payment',
    'Riwayat Pesanan',
    'Laporan Penjualan',
    'Pemasukan',
    'Saldo & Pengeluaran',
    'Setor Saldo Cash',
    'Terima Cash Pickup',
    'Saldo Perusahaan',
    'Pembayaran dari KaataGo',
    'Periksa Pembukuan',
    'Tutup Buku',
    'Rekonsiliasi Bank',
    'Mapping GL Account',
    'Pencairan Gateway',
    'Jurnal GL',
    'Laporan Transaksi',
    'Kelola Produk',
    'Impor Menu',
    'Kelola Karyawan',
    'Diskon',
    'Kirim Pengumuman',
    'Tagihan Langganan',
    'Kategori',
    'Level',
    'Info Merchant',
    'QR Meja',
    'Pengaturan Pembayaran',
    'Rekening Perusahaan',
    'Printer',
  ],
  'chef': [
    'Absensi',
    'Status Pesanan',
  ],
  // Gaji sengaja tidak ada di sini, dan itu bukan kelupaan. Yang
  // mencatat kehadiran tidak boleh jadi orang yang sama dengan yang
  // menentukan bayarannya — lihat catatan panjangnya di
  // lib/screens/hr_home_screen.dart.
  'hr': [
    'Pengaturan',
    'Absensi',
    'Absensi Karyawan',
    'Kelola Karyawan',
  ],
};

/// Nama peran yang dibaca orang.
const labelPeran = <String, String>{
  'owner': 'Owner',
  'admin': 'Admin',
  'finance': 'Finance',
  'kasir': 'Kasir',
  'chef': 'Waiters',
  'hr': 'HR',
};
