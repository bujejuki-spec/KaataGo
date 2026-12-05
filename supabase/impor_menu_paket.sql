-- KaataGo — mendaftarkan menu "Impor Menu" ke daftar menu berpaket.
--
-- ── Kenapa ini perlu dijalankan terpisah ─────────────────────────────
--
-- `_menu_semua()` adalah daftar SELURUH menu berpaket yang dikenal
-- server. Menu aplikasi yang tidak ada di situ TIDAK PERNAH dikunci:
-- `terapkan_paket()` menulis baris penguncinya dengan menyilangkan
-- daftar itu dengan daftar peran, lalu membuang yang ada di
-- `_menu_paket_basic()`. Yang tidak disebut `_menu_semua()` tidak
-- pernah ikut disilangkan, jadi ia lolos untuk semua paket — termasuk
-- Basic.
--
-- ── Penguncinya baru lahir saat paketnya disetel ULANG ──────────────
--
-- `terapkan_paket()` berjalan saat paket merchant diubah, bukan terus-
-- menerus. Jadi sesudah skrip ini, merchant Basic yang paketnya sudah
-- lama terpasang BELUM terkunci dari Impor Menu — barisnya baru terbit
-- begitu paketnya disetel sekali lagi di Billing Merchant.
--
-- Impor Menu sengaja TIDAK masuk `_menu_paket_basic()`. Impor borongan
-- adalah kemampuan Premium; Basic tetap bisa menambah menu satu per
-- satu lewat Kelola Produk, dan itu memang kemampuan yang tidak
-- diambil.
--
-- Aman diulang: `create or replace`.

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
    'Kelola Produk', 'Impor Menu', 'Kelola Karyawan', 'Diskon',
    'Kirim Pengumuman',
    'Kategori', 'Level', 'Info Merchant', 'QR Meja',
    'Pengaturan Pembayaran', 'Rekening Perusahaan',
    'Absensi', 'Absensi Karyawan', 'Payroll', 'Printer'
  ];
$$;

revoke all on function _menu_semua() from public, anon;

commit;

-- Laporan
--
-- Yang diperiksa keberadaannya di dua daftar, bukan hasil pemanggilan
-- `menu_terkunci_paket()` — fungsi itu TIDAK ADA. Versi pertama berkas
-- ini memanggilnya, dan skripnya gagal di baris terakhir dengan
-- "function menu_terkunci_paket(unknown) does not exist". Fungsinya
-- sudah terpasang dengan baik; yang gagal cuma laporannya.
--
-- Penguncian paket tidak bekerja lewat fungsi yang menjawab "terkunci
-- atau tidak". `terapkan_paket()` MENULIS baris `menu_access` berlevel
-- 'none' untuk tiap menu di `_menu_semua()` yang tidak ada di
-- `_menu_paket_basic()`. Jadi yang menentukan keduanya daftar itu.
select 'ada di _menu_semua()' as pemeriksaan,
       ('Impor Menu' = any (_menu_semua()))::text as hasil,
       'kalau false, menunya TIDAK PERNAH dikunci paket mana pun'
         as artinya
union all
select 'ada di _menu_paket_basic()',
       ('Impor Menu' = any (_menu_paket_basic()))::text,
       'sengaja false: impor borongan adalah kemampuan Premium'
union all
select 'merchant Basic yang sudah terkunci',
       count(*)::text,
       'terisi sesudah paketnya disetel ulang — terapkan_paket() yang '
         'menuliskannya, dan ia berjalan saat paket merchant diubah'
  from menu_access
 where menu_key = 'Impor Menu' and sumber = 'paket' and level = 'none';
