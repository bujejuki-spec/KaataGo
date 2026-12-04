-- KaataGo — billing per transaksi, menggantikan langganan bulanan.
--
-- Jalankan SETELAH billing.sql, billing_due_day.sql, tagihan_ikut_tanggal.sql
-- dan tax_and_service.sql. Aman diulang.
--
-- ── Apa yang berubah ────────────────────────────────────────────────────
--
-- Dulu: merchant memilih paket, paket punya harga bulanan, dan tagihan
-- tiap bulan berisi harga itu — sama besarnya entah restonya ramai atau
-- kosong.
--
-- Sekarang: tiap pesanan yang LUNAS menanggung Biaya Layanan Aplikasi,
-- besarnya Rp tetap atau persen dari subtotal, disetel KaataGo Admin per
-- merchant. Tagihan bulanannya adalah JUMLAH biaya itu selama satu
-- periode. Merchant yang sebulan tidak berjualan tidak ditagih apa pun.
--
-- ── Yang menanggung biayanya: pelanggan ────────────────────────────────
--
-- Biaya ini DITAMBAHKAN ke total yang dibayar pelanggan, bukan dipotong
-- dari pendapatan merchant. Merchant menampung uangnya sepanjang bulan,
-- lalu menyerahkannya ke KaataGo lewat tagihan.
--
-- Akibatnya yang harus diingat: uang itu BUKAN pendapatan merchant sejak
-- hari ia diterima. Ia dijurnal ke akun sendiri (payment_method
-- 'app_fee'), sama seperti PPN dan Biaya Service yang juga bukan
-- pendapatan — dan kalau dibukukan sebagai pemasukan, laporan laba
-- merchant naik palsu tiap bulan lalu jatuh sekali saat tagihannya
-- dibayar.
--
-- Satu INVARIAN LAMA PECAH di sini, dan itu disengaja:
--
--     dulu:     base + service + ppn           = total
--     sekarang: base + service + ppn + app_fee = total
--
-- Tiap tempat yang menghitung subtotal dengan mengurangi total harus
-- ikut mengurangi app_fee. Yang lupa akan menampilkan subtotal yang
-- kelebihan sebesar biaya layanan — tidak ada galat, cuma angka yang
-- salah di struk.
--
-- ── Kenapa dihitung server, bukan dikirim aplikasi ─────────────────────
--
-- Ini pendapatan KaataGo. Kalau nilainya dipercaya dari apa yang dikirim
-- aplikasi, siapa pun yang bisa memanggil API dengan token merchant bisa
-- mengirim nol — dan tagihannya ikut nol, tanpa satu pun galat yang
-- tercatat. Jadi pemicu di bawah MENIMPA apa pun yang dikirim, dihitung
-- dari setelan di tabel ini dan dari `base_amount` barisnya sendiri.
--
-- Aplikasi tetap menghitung angka yang sama untuk DITAMPILKAN di
-- checkout dan struk. Rumusnya harus sama persis; `test/biaya_layanan_
-- aplikasi_test.dart` menjaganya.

begin;

-- ─────────────────────────────────────────────────────────────────────
-- 1. Setelan tarif per merchant
-- ─────────────────────────────────────────────────────────────────────

-- 'off'     → tidak ada biaya layanan. Ini bawaannya: merchant yang
--             belum disepakati tarifnya tidak boleh diam-diam mulai
--             memungut dari pelanggannya.
-- 'flat'    → Rp tetap per pesanan lunas.
-- 'percent' → persen dari subtotal pesanan.
alter table resto_billing add column if not exists app_fee_mode text
  not null default 'off';

alter table resto_billing drop constraint if exists resto_billing_app_fee_mode_check;
alter table resto_billing add constraint resto_billing_app_fee_mode_check
  check (app_fee_mode in ('off', 'flat', 'percent'));

-- Rupiah per pesanan, dipakai saat mode 'flat'.
alter table resto_billing add column if not exists app_fee_flat bigint
  not null default 0 check (app_fee_flat >= 0);

