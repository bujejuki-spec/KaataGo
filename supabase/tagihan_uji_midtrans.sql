-- KaataGo — satu tagihan uji, untuk mencoba VA Midtrans sandbox.
--
--   supabase db query --linked -f supabase/tagihan_uji_midtrans.sql
--
-- Nominalnya Rp 10.000, bukan nol: Midtrans menolak gross_amount nol,
-- dan tagihan Rp 1 membuat "kurang bayar" mustahil diuji.
--
-- Periodenya sengaja diberi tanggal yang tidak mungkin bertabrakan
-- dengan periode tagihan sungguhan — indeksnya unik per resto per
-- period_start — jadi menjalankan berkas ini tidak pernah menghalangi
-- penjadwal menerbitkan tagihan yang asli pada tanggal 25.
--
-- Nomornya berawalan INV-UJI supaya terlihat sebagai tagihan uji di
-- layar Super Admin, dan supaya menghapusnya nanti tidak perlu
-- mencocokkan tanggal.
--
-- MEMBUANGNYA setelah selesai:
--   delete from billing_invoices where id like 'INV-UJI%';

insert into billing_invoices (
  id, resto_id, period_start, period_end, due_date, amount, status
)
select
  'INV-UJI-' || to_char(now(), 'MMDDHH24MI'),
  r.id,
  date '1999-01-01',
  date '1999-01-31',
  current_date + 7,
  10000,
  'unpaid'
from restaurants r
where r.name ilike '%maman%'
limit 1
on conflict do nothing;

select id, resto_id, amount, status, due_date
  from billing_invoices
 where id like 'INV-UJI%'
 order by created_at desc;
