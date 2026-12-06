-- Hanya membaca.
--
-- Berkas SQL di repo menunjukkan apa yang PERNAH dijadwalkan. Ini
-- menunjukkan apa yang benar-benar hidup sekarang, berikut seberapa
-- sering ia berjalan dan kapan terakhir.
select j.jobname as nama,
       j.schedule as jadwal,
       case when j.active then 'hidup' else 'MATI' end as keadaan,
       coalesce(max(r.end_time)::text, '(belum pernah)') as terakhir,
       count(r.*) filter (
         where r.start_time > now() - interval '24 hours')::text
         as jalan_24jam,
       count(r.*) filter (
         where r.status <> 'succeeded'
           and r.start_time > now() - interval '7 days')::text
         as gagal_7hari
  from cron.job j
  left join cron.job_run_details r on r.jobid = j.jobid
 group by j.jobname, j.schedule, j.active
 order by j.active desc, j.jobname;
