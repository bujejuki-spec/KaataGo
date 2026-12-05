-- KaataGo — Biaya Layanan Aplikasi: dibagi pelanggan dan merchant.
--
-- Dijalankan SESUDAH `penanggung_biaya_layanan.sql`. Aman diulang.
--
-- ── Yang berubah ─────────────────────────────────────────────────────
--
-- Penanggungnya tadinya cuma dua: pelanggan membayar seluruhnya di
-- kasir, atau merchant menyerap seluruhnya lewat tagihan. Sekarang ada
-- yang ketiga: dibagi.
--
--   pelanggan   pelanggan melihat Rp 1.000, membayar Rp 1.000
--   merchant    pelanggan tidak melihat apa pun
--   split 50%   pelanggan melihat Rp 500 dan membayar Rp 500;
--               Rp 500 sisanya ditanggung merchant
--
-- Yang DITAGIHKAN tidak berubah sama sekali: tetap Rp 1.000 per
-- transaksi, karena itu yang menjadi pendapatan KaataGo. Yang berubah
-- cuma berapa banyak dari jumlah itu yang sudah lebih dulu dipungut
-- dari pelanggan di kasir, dan sisanya yang harus merchant keluarkan
-- sendiri saat tagihan datang.
--
-- Pembagian kolomnya sudah menampung ini sejak `penanggung_biaya_
-- layanan.sql` dan tidak perlu disentuh:
--
--   app_fee_amount    bagian PELANGGAN, di dalam `total`
--   app_fee_accrued   yang DITAGIHKAN, utuh, siapa pun penanggungnya
--
-- Jadi tagihan tetap menjumlahkan satu kolom yang sama, dan jurnal
-- tetap mengkreditkan persis uang yang benar-benar lewat laci merchant.
--
-- ── Yang diskalakan tarifnya, bukan hasil hitungnya ─────────────────
--
-- Bagian pelanggan dihitung dari TARIF yang sudah dibagi, bukan dari
-- biaya penuh yang lalu dibagi dua. Keduanya tampak sama, dan untuk
-- tarif tetap memang sama. Untuk tarif persen tidak:
--
--   subtotal 1.050, tarif 2%, split 50%
--     dibagi hasilnya : round(round(1050 × 2%) ÷ 2) = round(21 ÷ 2) = 11
--     dibagi tarifnya : round(1050 × 1%)            = 11  ← dipakai
--
-- Yang satu membulatkan dua kali. Dua pembulatan yang bertumpuk membuat
-- angka di layar kasir berselisih serupiah dari angka yang dihitung
-- server — dan selisih itu ditutup server dengan menggeser `total`,
-- jadi uang yang masuk laci tidak sama dengan yang tertera di layar
-- saat pelanggan membayar. Satu rupiah, tapi tiap hari, dan selalu
-- ditemukan oleh orang yang menghitung laci.
--
-- ── Dan kenapa `tarif_layanan_aplikasi()` mengirim tarif yang sudah
--    diskalakan ──────────────────────────────────────────────────────
--
-- Alasan yang sama dengan 'off' untuk yang ditanggung merchant: APK
-- versi lama tidak tahu split ada. Diberi tarif penuh, ia menampilkan
-- dan memungut Rp 1.000 dari pelanggan untuk biaya yang sudah dibagi —
-- jadi merchant memungut lebih dari yang akan ditagihkan kepadanya,
-- dan selisihnya diam-diam jadi keuntungannya atas nama KaataGo.
--
-- Dikirim sudah diskalakan, perangkat lama ikut benar tanpa dipasangi
-- apa pun. Fungsi itu memang cuma menjawab satu pertanyaan: "apa yang
-- harus saya tampilkan dan tambahkan ke total pelanggan?"

-- ─────────────────────────────────────────────────────────────────────
-- 1. Bagian pelanggan, per merchant
-- ─────────────────────────────────────────────────────────────────────

