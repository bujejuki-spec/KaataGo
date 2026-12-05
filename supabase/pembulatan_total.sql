-- KaataGo — pembulatan total ke bawah, per merchant.
--
-- ── Apa yang diselesaikan ────────────────────────────────────────────
--
-- Total Rp 68.765. Tidak ada warung yang punya uang Rp 65, dan tidak
-- ada kasir yang mau menahan antrean untuk mencarinya. Yang terjadi
-- di lapangan: kasir membulatkannya sendiri, laci tidak cocok dengan
-- laporan, dan selisihnya dicari di akhir hari oleh orang yang tidak
-- ada di sana saat itu.
--
-- Sekarang aplikasinya yang membulatkan, ke bawah, ke kelipatan yang
-- disetel merchant. Rp 68.765 jadi Rp 68.700.
--
-- ── Kenapa KE BAWAH ─────────────────────────────────────────────────
--
-- Ke terdekat kadang MENAIKKAN yang dibayar pelanggan — Rp 68.765 jadi
-- Rp 68.800. Angka itu tidak pernah disetujui siapa pun: pelanggan
-- membayar Rp 35 lebih dari harga menu yang dia lihat, dan kasir tidak
-- punya penjelasan selain "sistemnya begitu".
--
-- Ke bawah selalu menguntungkan pelanggan, jadi ia tidak perlu
-- dijelaskan. Yang ditanggung merchant paling banyak satu kelipatan
-- kurang satu rupiah per transaksi.
--
-- ── Kenapa servernya yang berhak menentukan ─────────────────────────
--
-- `rounding_amount` yang dikirim perangkat TIDAK dipercaya. Dibiarkan,
-- perangkat yang setelannya sudah kedaluwarsa — atau yang sengaja
-- diubah — bisa mengirim pembulatan sebesar apa pun, dan yang
-- menanggungnya merchant. Pemicunya menghitung ulang dari
-- `restaurants.rounding_step` dan menimpa apa pun yang datang.
--
-- Aman diulang: semuanya `if not exists` atau `create or replace`.

-- ─────────────────────────────────────────────────────────────────────
-- 1. Kelipatannya, di baris restonya
-- ─────────────────────────────────────────────────────────────────────
begin;

alter table restaurants
  add column if not exists rounding_step smallint not null default 0;

comment on column restaurants.rounding_step is
  'Kelipatan pembulatan total ke bawah, dalam rupiah. 0 atau 1 berarti '
  'mati. Bawaannya 0: merchant yang belum memilih tidak boleh diam-diam '
  'mulai mengurangi totalnya sendiri.';

-- Batas atas 1000 adalah penjaga salah ketik, bukan selera. Kelipatan
-- 10000 pada tagihan Rp 12.000 membuangnya jadi Rp 10.000 — seperlima
-- pendapatan merchant, hilang tanpa satu pun galat.
alter table restaurants drop constraint if exists restaurants_rounding_step_ck;
alter table restaurants add constraint restaurants_rounding_step_ck
  check (rounding_step >= 0 and rounding_step <= 1000);

commit;

-- ─────────────────────────────────────────────────────────────────────
-- 2. Angkanya, di baris pesanannya
-- ─────────────────────────────────────────────────────────────────────
begin;

alter table orders
  add column if not exists rounding_amount integer not null default 0;

comment on column orders.rounding_amount is
  'Pembulatan yang benar-benar diberikan pada pesanan ini: nol atau '
  'NEGATIF. Disimpan, bukan dihitung ulang dari totalnya — kelipatannya '
  'bisa berubah atau dimatikan kapan saja, dan struk yang dicetak ulang '
  'bulan depan harus memperlihatkan angka yang benar-benar dibayar.';

commit;

-- ─────────────────────────────────────────────────────────────────────
-- 3. Menyetelnya: Owner/Finance dan KaataGo Admin
-- ─────────────────────────────────────────────────────────────────────
--
-- Lewat fungsi definer yang memeriksa perannya sendiri, bukan dengan
-- melebarkan kebijakan UPDATE di `restaurants` — yang itu juga akan
-- mengizinkan mereka mengganti nama resto, alamatnya, atau
-- mematikannya. Alasan yang sama dengan `set_tax_rates`.
begin;

