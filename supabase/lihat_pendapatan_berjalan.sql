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
-- ── Kenapa SATU hasil, bukan tiga query ─────────────────────────────
--
-- Versi pertama berkas ini tiga SELECT berurutan: ringkasan, per
-- merchant, rincian harian. Dijalankan lewat CLI, yang tampil HANYA
-- yang terakhir — klien itu mencetak satu tabel hasil, dan dua
-- query sebelumnya dihitung lalu dibuang tanpa jejak.
--
-- Yang terlihat adalah satu tabel kecil berisi rincian harian, dan
-- kesimpulan yang wajar dari itu adalah "cuma ini isinya". Ringkasan
-- dan daftar per merchant-nya tidak dilaporkan hilang; ia memang
-- tidak pernah muncul.
--
-- Jadi ketiganya disatukan dengan `union all`, dibedakan kolom
-- `bagian`, dan diurutkan dengan kunci tersembunyi supaya urutannya
-- tetap ringkasan → merchant → harian.
--
-- ── Catatan yang mengikat ───────────────────────────────────────────
--
-- Perhitungan periodenya SENGAJA disalin dari
-- `pendapatan_biaya_layanan.sql`, bukan dipanggil. Kalau suatu hari
-- rumusnya berubah di sana dan berkas ini tidak ikut, angka di sini
-- akan berbeda dari angka di aplikasi — dan yang benar adalah yang di
-- aplikasi.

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
),
per_resto as (
  select
    r.name as merchant,
    coalesce(p.hari, 1) as tgl_tagih,
    coalesce(p.dari, current_date) as dari,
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
    -- Dihitung dari pesanan yang BERBIAYA, bukan seluruh pesanan.
    -- "50 pesanan, Rp 0" terbaca seperti kesalahan sistem, padahal itu
    -- merchant yang tarifnya belum disetel.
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
),
harian as (
  -- Hari tanpa pesanan berbiaya tidak muncul. Baris nol memanjangkan
  -- daftarnya tanpa menambah satu pun kabar.
  select
    r.name as merchant,
    (o.created_at at time zone 'Asia/Jakarta')::date as tanggal,
    count(*)::bigint as pesanan,
    sum(o.app_fee_accrued)::bigint as biaya
  from orders o
  join restaurants r on r.id = o.resto_id
  where o.payment_status = 'paid'
    and coalesce(o.app_fee_accrued, 0) > 0
    and (o.created_at at time zone 'Asia/Jakarta')::date >= current_date - 30
  group by 1, 2
)
select bagian, merchant, keterangan, pesanan, biaya
from (
  -- 1. Ringkasan seluruh platform.
  select 1 as urut, null::text as kunci, 0 as urut2,
         '1. RINGKASAN' as bagian,
         '— seluruh platform —' as merchant,
         count(*) filter (where biaya > 0) || ' dari ' || count(*)
           || ' merchant menghasilkan' as keterangan,
         sum(pesanan) as pesanan,
         sum(biaya) as biaya
  from per_resto

  union all

  -- 2. Per merchant, periode berjalan masing-masing.
  --
  -- Tiap merchant punya tanggal tagihnya sendiri, jadi barisnya TIDAK
  -- menutup rentang tanggal yang sama. Dibaca sebagai "bulan ini",
  -- angkanya akan dibandingkan dengan bulan kalender yang tidak pernah
  -- sama — karena itu periodenya ditulis di tiap baris.
  select 2, merchant, 0,
         '2. MERCHANT',
         merchant,
         'tagih tgl ' || tgl_tagih || ' · ' || dari || '→' || current_date
           || ' · ' || tarif || ' · ' || ditanggung
           || case when aktif then '' else ' · TIDAK AKTIF' end,
         pesanan,
         biaya
  from per_resto

  union all

  -- 3. Rincian harian, 30 hari terakhir.
  select 3, merchant, 0,
         '3. HARIAN',
         merchant,
         tanggal::text,
         pesanan,
         biaya
  from harian
) t
order by urut,
         case when urut = 2 then -biaya end,
         kunci,
         keterangan desc;
