-- KaataGo — penagihan memakai tanggal Jakarta, bukan tanggal server.
--
-- Aman diulang.
--
-- ── Yang dilaporkan ──────────────────────────────────────────────────
--
-- Dua transaksi masuk, tapi "Biaya Bulan Ini" tetap Rp 0, dan
-- menerbitkan tagihan juga menghasilkan nol.
--
-- ── Sebabnya ─────────────────────────────────────────────────────────
--
-- Server berjalan di UTC. Jakarta tujuh jam di depannya, jadi setiap
-- hari antara pukul 00:00 dan 07:00 WIB, `current_date` di database
-- masih menunjuk tanggal KEMARIN menurut orang yang memakainya.
--
-- Pesanan tidak ikut keliru: `app_fee_terkumpul` sudah mengelompokkan
-- pesanan dengan `at time zone 'Asia/Jakarta'`, dan itu benar. Yang
-- keliru jendela waktunya, yang dihitung dari `current_date`. Jadi
-- pada jam-jam itu keduanya memakai kalender yang berbeda:
--
--   pesanan pukul 02:46 WIB  -> tanggal 9 (Jakarta)
--   jendela berakhir di      -> tanggal 8 (UTC)
--
-- Biayanya terkumpul dengan benar di kolomnya, lalu jatuh di luar
-- jendela yang mencarinya. Yang terlihat merchant: transaksi yang baru
-- saja dia layani tidak menambah apa pun.
--
-- `generate_billing_invoices` kena lebih keras. Ia hanya bekerja pada
-- tanggal terbitnya sendiri:
--
--   continue when b.billing_day <> extract(day from current_date)
--
-- Merchant bertanggal tagih 9 yang menerbitkan tagihan pukul 02:46 WIB
-- dibandingkan dengan tanggal 8, tidak pernah cocok, dan fungsinya
-- mengembalikan nol tanpa satu pun pesan. Tujuh jam setiap hari ketika
-- penerbitan tagihan diam-diam tidak bisa dilakukan.
--
-- ── Yang juga ikut lurus ─────────────────────────────────────────────
--
-- Tanggal tagihan berikutnya. Rumusnya sudah benar -- kemunculan
-- berikutnya SESUDAH hari ini -- tapi "hari ini"-nya yang salah:
--
--   hari ini 9 Des, tanggal tagih 9   -> 9 Jan   (bukan 9 Des hari ini)
--   hari ini 9 Des, tanggal tagih 10  -> 10 Des  (belum lewat)
--   hari ini 9 Des, tanggal tagih 8   -> 8 Jan   (sudah lewat)
--
-- Dengan tanggal server, pada jam-jam itu ketiganya mundur sehari.
--
-- ── Kenapa pembantunya, bukan menebar `at time zone` ─────────────────
--
-- Satu nama yang dibaca "hari ini menurut orang yang memakainya".
-- Yang ditebar akan tertinggal satu per satu saat fungsinya ditambah,
-- dan kekeliruannya hanya muncul tujuh jam sehari -- jam ketika tidak
-- ada yang sedang memeriksa.

create or replace function hari_ini_wib()
returns date
language sql
stable
set search_path to 'public'
as $$
  select (now() at time zone 'Asia/Jakarta')::date;
$$;

comment on function hari_ini_wib() is
  'Hari ini menurut Asia/Jakarta. Dipakai seluruh penagihan: server '
  'berjalan di UTC, jadi current_date menunjuk tanggal kemarin antara '
  'pukul 00:00 dan 07:00 WIB.';

