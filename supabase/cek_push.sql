-- Hanya membaca. Tidak mengubah apa pun.
--
-- Rahasianya tidak dicetak — hanya panjangnya, supaya ketahuan terisi
-- atau tidak tanpa menampilkannya di layar.
select 'push_config: url' as bagian,
       coalesce(function_url, '(kosong)') as nilai
  from push_config where id = 1
union all
select 'push_config: panjang secret',
       coalesce(length(secret)::text, '(kosong)')
  from push_config where id = 1
union all
select 'outbox: belum terkirim',
       count(*)::text
  from push_outbox where sent_at is null
union all
select 'outbox: belum terkirim, 7 hari terakhir',
       count(*)::text
  from push_outbox
 where sent_at is null and created_at > now() - interval '7 days'
union all
select 'outbox: terkirim 7 hari terakhir',
       count(*)::text
  from push_outbox
 where sent_at is not null and created_at > now() - interval '7 days'
union all
select 'outbox: baris terbaru',
       coalesce(max(created_at)::text, '(tidak ada)')
  from push_outbox
union all
select 'outbox: terkirim terakhir',
       coalesce(max(sent_at)::text, '(tidak pernah)')
  from push_outbox
union all
select 'perangkat terdaftar', count(*)::text from device_tokens
union all
select 'perangkat daftar ulang sesudah 1 Des',
       count(*)::text
  from device_tokens where updated_at > '2026-12-01'
union all
select 'pg_net terpasang',
       case when exists (
         select 1 from pg_extension where extname = 'pg_net')
       then 'ya' else 'TIDAK' end;
