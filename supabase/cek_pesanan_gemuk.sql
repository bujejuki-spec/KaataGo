-- Hanya membaca.
--
-- Satu merchant punya pesanan rata-rata 14 kB, merchant lain 560 byte.
-- Selisih 25x itu bukan soal menu yang lebih panjang. Berkas ini
-- mencari kolom mana yang menggemukkannya.
select * from (
  -- A. Kolom mana yang besar, dirata-rata per merchant.
  select 'A. ukuran kolom' as bagian,
         r.name as merchant,
         pg_size_pretty(avg(pg_column_size(o.items))::bigint) as items,
         pg_size_pretty(avg(pg_column_size(o.*))::bigint) as satu_baris,
         count(*)::text as pesanan,
         1 as urut
    from orders o
    join restaurants r on r.id = o.resto_id
   group by r.name
) a
union all
select * from (
  -- B. Lima pesanan tergemuk, dan berapa butir isinya.
  --    Butir sedikit tapi byte besar = ada yang disimpan di dalam
  --    items yang seharusnya tidak di sana.
  select 'B. pesanan tergemuk',
         o.id::text,
         pg_size_pretty(pg_column_size(o.items)::bigint),
         pg_size_pretty(pg_column_size(o.*)::bigint),
         jsonb_array_length(o.items)::text || ' butir',
         2
    from orders o
   where jsonb_typeof(o.items) = 'array'
   order by pg_column_size(o.items) desc
   limit 5
) b
union all
select * from (
  -- C. Kunci apa saja yang ada di dalam satu butir items, dan
  --    seberapa besar masing-masing. Di sinilah biasanya ketahuan
  --    ada gambar atau salinan menu ikut tersimpan.
  select 'C. isi satu butir',
         kunci,
         pg_size_pretty(avg(pg_column_size(nilai))::bigint),
         pg_size_pretty(max(pg_column_size(nilai))::bigint),
         count(*)::text || ' butir',
         3
    from orders o,
         lateral jsonb_array_elements(o.items) butir,
         lateral jsonb_each(butir) as kv(kunci, nilai)
   where jsonb_typeof(o.items) = 'array'
   group by kunci
   order by avg(pg_column_size(nilai)) desc
   limit 12
) c
order by urut;
