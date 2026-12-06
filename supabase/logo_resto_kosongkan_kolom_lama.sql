-- KaataGo — mengosongkan kolom logo lama di `restaurants`.
--
-- ⚠ JANGAN dijalankan sebelum aplikasi yang membaca tabel baru sudah
--   terpasang di semua tempat: konsol web DAN APK.
--
-- Alasan dan urutannya sama persis dengan
-- qris_statis_kosongkan_kolom_lama.sql: memindahkan belum menghemat
-- apa pun selama kolom lamanya terisi, tapi mengosongkannya terlalu
-- cepat membuat logo hilang dari struk dan daftar resto di aplikasi
-- yang belum diperbarui.
--
--   1. logo_resto_keluar_dari_restaurants.sql  (salin)
--   2. rilis aplikasi yang membaca tabel baru  (web + APK)
--   3. berkas ini                              (kosongkan)
--
-- Kolomnya ditinggal ada, cuma dikosongkan: kolom yang hilang membuat
-- penyimpanan dari APK lama gagal, dan merchant melihat "gagal
-- menyimpan" tanpa tahu kenapa.

begin;

do $$
declare
  v_baru int;
  v_lama int;
begin
  select count(*) into v_baru from resto_logo;
  select count(*) into v_lama from restaurants
   where logo_base64 is not null and logo_base64 <> '';

  if v_lama > 0 and v_baru < v_lama then
    raise exception
      'Tabel baru berisi % baris, kolom lama % baris. '
      'Jalankan logo_resto_keluar_dari_restaurants.sql dulu.',
      v_baru, v_lama;
  end if;
end $$;

update restaurants
   set logo_base64 = null
 where logo_base64 is not null;

commit;

select 'di tabel barunya' as bagian,
       count(*)::text as jumlah,
       pg_size_pretty(coalesce(sum(length(base64)),0)::bigint) as ukuran
  from resto_logo
union all
select 'masih di restaurants (harus 0)',
       count(*)::text,
       pg_size_pretty(coalesce(sum(length(logo_base64)),0)::bigint)
  from restaurants
 where logo_base64 is not null and logo_base64 <> ''
union all
select 'rata-rata baris restaurants sekarang',
       count(*)::text,
       pg_size_pretty(coalesce(avg(pg_column_size(r.*)),0)::bigint)
  from restaurants r;
