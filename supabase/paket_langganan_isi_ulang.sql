-- KaataGo — mengisi ulang paket_langganan di proyek Supabase baru.
--
-- Jalankan kapan saja. Aman diulang.
--
-- ── Kenapa ───────────────────────────────────────────────────────────
--
-- Tabelnya ikut pindah waktu ganti proyek Supabase, ISINYA tidak.
-- Akibatnya `paket_publik()` memulangkan daftar kosong, dan bagian
-- harga di landing page menampilkan pesan cadangan "Daftar paket
-- sedang tidak bisa dimuat" — berbunyi seperti situsnya rusak,
-- padahal yang kosong datanya.
--
-- Keterangannya memakai versi terakhir dari
-- keterangan_paket_tanpa_fitur_tersembunyi.sql, BUKAN teks asli di
-- paket_langganan.sql: yang asli menyebut absensi wajah dan payroll,
-- dua fitur yang sengaja tidak dipajang di landing page.
--
-- harga_bulanan tetap diisi karena kolomnya NOT NULL, tapi angkanya
-- TIDAK dipakai di mana pun yang terbaca merchant. Penagihan KaataGo
-- berjalan per transaksi, dan halamannya memajang "Gratis · ketentuan
-- berlaku". Jangan jadikan angka ini dasar tagihan.

insert into paket_langganan (kode, nama, harga_bulanan, keterangan, urutan, updated_by)
values
  ('basic', 'Basic', 99000,
   'Penjualan dan keuangan harian: kasir, layar pelanggan, riwayat '
   'pesanan, shift kasir, setor dan transfer saldo cash, serta '
   'pengeluaran. Cukup untuk warung yang ingin kasirnya rapi tanpa '
   'pembukuan penuh.', 1, 'skrip isi ulang paket'),
  ('premium', 'Premium', 249000,
   'Seluruh fitur KaataGo, termasuk pembukuan lengkap sampai Jurnal '
   'GL, laporan penjualan bergrafik, tutup buku harian, rekonsiliasi '
   'mutasi bank, kelola karyawan, diskon, dan impor menu borongan '
   'dari Excel.', 2, 'skrip isi ulang paket')
on conflict (kode) do update
   set nama = excluded.nama,
       keterangan = excluded.keterangan,
       urutan = excluded.urutan,
       updated_at = now(),
       updated_by = excluded.updated_by;

select kode, nama, urutan from paket_langganan order by urutan;
