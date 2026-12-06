-- KaataGo — bukti bayar pelanggan keluar dari tabel `orders`.
--
-- Jalankan kapan saja. Aman diulang.
--
-- ── Kenapa ───────────────────────────────────────────────────────────
--
-- `orders` adalah tabel yang PALING sering dialirkan di aplikasi ini:
-- enam langganan realtime — kasir, dapur, layar pelanggan, nomor
-- antrean, riwayat, sesi meja. Dan `.stream()` selalu mengirim baris
-- utuh.
--
-- Jadi satu pesanan yang berjalan dari masuk ke dimasak ke siap
-- menyiarkan bukti bayarnya tiga kali penuh, ke setiap perangkat yang
-- mendengarkan. Rata-rata kolom ini 3,9 kB, terbesar 193 kB.
--
-- Rata-ratanya kecil karena baru dua pesanan yang punya bukti. Itu
-- justru alasan mengerjakannya sekarang: tiap merchant QRIS Statis
-- mengunggah satu bukti per pesanan, jadi kolom ini tumbuh seiring
-- pemakaian — dan memindahkannya nanti berarti memindahkan ribuan
-- baris, bukan dua.
--
-- ── Pemeriksaannya tetap di satu tempat ─────────────────────────────
--
-- Yang boleh melampirkan bukti tetap diperiksa fungsi yang sama:
-- pesanan harus ada, dibayar lewat QRIS Statis, dan belum lunas.
-- Pemeriksaan itu TIDAK dipindah ke kebijakan tabel — kebijakan yang
-- menirunya adalah tempat kedua yang harus setuju selamanya.

begin;

-- ─────────────────────────────────────────────────────────────────────
-- Penanda kecil yang tetap ikut di barisnya
-- ─────────────────────────────────────────────────────────────────────
--
-- Kasir perlu tahu APAKAH pelanggan sudah melampirkan bukti, dan itu
-- harus sampai lewat aliran realtime yang sama — kalau tidak, ia baru
-- tahu sesudah membuka pesanannya satu per satu.
--
-- Yang ikut mengalir cuma satu boolean. Gambarnya diambil kalau ada
-- yang menekan "lihat bukti", yaitu saat seseorang memang mau
-- melihatnya.
alter table orders
  add column if not exists ada_bukti_bayar boolean not null default false;

create table if not exists bukti_bayar_pesanan (
  order_id uuid primary key references orders (id) on delete cascade,
  base64 text not null,
  updated_at timestamptz not null default now()
);

alter table bukti_bayar_pesanan enable row level security;

-- Tidak ada kebijakan menulis sama sekali. Satu-satunya jalan masuk
-- fungsi lampirkan_bukti_bayar di bawah, yang security definer dan
-- memeriksa syaratnya sendiri. Tabel yang bisa ditulis langsung
-- berarti siapa pun yang punya id pesanan bisa menempelkan gambar apa
-- pun sebagai "bukti bayar".
drop policy if exists "bukti_bayar: baca yang berhak" on bukti_bayar_pesanan;
create policy "bukti_bayar: baca yang berhak" on bukti_bayar_pesanan
  for select using (
    is_super_admin()
    or exists (
      select 1 from orders o
       where o.id = bukti_bayar_pesanan.order_id
         and is_resto_employee(o.resto_id, array['owner','admin','kasir'])
    )
  );

grant select on bukti_bayar_pesanan to anon, authenticated;

-- Fungsinya menulis ke tempat baru DAN kolom lama.
--
-- Kolom lama tetap diisi sampai APK yang membacanya habis: kasir yang
-- memakai APK lama harus tetap bisa melihat bukti yang baru diunggah
-- pelanggan, kalau tidak ia menolak pesanan yang sebenarnya sudah
-- dibayar.
create or replace function lampirkan_bukti_bayar(
  p_order_id text,
  p_jalur text)
returns void
language plpgsql
security definer
set search_path = public
as $fn$
declare
  v_o record;
begin
  select * into v_o from orders where id::text = p_order_id;

  if v_o is null then
    raise exception 'Pesanannya tidak ditemukan.';
  end if;

  if v_o.payment_method is distinct from 'qris_static' then
    raise exception 'Pesanan ini tidak dibayar lewat QRIS Statis.';
  end if;

  if v_o.payment_status is distinct from 'pending' then
    raise exception 'Pesanan ini sudah selesai pembayarannya.';
  end if;

  insert into bukti_bayar_pesanan (order_id, base64)
  values (v_o.id, p_jalur)
  on conflict (order_id) do update
     set base64 = excluded.base64,
         updated_at = now();

  update orders
     set bukti_bayar_base64 = p_jalur,
         ada_bukti_bayar = true
   where id::text = p_order_id;
end;
$fn$;

revoke all on function lampirkan_bukti_bayar(text, text) from public;
grant execute on function lampirkan_bukti_bayar(text, text)
  to anon, authenticated;

-- Penanda untuk yang sudah terlanjur punya bukti.
update orders
   set ada_bukti_bayar = true
 where coalesce(bukti_bayar_base64, '') <> ''
    or coalesce(bukti_bayar_url, '') <> '';

-- Yang sudah ada disalin.
insert into bukti_bayar_pesanan (order_id, base64)
select o.id, o.bukti_bayar_base64
  from orders o
 where o.bukti_bayar_base64 is not null
   and o.bukti_bayar_base64 <> ''
on conflict (order_id) do update
   set base64 = excluded.base64,
       updated_at = now();

commit;

-- ─────────────────────────────────────────────────────────────────────
-- Laporan
-- ─────────────────────────────────────────────────────────────────────
select 'bukti dipindah' as bagian,
       count(*)::text as jumlah,
       pg_size_pretty(coalesce(sum(length(base64)),0)::bigint) as ukuran
  from bukti_bayar_pesanan
union all
select 'masih di orders (sengaja, untuk APK lama)',
       count(*)::text,
       pg_size_pretty(coalesce(sum(length(bukti_bayar_base64)),0)::bigint)
  from orders
 where bukti_bayar_base64 is not null and bukti_bayar_base64 <> ''
union all
select 'bertanda ada bukti',
       count(*)::text,
       '-'
  from orders where ada_bukti_bayar
union all
select 'rata-rata baris orders sekarang',
       count(*)::text,
       pg_size_pretty(coalesce(avg(pg_column_size(o.*)),0)::bigint)
  from orders o;
