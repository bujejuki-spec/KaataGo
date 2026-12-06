-- KaataGo — gambar QRIS statis keluar dari tabel `settings`.
--
-- Jalankan kapan saja. Aman diulang.
--
-- ── Kenapa ───────────────────────────────────────────────────────────
--
-- Alasannya sama persis dengan yang sudah ditulis di gambar_base64.sql
-- untuk foto menu, dan berlaku lebih keras di sini:
--
--   `.stream()` selalu mengirim BARIS UTUH dan tidak bisa memilih
--   kolom. Selama gambarnya di sana, satu perubahan kecil berarti
--   mengirim ulang gambarnya ke setiap orang yang mendengarkan.
--
-- `settings` dialirkan dua kali — metode bayar di checkout, dan layar
-- QRIS pelanggan. Keduanya dibuka PELANGGAN, bukan staf. Dan gambar
-- QRIS statis rata-rata 82 kB, terbesar 245 kB: kolom gambar terbesar
-- di seluruh basis data ini, duduk di tabel yang dialirkan ke orang
-- terbanyak.
--
-- Jadi tiap pelanggan yang membuka checkout menerima gambar itu, dan
-- menerimanya lagi tiap kali koneksinya tersambung ulang, dan lagi
-- tiap kali ada perubahan apa pun pada baris setelan restonya.
--
-- ── Yang berubah bagi yang membacanya ───────────────────────────────
--
-- Gambarnya diambil sekali saat layar QRIS dibuka — yaitu saat orang
-- memang mau melihatnya — bukan ikut dalam tiap aliran setelan.
--
-- Kolom lamanya TIDAK dibuang. APK yang sudah beredar masih
-- membacanya, dan baris yang kosong di sana berarti pelanggan melihat
-- kotak putih di layar pembayaran. Ia dikosongkan nanti, setelah
-- tidak ada lagi yang memakainya.

begin;

-- ─────────────────────────────────────────────────────────────────────
-- 1. Tabelnya sendiri
-- ─────────────────────────────────────────────────────────────────────
--
-- Satu resto satu QRIS statis, jadi resto_id sekaligus kuncinya.
create table if not exists qris_statis_foto (
  resto_id uuid primary key references restaurants (id) on delete cascade,
  base64 text not null,
  updated_at timestamptz not null default now()
);

alter table qris_statis_foto enable row level security;

-- Membaca: siapa pun, termasuk pelanggan yang belum punya akun.
-- Pelanggan yang memindai QR meja memang tidak login, dan tanpa ini
-- ia tidak bisa melihat ke mana harus membayar.
drop policy if exists "qris_statis_foto: baca umum" on qris_statis_foto;
create policy "qris_statis_foto: baca umum" on qris_statis_foto
  for select using (true);

-- Menulis: pemilik atau admin resto yang bersangkutan.
--
-- resto_id diperiksa, bukan sekadar "karyawan mana pun": tanpa itu
-- karyawan resto lain bisa menimpa QRIS resto ini, dan uang pelanggan
-- masuk ke rekening orang lain. Ini kolom yang paling mahal kalau
-- tertukar.
drop policy if exists "qris_statis_foto: pemilik menulis" on qris_statis_foto;
create policy "qris_statis_foto: pemilik menulis" on qris_statis_foto
  for all using (
    is_super_admin()
    or is_resto_employee(resto_id, array['owner', 'admin'])
  ) with check (
    is_super_admin()
    or is_resto_employee(resto_id, array['owner', 'admin'])
  );

grant select on qris_statis_foto to anon, authenticated;
grant insert, update, delete on qris_statis_foto to authenticated;

-- ─────────────────────────────────────────────────────────────────────
-- 2. Yang sudah ada dipindah
-- ─────────────────────────────────────────────────────────────────────
--
-- Disalin, bukan dipindah: kolom lamanya tetap terisi sampai APK lama
-- habis. Dua tempat berisi hal yang sama untuk sementara, dan yang
-- menulis belakangan menulis ke keduanya.
insert into qris_statis_foto (resto_id, base64)
select s.resto_id, s.qris_static_base64
  from settings s
 where s.qris_static_base64 is not null
   and s.qris_static_base64 <> ''
on conflict (resto_id) do update
   set base64 = excluded.base64,
       updated_at = now();

commit;

-- ─────────────────────────────────────────────────────────────────────
-- Laporan
-- ─────────────────────────────────────────────────────────────────────
select 'dipindah' as bagian,
       count(*)::text as jumlah,
       pg_size_pretty(coalesce(sum(length(base64)),0)::bigint) as ukuran
  from qris_statis_foto
union all
select 'masih di settings (sengaja, untuk APK lama)',
       count(*)::text,
       pg_size_pretty(coalesce(sum(length(qris_static_base64)),0)::bigint)
  from settings
 where qris_static_base64 is not null and qris_static_base64 <> '';
