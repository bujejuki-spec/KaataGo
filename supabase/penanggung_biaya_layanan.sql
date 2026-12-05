-- KaataGo — Biaya Layanan Aplikasi: siapa yang menanggungnya.
--
-- Dijalankan di SQL Editor proyek KaataGo, SESUDAH
-- `biaya_layanan_aplikasi.sql`. Aman diulang.
--
-- Sejak penanggung ketiga lahir, ia juga butuh `biaya_layanan_split.sql`
-- sudah jalan: pemicu di bawah membaca `bagian_pelanggan_biaya()` dari
-- sana, alih-alih memutuskan bebannya sendiri dari dua penanggung.
-- Lihat alasannya di pemicunya.
--
-- ⚠ JANGAN dijalankan ulang sendirian di proyek yang sudah berjalan.
--
-- Bagian 6 di bawah mendefinisikan ulang `resto_billing_state` TANPA
-- kolom `app_fee_customer_percent` — kolom itu baru lahir di
-- `biaya_layanan_split.sql`. Yang berlaku di server adalah definisi
-- yang TERAKHIR dijalankan, jadi menjalankan berkas ini sesudahnya
-- mengembalikan fungsinya ke bentuk lamanya: layar Tagihan Langganan
-- berhenti tahu pembagian split merchant dan jatuh ke 50% bawaan,
-- tanpa satu pun galat.
--
-- Kolomnya tidak bisa ditambahkan di sini: pada proyek baru, berkas ini
-- berjalan SEBELUM kolom itu ada. Kalau berkas ini perlu dijalankan
-- ulang, jalankan `biaya_layanan_split.sql` sesudahnya.
--
-- ── Yang berubah ─────────────────────────────────────────────────────
--
-- Sampai sekarang biaya layanan selalu ditanggung PELANGGAN: ia muncul
-- di checkout, tercetak di struk, dan menambah total yang dibayar.
-- Merchant cuma meneruskannya — uang itu lewat lacinya, lalu ditagihkan
-- kembali tiap bulan.
--
-- Sekarang ada pilihan kedua: ditanggung MERCHANT. Tarifnya sama, cara
-- menghitungnya sama, tagihan bulanannya sama. Yang berbeda cuma satu
-- hal, dan hal itu menyentuh banyak tempat: pelanggan tidak pernah
-- melihatnya.
--
--   ditanggung pelanggan   muncul di checkout, muncul di struk,
--                          menambah total, masuk jurnal sebagai uang
--                          KaataGo yang sedang dipegang merchant
--
--   ditanggung merchant    tidak muncul di mana pun yang dilihat
--                          pelanggan, tidak menambah total, tidak masuk
--                          jurnal pesanan — cuma dicatat, lalu
--                          ditagihkan pada tanggal tagihnya
--
-- ── Kenapa dua kolom di `orders`, bukan satu ────────────────────────
--
-- `app_fee_amount` punya arti yang dipakai di banyak tempat: ia ADA DI
-- DALAM `total`. Struk menguranginya untuk mendapatkan subtotal, jurnal
-- mengkreditkannya, dan penjaga aritmetika menuntut
-- `base + service + ppn + app_fee = total`.
--
-- Biaya yang ditanggung merchant tidak ada di dalam total. Dipaksakan ke
-- kolom yang sama, tiga hal itu patah serentak: struk menampilkan
-- subtotal yang kurang, jurnal mengkreditkan uang yang tidak pernah
-- diterima, dan barisnya tidak bisa dijumlahkan.
--
-- Jadi:
--
--   app_fee_amount    yang DIBAYAR PELANGGAN, di dalam total.
--                     Nol kalau merchant yang menanggung.
--
--   app_fee_accrued   yang DITAGIHKAN KE MERCHANT. Selalu terisi,
--                     siapa pun yang menanggung.
--
-- Untuk yang ditanggung pelanggan keduanya sama besar. Tagihan bulanan
-- menjumlahkan `app_fee_accrued` — satu kolom, satu arti, tidak peduli
-- siapa penanggungnya.
--
-- ── Batas periode tidak berubah ─────────────────────────────────────
--
-- Sudah benar sejak `biaya_layanan_aplikasi.sql` dan ditegaskan di sini
-- karena mudah dikira salah: tagihan yang terbit tanggal 25 menutup
-- periode yang BERAKHIR tanggal 24. Transaksi tanggal 25 dan sesudahnya
-- masuk ke tagihan tanggal 25 BULAN BERIKUTNYA.
--
-- Jadwalnya 00.05 WIB, jadi pada saat tagihan terbit belum ada satu pun
-- transaksi tanggal 25 — dan yang masuk hari itu sudah terhitung di
-- periode berikutnya. Tidak ada celah, tidak ada yang dihitung dua kali.