create or replace function set_rounding_step(
  p_resto_id uuid,
  p_step smallint
)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  if not (is_super_admin()
          or is_resto_employee(p_resto_id,
                               array['owner', 'finance', 'admin'])) then
    raise exception 'Tidak punya akses mengubah pembulatan';
  end if;

  if p_step is null or p_step < 0 or p_step > 1000 then
    raise exception 'Kelipatan pembulatan harus antara 0 dan 1000';
  end if;

  update restaurants
     set rounding_step = p_step
   where id = p_resto_id;
end;
$$;

revoke all on function set_rounding_step(uuid, smallint) from public;
grant execute on function set_rounding_step(uuid, smallint) to authenticated;

commit;

-- ─────────────────────────────────────────────────────────────────────
-- 4. Pemicunya: menghitung ulang, dan merapikan total
-- ─────────────────────────────────────────────────────────────────────
--
-- Dijalankan SESUDAH `trg_set_order_app_fee`, dan itu wajib. Pemicu
-- biaya layanan menggeser `total` kalau penanggungnya berubah — dan
-- total yang digeser sesudah dibulatkan bukan kelipatan apa pun lagi.
--
-- Urutan pemicu di Postgres mengikuti NAMA, abjad. `trg_set_order_app_fee`
-- < `trg_z_set_order_rounding`, jadi namanya diawali `z` dengan sengaja.
-- Ini rapuh dan ditulis di sini supaya yang menambah pemicu ketiga tahu
-- apa yang dia masuki.
begin;

create or replace function set_order_rounding()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_step smallint;
  v_sebelum integer;
  v_bulat integer;
begin
  select coalesce(rounding_step, 0) into v_step
    from restaurants where id = new.resto_id;

  -- Totalnya dikembalikan dulu ke keadaan sebelum dibulatkan.
  --
  -- Perangkat mengirim total yang SUDAH dibulatkan beserta
  -- rounding_amount-nya. Dihitung langsung dari total yang datang,
  -- pembulatannya dikenakan dua kali — dan tiap kali baris itu disentuh
  -- ulang, totalnya turun lagi satu kelipatan.
  v_sebelum := new.total - coalesce(new.rounding_amount, 0);

  if coalesce(v_step, 0) <= 1 or v_sebelum <= 0 then
    new.rounding_amount := 0;
    new.total := v_sebelum;
    return new;
  end if;

  v_bulat := -(v_sebelum % v_step);
  new.rounding_amount := v_bulat;
  new.total := v_sebelum + v_bulat;
  return new;
end;
$$;

drop trigger if exists trg_z_set_order_rounding on orders;
create trigger trg_z_set_order_rounding
  before insert on orders
  for each row execute function set_order_rounding();

commit;

-- ─────────────────────────────────────────────────────────────────────
-- Laporan
-- ─────────────────────────────────────────────────────────────────────
--
-- Keberadaan objeknya, bukan hasil pemanggilan fungsinya: peran login
-- CLI bukan super admin maupun pegawai resto mana pun, jadi memanggil
-- `set_rounding_step` dari sini akan selalu ditolak — dan galat merah
-- di baris terakhir skrip yang berhasil membuat orang menjalankannya
-- ulang.
select 'restaurants.rounding_step' as objek,
       count(*)::text as ada
  from information_schema.columns
 where table_schema = 'public' and table_name = 'restaurants'
   and column_name = 'rounding_step'
union all
select 'orders.rounding_amount',
       count(*)::text
  from information_schema.columns
 where table_schema = 'public' and table_name = 'orders'
   and column_name = 'rounding_amount'
union all
select 'set_rounding_step()',
       count(*)::text
  from pg_proc p join pg_namespace ns on ns.oid = p.pronamespace
 where ns.nspname = 'public' and p.proname = 'set_rounding_step'
union all
select 'trg_z_set_order_rounding',
       count(*)::text
  from pg_trigger
 where tgname = 'trg_z_set_order_rounding' and not tgisinternal
union all
select 'merchant yang membulatkan',
       count(*)::text
  from restaurants
 where coalesce(rounding_step, 0) > 1;
