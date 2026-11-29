-- KaataGo — daftar menu per paket disegarkan.
--
-- Jalankan SETELAH paket_langganan.sql. Aman dijalankan berulang kali.
--
-- Kedua daftar ini masih menyebut Riwayat Kasir dan Pesanan Masuk —
-- dua layar yang sudah dilebur jadi Riwayat Pesanan — dan belum tahu
-- sama sekali tentang Total Saldo, Transfer Saldo Cash, Pengeluaran,
-- dan Pengaturan.
--
-- Akibatnya: paket Basic TIDAK menutup keempat menu baru itu, karena
-- yang ditutupnya adalah selisih terhadap daftar "seluruh menu" yang
-- tidak pernah menyebutnya. Merchant Basic memakainya tanpa ada satu
-- pun galat yang memberitahukannya.
--
-- Basis data tidak bisa melihat katalog menu di dalam APK, jadi yang
-- menjaga keduanya tetap sama adalah `test/paket_langganan_test.dart`.

begin;

create or replace function _menu_semua()
returns text[]
language sql
immutable
as $$
  select array[
    'Shift Kasir', 'Kasir / Input Pesanan', 'Layar Pelanggan',
    'Pending Payment', 'Riwayat Pesanan', 'Status Pesanan',
    'Laporan Penjualan', 'Pemasukan', 'Saldo & Pengeluaran',
    'Total Saldo', 'Transfer Saldo Cash', 'Pengeluaran', 'Pengaturan',
    'Setor Saldo Cash', 'Terima Cash Pickup', 'Saldo Perusahaan',
    'Pembayaran dari KaataGo', 'Periksa Pembukuan', 'Tutup Buku',
    'Rekonsiliasi Bank', 'Mapping GL Account', 'Jurnal GL',
    'Laporan Transaksi', 'Pencairan Gateway', 'Tagihan Langganan',
    'Kelola Produk', 'Kelola Karyawan', 'Diskon', 'Kirim Pengumuman',
    'Kategori', 'Level', 'Info Merchant', 'QR Meja',
    'Pengaturan Pembayaran', 'Rekening Perusahaan',
    'Absensi', 'Absensi Karyawan', 'Payroll'
  ];
$$;

create or replace function _menu_paket_basic()
returns text[]
language sql
immutable
as $$
  select array[
    -- Penjualan
    'Kasir / Input Pesanan',
    'Layar Pelanggan',
    'Pending Payment',
    -- Riwayat Kasir dan Pesanan Masuk sudah dilebur jadi satu layar.
    'Riwayat Pesanan',
    -- Shift kasir
    'Shift Kasir',
    -- Keuangan harian
    'Saldo & Pengeluaran',
    'Setor Saldo Cash',
    -- Penerus ketiganya, sejak saldo merchant berdiri sendiri.
    -- Ditinggalkan di luar, Basic kehilangan kemampuan yang sudah
    -- dipakainya selama ini hanya karena menunya berganti nama.
    'Total Saldo',
    'Transfer Saldo Cash',
    'Pengeluaran',
    -- Setelan dasar: tanpa ini tidak ada cara mengganti tema atau
    -- membaca versi aplikasinya.
    'Pengaturan',
    -- Info merchant dan info pembayaran
    'Info Merchant',
    'Pengaturan Pembayaran',
    -- Absensi dirinya sendiri tetap dibuka: ia bukan fitur pembukuan,
    -- dan mengunci orang dari menyatakan dirinya sudah datang bekerja
    -- adalah pembatasan yang menyakiti orang yang salah.
    'Absensi'
  ];
$$;

commit;
