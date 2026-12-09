-- Akrual dan tagihan berhenti memakai tanggal, dan mulai memakai
-- penanda di pesanannya sendiri.
--
-- Gejalanya: layar merchant menunjukkan Berjalan Rp 5.000, tombol
-- Terbitkan Tagihan menjawab nol, dan setelan tanggal yang disetel
-- admin ikut hilang tanpa penjelasan.
--
-- Tiga sebab berlapis. Dua di kode, satu di datanya.
--
--
-- SATU. Dua jendela yang berbeda soal "hari ini".
--
--   berjalan  : [tanggal tagih bulan ini .. HARI INI]   inklusif
--   tagihan   : [hari ini - 1 bulan .. HARI INI - 1]    eksklusif
--
-- Pada tanggal tagih keduanya tidak pernah bisa sama. Merchant yang
-- transaksinya terjadi pada tanggal tagih itu sendiri melihat Berjalan
-- Rp 5.000 dan tagihan Rp 0. Uangnya tidak hilang — ia tertagih
-- sebulan kemudian — tapi yang membacanya tidak punya cara mengetahui
-- itu, dan yang terlihat adalah tombol yang tidak bekerja.
--
--
-- DUA. Jendelanya dihitung dari aritmetika tanggal tagih, bukan dari
-- apa yang sudah benar-benar ditagihkan.
--
-- Jadi tanggal tagih yang diubah di tengah periode menggeser
-- jendelanya, dan hari-hari antara posisi lama dan baru bisa terlewat
-- atau terhitung dua kali. Begitu juga penerbitan yang terlewat
-- sehari: jendela berikutnya tetap satu bulan, jadi hari yang
-- terlewat itu tidak ditagih oleh siapa pun.
--
-- Perbaikan untuk keduanya: berhenti menanyakan "kapan" sama sekali.
-- Tiap pesanan diberi penanda tagihan mana yang sudah menagihnya, dan
--
--   berjalan = jumlah akrual pesanan yang penandanya masih kosong
--   tagihan  = hal yang sama persis, lalu pesanannya ditandai
--
-- Keduanya satu definisi, jadi tidak ada lagi yang bisa berselisih.
-- Sifat yang mengikutinya:
--
--   * Pada tanggal tagih, tagihannya PERSIS sebesar yang berjalan, dan
--     sesudah terbit berjalan menjadi nol dengan sendirinya.
--   * Pesanan tidak bisa tertagih dua kali — penandanya sudah terisi.
--   * Pesanan tidak bisa terlewat. Tanpa penanda, ia menunggu, berapa
--     lama pun penerbitannya tertunda.
--   * Tanggal tagih hanya menentukan KAPAN ditagih, bukan APA.
--   * Periode tagihannya menjadi keterangan, bukan penentu: ia
--     mencatat rentang pesanan yang sebenarnya ikut di dalamnya.
--
--
-- TIGA. Setelan tanggal terbit hangus walau tidak ada yang terbit.
--
-- Urutannya dulu: cocokkan tanggal, hapus setelannya, baru periksa ada
-- tidaknya biaya. Admin menyetel tanggal, menekan Terbitkan, dibalas
-- "0 tagihan terbentuk", dan setelannya hilang. Untuk mencoba lagi ia
-- harus menyetel ulang sambil menduga apa yang berubah.
--
-- Sekarang dihapus hanya kalau tagihannya benar-benar terbit, atau
-- kalau tanggalnya sudah lewat. Yang kedua tetap perlu: setelan yang
-- menunjuk masa lalu akan ditampilkan sebagai "tagihan berikutnya"
-- selamanya.
--
-- Pencocokannya dilonggarkan ke `>` dari `<>`: dengan `<>`, jalanan
-- yang terlewat sehari membuat setelannya tidak pernah cocok lagi.

-- ── Penanda ────────────────────────────────────────────────────────

alter table orders
  add column if not exists app_fee_invoice_id text
  references billing_invoices(id) on delete set null;

create index if not exists orders_app_fee_belum_idx
  on orders (resto_id)
  where app_fee_invoice_id is null and coalesce(app_fee_accrued, 0) > 0;

-- `on delete set null`, bukan cascade: menghapus tagihan berarti
-- tagihan itu tidak pernah ada, jadi pesanannya kembali menunggu
-- ditagih. Itu juga satu-satunya cara memperbaiki tagihan yang
-- terbit keliru — hapus, lalu terbitkan lagi.
--
-- Tagihan yang DIBATALKAN tidak melepaskan penandanya. Membatalkan
-- adalah keputusan untuk tidak menagihnya; menagihnya ulang bulan
-- depan membatalkan keputusan itu tanpa ada yang memutuskannya.

-- ── Backfill ───────────────────────────────────────────────────────
--
-- Pesanan yang tanggalnya jatuh di dalam periode sebuah tagihan yang
-- sudah terbit dianggap sudah tertagih. Tanpa ini, jalanan pertama
-- akan menagih ulang seluruh riwayat.
--
-- DUA JENIS TAGIHAN SENGAJA DIKECUALIKAN:
--
--   `%-langganan`  tagihan langganan bulanan dari model lama. Ia
--                  menagih harga paket, bukan biaya per transaksi,
--                  dan periodenya sebagian menjangkau ke depan —
--                  sampai 28 Desember. Menghitungnya sebagai
--                  "sudah menagih" berarti biaya per transaksi
--                  sepanjang periode itu tidak pernah ditagih oleh
--                  siapa pun.
--
--   `INV-UJI%`     tagihan uji webhook Midtrans. Bukan uang.
--
-- Inilah yang membuat seluruh akrual terbaca nol: periode tagihan
-- lama menelan semuanya.

