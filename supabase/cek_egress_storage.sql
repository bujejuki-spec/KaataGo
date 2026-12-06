-- Hanya membaca.
--
-- Basis datanya cuma ~9 MB, jadi egress tidak mungkin datang dari
-- besarnya tabel. Dua tersangka yang tersisa: berkas di Storage, dan
-- pengulangan. Yang ini mengukur Storage.
select 'A. ukuran bucket' as bagian,
       coalesce(bucket_id, '(tanpa bucket)') as nama,
       count(*)::text as berkas,
       pg_size_pretty(
         sum((metadata->>'size')::bigint)) as total,
       pg_size_pretty(
         avg((metadata->>'size')::bigint)::bigint) as rata_rata
  from storage.objects
 group by bucket_id
union all
select 'B. berkas terbesar',
       left(name, 40),
       '1',
       pg_size_pretty((metadata->>'size')::bigint),
       bucket_id
  from storage.objects
 order by 1, 4 desc
 limit 20;
