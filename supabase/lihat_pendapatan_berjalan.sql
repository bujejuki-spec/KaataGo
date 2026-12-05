-- KaataGo — melihat pendapatan biaya layanan berjalan dari SQL Editor.
--
-- BACA-SAJA. Tidak membuat fungsi, tidak mengubah satu baris pun.
--
-- ── Kenapa ini ada, padahal RPC-nya sudah terpasang ─────────────────
--
-- `kaatago_pendapatan_berjalan()` dijaga `is_super_admin()`, dan
-- penjaga itu memeriksa `auth.uid()` — identitas pengguna aplikasi.
-- Di SQL Editor dan di CLI tidak ada `auth.uid()`: yang menjalankan
-- adalah peran database, bukan akun KaataGo Admin. Jadi memanggil
-- fungsinya dari sini SELALU ditolak, dan itu benar.
--
-- Berkas ini menghitung hal yang sama dengan SELECT biasa, supaya
-- angkanya bisa dilihat tanpa membuka aplikasi dan tanpa melunakkan
-- penjaga RPC-nya.
--
-- Perhitungannya SENGAJA disalin, bukan dipanggil. Kalau suatu hari
-- rumus periodenya berubah di `pendapatan_biaya_layanan.sql` dan
-- berkas ini tidak ikut, angka di sini akan berbeda dari angka di
-- aplikasi — dan yang benar adalah yang di aplikasi.

-- ── 1. Ringkasan seluruh platform ───────────────────────────────────
with periode as (
  select
    b.resto_id as rid,
    coalesce(b.billing_day, 1::smallint) as hari,
    case
      when current_date >= _billing_day_in_month(
             coalesce(b.billing_day, 1::smallint), current_date)
        then _billing_day_in_month(
               coalesce(b.billing_day, 1::smallint), current_date)
      else _billing_day_in_month(
             coalesce(b.billing_day, 1::smallint),
             (date_trunc('month', current_date) - interval '1 month')::date)
    end as dari,
    coalesce(b.app_fee_bearer, 'customer') as penanggung,
    coalesce(b.active, false) as aktif
  from resto_billing b
),
per_resto as (
  select
    r.name as merchant,
    p.hari as tgl_tagih,
    p.dari as periode_dari,
    current_date as periode_sampai,
    coalesce(p.penanggung, 'customer') as ditanggung,
    coalesce(p.aktif, false) as aktif,
    coalesce(o.pesanan, 0) as pesanan,
    coalesce(o.biaya, 0) as biaya
  from restaurants r
  left join periode p on p.rid = r.id
  left join lateral (
    select count(*)::bigint as pesanan,
           coalesce(sum(x.app_fee_accrued), 0)::bigint as biaya
    from orders x
    where x.resto_id = r.id
      and x.payment_status = 'paid'
      and coalesce(x.app_fee_accrued, 0) > 0
      and (x.created_at at time zone 'Asia/Jakarta')::date
          between coalesce(p.dari, current_date) and current_date
  ) o on true
  where coalesce(r.is_deleted, false) = false
)
select 'RINGKASAN' as bagian,
       count(*) filter (where biaya > 0) as merchant_menghasilkan,
       count(*) as merchant_terbaca,
       sum(pesanan) as total_pesanan,
       sum(biaya) as total_biaya
from per_resto;

-- ── 2. Per merchant, periode berjalan masing-masing ─────────────────
--
-- Tiap merchant punya tanggal tagihnya sendiri, jadi barisnya TIDAK
-- menutup rentang tanggal yang sama. Dibaca sebagai "bulan ini",
-- angkanya akan dibandingkan dengan bulan kalender yang tidak pernah
-- sama.
with periode as (
  select
    b.resto_id as rid,
    coalesce(b.billing_day, 1::smallint) as hari,
    case
      when current_date >= _billing_day_in_month(
             coalesce(b.billing_day, 1::smallint), current_date)
        then _billing_day_in_month(
               coalesce(b.billing_day, 1::smallint), current_date)
      else _billing_day_in_month(
             coalesce(b.billing_day, 1::smallint),
             (date_trunc('month', current_date) - interval '1 month')::date)
    end as dari,
    b.app_fee_mode as mode,
    b.app_fee_flat as tetap,
    b.app_fee_percent as persen,
    coalesce(b.app_fee_bearer, 'customer') as penanggung,
    coalesce(b.active, false) as aktif
  from resto_billing b
)
select
  r.name as merchant,
  coalesce(p.hari, 1) as tgl_tagih,
  coalesce(p.dari, current_date) as dari,
  current_date as sampai,
  case coalesce(p.mode, 'off')
    when 'off'     then 'mati'
    when 'flat'    then 'Rp ' || coalesce(p.tetap, 0)
    when 'percent' then coalesce(p.persen, 0) || '%'
    else coalesce(p.mode, 'off')
  end as tarif,
  coalesce(p.penanggung, 'customer') as ditanggung,
  coalesce(p.aktif, false) as aktif,
  coalesce(o.pesanan, 0) as pesanan,
  coalesce(o.biaya, 0) as biaya
from restaurants r
left join periode p on p.rid = r.id
left join lateral (
  select count(*)::bigint as pesanan,
         coalesce(sum(x.app_fee_accrued), 0)::bigint as biaya
  from orders x
  where x.resto_id = r.id
    and x.payment_status = 'paid'
    and coalesce(x.app_fee_accrued, 0) > 0
    and (x.created_at at time zone 'Asia/Jakarta')::date
        between coalesce(p.dari, current_date) and current_date
) o on true
where coalesce(r.is_deleted, false) = false
order by coalesce(o.biaya, 0) desc, r.name;

-- ── 3. Rincian harian, 30 hari terakhir, semua merchant ─────────────
--
-- Hari tanpa pesanan berbiaya tidak muncul. Baris nol memanjangkan
-- daftarnya tanpa menambah satu pun kabar.
select
  r.name as merchant,
  (o.created_at at time zone 'Asia/Jakarta')::date as tanggal,
  count(*) as pesanan,
  sum(o.app_fee_accrued) as biaya
from orders o
join restaurants r on r.id = o.resto_id
where o.payment_status = 'paid'
  and coalesce(o.app_fee_accrued, 0) > 0
  and (o.created_at at time zone 'Asia/Jakarta')::date
      >= current_date - 30
group by 1, 2
order by 2 desc, 4 desc;
