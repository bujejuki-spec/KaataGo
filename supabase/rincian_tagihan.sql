-- ─────────────────────────────────────────────────────────────────────
-- Rincian satu tagihan: berapa transaksi, dibebani berapa per transaksi
-- ─────────────────────────────────────────────────────────────────────
--
-- Tagihan per transaksi yang cuma menampilkan satu angka total adalah
-- tagihan yang tidak bisa dibantah. Merchant tidak punya cara memeriksa
-- apakah Rp 120.000 itu 120 transaksi kali Rp 1.000 atau 80 transaksi
-- kali Rp 1.500 — dan yang menerima telepon soal selisihnya juga tidak.
--
-- ── Dihitung dari pesanannya, bukan dari tarif yang berlaku sekarang ──
--
-- `billing_invoices` tidak menyimpan potret tarifnya. Jadi menghitung
-- rinciannya dari setelan tarif hari ini akan SALAH untuk setiap
-- periode yang tarifnya sudah berubah sejak itu: angkanya tidak akan
-- berjumlah sama dengan total yang sudah ditagihkan, dan yang terlihat
-- merchant adalah tagihan yang membantah dirinya sendiri.
--
-- Yang benar ada di pesanannya sendiri: `app_fee_accrued` dicatat per
-- pesanan dengan tarif yang berlaku SAAT ITU. Jadi rinciannya
-- dikelompokkan menurut nilai itu, dan jumlahnya pasti sama dengan
-- totalnya.
--
-- Satu kelompok berarti tarifnya seragam sepanjang periode — itu kasus
-- yang biasa, dan layarnya bisa menuliskannya sebagai "Rp 1.000 × 120".
-- Lebih dari satu berarti tarifnya tetap tapi berubah di tengah
-- periode, ATAU tarifnya persen sehingga tiap pesanan berbeda. Layarnya
-- harus menampilkan barisnya satu per satu di kasus itu; mengalikan
-- salah satunya dengan jumlah transaksi akan menghasilkan angka yang
-- bukan totalnya.
--
-- ── Security invoker, bukan definer ──────────────────────────────────
--
-- Sengaja TIDAK security definer. Dengan invoker, RLS `orders` dan
-- `billing_invoices` yang memutuskan siapa boleh melihat apa — merchant
-- melihat miliknya, Super Admin melihat semuanya, dan tidak ada
-- kebijakan baru yang perlu ditulis di sini. Definer akan membuat satu
-- nomor tagihan milik orang lain cukup untuk membaca rincian transaksi
-- resto itu.
--
-- Jalankan sekali:  supabase db query --linked -f supabase/rincian_tagihan.sql

begin;

drop function if exists rincian_tagihan(text);

create or replace function rincian_tagihan(p_invoice_id text)
returns table (
  biaya bigint,
  jumlah bigint,
  subtotal bigint
)
language sql
stable
set search_path = public
as $$
  with inv as (
    select resto_id, period_start, period_end
    from billing_invoices
    where id = p_invoice_id
  )
  select
    o.app_fee_accrued::bigint as biaya,
    count(*)::bigint as jumlah,
    (o.app_fee_accrued * count(*))::bigint as subtotal
  from orders o
  join inv on o.resto_id = inv.resto_id
  where o.payment_status = 'paid'
    and coalesce(o.app_fee_accrued, 0) > 0
    -- Syaratnya SAMA PERSIS dengan app_fee_terkumpul, zona waktunya
    -- termasuk. Satu pesanan jam 23.30 WIB di hari terakhir periode
    -- masuk hitungan di satu tempat dan tidak di tempat lain kalau
    -- yang satu memakai UTC — lalu rinciannya tidak berjumlah sama
    -- dengan tagihannya, selisih satu pesanan, tiap akhir bulan.
    and (o.created_at at time zone 'Asia/Jakarta')::date
          between inv.period_start and inv.period_end
  group by o.app_fee_accrued
  order by o.app_fee_accrued;
$$;

commit;

-- ─────────────────────────────────────────────────────────────────────
-- Laporan: rinciannya berjumlah sama dengan tagihannya?
-- ─────────────────────────────────────────────────────────────────────
--
-- Selisih di sini bukan galat fungsi ini. Ia berarti tagihannya terbit
-- dari angka yang sudah berubah sesudahnya — pesanan yang dibatalkan,
-- atau dilunasi terlambat sehingga masuk hitungan setelah tagihan
-- terbit. Yang penting: selisihnya KELIHATAN, bukan diam-diam.

select
  i.id,
  coalesce(i.gross_amount, i.amount) as tertagih,
  coalesce((select sum(r.subtotal) from rincian_tagihan(i.id) r), 0) as terinci,
  coalesce(i.gross_amount, i.amount)
    - coalesce((select sum(r.subtotal) from rincian_tagihan(i.id) r), 0)
    as selisih,
  coalesce((select sum(r.jumlah) from rincian_tagihan(i.id) r), 0) as transaksi
from billing_invoices i
where i.id not like 'INV-UJI%'
order by i.created_at desc
limit 10;
