-- Kategori yang masih dipakai produk tidak bisa dihapus.
--
-- ── Kenapa penjaganya di server, bukan di aplikasi ──────────────────
--
-- Dialognya dulu berbunyi "Produk yang sudah pakai kategori ini tidak
-- ikut terhapus" — jujur tentang akibatnya, dan tetap melanjutkan.
-- Yang tertinggal adalah produk yang kategorinya menunjuk sesuatu yang
-- sudah tidak ada: tidak muncul di kelompok mana pun, tidak muncul di
-- saringan mana pun, dan tidak ada galat apa pun yang memberi tahu.
--
-- Pemeriksaan di aplikasi saja tidak cukup. Aplikasi lama yang belum
-- diperbarui tetap mengirim DELETE, dan daftar produk di HP bisa basi
-- atau cuma sebagian. Yang tahu pasti cuma server.
--
-- ── products.category menyimpan NAMA, bukan id ──────────────────────
--
-- Jadi pencocokannya memakai nama, bukan kunci asing. Ini juga berarti
-- mengganti NAMA kategori memutus hubungan yang sama diam-diamnya --
-- dan itu perkara terpisah yang belum ditangani di sini.

create or replace function produk_pakai_kategori(
  p_resto_id uuid, p_nama text
) returns bigint
language sql stable security definer set search_path to public
as $fn$
  select count(*) from products
   where resto_id = p_resto_id
     and category = p_nama;
$fn$;

create or replace function _kategori_ditahan_produk()
returns trigger
language plpgsql security definer set search_path to public
as $fn$
declare
  v_pakai bigint;
begin
  select count(*) into v_pakai
    from products
   where resto_id = old.resto_id
     and category = old.name;

  if v_pakai > 0 then
    raise exception 'Kategori "%" masih dipakai % produk', old.name, v_pakai
      using errcode = '23514';
  end if;

  return old;
end;
$fn$;

drop trigger if exists trg_kategori_ditahan_produk on categories;
create trigger trg_kategori_ditahan_produk
  before delete on categories for each row
  execute function _kategori_ditahan_produk();

-- ── Bukti ───────────────────────────────────────────────────────────
--
-- Dijalankan tiap kali berkas ini dijalankan. Berkas yang melapor
-- "berhasil" tanpa memperlihatkan apa pun sudah menipu sekali di
-- proyek ini.
select
  (select count(*) from categories) as kategori,
  (select count(*) from categories c
    where exists (select 1 from products p
                   where p.resto_id = c.resto_id and p.category = c.name))
    as kategori_tertahan,
  (select count(*) from pg_trigger
    where tgname = 'trg_kategori_ditahan_produk' and not tgisinternal)
    as pemicu_terpasang;
