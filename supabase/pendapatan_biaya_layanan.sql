-- KaataGo — pendapatan Biaya Layanan Aplikasi, dilihat KaataGo Admin.
--
-- Dijalankan di SQL Editor proyek KaataGo, SESUDAH
-- `penanggung_biaya_layanan.sql` — fungsi di bawah membaca kolom
-- `orders.app_fee_accrued` yang dibuat di sana. Aman diulang.
--
-- ── Kenapa ini ada ───────────────────────────────────────────────────
--
-- Sampai sekarang satu-satunya cara tahu berapa yang sedang terkumpul
-- dari sebuah merchant adalah membuka layar billing merchant itu, satu
-- per satu. Pertanyaan yang sebenarnya — "bulan ini KaataGo dapat
-- berapa, dan dari siapa" — tidak punya satu pun tempat untuk dijawab.
--
-- ── Dua pertanyaan, dua fungsi ──────────────────────────────────────
--
--   berjalan   satu baris per merchant: periodenya, berapa pesanan,
--              berapa yang sudah terkumpul
--   harian     satu baris per tanggal untuk SATU merchant: hari itu ada
--              berapa pesanan dan KaataGo dapat berapa
--
-- Dipisah karena rinciannya cuma dibuka untuk merchant yang sedang
-- dilihat. Digabung, daftar 50 merchant berarti 1.500 baris harian
-- terkirim tiap kali layarnya dibuka — dan 49 di antaranya tidak
-- dibaca siapa pun.

-- ─────────────────────────────────────────────────────────────────────
-- 0. Prasyarat, disebut keras-keras
-- ─────────────────────────────────────────────────────────────────────
--
-- Tanpa ini, pesan galatnya adalah "column app_fee_accrued does not
-- exist" di tengah blok — benar, tapi tidak memberi tahu apa yang harus
-- dilakukan.
do $$
begin
  if not exists (
    select 1 from information_schema.columns
     where table_schema = 'public' and table_name = 'orders'
       and column_name = 'app_fee_accrued'
  ) then
    raise exception
      'Jalankan supabase/penanggung_biaya_layanan.sql lebih dulu — '
      'kolom orders.app_fee_accrued belum ada.';
  end if;
end;
$$;

begin;

-- ─────────────────────────────────────────────────────────────────────
-- 1. Satu baris per merchant: periode berjalan
-- ─────────────────────────────────────────────────────────────────────
--
-- Periodenya sama persis dengan yang dipakai `resto_billing_state`:
-- dari tanggal terbit terakhir sampai hari ini, tanggal terbitnya
-- sendiri ikut. Dua perhitungan periode yang berbeda berarti angka di
-- layar KaataGo Admin tidak akan cocok dengan angka di layar
-- merchantnya — dan yang akan dipercaya adalah yang lebih besar.
create or replace function kaatago_pendapatan_berjalan()
returns table (
  resto_id uuid,
  nama text,
  billing_day smallint,
  mulai date,
  sampai date,
  app_fee_mode text,
  app_fee_flat bigint,
  app_fee_percent numeric,
  app_fee_bearer text,
  aktif boolean,
  pesanan bigint,
  biaya bigint
)
language plpgsql
stable
security definer
set search_path = public
as $$
begin
  -- Hanya KaataGo Admin. Ini angka pendapatan seluruh platform, dan
  -- merchant yang bisa membacanya tahu omzet tetangganya.
  if not is_super_admin() then
    raise exception 'Hanya KaataGo Admin.';
  end if;

  return query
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
    r.id,
    r.name,
    p.hari,
    p.dari,
    current_date,
    coalesce(p.mode, 'off'),
    coalesce(p.tetap, 0),
    coalesce(p.persen, 0),
    coalesce(p.penanggung, 'customer'),
    coalesce(p.aktif, false),
    -- Dihitung dari pesanan yang BERBIAYA, bukan seluruh pesanan.
    --
    -- Pesanan yang tarifnya belum disetel, yang batal, atau yang tidak
    -- jadi dibayar tidak menghasilkan apa pun — memasukkannya ke
    -- hitungan membuat "50 pesanan, Rp 0" terbaca seperti kesalahan
    -- sistem, padahal itu memang merchant yang tarifnya belum disetel.
    coalesce(o.pesanan, 0),
    coalesce(o.biaya, 0)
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
end;
$$;

grant execute on function kaatago_pendapatan_berjalan() to authenticated;

-- ─────────────────────────────────────────────────────────────────────
-- 2. Rincian harian satu merchant
-- ─────────────────────────────────────────────────────────────────────
--
-- Hari tanpa pesanan TIDAK dikembalikan sebagai baris nol.
--
-- Deretan "Rp 0" sepanjang dua minggu membuat yang membacanya menggulir
-- melewati hari-hari yang justru berisi. Yang ingin tahu bahwa suatu
-- hari kosong bisa melihatnya dari tanggal yang melompat — dan itu
-- lebih cepat dibaca daripada dua puluh baris nol.
create or replace function kaatago_rincian_biaya_harian(
  p_resto_id uuid, p_dari date, p_sampai date)
returns table (tanggal date, pesanan bigint, biaya bigint)
language plpgsql
stable
security definer
set search_path = public
as $$
begin
  if not is_super_admin() then
    raise exception 'Hanya KaataGo Admin.';
  end if;

  return query
  select
    (o.created_at at time zone 'Asia/Jakarta')::date as tanggal,
    count(*)::bigint,
    coalesce(sum(o.app_fee_accrued), 0)::bigint
  from orders o
  where o.resto_id = p_resto_id
    and o.payment_status = 'paid'
    and coalesce(o.app_fee_accrued, 0) > 0
    and (o.created_at at time zone 'Asia/Jakarta')::date
        between p_dari and p_sampai
  group by 1
  order by 1 desc;
end;
$$;

grant execute on function kaatago_rincian_biaya_harian(uuid, date, date)
  to authenticated;

commit;

-- ── Laporan ─────────────────────────────────────────────────────────
--
-- Yang dilaporkan keberadaan fungsinya, BUKAN hasil pemanggilannya.
--
-- Versi pertama berkas ini menutup dengan `select * from
-- kaatago_pendapatan_berjalan()`, dan skripnya gagal di baris terakhir
-- dengan "Hanya KaataGo Admin." — peran login CLI memang bukan super
-- admin. Kedua fungsinya sudah terpasang dengan baik; yang gagal cuma
-- laporannya. Tapi yang terlihat di layar adalah satu galat merah di
-- ujung skrip, dan kesimpulan yang wajar dari itu adalah "tidak
-- berhasil" — lalu skripnya dijalankan ulang, dan gagal lagi di tempat
-- yang sama.
--
-- Penjaganya benar dan tidak dilunakkan. Yang diganti laporannya.
select p.proname as fungsi,
       pg_get_function_identity_arguments(p.oid) as argumen,
       'terpasang' as status
  from pg_proc p
  join pg_namespace ns on ns.oid = p.pronamespace
 where ns.nspname = 'public'
   and p.proname in ('kaatago_pendapatan_berjalan',
                     'kaatago_rincian_biaya_harian')
 order by 1;
