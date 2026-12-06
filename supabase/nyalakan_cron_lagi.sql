-- KaataGo — menyalakan kembali cron yang sempat dimatikan.
--
-- Jalankan kapan saja. Aman diulang.
--
-- ── Kenapa dinyalakan lagi ──────────────────────────────────────────
--
-- Cron dimatikan untuk menekan egress. Tapi egress adalah byte yang
-- KELUAR dari Supabase ke perangkat, dan cron berjalan di dalam basis
-- data: ia membaca dan menulis di tempat, tidak mengirim apa pun
-- keluar. Semuanya SQL murni — tidak satu pun memanggil Edge Function.
--
-- Jadi yang dihemat nol, sementara yang hilang nyata, dan sebagiannya
-- menyangkut uang:
--
--   settle-voucher-payouts    pencairan voucher ke merchant berhenti
--   jurnal-pendapatan-bank    pendapatan bank tidak dibukukan harian
--   expire-vouchers           voucher kedaluwarsa masih bisa dipakai
--   expire-unpaid-cash-orders pesanan tak dibayar menumpuk selamanya
--   review-prompts            undangan menilai tidak pernah dikirim
--   close-idle-support        tiket tidak pernah tertutup sendiri
--   auto-end-idle-sessions    sesi meja tidak pernah berakhir
--   kaatago-ingat-percobaan   pengingat masa percobaan berhenti
--
-- ── Dua jadwal diperbaiki sekalian ──────────────────────────────────
--
-- auto-end-idle-sessions tertulis '*/720 * * * *'. Kolom pertama cron
-- adalah MENIT, dan menit hanya sampai 59 — jadi */720 tidak berarti
-- "tiap 12 jam", ia jatuh ke menit 0 saja, yaitu tiap jam. Maksudnya
-- 12 jam, jalannya 12 kali lebih sering. Diperbaiki jadi '0 */12 * * *'.
--
-- expire-unpaid-cash-orders berjalan tiap menit. Itu tidak menambah
-- egress, tapi 1.440 kali sehari untuk pekerjaan yang hasilnya sama
-- kalau terlambat beberapa menit. Diturunkan jadi tiap 5 menit —
-- pesanan yang kedaluwarsa paling lama 5 menit lebih lambat hilang,
-- dan tidak ada yang menunggui itu.

do $$
declare r record;
begin
  for r in
    select * from (values
      ('expire-unpaid-cash-orders', '*/5 * * * *'),
      ('auto-end-idle-sessions',    '0 */12 * * *'),
      ('close-idle-support',        '0 * * * *'),
      ('expire-vouchers',           '10 17 * * *'),
      ('jurnal-pendapatan-bank',    '0 22 * * *'),
      ('kaatago-ingat-percobaan',   '0 2 * * *'),
      ('review-prompts',            '*/20 * * * *'),
      ('settle-voucher-payouts',    '*/15 * * * *')
    ) as v(nama, jadwal)
  loop
    -- Jadwalnya diperbarui lewat cron.alter_job, bukan dijadwalkan
    -- ulang: menjadwalkan ulang dengan cron.schedule menimpa perintah
    -- yang tersimpan, dan perintah itulah isi pekerjaannya. Yang mau
    -- diubah cuma jadwal dan keadaannya.
    if exists (select 1 from cron.job where jobname = r.nama) then
      perform cron.alter_job(
        (select jobid from cron.job where jobname = r.nama),
        schedule := r.jadwal,
        active   := true);
    else
      raise notice 'Job % tidak ada — perlu dijadwalkan ulang dari berkasnya.', r.nama;
    end if;
  end loop;
end $$;

-- ─────────────────────────────────────────────────────────────────────
-- Laporan
-- ─────────────────────────────────────────────────────────────────────
select jobname as nama,
       schedule as jadwal,
       case when active then 'hidup' else 'MASIH MATI' end as keadaan
  from cron.job
 order by active desc, jobname;