begin;

alter table resto_billing drop constraint if exists resto_billing_app_fee_bearer_check;
alter table resto_billing add constraint resto_billing_app_fee_bearer_check
  check (app_fee_bearer in ('customer', 'merchant', 'split'));

-- Bawaannya 50, dan itu TIDAK memindahkan beban siapa pun: kolomnya
-- hanya dibaca saat `app_fee_bearer = 'split'`, dan tidak ada satu pun
-- baris yang bernilai itu sampai seseorang memilihnya sendiri.
alter table resto_billing add column if not exists app_fee_customer_percent
  numeric(5, 2) not null default 50;

alter table resto_billing
  drop constraint if exists resto_billing_app_fee_customer_percent_check;
alter table resto_billing add constraint resto_billing_app_fee_customer_percent_check
  check (app_fee_customer_percent >= 0 and app_fee_customer_percent <= 100);

comment on column resto_billing.app_fee_customer_percent is
  'Persen biaya layanan yang dibayar pelanggan saat app_fee_bearer = '
  '''split''. Diabaikan untuk ''customer'' (selalu 100%) dan '
  '''merchant'' (selalu 0%).';

comment on column resto_billing.app_fee_bearer is
  'customer: biaya muncul di checkout dan struk, menambah total. '
  'merchant: tidak ditampilkan dan tidak menambah total, cuma '
  'ditagihkan pada tanggal tagih. '
  'split: sebagian muncul dan ditagihkan ke pelanggan sebesar '
  'app_fee_customer_percent, sisanya ditanggung merchant. Yang '
  'ditagihkan ke merchant tetap utuh dalam ketiganya.';

commit;

-- ─────────────────────────────────────────────────────────────────────
-- 2. Satu fungsi yang menjawab "berapa bagian pelanggan"
-- ─────────────────────────────────────────────────────────────────────

begin;

-- Rumusnya harus sama persis dengan `TarifLayananAplikasi.untuk` di
-- aplikasi. Dipisah jadi fungsi sendiri supaya pemicu dan fungsi tarif
-- di bawah membacanya dari satu tempat — ditulis dua kali, yang kedua
-- akan ketinggalan saat rumusnya disesuaikan.
create or replace function bagian_pelanggan_biaya(
  p_resto_id uuid, p_subtotal integer)
returns integer
language sql
stable
security definer
set search_path = public
as $$
  select case coalesce(b.app_fee_bearer, 'customer')
    when 'merchant' then 0
    when 'split' then case b.app_fee_mode
      -- Tarifnya yang dibagi, lalu dihitung. Bukan hasilnya yang
      -- dibagi: dua pembulatan yang bertumpuk menggeser totalnya.
      when 'flat' then
        round(b.app_fee_flat * coalesce(b.app_fee_customer_percent, 50)
              / 100)::integer
      when 'percent' then
        round(greatest(p_subtotal, 0)
              * (b.app_fee_percent * coalesce(b.app_fee_customer_percent, 50)
                 / 100)
              / 100)::integer
      else 0
    end
    else coalesce(hitung_biaya_layanan(p_resto_id, p_subtotal), 0)
  end
  from resto_billing b
  where b.resto_id = p_resto_id
    and b.active = true;
$$;

grant execute on function bagian_pelanggan_biaya(uuid, integer)
  to anon, authenticated;

commit;

-- ─────────────────────────────────────────────────────────────────────
-- 3. Pemicu: akrual utuh, beban sebagian
-- ─────────────────────────────────────────────────────────────────────

begin;

create or replace function set_order_app_fee()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_dikirim integer := coalesce(new.app_fee_amount, 0);
  v_subtotal integer := coalesce(new.base_amount, new.total);
  v_akrual integer;
  v_beban integer;