update orders o
   set app_fee_invoice_id = i.id
  from billing_invoices i
 where i.resto_id = o.resto_id
   and o.app_fee_invoice_id is null
   and coalesce(o.app_fee_accrued, 0) > 0
   and i.id not like '%-langganan'
   and i.id not like 'INV-UJI%'
   and (o.created_at at time zone 'Asia/Jakarta')::date
         between i.period_start and i.period_end;

-- ── Satu definisi akrual ───────────────────────────────────────────

create or replace function app_fee_belum_ditagih(p_resto_id uuid)
returns bigint
language sql
stable
security definer
set search_path to public
as $$
  select coalesce(sum(o.app_fee_accrued), 0)::bigint
    from orders o
   where o.resto_id = p_resto_id
     and o.payment_status = 'paid'
     and coalesce(o.app_fee_accrued, 0) > 0
     and o.app_fee_invoice_id is null;
$$;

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
stable
security definer
set search_path to public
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
    end
  from hari h
  cross join setelan s
  left join tertunggak t on true;
$function$;

-- ── Penerbitan ─────────────────────────────────────────────────────

create or replace function generate_billing_invoices()
returns integer
language plpgsql
security definer
set search_path to public
as $function$
declare
  v_count integer := 0;
  b record;
  v_ini date := hari_ini_wib();
  v_hari integer := extract(day from v_ini)::integer;
  v_jumlah bigint;
  v_mulai date;
  v_akhir date;
  v_id text;
  v_pakai_setelan boolean;
  v_terbit boolean;
begin
  for b in
    select * from resto_billing
    where active = true and app_fee_mode <> 'off'
  loop
    v_pakai_setelan := b.next_due_override is not null;

    if v_pakai_setelan then
      continue when b.next_due_override > v_ini;
    else
      continue when b.billing_day <> v_hari;
    end if;

    v_jumlah := app_fee_belum_ditagih(b.resto_id);
    v_terbit := false;

    -- Dikosongkan tiap putaran. Variabel yang hidup sepanjang loop
    -- membawa nilai merchant sebelumnya, dan yang terjadi kalau
    -- insert-nya bentrok: pesanan merchant ini ditandai dengan nomor
    -- tagihan merchant lain.
    v_id := null;

    if v_jumlah > 0 then
      -- Periodenya dibaca dari pesanannya, bukan ditebak dari
      -- tanggal tagih: yang tertulis di tagihan jadi rentang yang
      -- benar-benar ada di dalamnya.
      select min((o.created_at at time zone 'Asia/Jakarta')::date),
             max((o.created_at at time zone 'Asia/Jakarta')::date)
        into v_mulai, v_akhir
        from orders o
       where o.resto_id = b.resto_id
         and o.payment_status = 'paid'
         and coalesce(o.app_fee_accrued, 0) > 0
         and o.app_fee_invoice_id is null;

      insert into billing_invoices (
        id, resto_id, period_start, period_end, due_date, amount
      ) values (
        _nomor_tagihan(b.resto_id, v_mulai),
        b.resto_id, v_mulai, v_akhir, v_ini + b.term_days, v_jumlah
      )
      on conflict (resto_id, period_start) do nothing
      returning id into v_id;

      if v_id is not null then
        -- Penandanya dipasang di transaksi yang sama dengan
        -- tagihannya. Tagihan yang terbit tanpa pesanannya tertandai
        -- akan ditagih ulang bulan depan, dan yang menemukannya
        -- adalah merchant yang membayar dua kali.
        update orders o
           set app_fee_invoice_id = v_id
         where o.resto_id = b.resto_id
           and o.payment_status = 'paid'
           and coalesce(o.app_fee_accrued, 0) > 0
           and o.app_fee_invoice_id is null;

        v_terbit := true;
        v_count := v_count + 1;
      end if;
    end if;

    if v_pakai_setelan and (v_terbit or b.next_due_override < v_ini) then
      update resto_billing
         set next_due_override = null
       where resto_id = b.resto_id;
    end if;
  end loop;
  return v_count;
end;
$function$;

-- ── Bukti ──────────────────────────────────────────────────────────
--
-- `berjalan` dan `akan_ditagih` HARUS sama. Keduanya kini satu
-- fungsi, jadi selisih apa pun berarti perbaikannya tidak terpasang.

select
  r.name,
  b.billing_day as tanggal_tagih,
  b.next_due_override as disetel_admin,
  app_fee_belum_ditagih(b.resto_id) as akan_ditagih,
  (select s.berjalan from resto_billing_state(b.resto_id) s) as berjalan,
  (select s.next_due_date from resto_billing_state(b.resto_id) s)
    as tagihan_berikutnya,
  (select count(*) from orders o
    where o.resto_id = b.resto_id
      and o.payment_status = 'paid'
      and coalesce(o.app_fee_accrued, 0) > 0
      and o.app_fee_invoice_id is null) as pesanan_menunggu
from resto_billing b
join restaurants r on r.id = b.resto_id
where b.active and b.app_fee_mode <> 'off'
order by r.name;
