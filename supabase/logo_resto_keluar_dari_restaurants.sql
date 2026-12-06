-- KaataGo — logo merchant keluar dari tabel `restaurants`.
--
-- Jalankan kapan saja. Aman diulang.
--
-- ── Kenapa ───────────────────────────────────────────────────────────
--
-- Aturan yang sama dengan foto menu dan QRIS statis: `.stream()`
-- Supabase selalu mengirim BARIS UTUH dan tidak bisa memilih kolom.
--
-- Logonya rata-rata 12 kB, terbesar 117 kB. Tidak sebesar QRIS statis,
-- tapi barisnya dibaca jauh lebih sering dan di tempat yang tidak ada
-- hubungannya dengan logo: pemeriksaan paket, nama resto di struk,
-- status aktif, pemilih resto di layar karyawan.
--
-- Yang paling mahal daftar resto pelanggan. Ia mengambil SEMUA resto
-- sekaligus — 17 merchant x 12 kB = sekitar 200 kB, tiap kali daftarnya
-- dibuka, oleh orang yang baru mau memilih mau makan di mana.
--
-- ── Kolom lamanya belum dikosongkan di sini ─────────────────────────
--
-- Sama seperti QRIS: memindahkan saja belum menghemat apa pun, karena
-- Postgres tetap mengirim kolom lamanya. Pengosongannya di
-- logo_resto_kosongkan_kolom_lama.sql, dan baru boleh dijalankan
-- setelah aplikasi yang membaca tabel baru terpasang di web DAN di APK.

begin;

create table if not exists resto_logo (
  resto_id uuid primary key references restaurants (id) on delete cascade,
  base64 text not null,
  updated_at timestamptz not null default now()
);

alter table resto_logo enable row level security;

-- Membaca: siapa pun, termasuk yang belum punya akun.
--
-- Daftar resto adalah hal pertama yang dilihat pelanggan baru, sebelum
-- ia login — dan logo memang dipajang untuk dikenali.
drop policy if exists "resto_logo: baca umum" on resto_logo;
create policy "resto_logo: baca umum" on resto_logo
  for select using (true);

-- Menulis: pemilik atau admin resto yang bersangkutan.
--
-- resto_id diperiksa, bukan sekadar "karyawan mana pun": logo yang
-- tertukar membuat pelanggan mengira ia memesan di tempat lain.
drop policy if exists "resto_logo: pemilik menulis" on resto_logo;
create policy "resto_logo: pemilik menulis" on resto_logo
  for all using (
    is_super_admin()
    or is_resto_employee(resto_id, array['owner', 'admin'])
  ) with check (
    is_super_admin()
    or is_resto_employee(resto_id, array['owner', 'admin'])
  );

grant select on resto_logo to anon, authenticated;
grant insert, update, delete on resto_logo to authenticated;

-- Yang sudah ada disalin. Kolom lamanya tetap terisi sampai APK lama
-- habis; yang menulis belakangan menulis ke keduanya.
insert into resto_logo (resto_id, base64)
select r.id, r.logo_base64
  from restaurants r
 where r.logo_base64 is not null
   and r.logo_base64 <> ''
on conflict (resto_id) do update
   set base64 = excluded.base64,
       updated_at = now();

commit;

-- ─────────────────────────────────────────────────────────────────────
-- Laporan
-- ─────────────────────────────────────────────────────────────────────
select 'logo dipindah' as bagian,
       count(*)::text as jumlah,
       pg_size_pretty(coalesce(sum(length(base64)),0)::bigint) as ukuran
  from resto_logo
union all
select 'masih di restaurants (sengaja, untuk APK lama)',
       count(*)::text,
       pg_size_pretty(coalesce(sum(length(logo_base64)),0)::bigint)
  from restaurants
 where logo_base64 is not null and logo_base64 <> ''
union all
-- Dua angka, supaya selisihnya terlihat. Yang pertama biaya sekali
-- buka daftar resto HARI INI — logonya masih ikut di barisnya. Yang
-- kedua biayanya sesudah kolom lamanya dikosongkan, yaitu barisnya
-- tanpa logo.
select 'sekali buka daftar resto, hari ini',
       count(*)::text || ' resto',
       pg_size_pretty(coalesce(sum(pg_column_size(r.*)),0)::bigint)
  from restaurants r
 where r.is_deleted = false and r.active = true
union all
select 'sekali buka daftar resto, sesudah dikosongkan nanti',
       count(*)::text || ' resto',
       pg_size_pretty(coalesce(sum(pg_column_size(r.*)
                                   - coalesce(length(r.logo_base64), 0)),
                               0)::bigint)
  from restaurants r
 where r.is_deleted = false and r.active = true;
