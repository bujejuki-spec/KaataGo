-- KaataGo — mencabut jadwal settle-voucher-payouts.
--
-- Fungsinya sudah dibuang bersama Xendit, tapi jadwalnya memanggilnya
-- TIAP 15 MENIT. Yang terjadi kalau dibiarkan: 96 panggilan gagal per
-- hari ke alamat yang sudah tidak ada, selamanya, dan log yang penuh
-- galat palsu adalah log yang berhenti dibaca orang.
--
-- Fitur voucher payout sendiri sudah dibuang dari aplikasi sejak awal
-- perombakan scope, jadi tidak ada yang menunggu hasilnya.
--
-- Aman dijalankan meski jadwalnya memang tidak pernah ada di proyek
-- ini: cron.job hidup di skema `cron`, yang TIDAK ikut berpindah saat
-- database dipindahkan — jadi proyek baru kemungkinan besar belum
-- punya jadwal ini sama sekali.
--
-- Jalankan sekali:
--   supabase db query --linked -f supabase/cabut_jadwal_voucher.sql

begin;

do $$
begin
  if exists (select 1 from cron.job where jobname = 'settle-voucher-payouts')
  then
    perform cron.unschedule('settle-voucher-payouts');
    raise notice 'Jadwal settle-voucher-payouts dicabut.';
  else
    raise notice 'Tidak ada jadwal settle-voucher-payouts — tidak ada yang perlu dicabut.';
  end if;
exception
  -- Proyek tanpa ekstensi pg_cron sama sekali. Bukan kegagalan: berarti
  -- memang tidak ada jadwal apa pun yang bisa menabrak.
  when undefined_table then
    raise notice 'pg_cron tidak terpasang — tidak ada jadwal apa pun.';
end $$;

commit;