begin
  -- Yang DITAGIHKAN: utuh, siapa pun penanggungnya. Split tidak
  -- mengurangi pendapatan KaataGo — ia cuma memindahkan sebagian
  -- bebannya dari struk pelanggan ke tagihan merchant.
  v_akrual := coalesce(hitung_biaya_layanan(new.resto_id, v_subtotal), 0);
  new.app_fee_accrued := v_akrual;

  -- Yang DIBAYAR PELANGGAN: penuh, nol, atau sebagian.
  v_beban := coalesce(bagian_pelanggan_biaya(new.resto_id, v_subtotal), 0);
  new.app_fee_amount := v_beban;

  -- Perangkat yang belum tahu penanggungnya berubah masih mengirim
  -- biaya itu di dalam totalnya. Dibiarkan, pelanggan membayar biaya
  -- yang sudah dipindahkan ke merchant — jadi selisihnya dikurangkan,
  -- bukan cuma yang kurang yang ditambahkan.
  if v_beban <> v_dikirim then
    new.total := new.total + (v_beban - v_dikirim);
  end if;
  return new;
end;
$$;

drop trigger if exists trg_set_order_app_fee on orders;
create trigger trg_set_order_app_fee
  before insert on orders
  for each row execute function set_order_app_fee();

commit;

-- ─────────────────────────────────────────────────────────────────────
-- 4. Tarif yang dibaca aplikasi: sudah diskalakan untuk split
-- ─────────────────────────────────────────────────────────────────────

begin;

create or replace function tarif_layanan_aplikasi(p_resto_id uuid)
returns table (mode text, flat bigint, persen numeric)
language sql
stable
security definer
set search_path = public
as $$
  select
    case
      when not b.active then 'off'
      when coalesce(b.app_fee_bearer, 'customer') = 'merchant' then 'off'
      -- Split 0% ke pelanggan sama artinya dengan ditanggung merchant.
      -- Dijawab dengan tarif nol, aplikasi akan menampilkan baris
      -- "Biaya Layanan Aplikasi Rp 0" — baris yang cuma menimbulkan
      -- pertanyaan.
      when coalesce(b.app_fee_bearer, 'customer') = 'split'
       and coalesce(b.app_fee_customer_percent, 50) = 0 then 'off'
      else b.app_fee_mode
    end,
    case
      when coalesce(b.app_fee_bearer, 'customer') = 'split' then
        round(b.app_fee_flat * coalesce(b.app_fee_customer_percent, 50)
              / 100)::bigint
      else b.app_fee_flat
    end,
    case
      when coalesce(b.app_fee_bearer, 'customer') = 'split' then
        b.app_fee_percent * coalesce(b.app_fee_customer_percent, 50) / 100
      else b.app_fee_percent
    end
  from resto_billing b
  where b.resto_id = p_resto_id;
$$;

grant execute on function tarif_layanan_aplikasi(uuid) to anon, authenticated;

commit;

-- ─────────────────────────────────────────────────────────────────────
-- 5. Keadaan billing menyebut bagiannya
-- ─────────────────────────────────────────────────────────────────────
--
-- Satu kolom ditambahkan, `app_fee_customer_percent`. Sisanya disalin
-- apa adanya dari `penanggung_biaya_layanan.sql` — fungsi ini punya
-- daftar kolom tetap, jadi menambah satu berarti menuliskannya ulang
-- utuh, dan satu baris yang lupa disalin mematikan gerbang billing di
-- layar pertama yang dilihat orang.

begin;

drop function if exists resto_billing_state(uuid);

