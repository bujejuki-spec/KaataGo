-- Hanya membaca. Tidak mengubah apa pun.
--
-- Egress = ukuran baris x berapa kali baris itu dikirim. Berkas ini
-- mengukur sisi kirinya; sisi kanan dibaca dari kode.
--
-- Satu hasil saja: `supabase db query` hanya mencetak result set
-- terakhir, jadi beberapa select terpisah membuat bagian awalnya
-- hilang tanpa pemberitahuan.
with besar as (
  select s.relname,
         pg_total_relation_size(c.oid) as total,
         s.n_live_tup,
         pg_relation_size(c.oid) as data,
         s.seq_tup_read
    from pg_stat_user_tables s
    -- Lewat relid, bukan nama: nama yang sama bisa ada di skema lain.
    join pg_class c on c.oid = s.relid
   where s.schemaname = 'public'
),
pesanan as (
  select r.name as merchant,
         count(*) as jml,
         sum(pg_column_size(o.*)) as bytes
    from orders o
    join restaurants r on r.id = o.resto_id
   group by r.name
)
select * from (
  select 'A. tabel terbesar' as bagian,
         relname as nama,
         pg_size_pretty(total) as nilai,
         n_live_tup::text as baris,
         case when n_live_tup > 0
              then pg_size_pretty((data / n_live_tup)::bigint)
              else '-' end as per_baris,
         1 as urut, total as sortir
    from besar
   order by besar.total desc
   limit 10
) a
union all
select * from (
  select 'B. pesanan per merchant',
         merchant,
         pg_size_pretty(bytes::bigint),
         jml::text,
         pg_size_pretty((bytes / greatest(jml,1))::bigint),
         2, bytes
    from pesanan
   order by pesanan.bytes desc
   limit 8
) b
union all
select * from (
  select 'C. dibaca penuh berulang',
         relname,
         pg_size_pretty(data),
         seq_tup_read::text,
         '-',
         3, seq_tup_read
    from besar
   where besar.seq_tup_read > 0
   order by besar.seq_tup_read desc
   limit 8
) c
union all
select 'D. sekali buka layar Finance',
       'merchant tersibuk',
       pg_size_pretty(max(bytes)::bigint),
       'x4 layar, tiap kali dibuka',
       '-', 4, 0
  from pesanan
order by urut, sortir desc;