-- ─────────────────────────────────────────────────────────────────────
-- 1. Penanggung biaya, per merchant
-- ─────────────────────────────────────────────────────────────────────

begin;

-- Bawaannya 'customer', bukan 'merchant'.
--
-- Itu keadaan yang sudah berjalan untuk semua merchant yang ada, dan
-- bawaan yang mengubah arti baris yang sudah ada diam-diam memindahkan
-- beban biaya seluruh pelanggan ke seluruh merchant pada satu perintah
-- ALTER — tanpa satu pun dari mereka diberi tahu.
alter table resto_billing add column if not exists app_fee_bearer text
  not null default 'customer';

alter table resto_billing drop constraint if exists resto_billing_app_fee_bearer_check;
-- 'split' ikut di sini, meski penanggung ketiga itu baru lahir di
-- `biaya_layanan_split.sql`.
--
-- Bukan untuk berkas ini, tapi untuk hari berkas ini dijalankan ULANG
-- sesudahnya. Daftar yang menyempit menolak baris yang sudah memakai
-- nilai baru, dan pesan galatnya menuduh datanya yang salah — tiga
-- migrasi berturut-turut sudah gagal dengan sebab yang sama.
alter table resto_billing add constraint resto_billing_app_fee_bearer_check
  check (app_fee_bearer in ('customer', 'merchant', 'split'));

comment on column resto_billing.app_fee_bearer is
  'customer: biaya muncul di checkout dan struk, menambah total. '
  'merchant: tidak ditampilkan dan tidak menambah total, cuma '
  'ditagihkan pada tanggal tagih.';

commit;

-- ─────────────────────────────────────────────────────────────────────
-- 2. Yang ditagihkan, terpisah dari yang dibayar pelanggan
-- ─────────────────────────────────────────────────────────────────────

begin;

alter table orders add column if not exists app_fee_accrued integer;

comment on column orders.app_fee_accrued is
  'Biaya layanan yang ditagihkan ke merchant untuk pesanan ini, siapa '
  'pun penanggungnya. Bandingkan app_fee_amount, yang hanya berisi '
  'bagian yang dibayar pelanggan dan ada di dalam total.';

-- Pesanan yang sudah ada diisi dari kolom lama.
--
-- Tanpa ini, tagihan berikutnya menjumlahkan kolom yang masih kosong
-- untuk seluruh periode yang sudah berjalan — dan hasilnya nol. Bukan
-- galat, bukan angka yang salah sedikit: seluruh biaya yang sudah
-- dipungut dari pelanggan sebulan ini hilang dari tagihan, dan tagihan
-- nol tidak diterbitkan sama sekali.
--
-- Semua baris yang ada ditanggung pelanggan, karena sampai hari ini
-- itulah satu-satunya cara yang pernah ada.
update orders
   set app_fee_accrued = app_fee_amount
 where app_fee_accrued is null
   and coalesce(app_fee_amount, 0) > 0;

