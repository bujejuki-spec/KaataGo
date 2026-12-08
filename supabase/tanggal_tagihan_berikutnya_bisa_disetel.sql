-- KaataGo — tanggal tagihan berikutnya bisa disetel KaataGo Admin.
--
-- Aman diulang. Jalankan SESUDAH billing_pakai_tanggal_wib.sql.
--
-- ── Yang diminta ─────────────────────────────────────────────────────
--
-- Tanggal tagihan berikutnya ditampilkan saat menyetel tanggal tagih,
-- dan bisa diubah.
--
-- ── Bentuknya: sekali pakai, bukan tanggal tetap kedua ───────────────
--
-- Yang disetel adalah tanggal terbit BERIKUTNYA saja. Sesudah
-- tagihannya terbit, setelannya terhapus sendiri dan siklusnya kembali
-- mengikuti `billing_day`.
--
-- Alternatifnya -- menjadikannya tanggal tetap yang menimpa
-- `billing_day` -- berarti dua sumber kebenaran untuk satu hal, dan
-- yang kedua tidak pernah terlihat oleh siapa pun yang membaca
-- `billing_day` saja. Merchant yang tagihannya terbit di tanggal yang
-- tidak tertulis di mana pun tidak punya cara menebak kenapa.
--
-- Dipakai untuk menggeser sekali: merchant yang baru bergabung di
-- tengah bulan, atau yang periodenya perlu dipotong karena perubahan
-- tarif. Keduanya memang kejadian sekali, bukan aturan baru.
--
-- ── Yang sengaja TIDAK dilakukan ─────────────────────────────────────
--
-- Tidak ada pemeriksaan bahwa tanggalnya di masa depan. Menyetelnya ke
-- hari ini adalah cara yang sah untuk menerbitkan tagihan hari ini juga
-- lewat cron, dan melarangnya berarti melarang satu-satunya penggunaan
-- yang paling masuk akal pada hari penyetelannya sendiri.

alter table resto_billing
  add column if not exists next_due_override date;

comment on column resto_billing.next_due_override is
  'Tanggal terbit tagihan BERIKUTNYA, sekali pakai. Terhapus sendiri '
  'sesudah tagihannya terbit, lalu siklusnya kembali ke billing_day.';

-- ── Keadaan yang dibaca aplikasi ─────────────────────────────────────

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
    coalesce(s.app_fee_mode, 'off'),
    coalesce(s.app_fee_flat, 0),
    coalesce(s.app_fee_percent, 0),
    coalesce(s.app_fee_bearer, 'customer'),
    coalesce(s.app_fee_customer_percent, 50),
    s.paket,
    s.trial_until,

    -- Setelan sekali pakai lebih dulu; kalau tidak ada, kemunculan
    -- tanggal tagih berikutnya SESUDAH hari ini.
    case
      when not coalesce(s.active, false)
        or coalesce(s.app_fee_mode, 'off') = 'off' then null
      else coalesce(s.next_due_override,
                    _billing_due_on(s.billing_day, h.ini + 1))
    end,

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

-- ── Penerbitan ───────────────────────────────────────────────────────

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
  v_pakai_setelan boolean;
begin
  for b in
    select * from resto_billing
    where active = true and app_fee_mode <> 'off'
  loop
    v_pakai_setelan := b.next_due_override is not null;

    -- Setelan sekali pakai MENGGANTIKAN tanggal tagih, tidak
    -- menambahinya: selama ia ada, tanggal tagih tidak menerbitkan apa
    -- pun. Kalau keduanya sama-sama berlaku, menggesernya ke depan
    -- justru menerbitkan dua tagihan -- yang digeser, dan yang asli.
    if v_pakai_setelan then
      continue when b.next_due_override <> v_ini;
    else
      continue when b.billing_day <> v_hari;
    end if;

    v_akhir := v_ini - interval '1 day';
    v_mulai := (v_ini - interval '1 month')::date;
    v_due   := v_ini + b.term_days;
    v_jumlah := app_fee_terkumpul(b.resto_id, v_mulai, v_akhir);

    -- Setelannya dihapus walau tidak ada yang ditagihkan.
    --
    -- Kalau tidak, ia tertinggal menunjuk tanggal yang sudah lewat,
    -- dan layar menampilkan tanggal di masa lalu sebagai "tagihan
    -- berikutnya" -- selamanya, karena tanggal itu tidak akan datang
    -- lagi.
    if v_pakai_setelan then
      update resto_billing
         set next_due_override = null
       where resto_id = b.resto_id;
    end if;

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

-- ── Pembuktian ───────────────────────────────────────────────────────

select r.name,
       rb.billing_day        as tanggal_tagih,
       rb.next_due_override  as disetel_admin,
       s.next_due_date       as tagihan_berikutnya,
       s.berjalan            as biaya_berjalan
  from resto_billing rb
  join restaurants r on r.id = rb.resto_id
  cross join lateral resto_billing_state(rb.resto_id) s
 where rb.active and rb.app_fee_mode <> 'off'
 order by r.name;
