-- KaataGo — verifikasi merchant, lepas dari paket.
--
-- Dulu gerbangnya membaca `paket is null and trial_until is null`.
-- Paket sudah dibuang dari aplikasi, jadi KaataGo Admin tidak pernah
-- mengisi kolom itu lagi — dan akibatnya SETIAP merchant, termasuk yang
-- sudah disetel lengkap, berhenti di layar "Menunggu Verifikasi"
-- selamanya. Tidak ada yang bisa dilakukan merchant untuk keluar dari
-- sana, dan tidak ada centang apa pun di admin yang membebaskannya.
--
-- Penandanya sekarang kolomnya sendiri, tanpa kaitan dengan paket.
--
-- Kenapa kolom baru dan bukan kolom yang sudah ada: tidak satu pun yang
-- bisa dipakai. `resto_billing.active` bawaannya true, dan barisnya
-- dibuat otomatis oleh trg_seed_resto_billing saat merchant mendaftar —
-- jadi baris yang ada maupun active=true sama-sama TIDAK membedakan
-- "sudah diperiksa KaataGo" dari "baru saja mendaftar sendiri".
-- `restaurants.active` juga bawaannya true, dan ia saklar penangguhan,
-- bukan verifikasi.
--
-- Jalankan sekali:
--   supabase db query --linked -f supabase/verifikasi_merchant.sql

begin;

alter table resto_billing
  add column if not exists diverifikasi boolean not null default false;

comment on column resto_billing.diverifikasi is
  'Dicentang KaataGo Admin setelah merchant diperiksa. Tanpa ini '
  'merchant berhenti di layar Menunggu Verifikasi. Tidak ada kaitan '
  'dengan paket — paket sudah dibuang.';

-- Merchant yang SUDAH disetel tidak boleh ikut terkunci.
--
-- Bawaan false benar untuk pendaftar baru, tapi salah untuk yang sudah
-- ada: mereka sudah diperiksa dan disetel tagihannya jauh sebelum kolom
-- ini lahir. Membiarkannya false berarti memperbaiki bug dengan cara
-- mengunci orang yang hari ini sudah bisa masuk.
update resto_billing set diverifikasi = true where diverifikasi = false;

-- RPC-nya ikut mengembalikan kolom itu.
--
-- Ditambahkan di UJUNG daftar, bukan di tengah: pemanggil yang membaca
-- kolom berdasarkan posisi akan bergeser semuanya kalau disisipkan di
-- tengah, dan pergeseran seperti itu tidak memunculkan galat — ia
-- memunculkan angka yang salah di layar.
drop function if exists resto_billing_state(uuid);
CREATE OR REPLACE FUNCTION public.resto_billing_state(p_resto_id uuid)
 RETURNS TABLE(locked boolean, due_date date, days_left integer, amount bigint, invoice_id text, invoice_status text, monthly_price bigint, billing_day smallint, active boolean, app_fee_mode text, app_fee_flat bigint, app_fee_percent numeric, app_fee_bearer text, app_fee_customer_percent numeric, paket text, trial_until date, next_due_date date, berjalan bigint, diverifikasi boolean)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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

    -- Setelan yang tanggalnya sudah lewat tidak ditampilkan. Ia akan
    -- dihapus pada jalanan berikutnya, tapi di antara keduanya
    -- layarnya menampilkan tanggal di masa lalu sebagai rencana.
    case
      when not coalesce(s.active, false)
        or coalesce(s.app_fee_mode, 'off') = 'off' then null
      when s.next_due_override >= h.ini then s.next_due_override
      else _billing_due_on(s.billing_day, h.ini + 1)
    end,

    case
      when s.resto_id is null then 0::bigint
      else app_fee_belum_ditagih(p_resto_id)
    end,

    -- Dicentang KaataGo Admin setelah merchant diperiksa.
    --
    -- coalesce ke false: merchant tanpa baris resto_billing sama sekali
    -- belum pernah disentuh siapa pun, dan itu justru keadaan yang
    -- paling harus tertahan di layar verifikasi.
    coalesce(s.diverifikasi, false)
  from hari h
  cross join setelan s
  left join tertunggak t on true;
$function$;

commit;