-- Indeks untuk penjumlahan tagihan, menggantikan yang membaca kolom
-- lama. Yang lama dibiarkan: ia masih dipakai laporan yang membaca
-- bagian pelanggan.
create index if not exists idx_orders_app_fee_accrued
  on orders (resto_id, created_at)
  where payment_status = 'paid' and coalesce(app_fee_accrued, 0) > 0;

commit;

-- ─────────────────────────────────────────────────────────────────────
-- 3. Pemicu: menghitung sekali, membebankan sesuai setelan
-- ─────────────────────────────────────────────────────────────────────

begin;

-- Penanggung biaya sebuah resto, 'customer' kalau belum disetel.
create or replace function penanggung_biaya_layanan(p_resto_id uuid)
returns text
language sql
stable
security definer
set search_path = public
as $$
  select coalesce(b.app_fee_bearer, 'customer')
  from resto_billing b
  where b.resto_id = p_resto_id
    and b.active = true;
$$;

grant execute on function penanggung_biaya_layanan(uuid) to anon, authenticated;

-- Menimpa nilai yang dikirim aplikasi, dan merapikan totalnya.
--
-- Yang ditambahkan ke `total` hanya bagian PELANGGAN. Kalau merchant
-- yang menanggung, totalnya tidak disentuh sama sekali: pelanggan
-- membayar persis apa yang dia lihat di layar, dan biaya layanannya
-- hidup di `app_fee_accrued` saja sampai tanggal tagih.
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
  -- Dicatat untuk ditagihkan, siapa pun penanggungnya.
  v_akrual := coalesce(hitung_biaya_layanan(new.resto_id, v_subtotal), 0);
  new.app_fee_accrued := v_akrual;

  -- Bebannya lewat `bagian_pelanggan_biaya`, bukan dihitung di sini
  -- dari dua penanggung.
  --
  -- Versi pertama berkas ini memutuskannya sendiri: nol untuk merchant,
  -- penuh untuk selainnya. Itu benar sampai penanggung ketiga lahir di
  -- `biaya_layanan_split.sql` — dan sejak itu, berkas ini yang
  -- dijalankan ULANG akan menimpa pemicu yang sudah tahu soal split
  -- dengan pemicu yang tidak. Merchant yang penanggungnya 'split' lalu
  -- memungut biaya PENUH dari pelanggan, tanpa satu pun galat; yang
  -- menemukannya pelanggan yang membandingkan struk dengan harga menu.
  --
  -- Jadi keputusannya dipindahkan ke satu fungsi yang dibaca keduanya.
  -- Berkas ini butuh `biaya_layanan_split.sql` sudah jalan; dijalankan
  -- di proyek yang belum punya fungsi itu, ia gagal dengan nama fungsi
  -- yang jelas — dan itu jauh lebih baik daripada berhasil lalu
  -- memungut salah.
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
-- 4. Tarif yang dibaca aplikasi: 'off' kalau merchant yang menanggung
-- ─────────────────────────────────────────────────────────────────────

begin;

-- Fungsi ini menjawab satu pertanyaan saja: "apa yang harus saya
-- tampilkan dan tambahkan ke total pelanggan?"
--
-- Kalau merchant yang menanggung, jawabannya tidak ada — dan cara
-- menjawabnya adalah 'off', bukan menyebut tarifnya lalu menitipkan
-- keputusan ke aplikasinya.
--
-- Alasannya APK versi lama. Perangkat yang sudah terpasang tidak tahu
-- kolom `app_fee_bearer` ada; diberi tarif apa adanya, ia akan
-- menampilkan dan memungut biaya yang sudah dipindahkan ke merchant,
-- dan pelanggan membayarnya dua kali — sekali di kasir, sekali lagi
-- lewat tagihan merchant. Dijawab 'off', perangkat lama ikut benar
-- tanpa dipasangi apa pun.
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
      else b.app_fee_mode
    end,
    b.app_fee_flat,
    b.app_fee_percent
  from resto_billing b
  where b.resto_id = p_resto_id;