-- Persen dari subtotal, dipakai saat mode 'percent'.
--
-- Dibatasi 100: tarif di atas itu membuat biaya layanan lebih besar
-- daripada makanannya, dan yang pertama melihatnya adalah pelanggan di
-- meja — bukan kita.
alter table resto_billing add column if not exists app_fee_percent numeric(6,3)
  not null default 0 check (app_fee_percent >= 0 and app_fee_percent <= 100);

-- Berapa hari sesudah tagihan diterbitkan sampai jatuh temponya.
--
-- ── `billing_day` berubah artinya di sini ──────────────────────────────
--
-- Dulu `billing_day` adalah TANGGAL JATUH TEMPO, dan tagihannya terbit
-- tujuh hari sebelumnya. Itu tidak bisa dipakai untuk billing per
-- transaksi: periode yang ditagih harus sudah TUTUP saat tagihannya
-- dihitung, sementara cara lama menerbitkan tagihan untuk periode yang
-- masih berjalan enam hari lagi. Tagihannya akan selalu kurang dari
-- pemakaian sebenarnya, tiap bulan, tanpa ada yang menyadarinya.
--
-- Sekarang `billing_day` adalah TANGGAL TAGIHAN DITERBITKAN, periodenya
-- adalah satu bulan penuh yang berakhir sehari sebelumnya, dan jatuh
-- temponya terbit + `term_days`.
alter table resto_billing add column if not exists term_days smallint
  not null default 7 check (term_days between 1 and 60);

-- Harga bulanan ditinggalkan, tidak dibuang.
--
-- Kolomnya dipertahankan karena tagihan yang sudah terbit mengacu pada
-- angka itu, dan menghapusnya berarti riwayat tagihan merchant berubah
-- arti di belakang. Yang berubah: tidak ada lagi yang MEMBACA-nya untuk
-- menerbitkan tagihan baru.
comment on column resto_billing.monthly_price is
  'Ditinggalkan. Billing sekarang per transaksi — lihat app_fee_mode. '
  'Dipertahankan untuk membaca riwayat tagihan lama.';

commit;

-- ─────────────────────────────────────────────────────────────────────
-- 2. Biaya layanan menempel di pesanannya
-- ─────────────────────────────────────────────────────────────────────

begin;

-- Disimpan di barisnya, bukan dihitung ulang dari setelan.
--
-- Tarifnya bisa berubah bulan depan; struk yang dicetak ulang dan
-- tagihan yang sudah terbit harus tetap menyebut angka yang waktu itu
-- benar-benar dipungut. Tarif yang dibaca ulang saat dilihat membuat
-- tagihan lama berubah sendiri setiap tarifnya disetel.
alter table orders add column if not exists app_fee_amount integer;

create index if not exists idx_orders_app_fee
  on orders (resto_id, created_at)
  where payment_status = 'paid' and coalesce(app_fee_amount, 0) > 0;

-- Akun jurnal untuk biaya yang ditampung, sejajar dengan 'ppn' dan
-- 'service' — uang yang dipegang merchant tapi bukan miliknya.
alter table gl_accounts drop constraint if exists gl_accounts_payment_method_check;
alter table gl_accounts add constraint gl_accounts_payment_method_check
  check (
    payment_method in
    ('cash', 'qris', 'qris_static', 'transfer', 'petty_cash',
     'income_aggregate', 'total_balance',
     'ppn', 'service', 'app_fee',
     'suspense', 'suspense_petty', 'gateway_fee', 'discount',
     'subscription', 'subscription_discount', 'voucher', 'voucher_redeem',
     'capital', 'cash_variance', 'other_income',
     'cash_pickup', 'company_cash', 'company_bank', 'opening_balance'));

commit;

-- ─────────────────────────────────────────────────────────────────────
-- 3. Perhitungannya, di server
-- ─────────────────────────────────────────────────────────────────────

begin;

-- Biaya layanan untuk satu subtotal, menurut setelan sebuah resto.
--
-- Dibulatkan dengan `round`, cara yang sama dengan kalkulator di
-- aplikasi. Dua pembulatan berbeda menghasilkan selisih satu rupiah
-- antara angka di layar pelanggan dan angka yang ditagihkan — dan
-- selisih satu rupiah yang tidak bisa dijelaskan lebih merusak
-- kepercayaan daripada biaya yang besar tapi konsisten.
create or replace function hitung_biaya_layanan(p_resto_id uuid, p_subtotal integer)
returns integer
language sql
stable
security definer
set search_path = public
as $$
  select case b.app_fee_mode
    when 'flat' then b.app_fee_flat::integer
    when 'percent' then round(greatest(p_subtotal, 0) * b.app_fee_percent / 100)::integer
    else 0
  end
  from resto_billing b
  where b.resto_id = p_resto_id
    and b.active = true;