-- ── Periode berjalan, penguncian, dan tanggal tagihan berikutnya ─────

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
stable security definer
set search_path to 'public'
as $function$
  with hari as (select hari_ini_wib() as ini),
  setelan as (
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
      and h.ini > t.due_date + s.grace_days,
      false
    ),
    t.due_date,
    (t.due_date - h.ini)::integer,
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
    -- penuh yang akan ditagihkan kepadanya -- bukan bagian yang
    -- dipungutnya dari pelanggan.
    coalesce(s.app_fee_mode, 'off'),
    coalesce(s.app_fee_flat, 0),
    coalesce(s.app_fee_percent, 0),
    coalesce(s.app_fee_bearer, 'customer'),
    coalesce(s.app_fee_customer_percent, 50),
    s.paket,
    s.trial_until,

    -- Kemunculan tanggal tagih berikutnya SESUDAH hari ini. Tanggal
    -- tagih yang jatuh tepat hari ini sudah lewat untuk periode ini.
    case
      when not coalesce(s.active, false)
        or coalesce(s.app_fee_mode, 'off') = 'off' then null
      else _billing_due_on(s.billing_day, h.ini + 1)
    end,

    -- Periode berjalan: dari tanggal terbit terakhir sampai hari ini.
    --
    -- Tanggal terbitnya sendiri IKUT, dan itu yang membuatnya bersambung
    -- rapat dengan periode yang sudah ditutup -- yang berakhir sehari
    -- sebelum tanggal terbit.
    case
      when s.resto_id is null then 0::bigint
      else app_fee_terkumpul(
        p_resto_id,
        case
          when h.ini >= _billing_day_in_month(s.billing_day, h.ini)
            then _billing_day_in_month(s.billing_day, h.ini)
          else _billing_day_in_month(
                 s.billing_day,
                 (date_trunc('month', h.ini) - interval '1 month')::date)
        end,
        h.ini)
    end
  from hari h
  cross join setelan s
  left join tertunggak t on true;
$function$;

-- ── Penerbitan tagihan ───────────────────────────────────────────────

create or replace function generate_billing_invoices()
returns integer
language plpgsql
security definer
set search_path to 'public'
as $function$
declare
  v_count integer := 0;
  b record;
  v_ini date := hari_ini_wib();
  v_hari integer := extract(day from v_ini)::integer;
  v_mulai date;
  v_akhir date;
  v_due date;
  v_jumlah bigint;
begin
  for b in
    select * from resto_billing
    where active = true and app_fee_mode <> 'off'
  loop
    -- Hanya pada tanggal terbitnya sendiri.
    continue when b.billing_day <> v_hari;

    v_akhir := v_ini - interval '1 day';
    v_mulai := (v_ini - interval '1 month')::date;
    v_due   := v_ini + b.term_days;
    v_jumlah := app_fee_terkumpul(b.resto_id, v_mulai, v_akhir);

    continue when v_jumlah <= 0;

    insert into billing_invoices (
      id, resto_id, period_start, period_end, due_date, amount
    ) values (
      _nomor_tagihan(b.resto_id, v_mulai),
      b.resto_id, v_mulai, v_akhir, v_due, v_jumlah
    )
    on conflict (resto_id, period_start) do nothing;

    if found then
      v_count := v_count + 1;
    end if;
  end loop;
  return v_count;
end;
$function$;

-- ── Masa berlaku diskon langganan ────────────────────────────────────
--
-- Diskon yang mulai berlaku hari ini seharusnya berlaku sejak pukul
-- 00:00 WIB, bukan pukul 07:00.

create or replace function _best_billing_discount(p_resto_id uuid, p_price bigint)
returns table(id text, name text, amount bigint)
language sql
stable
set search_path to 'public'
as $function$
  select d.id, d.name,
    least(
      case when d.kind = 'percent' then p_price * d.value / 100 else d.value end,
      p_price
    )::bigint as amount
  from billing_discounts d
  where d.active
    and (d.starts_on is null or d.starts_on <= hari_ini_wib())
    and (d.ends_on is null or d.ends_on >= hari_ini_wib())
    and d.resto_ids ? p_resto_id::text
  order by amount desc
  limit 1;
$function$;

-- ── Pembuktian ───────────────────────────────────────────────────────
--
-- Dijalankan apa adanya pada jam berapa pun. Kalau dijalankan antara
-- 00:00 dan 07:00 WIB, kolom `beda_hari` akan true -- dan di situlah
-- bug ini hidup.

select
  current_date                             as tanggal_server_utc,
  hari_ini_wib()                           as tanggal_jakarta,
  current_date <> hari_ini_wib()           as beda_hari;

-- Biaya berjalan untuk tiap merchant yang penagihannya menyala.
select r.name,
       s.billing_day   as tanggal_tagih,
       s.berjalan      as biaya_berjalan,
       s.next_due_date as tagihan_berikutnya
  from resto_billing rb
  join restaurants r on r.id = rb.resto_id
  cross join lateral resto_billing_state(rb.resto_id) s
 where rb.active and rb.app_fee_mode <> 'off'
 order by r.name;
