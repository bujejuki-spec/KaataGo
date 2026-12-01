-- KaataGo — peta slug lama boleh dibaca publik, untuk stiker QR lama.
--
-- Jalankan SETELAH resto_uuid_employee_resto.sql. Aman diulang.
--
-- ── Kenapa ──────────────────────────────────────────────────────────
--
-- Stiker QR meja yang sudah tercetak menyimpan id resto LAMA di dalam
-- tautannya. Sesudah id resto jadi uuid, stiker itu menunjuk merchant
-- yang tidak ada lagi — dan gagalnya diam: halamannya tetap terbuka,
-- menunya saja yang kosong.
--
-- Yang memindai stiker itu pelanggan yang belum login, bahkan sering
-- belum memasang aplikasinya. Jadi petanya harus terbaca tanpa sesi.
--
-- Tidak ada yang dibocorkan: slug lamanya memang sudah tercetak di
-- stiker yang tertempel di meja, dan uuid-nya ada di tautan QR yang
-- baru. Keduanya publik sejak awal.

begin;

alter table resto_id_lama enable row level security;

drop policy if exists "resto_id_lama: baca publik" on resto_id_lama;
create policy "resto_id_lama: baca publik" on resto_id_lama
  for select using (true);

-- Menulisnya tetap tertutup: tidak ada kebijakan insert/update/delete,
-- jadi hanya service role yang bisa mengubahnya. Peta yang bisa ditulis
-- siapa saja berarti siapa saja bisa mengalihkan stiker QR merchant
-- lain ke merchantnya sendiri.

commit;