$$;

-- Menimpa nilai yang dikirim aplikasi, dan merapikan totalnya.
--
-- BEFORE INSERT, bukan sesudah: jurnal pesanan lunas berjalan AFTER, dan
-- ia membaca kolom ini. Dihitung sesudahnya, yang terjurnal adalah nilai
-- yang dikirim aplikasi — yaitu nilai yang justru tidak dipercaya.
--
-- ── Kenapa `total` ikut disesuaikan ────────────────────────────────────
--
-- Biaya ini ada DI DALAM total yang dibayar pelanggan. Aplikasi sudah
-- memasukkannya saat mengirim, jadi biasanya selisihnya nol dan baris
-- ini tidak mengubah apa pun.
--
-- Yang tidak biasa: perangkat yang belum tahu tarifnya — baru dipasang,
-- sedang offline saat tarifnya disetel, atau versi lama — mengirim total
-- TANPA biaya itu. Dibiarkan, barisnya jadi tidak konsisten:
-- `base + service + ppn + app_fee` tidak lagi sama dengan `total`,
-- struk yang dicetak ulang dari server menampilkan rincian yang tidak
-- menjumlah, dan tagihan bulanan memuat biaya yang tidak pernah
-- dipungut dari siapa pun.
--
-- Jadi selisihnya ditambahkan ke total. Akibat yang harus diakui: pada
-- pesanan itu, uang yang diterima kasir kurang sebesar biaya layanan,
-- sementara barisnya tetap benar secara aritmetika. Itu pilihan yang
-- paling kecil kerugiannya di antara tiga yang buruk — yang lain
-- kehilangan pendapatan KaataGo diam-diam, atau meninggalkan baris
-- yang angkanya tidak bisa dijumlahkan selamanya.
--
-- Supaya keadaan itu jarang, aplikasi menyimpan tarif terakhir yang
-- diketahuinya di perangkat — lihat `TarifLayananRepository`.
create or replace function set_order_app_fee()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_dikirim integer := coalesce(new.app_fee_amount, 0);
  v_benar integer;
begin
  v_benar := coalesce(
    hitung_biaya_layanan(new.resto_id,
                         coalesce(new.base_amount, new.total)),
    0);

  new.app_fee_amount := v_benar;
  if v_benar <> v_dikirim then
    new.total := new.total + (v_benar - v_dikirim);
  end if;
  return new;
end;
$$;

drop trigger if exists trg_set_order_app_fee on orders;
create trigger trg_set_order_app_fee
  before insert on orders
  for each row execute function set_order_app_fee();

-- Tarif yang berlaku, dibaca siapa pun.
--
-- `resto_billing` hanya boleh dibaca owner, admin, dan finance — dan
-- itu benar: isinya kesepakatan harga antara KaataGo dan merchant.
-- Tapi yang perlu MENAMPILKAN biaya ini di layar adalah kasir dan
-- pelanggan yang memindai QR di meja, dan pelanggan itu bahkan tidak
-- masuk akun.
--
-- Tanpa pintu ini, biaya layanan akan muncul di total yang harus
-- dibayar tanpa satu pun baris yang menjelaskannya — pelanggan melihat
-- angka yang tidak bisa dia cocokkan dengan daftar pesanannya, dan
-- kasir tidak punya jawaban saat ditanya.
--
-- Yang dibuka hanya tarifnya, bukan seluruh barisnya: jatuh tempo,
-- tunggakan, dan catatan KaataGo tetap tertutup.
create or replace function tarif_layanan_aplikasi(p_resto_id uuid)
returns table (mode text, flat bigint, persen numeric)
language sql
stable
security definer
set search_path = public
as $$
  select
    case when b.active then b.app_fee_mode else 'off' end,
    b.app_fee_flat,
    b.app_fee_percent
  from resto_billing b
  where b.resto_id = p_resto_id;
