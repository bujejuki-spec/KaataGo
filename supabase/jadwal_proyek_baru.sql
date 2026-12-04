-- KaataGo — memasang kembali pekerjaan terjadwal di proyek baru.
--
-- ── Kenapa ini perlu ─────────────────────────────────────────────────
--
-- `pg_dump` tidak membawa isi `cron.job`. Jadwalnya hidup di skema
-- `cron`, bukan `public`, dan tidak ikut dalam pemindahan data kemarin.
--
-- Akibatnya proyek baru punya NOL jadwal sementara repo mengharapkan
-- sembilan. Tidak ada galat, tidak ada yang gagal — pekerjaannya cuma
-- tidak pernah berjalan:
--
--   voucher tidak pernah kedaluwarsa, pencairan voucher tidak pernah
--   dicairkan, pesanan tunai yang tidak dibayar menggantung selamanya,
--   tagihan bulanan tidak terbit, jurnal bank tidak diposting, tiket
--   support menganggur tidak tertutup, pengingat masa percobaan tidak
--   terkirim, dan sesi kasir yang ditinggal tidak tertutup sendiri.
--
-- Semuanya diam. Yang pertama menyadarinya adalah merchant yang
-- tagihannya tidak pernah datang, atau pelanggan yang vouchernya masih
-- bisa dipakai sebulan sesudah kedaluwarsa.
--
-- ── Yang akan terjadi begitu ini dijalankan ─────────────────────────
--
-- Jadwalnya langsung hidup dan MENYENTUH DATA SUNGGUHAN. Yang paling
-- cepat terasa:
--
--   expire-unpaid-cash-orders   tiap menit  — membatalkan pesanan tunai
--                                             yang lewat tenggat
--   settle-voucher-payouts      tiap 15 mnt — mencairkan voucher
--   review-prompts              tiap 20 mnt — mengantre ajakan menilai
--
-- Kalau ada pesanan tunai lama yang menggantung sejak pindah server, ia
-- akan dibatalkan pada menit pertama. Itu memang perilaku yang
-- diinginkan, tapi lebih baik diketahui sebelum terjadi daripada
-- sesudah.
--
-- ── Aman diulang ────────────────────────────────────────────────────
--
-- `cron.schedule` dengan nama yang sama memperbarui jadwalnya, bukan
-- menambah yang kedua. Fungsi yang belum ada DILEWATI, bukan
-- dijadwalkan — jadwal yang memanggil fungsi tidak ada akan gagal tiap
-- kali berjalan, diam-diam, dan menumpuk galat yang tidak dibaca siapa
-- pun.
--
-- Zona waktunya UTC. Jam yang terlihat ganjil memang sengaja:
-- 17:00 UTC = 00:00 WIB.

create or replace function pg_temp.pasang_jadwal()
returns table(pekerjaan text, jadwal text, fungsi text, status text)
language plpgsql
as $fn$
declare
  r record;
begin
  for r in
    select * from (values
      ('auto-end-idle-sessions',    '*/5 * * * *',  'auto_end_idle_sessions'),
      ('expire-unpaid-cash-orders', '* * * * *',    'expire_unpaid_cash_orders'),
      ('settle-voucher-payouts',    '*/15 * * * *', 'run_voucher_payouts'),
      ('review-prompts',            '*/20 * * * *', 'queue_review_prompts'),
      ('close-idle-support',        '0 * * * *',    'close_idle_support_tickets'),
      ('generate-billing-invoices', '5 17 * * *',   'generate_billing_invoices'),
      ('expire-vouchers',           '10 17 * * *',  'expire_vouchers'),
      ('jurnal-pendapatan-bank',    '0 22 * * *',   'jurnal_pendapatan_bank'),
      ('kaatago-ingat-percobaan',   '0 2 * * *',    'ingatkan_percobaan_habis')
    ) as t(nama, waktu, fn)
  loop
    pekerjaan := r.nama;
    jadwal    := r.waktu;
    fungsi    := r.fn || '()';

    if not exists (
      select 1 from pg_proc p
        join pg_namespace ns on ns.oid = p.pronamespace
       where ns.nspname = 'public' and p.proname = r.fn
    ) then
      status := 'DILEWATI — fungsinya belum ada di proyek ini';
      return next;
      continue;
    end if;

    perform cron.schedule(r.nama, r.waktu,
                          format('select public.%I();', r.fn));
    status := 'terpasang';
    return next;
  end loop;
end;
$fn$;

select * from pg_temp.pasang_jadwal() order by pekerjaan;
