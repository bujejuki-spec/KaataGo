-- KaataGo — nama pendek resto untuk dipakai di QR meja.
--
-- Jalankan kapan saja. Aman diulang.
--
-- ── Kenapa ───────────────────────────────────────────────────────────
--
-- QR meja sekarang berisi uuid resto:
--
--   https://.../?resto=435f95cd-8943-4a9f-b8b7-1d0591bd6eec&meja=3
--
-- Itu bukan rahasia — siapa pun yang memindai QR memang harus bisa
-- melihat menu resto itu, dan yang menjaga sisanya RLS. Tapi ia
-- identitas internal basis data, tercetak di stiker yang ditempel di
-- meja umum, dan tidak ada alasan ia harus ada di sana.
--
-- Dengan slug, isinya jadi:
--
--   https://.../?resto=kopi-maman&meja=3
--
-- ── Jalur bacanya sudah ada ─────────────────────────────────────────
--
-- `PetaRestoLama.terjemahkan` sudah menerjemahkan slug ke uuid lewat
-- tabel `resto_id_lama` — dibuat saat migrasi uuid, supaya stiker
-- lama berisi slug tetap jalan. Jadi yang kurang bukan pembacanya,
-- melainkan slug untuk resto yang LAHIR SESUDAH migrasi itu.
--
-- Skrip ini mengisinya, dan memakai tabel yang sama — bukan tabel
-- kedua yang artinya sama. Dua tempat yang memetakan hal yang sama
-- akan berbeda isinya suatu saat.
--
-- ── Slug lama tidak pernah diubah ───────────────────────────────────
--
-- `on conflict do nothing`: resto yang sudah punya slug tetap memakai
-- slug itu. Mengubahnya berarti stiker yang sudah tertempel menunjuk
-- resto yang tidak ada.

begin;

-- Nama jadi slug: huruf kecil, selain huruf dan angka jadi tanda
-- hubung, tanda hubung beruntun dirapatkan, dan ujungnya dibersihkan.
create or replace function _slug_dari_nama(p_nama text)
returns text
language sql
immutable
as $$
  select nullif(
    trim(both '-' from
      regexp_replace(
        regexp_replace(lower(coalesce(p_nama, '')), '[^a-z0-9]+', '-', 'g'),
        '-{2,}', '-', 'g')),
    '');
$$;

-- Resto yang belum punya slug, diberi satu.
--
-- Nama yang bentrok diberi akhiran angka. Dua "Kopi Maman" di dua kota
-- bukan hal aneh, dan slug yang bentrok berarti QR satu cabang membuka
-- menu cabang lain — kesalahan yang paling sulit dipercaya saat
-- dilaporkan.
--
-- Diurutkan berdasarkan id saja: restaurants tidak punya created_at,
-- jadi "yang terdaftar lebih dulu dapat slug tanpa angka" tidak bisa
-- diketahui dari tabel ini. Yang penting urutannya tetap sama kalau
-- berkas ini dijalankan dua kali, dan id memenuhi itu.
insert into resto_id_lama (slug, uuid_baru)
select s.slug, s.id
  from (
    select r.id,
           case
             when row_number() over (partition by dasar.slug
                                     order by r.id) = 1
               then dasar.slug
             else dasar.slug || '-' ||
                  row_number() over (partition by dasar.slug
                                     order by r.id)::text
           end as slug
      from restaurants r
      cross join lateral (
        select coalesce(_slug_dari_nama(r.name), 'resto-' || left(r.id::text, 8))
               as slug
      ) dasar
     where not exists (select 1 from resto_id_lama m where m.uuid_baru = r.id)
  ) s
 where not exists (select 1 from resto_id_lama m where m.slug = s.slug)
on conflict (slug) do nothing;

commit;

-- ─────────────────────────────────────────────────────────────────────
-- Laporan
-- ─────────────────────────────────────────────────────────────────────
select r.name,
       coalesce(m.slug, '(BELUM ADA — QR-nya akan memakai uuid)') as slug
  from restaurants r
  left join resto_id_lama m on m.uuid_baru = r.id
 where r.is_deleted = false
 order by r.name;
