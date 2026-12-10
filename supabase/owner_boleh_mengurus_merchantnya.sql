-- Owner boleh mengurus merchantnya sendiri.
--
-- ── Yang terjadi ────────────────────────────────────────────────────
--
-- Sate Marwadi punya produk di HP pemiliknya dan NOL produk di server.
-- Pelanggan yang memindai QR-nya melihat menu kosong.
--
-- Kebijakan tulis produk berbunyi:
--
--     is_resto_employee(resto_id, ARRAY['admin', 'kasir'])
--
-- `owner` tidak ada di situ. Sate Marwadi hanya punya akun ber-role
-- owner, jadi setiap penyimpanan produk ditolak server.
--
-- ── Kenapa tidak ada yang melihat penolakannya ──────────────────────
--
-- ProductProvider menulis ke SQLite lokal dulu — itu yang membuat
-- kasir bisa bekerja tanpa sinyal — lalu mengirimkannya ke server
-- tanpa menunggu. Kegagalan kiriman itu berakhir di debugPrint.
--
-- Jadi pemiliknya melihat produknya tersimpan, karena memang
-- tersimpan: di HP-nya. Yang tidak pernah terjadi adalah bagian yang
-- dilihat pelanggan. Tidak ada galat, tidak ada tanda, tidak ada
-- percobaan ulang.
--
-- ── Kenapa owner yang keliru, bukan merchantnya ─────────────────────
--
-- Owner adalah pemilik merchant itu. Kalau ada satu orang yang pasti
-- boleh menentukan isi menunya sendiri, dialah orangnya. Daftar peran
-- ini tumbuh dari pembagian tugas HARIAN — admin mengelola, kasir
-- melayani — dan owner tidak pernah ikut ditulis karena dalam
-- kehidupan sehari-hari dia tidak mengetik menu. Sampai dia merchant
-- yang baru mulai dan belum punya siapa-siapa selain dirinya.
--
-- Merchant yang baru dibuat SELALU dalam keadaan itu. Jadi yang paling
-- terkena justru merchant hari pertama — yang paling tidak punya cara
-- untuk tahu apa yang sedang terjadi.
--
-- Berkas ini menambahkan 'owner' ke kebijakan yang mengurus KATALOG
-- dan PROFIL merchant. Tabel keuangan sengaja tidak disentuh di sini;
-- itu keputusan terpisah.

begin;

-- ── Produk ──────────────────────────────────────────────────────────
drop policy if exists "products: employees insert" on products;
create policy "products: employees insert" on products
  for insert with check (
    is_resto_employee(resto_id, array['owner', 'admin', 'kasir'])
  );

drop policy if exists "products: employees update" on products;
create policy "products: employees update" on products
  for update using (
    is_resto_employee(resto_id, array['owner', 'admin', 'kasir'])
  ) with check (
    is_resto_employee(resto_id, array['owner', 'admin', 'kasir'])
  );

drop policy if exists "products: employees delete" on products;
create policy "products: employees delete" on products
  for delete using (
    is_resto_employee(resto_id, array['owner', 'admin', 'kasir'])
  );

-- ── Kelompok level (varian: pedas, ukuran, jenis susu) ──────────────
drop policy if exists "level_groups: admin write" on level_groups;
create policy "level_groups: admin write" on level_groups
  for all using (
    is_super_admin() or is_resto_employee(resto_id, array['owner', 'admin'])
  ) with check (
    is_super_admin() or is_resto_employee(resto_id, array['owner', 'admin'])
  );

-- ── Spanduk promo ───────────────────────────────────────────────────
drop policy if exists "promo_banners: admin manage" on promo_banners;
create policy "promo_banners: admin manage" on promo_banners
  for all using (
    is_super_admin() or is_resto_employee(resto_id, array['owner', 'admin'])
  ) with check (
    is_super_admin() or is_resto_employee(resto_id, array['owner', 'admin'])
  );

-- ── Profil merchant (nama, alamat, jam buka, PPN) ───────────────────
drop policy if exists "restaurants: admin or super_admin update" on restaurants;
create policy "restaurants: admin or super_admin update" on restaurants
  for update using (
    is_super_admin() or is_resto_employee(id, array['owner', 'admin'])
  ) with check (
    is_super_admin() or is_resto_employee(id, array['owner', 'admin'])
  );

-- ── Pengumuman merchant sendiri ─────────────────────────────────────
drop policy if exists "announcements: resto admin general" on app_announcements;
create policy "announcements: resto admin general" on app_announcements
  for insert with check (
    category = 'general'
    and resto_id is not null
    and is_resto_employee(resto_id, array['owner', 'admin'])
  );

drop policy if exists "announcements: resto admin delete own" on app_announcements;
create policy "announcements: resto admin delete own" on app_announcements
  for delete using (
    category = 'general'
    and resto_id is not null
    and is_resto_employee(resto_id, array['owner', 'admin'])
  );

commit;

-- ── Bukti ───────────────────────────────────────────────────────────
--
-- sisa_tanpa_owner harus 0 untuk kelima tabel ini. Kalau tidak, ada
-- kebijakan yang namanya sudah berubah dan drop-nya tidak kena —
-- yang berarti kebijakan LAMA masih berlaku berdampingan.
select
  (select count(*) from pg_policy
    where polpermissive
      and polrelid::regclass::text in
        ('products','level_groups','promo_banners','restaurants',
         'app_announcements')
      and polcmd in ('a','w','d','*')
      and pg_get_expr(coalesce(polwithcheck,polqual),polrelid)
            like '%is_resto_employee%'
      and pg_get_expr(coalesce(polwithcheck,polqual),polrelid)
            not like '%owner%') as sisa_tanpa_owner,
  (select count(*) from pg_policy
    where polrelid = 'products'::regclass
      and polcmd in ('a','w','d')) as kebijakan_produk;
