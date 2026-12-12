-- Kategori kembar: dijaga di database, bukan di aplikasi.
--
-- Sebelum ini, dua kategori bernama sama (atau beda huruf besar-kecil, atau
-- beda spasi di ujung) bisa hidup berdampingan di satu restoran. Aplikasi
-- tidak pernah menolaknya, dan karena products.category menyimpan NAMA,
-- produk jadi menunjuk ke salah satu dari dua baris yang tak bisa dibedakan.
--
-- Berkas ini: (1) menyatukan yang sudah kembar, (2) memasang indeks unik
-- supaya kembar berikutnya ditolak server, (3) menerjemahkan penolakan itu
-- jadi pesan yang bisa dibaca orang.

begin;

-- 1. Satukan yang sudah kembar.
--    Kunci perbandingan: huruf kecil, tanpa spasi di ujung.
--    Yang disimpan: baris dengan id terkecil (stabil, bukan acak).
--    Produk yang menunjuk nama yang dibuang dialihkan ke nama yang disimpan.
create temporary table _kembar as
select
  c.resto_id,
  c.id,
  c.name,
  first_value(c.id)   over w as id_simpan,
  first_value(c.name) over w as nama_simpan
from categories c
window w as (
  partition by c.resto_id, lower(btrim(c.name))
  order by c.id
);

-- Produk yang menunjuk nama yang akan dibuang: alihkan dulu.
update products p
set category = k.nama_simpan
from _kembar k
where p.resto_id = k.resto_id
  and p.category = k.name
  and k.id <> k.id_simpan
  and k.name <> k.nama_simpan;

-- Baru buang baris kembarnya.
delete from categories c
using _kembar k
where c.id = k.id and k.id <> k.id_simpan;

-- 2. Penjaga: satu nama, satu kali, per restoran.
--    Indeks atas ekspresi, supaya "Minuman", "minuman" dan "Minuman "
--    dihitung sebagai nama yang sama.
create unique index if not exists idx_categories_nama_unik
  on categories (resto_id, lower(btrim(name)));

-- 3. Pesan yang bisa dibaca orang.
--    Tanpa ini, aplikasi menerima SQLSTATE 23505 dengan nama indeks di
--    dalamnya — benar, tapi tidak untuk dibaca kasir.
create or replace function _kategori_tidak_kembar() returns trigger
language plpgsql security definer set search_path to public
as $fn$
begin
  if exists (
    select 1 from categories
    where resto_id = new.resto_id
      and lower(btrim(name)) = lower(btrim(new.name))
      and id <> new.id
  ) then
    raise exception 'Kategori "%" sudah ada', btrim(new.name)
      using errcode = '23514';
  end if;
  return new;
end;
$fn$;

drop trigger if exists trg_kategori_tidak_kembar on categories;
create trigger trg_kategori_tidak_kembar
  before insert or update of name, resto_id on categories
  for each row
  execute function _kategori_tidak_kembar();

commit;

-- Bukti.
select
  (select count(*) from categories) as kategori,
  (select count(*) from (
     select 1 from categories group by resto_id, lower(btrim(name)) having count(*) > 1
   ) t) as masih_kembar,
  (select count(*) from pg_indexes
    where tablename = 'categories' and indexname = 'idx_categories_nama_unik') as indeks_terpasang,
  (select count(*) from pg_trigger
    where tgname = 'trg_kategori_tidak_kembar' and not tgisinternal) as pemicu_terpasang;