$$;

grant execute on function tarif_layanan_aplikasi(uuid) to anon, authenticated;
grant execute on function hitung_biaya_layanan(uuid, integer) to anon, authenticated;

commit;

-- ─────────────────────────────────────────────────────────────────────
-- 4. Biaya layanan masuk jurnal
-- ─────────────────────────────────────────────────────────────────────

begin;

create or replace function log_order_paid_journal()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_gl record;
  v_ppn_gl record;
  v_service_gl record;
  v_app_gl record;
  v_now timestamptz := now();
  v_date date;
  v_time time;
  v_method text;
  v_ref text;
  v_base integer;
begin
  if new.payment_status <> 'paid' then
    return new;
  end if;

  v_date := (v_now at time zone 'Asia/Jakarta')::date;
  v_time := (v_now at time zone 'Asia/Jakarta')::time;
  v_ref := upper(substr(new.id::text, 1, 8));
  v_base := coalesce(new.base_amount, new.total);

  v_method := _normalize_payment_method(new.source, new.payment_method);
  select * into v_gl from _gl_account_for(new.resto_id, v_method);
  if v_gl.gl_code is not null and v_gl.gl_code <> '' then
    insert into gl_journal_entries (
      resto_id, entry_date, entry_time, gl_code, gl_name,
      reference_type, reference_id, amount, entry_type, description
    ) values (
      new.resto_id, v_date, v_time, v_gl.gl_code, v_gl.gl_name,
      'order', new.id::text, v_base, 'credit',
      'Pemasukan pesanan #' || v_ref
    );
  end if;

  if coalesce(new.service_amount, 0) > 0 then
    select * into v_service_gl from _gl_account_for(new.resto_id, 'service');
    if v_service_gl.gl_code is not null and v_service_gl.gl_code <> '' then
      insert into gl_journal_entries (
        resto_id, entry_date, entry_time, gl_code, gl_name,
        reference_type, reference_id, amount, entry_type, description
      ) values (
        new.resto_id, v_date, v_time, v_service_gl.gl_code, v_service_gl.gl_name,
        'order', new.id::text, new.service_amount, 'credit',
        'Biaya service pesanan #' || v_ref
      );
    end if;
  end if;

  if coalesce(new.ppn_amount, 0) > 0 then
    select * into v_ppn_gl from _gl_account_for(new.resto_id, 'ppn');
    if v_ppn_gl.gl_code is not null and v_ppn_gl.gl_code <> '' then
      insert into gl_journal_entries (
        resto_id, entry_date, entry_time, gl_code, gl_name,
        reference_type, reference_id, amount, entry_type, description
      ) values (
        new.resto_id, v_date, v_time, v_ppn_gl.gl_code, v_ppn_gl.gl_name,
        'order', new.id::text, new.ppn_amount, 'credit',
        'PPN pesanan #' || v_ref
      );
    end if;
  end if;

  -- Biaya Layanan Aplikasi: uang KaataGo yang sedang dipegang merchant.
  if coalesce(new.app_fee_amount, 0) > 0 then
    select * into v_app_gl from _gl_account_for(new.resto_id, 'app_fee');
    if v_app_gl.gl_code is not null and v_app_gl.gl_code <> '' then
      insert into gl_journal_entries (
        resto_id, entry_date, entry_time, gl_code, gl_name,
        reference_type, reference_id, amount, entry_type, description
      ) values (
        new.resto_id, v_date, v_time, v_app_gl.gl_code, v_app_gl.gl_name,
        'order', new.id::text, new.app_fee_amount, 'credit',
        'Biaya layanan aplikasi pesanan #' || v_ref
      );
    end if;
  end if;

  return new;
end;
$$;

commit;

-- ─────────────────────────────────────────────────────────────────────
-- 5. Akumulasi dan penerbitan tagihan
-- ─────────────────────────────────────────────────────────────────────

begin;