create or replace function resto_billing_state(p_resto_id uuid)
returns table (
  locked boolean,
  due_date date,
  days_left integer,
  amount bigint,
  invoice_id text,
  invoice_status text,
  monthly_price bigint,
  billing_day smallint,
  active boolean,
  app_fee_mode text,
  app_fee_flat bigint,
  app_fee_percent numeric,
  app_fee_bearer text,
  app_fee_customer_percent numeric,
  paket text,
  trial_until date,
  next_due_date date,
  berjalan bigint
)
language sql
security definer
set search_path = public
stable
as $$
  with setelan as (
    select * from resto_billing where resto_id = p_resto_id
  ),
  tertunggak as (
    select i.* from billing_invoices i
    where i.resto_id = p_resto_id
      and i.status in ('unpaid', 'review')
    order by i.due_date
    limit 1
  )
  select
    coalesce(
      s.active
      and t.id is not null
      and t.status = 'unpaid'
      and current_date > t.due_date + s.grace_days,
      false
    ),
    t.due_date,
    (t.due_date - current_date)::integer,
    t.amount,
    t.id,
    t.status,
    coalesce(s.monthly_price, 0),
    coalesce(s.billing_day, 1::smallint),
    coalesce(s.active, false),

    -- Mode di sini TIDAK dipaksa 'off' untuk yang ditanggung merchant,
    -- dan TIDAK diskalakan untuk split.
    --
    -- Berbeda dari `tarif_layanan_aplikasi`, yang dibaca kasir dan
    -- pelanggan untuk menampilkan biaya. Ini dibaca layar billing
    -- merchant, dan di layar itu merchant justru harus melihat tarif
    -- penuh yang akan ditagihkan kepadanya — bukan bagian yang
    -- dipungutnya dari pelanggan.
    coalesce(s.app_fee_mode, 'off'),
    coalesce(s.app_fee_flat, 0),
    coalesce(s.app_fee_percent, 0),
    coalesce(s.app_fee_bearer, 'customer'),
    coalesce(s.app_fee_customer_percent, 50),
    s.paket,
    s.trial_until,

    case
      when not coalesce(s.active, false)
        or coalesce(s.app_fee_mode, 'off') = 'off' then null
      else _billing_due_on(s.billing_day, current_date + 1)
    end,

    -- Periode berjalan: dari tanggal terbit terakhir sampai hari ini.
    --
    -- Tanggal terbitnya sendiri IKUT, dan itu yang membuatnya bersambung
    -- rapat dengan periode yang sudah ditutup — yang berakhir sehari
    -- sebelum tanggal terbit.
    case
      when s.resto_id is null then 0::bigint
      else app_fee_terkumpul(
        p_resto_id,
        case
          when current_date >= _billing_day_in_month(s.billing_day, current_date)
            then _billing_day_in_month(s.billing_day, current_date)
          else _billing_day_in_month(
                 s.billing_day,
                 (date_trunc('month', current_date) - interval '1 month')::date)
        end,
        current_date)
    end
  from setelan s
  left join tertunggak t on true;
$$;

commit;

-- ─────────────────────────────────────────────────────────────────────
-- 6. Laporan
-- ─────────────────────────────────────────────────────────────────────
--
-- Contoh hitungnya dibawa sekalian: angka di kolom `pelanggan_lihat`
-- itulah yang akan muncul di checkout dan di struk, dan `ditagihkan`
-- yang akan masuk tagihan.
select r.name as merchant,
       coalesce(b.app_fee_bearer, 'customer') as penanggung,
       case coalesce(b.app_fee_mode, 'off')
         when 'flat' then 'Rp ' || b.app_fee_flat || ' / transaksi'
         when 'percent' then b.app_fee_percent || '% / transaksi'
         else 'tanpa biaya'
       end as tarif,
       case when coalesce(b.app_fee_bearer, 'customer') = 'split'
            then b.app_fee_customer_percent || '% ke pelanggan'
            else '—' end as bagian,
       -- Contoh untuk pesanan ber-subtotal Rp 50.000.
       coalesce(bagian_pelanggan_biaya(b.resto_id, 50000), 0)
         as pelanggan_lihat,
       coalesce(hitung_biaya_layanan(b.resto_id, 50000), 0) as ditagihkan
  from resto_billing b
  join restaurants r on r.id = b.resto_id
 where b.active = true
 order by 2, 1;
