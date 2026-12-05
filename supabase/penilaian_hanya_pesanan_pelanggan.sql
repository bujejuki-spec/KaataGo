-- KaataGo — penilaian hanya lahir dari pesanan pelanggan sendiri.
--
-- ── Yang dilaporkan ──────────────────────────────────────────────────
--
-- "Review penilaian resto itu ada kalau ada customer login yang order;
--  kalau di-order lewat kasir tidak perlu ditampilkan."
--
-- ── Sebabnya ─────────────────────────────────────────────────────────
--
-- Pesanan kasir menyimpan email KASIRNYA di `customer_label`
-- (`cart_provider.checkout` → `customerLabel: cashierLabel`). Labelnya
-- memang perlu ada: ia yang menandai akun mana yang merekam penjualan
-- itu. Tapi dua aturan di bawah membaca `customer_label` sebagai "orang
-- yang memesan", dan keduanya tidak pernah bertanya pesanannya datang
-- dari mana.
--
-- Akibatnya, kasir yang juga punya akun pelanggan — email yang sama,
-- dan di KaataGo itu lumrah — jadi:
--
--   1. menerima ajakan "Gimana pesanan kamu di <resto>?" untuk tiap
--      penjualan yang DIA sendiri input, berjam-jam sepanjang shift;
--   2. berhak menulis penilaian menu atas nama pesanan tamu yang dia
--      layani, bukan atas nama pesanannya sendiri.
--
-- Yang kedua bukan cuma gangguan tampilan: bintangnya ikut terhitung di
-- `product_stats()`, jadi rata-rata yang dipajang ke pelanggan bisa
-- digerakkan dari balik meja kasir.
--
-- ── Perbaikannya ─────────────────────────────────────────────────────
--
-- `source = 'customer'` disebut di kedua tempat. Kolomnya sudah ada
-- sejak awal (`check (source in ('customer', 'kasir'))`) dan sudah
-- dipakai dengan cara yang sama oleh `claim_guest_orders` dan
-- `mark_order_paid` — ini menyelaraskan dua aturan yang tertinggal.
--
-- Angka "terjual" di `product_stats()` TIDAK disentuh: penjualan kasir
-- tetap penjualan.
--
-- Aman diulang.

begin;

-- ─────────────────────────────────────────────────────────────────────
-- 1. Ajakan menilai
-- ─────────────────────────────────────────────────────────────────────
create or replace function queue_review_prompts()
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
  v_count integer := 0;
  o record;
begin
  for o in
    select distinct on (ord.customer_label, ord.resto_id)
           ord.id, ord.customer_label, ord.resto_id, r.name as merchant
    from orders ord
    join restaurants r on r.id = ord.resto_id
    where ord.payment_status = 'paid'
      -- Hanya pesanan yang dibuat pelanggan sendiri. Pesanan kasir
      -- menyimpan email kasirnya di customer_label, dan mengajak kasir
      -- menilai restonya sendiri tiap kali dia menutup penjualan bukan
      -- ajakan — itu notifikasi sepanjang shift.
      and ord.source = 'customer'
      and ord.created_at < now() - interval '1 hour'
      and ord.created_at > now() - interval '3 hours'
      -- Hanya akun terdaftar. Pesanan tamu memakai nama yang diketik di
      -- tempat; tidak ada perangkat yang bisa dituju.
      and exists (select 1 from customers c where c.email = ord.customer_label)
      -- Yang sudah menilai tempat ini tidak diajak lagi.
      and not exists (
        select 1 from merchant_reviews mr
        where mr.resto_id = ord.resto_id
          and mr.customer_email = ord.customer_label
      )
      and not exists (
        select 1 from review_prompts p where p.order_id = ord.id
      )
    order by ord.customer_label, ord.resto_id, ord.created_at desc
  loop
    insert into push_outbox (resto_id, event, payload) values (
      o.resto_id, 'review_prompt',
      jsonb_build_object(
        'audience', 'email',
        'email', o.customer_label,
        'resto_id', o.resto_id,
        'title', 'Gimana pesanan kamu di ' || o.merchant || '?',
        'body', 'Bikin nagih ga nih? Jangan lupa kasih ulasan untuk ' ||
                o.merchant || ' di KaataGo.'
      )
    );

    insert into review_prompts (order_id) values (o.id)
    on conflict (order_id) do nothing;

    v_count := v_count + 1;
  end loop;

  return v_count;
end;
$$;

revoke all on function queue_review_prompts() from public, anon, authenticated;

-- ─────────────────────────────────────────────────────────────────────
-- 2. Hak menulis penilaian menu
-- ─────────────────────────────────────────────────────────────────────
--
-- Versi sebelumnya ada di `product_review_per_order.sql`; yang berubah
-- di sini cuma satu baris, `o.source = 'customer'`. Sisanya disalin
-- apa adanya supaya penyempitan "pesanan itu miliknya, berisi menunya,
-- dan sudah lunas" tidak ikut hilang.
drop policy if exists "product_reviews: own write" on product_reviews;
create policy "product_reviews: own write" on product_reviews
  for all
  using (customer_email = auth.jwt() ->> 'email')
  with check (
    customer_email = auth.jwt() ->> 'email'
    and exists (
      select 1
      from orders o
      where o.customer_label = auth.jwt() ->> 'email'
        and o.payment_status = 'paid'
        -- Pesanan kasir tidak memberi hak menilai: labelnya milik
        -- kasirnya, isinya pesanan tamu yang dia layani.
        and o.source = 'customer'
        and o.items @> jsonb_build_array(
              jsonb_build_object('productId', product_reviews.product_id))
        -- Baris lama tanpa order_id tetap boleh disunting pemiliknya.
        and (product_reviews.order_id is null
             or o.id = product_reviews.order_id)
    )
  );

commit;

-- ─────────────────────────────────────────────────────────────────────
-- Laporan
-- ─────────────────────────────────────────────────────────────────────
select 'ajakan menilai menyebut source' as pemeriksaan,
       (prosrc like '%ord.source = ''customer''%')::text as hasil,
       'kalau false, kasir masih diajak menilai restonya sendiri'
         as artinya
  from pg_proc
 where proname = 'queue_review_prompts'
union all
select 'kebijakan penilaian menu menyebut source',
       (coalesce(with_check, '') like '%customer%'
        and coalesce(with_check, '') like '%source%')::text,
       'kalau false, pesanan kasir masih memberi hak menilai menu'
  from pg_policies
 where schemaname = 'public'
   and tablename = 'product_reviews'
   and policyname = 'product_reviews: own write'
union all
select 'ajakan yang sudah terkirim untuk pesanan kasir',
       count(*)::text,
       'yang sudah lewat tidak dicabut — barisnya cuma penanda sudah '
         'pernah diajak, dan menghapusnya akan mengajak ulang'
  from review_prompts p
  join orders o on o.id = p.order_id
 where o.source = 'kasir';