-- Jumlah biaya layanan dari pesanan LUNAS dalam satu rentang tanggal.
--
-- Hanya yang lunas. Pesanan yang dibatalkan, kedaluwarsa, atau belum
-- dibayar tidak dihitung: menagih merchant atas uang yang tidak pernah
-- masuk ke lacinya adalah tagihan yang akan dia bantah, dan dia benar.
--
-- Tanggalnya dibaca di zona Jakarta. Dihitung di UTC, penjualan pukul
-- 23.30 WIB tanggal 31 jatuh ke periode bulan berikutnya — dan tiap
-- tutup bulan menggeser beberapa transaksi ke tagihan yang salah.
create or replace function app_fee_terkumpul(
  p_resto_id uuid, p_dari date, p_sampai date)
returns bigint
language sql
stable
security definer
set search_path = public
as $$
  select coalesce(sum(o.app_fee_amount), 0)::bigint
  from orders o
  where o.resto_id = p_resto_id
    and o.payment_status = 'paid'
    and coalesce(o.app_fee_amount, 0) > 0
    and (o.created_at at time zone 'Asia/Jakarta')::date between p_dari and p_sampai;
$$;

-- Menerbitkan tagihan pada tanggal terbitnya, untuk periode yang sudah
-- TUTUP.
--
-- Periodenya satu bulan penuh yang berakhir sehari sebelum tanggal
-- terbit. Tagihan nol tidak diterbitkan: merchant yang sebulan tidak
-- berjualan tidak perlu menerima tagihan Rp 0, dan tagihan Rp 0 yang
-- menggantung tak terbayar akan mengunci restonya.
create or replace function generate_billing_invoices()
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
  v_count integer := 0;
  b record;
  v_hari integer := extract(day from current_date)::integer;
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

    v_akhir := current_date - interval '1 day';
    v_mulai := (current_date - interval '1 month')::date;
    v_due   := current_date + b.term_days;
    v_jumlah := app_fee_terkumpul(b.resto_id, v_mulai, v_akhir);

    continue when v_jumlah <= 0;

    insert into billing_invoices (
      id, resto_id, period_start, period_end, due_date, amount
    ) values (
      'INV-' || upper(substr(md5(b.resto_id || v_due::text), 1, 10)),
      b.resto_id, v_mulai, v_akhir, v_due, v_jumlah
    )
    on conflict (resto_id, period_start) do nothing;

    if found then
      v_count := v_count + 1;
    end if;
  end loop;
  return v_count;
end;
$$;

commit;

-- ─────────────────────────────────────────────────────────────────────
-- 6. Keadaan billing: tidak lagi bergantung harga bulanan
-- ─────────────────────────────────────────────────────────────────────

begin;

