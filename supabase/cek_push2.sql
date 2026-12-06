-- Hanya membaca.
--
-- Baris yang gagal: kalau error null dan attempts 0, fungsinya tidak
-- pernah dipanggil — permintaannya ditolak gerbang sebelum sampai.
-- Kalau error terisi, fungsinya jalan dan gagal di dalam.
select 'belum terkirim' as bagian,
       created_at::text as waktu,
       event,
       coalesce(attempts::text, '-') as attempts,
       coalesce(error, '(null)') as error
  from push_outbox
 where sent_at is null
 order by created_at desc
 limit 10;