$$;

grant execute on function tarif_layanan_aplikasi(uuid) to anon, authenticated;

commit;

-- ─────────────────────────────────────────────────────────────────────
-- 5. Tagihan menjumlahkan yang diakru, bukan yang dibayar pelanggan
-- ─────────────────────────────────────────────────────────────────────

begin;

-- Hanya yang lunas, dan hanya `app_fee_accrued`.
--
-- Membaca `app_fee_amount` di sini berarti merchant yang menanggung
-- biayanya sendiri tidak pernah ditagih sepeser pun: kolom itu nol
-- untuk seluruh pesanannya, tagihannya nol, dan tagihan nol tidak
-- diterbitkan. Keadaan itu tidak akan menimbulkan satu pun galat — ia
-- cuma berarti KaataGo berhenti menagih tanpa ada yang menyadarinya.
create or replace function app_fee_terkumpul(
  p_resto_id uuid, p_dari date, p_sampai date)
returns bigint
language sql
stable
security definer
set search_path = public
as $$
  select coalesce(sum(o.app_fee_accrued), 0)::bigint
  from orders o
  where o.resto_id = p_resto_id
    and o.payment_status = 'paid'
    and coalesce(o.app_fee_accrued, 0) > 0
    and (o.created_at at time zone 'Asia/Jakarta')::date between p_dari and p_sampai;
$$;

commit;

-- ─────────────────────────────────────────────────────────────────────
-- 6. Keadaan billing menyebut penanggungnya
-- ─────────────────────────────────────────────────────────────────────

begin;

-- Layar billing merchant menyebutnya sendiri. Merchant yang
-- menanggung biayanya perlu melihat itu tertulis: tagihan yang datang
-- untuk biaya yang tidak pernah dia pungut dari siapa pun adalah
-- tagihan yang dia bantah, dan dia berhak bertanya.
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

  -- Paket yang berjalan, dan sampai kapan masa percobaannya.
  --
  -- Dibawa di sini supaya gerbang aplikasi tidak perlu memanggil
  -- `keadaan_langganan` sebagai permintaan KEDUA tiap kali aplikasi
  -- dibuka. Dua panggilan untuk satu keputusan berarti dua kali
  -- menunggu, di layar pertama yang dilihat orang.
  --
  -- Keduanya mentah, tanpa kesimpulan: yang menyimpulkan "belum
  -- diverifikasi" adalah aplikasinya, dan kolom yang sudah berisi
  -- kesimpulan tidak bisa dipakai untuk pertanyaan lain.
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

    -- Mode di sini TIDAK dipaksa 'off' untuk yang ditanggung merchant.
    --
    -- Berbeda dari `tarif_layanan_aplikasi`, yang dibaca kasir dan
    -- pelanggan untuk menampilkan biaya. Ini dibaca layar billing
    -- merchant, dan di layar itu merchant justru harus melihat tarif
    -- yang akan ditagihkan kepadanya. Dipaksa 'off', layarnya berbunyi
    -- "Tanpa biaya layanan" pada merchant yang tagihannya berjalan.
    coalesce(s.app_fee_mode, 'off'),
    coalesce(s.app_fee_flat, 0),
    coalesce(s.app_fee_percent, 0),
    coalesce(s.app_fee_bearer, 'customer'),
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
-- 7. Laporan: apa yang berubah
-- ─────────────────────────────────────────────────────────────────────

select
  (select count(*) from resto_billing where app_fee_bearer = 'customer')
    as ditanggung_pelanggan,
  (select count(*) from resto_billing where app_fee_bearer = 'merchant')
    as ditanggung_merchant,
  (select count(*) from orders where coalesce(app_fee_accrued, 0) > 0)
    as pesanan_terakru,
  (select coalesce(sum(app_fee_accrued), 0) from orders
    where payment_status = 'paid')
    as total_terakru;