-- Tipe kembaliannya berubah, jadi dibuang dulu — Postgres menolak
-- `create or replace` yang mengubahnya (42P13).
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

  -- Tarif yang berlaku sekarang, supaya layar merchant bisa menyebutnya
  -- tanpa membaca tabel setelan sendiri.
  app_fee_mode text,
  app_fee_flat bigint,
  app_fee_percent numeric,

  -- Tanggal terbit tagihan berikutnya.
  --
  -- Sudah ada sejak `billing_due_day.sql` dan DIBACA layar merchant,
  -- jadi ia harus tetap ada di kembalian ini. Dihilangkan, layarnya
  -- bukan menampilkan tanggal yang salah — ia gagal membaca barisnya
  -- sama sekali.
  next_due_date date,

  -- Biaya layanan yang sudah terkumpul dalam periode yang BERJALAN.
  --
  -- Ini yang menjawab "bulan ini saya kena berapa" sebelum tagihannya
  -- terbit. Tanpa angka ini, tagihan yang datang tanggal 1 adalah
  -- kejutan sebulan penuh — dan tagihan yang mengejutkan adalah tagihan
  -- yang dibantah.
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
    -- Terkunci hanya kalau tagihannya benar-benar lewat tenggang DAN
    -- belum diserahkan buktinya. Resto yang sudah mengunggah bukti
    -- diberi kesempatan sampai diperiksa — mengunci orang yang sudah
    -- membayar adalah kesalahan yang paling mahal di seluruh fitur ini.
    --
    -- Syarat `monthly_price > 0` DIBUANG dari sini. Dengan billing per
    -- transaksi harga bulanannya nol untuk semua orang, dan syarat itu
    -- akan membuat tidak ada satu pun resto yang bisa terkunci —
    -- tunggakan berapa pun besarnya tidak akan pernah berakibat apa-apa.
    -- Yang menggantikannya: adanya tagihan tertunggak itu sendiri.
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
    coalesce(s.app_fee_mode, 'off'),
    coalesce(s.app_fee_flat, 0),
    coalesce(s.app_fee_percent, 0),

    -- Tanggal terbit berikutnya. Null kalau memang tidak akan menagih.
    case
      when not coalesce(s.active, false)
        or coalesce(s.app_fee_mode, 'off') = 'off' then null
      else _billing_due_on(s.billing_day, current_date + 1)
    end,

    -- Periode berjalan: dari tanggal terbit terakhir sampai hari ini.
    --
    -- Memakai `_billing_day_in_month`, bukan `make_date` langsung:
    -- tanggal terbit 31 tidak ada di Februari, dan `make_date` dengan
    -- hari yang tidak ada MELEMPAR galat — bukan memberi angka yang
    -- salah, tapi menggagalkan seluruh pembacaan keadaan billing, yang
    -- berarti layar merchant kosong setiap tanggal 29 Februari dan
    -- seterusnya.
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
-- 7. Pembatalan tagihan: aturannya berubah bersama artinya
-- ─────────────────────────────────────────────────────────────────────
--
-- `tagihan_ikut_tanggal.sql` membatalkan tagihan yang belum jatuh tempo
-- kalau jatuh temponya tidak lagi cocok dengan `_billing_due_on(
-- billing_day)`. Itu benar selama tagihan terbit TUJUH HARI SEBELUM
-- jatuh tempo pada tanggal tagih — jatuh temponya memang bisa dihitung
-- ulang dari setelannya.
--
-- Sekarang tidak bisa. Jatuh tempo adalah tanggal terbit + term_days,
-- dan tanggal terbitnya sudah lewat saat barisnya dibuat. Dibiarkan,
-- pemicu lama akan MEMBATALKAN SETIAP TAGIHAN BARU begitu setelan
-- restonya disentuh — termasuk tagihan atas sebulan pemakaian yang
-- benar-benar terjadi. Tidak ada galat; tagihannya cuma lenyap, dan
-- KaataGo kehilangan uangnya tanpa tahu.
--
-- Aturan barunya: yang membatalkan hanya KEPUTUSAN untuk tidak menagih
-- resto itu — langganannya dimatikan, atau tarifnya dimatikan. Tanggal
-- terbit yang digeser tidak membatalkan apa pun, karena bulan yang
-- sudah terpakai tetap terpakai.

begin;

create or replace function _bersihkan_tagihan_tak_berlaku(
  p_resto_id uuid,
  p_billing_day smallint,
  p_active boolean,
  p_monthly_price bigint)
returns integer
language plpgsql
security definer
set search_path = public
as $fn$
declare
  v_count integer;
  v_mode text;
begin
  -- Tanda tangannya dipertahankan apa adanya supaya pemicu dan
  -- pemanggil lama tetap jalan. `p_billing_day` dan `p_monthly_price`
  -- sengaja tidak dipakai lagi: keduanya tidak lagi menentukan apakah
  -- sebuah tagihan sah.
  select app_fee_mode into v_mode
    from resto_billing where resto_id = p_resto_id;

  update billing_invoices
     set status = 'cancelled'
   where resto_id = p_resto_id
     and status = 'unpaid'
     -- Belum jatuh tempo. Yang sudah lewat adalah tunggakan, dan
     -- mengubah satu angka di setelan tidak boleh jadi cara
     -- membatalkan tunggakan.
     and due_date > current_date
     and (coalesce(p_active, false) = false
          or coalesce(v_mode, 'off') = 'off');

  get diagnostics v_count = row_count;
  return v_count;
end;
$fn$;

-- Pemicunya ikut mendengar perubahan tarif.
drop trigger if exists bersihkan_tagihan_saat_setelan_berubah on resto_billing;
create trigger bersihkan_tagihan_saat_setelan_berubah
  after update of billing_day, active, monthly_price, app_fee_mode
  on resto_billing
  for each row
  execute function _trigger_bersihkan_tagihan();

commit;
