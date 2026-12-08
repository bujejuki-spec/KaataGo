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

-- Periodenya maju sehari tiap tagihan uji yang sudah ada.
--
-- Versi pertama berkas ini memakai 1999-01-01 tetap. Indeksnya unik per
-- resto per period_start, jadi jalanan KEDUA tidak membuat apa pun --
-- dan `on conflict do nothing` membuatnya tidak bersuara. Yang terbaca
-- di layar adalah tagihan uji lama, lunas, dipersembahkan seolah baru
-- saja dibuat; lalu tombol VA-nya diketuk pada tagihan yang sudah
-- selesai dan tidak terjadi apa-apa.
--
-- Diam yang menyesatkan lebih buruk daripada galat. Sekarang tiap
-- jalanan memakai periode sendiri, dan laporan di bawah menyebut apa
-- yang benar-benar terjadi.
insert into billing_invoices (
  id, resto_id, period_start, period_end, due_date, amount, status
)
select
  'INV-UJI-' || to_char(now(), 'MMDDHH24MISS'),
  r.id,
  date '1999-01-01' + n.urutan,
  date '1999-01-31' + n.urutan,
  current_date + 7,
  -- Rp 20.000, bukan Rp 10.000: itu batas terkecil yang boleh lewat
  -- Virtual Account. Di bawahnya tombol VA-nya tidak dipasang sama
  -- sekali, jadi tagihan uji Rp 10.000 tidak bisa dipakai menguji VA
  -- -- persis satu-satunya hal yang dibuatnya untuk diuji.
  20000,
  'unpaid'
from restaurants r
cross join (
  select count(*)::integer as urutan
  from billing_invoices
  where id like 'INV-UJI%'
) n
where r.name ilike '%maman%'
limit 1;

-- Yang terbuka didahulukan: itu satu-satunya baris yang tombol VA-nya
-- bisa dikerjakan. Yang lunas ikut ditampilkan supaya terlihat berapa
-- banyak tagihan uji yang menumpuk dan layak dibuang.
select id, amount, status, due_date, period_start
  from billing_invoices
 where id like 'INV-UJI%'
 order by (status = 'unpaid') desc, id desc;
