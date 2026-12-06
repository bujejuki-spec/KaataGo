-- Hanya membaca.
--
-- items ternyata wajar (323 byte). Sisa ~13,7 kB per baris ada di
-- kolom lain, dan cuma pada satu merchant. Berkas ini mengukur SETIAP
-- kolom orders, tanpa perlu menyebut namanya satu per satu — kolomnya
-- dibaca dari katalog, jadi kolom yang ditambahkan nanti ikut terukur.
select bagian, kolom, rata_rata, terbesar, catatan
from (
  select 'ukuran kolom orders' as bagian,
         a.attname as kolom,
         pg_size_pretty(avg(sz)::bigint) as rata_rata,
         pg_size_pretty(max(sz)::bigint) as terbesar,
         count(*) filter (where sz > 1000)::text || ' baris >1kB'
           as catatan,
         avg(sz) as sortir
    from pg_attribute a
    cross join lateral (
      select pg_column_size(
               (to_jsonb(o.*) -> a.attname)) as sz
        from orders o
    ) s
   where a.attrelid = 'orders'::regclass
     and a.attnum > 0
     and not a.attisdropped
   group by a.attname
) t
 order by sortir desc
 limit 15;
