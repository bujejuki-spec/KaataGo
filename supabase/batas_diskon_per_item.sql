-- KaataGo — dua batas baru untuk diskon per item.
--
-- ── Yang sudah ada, dan kenapa tidak cukup ───────────────────────────
--
-- `discounts.quota` membatasi jumlah TRANSAKSI ("sepuluh pembeli
-- pertama"). Yang diminta di sini satuannya unit menu, dan itu
-- pertanyaan yang berbeda: satu nota berisi lima kopi aren memakai satu
-- transaksi, tapi lima unit.
--
-- ── Dua batas, bukan satu ────────────────────────────────────────────
--
-- `product_rules[].max_qty` — berapa unit yang kebagian potongan di
-- DALAM satu nota. "Diskon untuk 1 kopi aren": yang memesan dua
-- membayar satu dengan potongan, satu lagi penuh.
--
-- `discounts.max_qty_total` — berapa unit yang kebagian potongan
-- SELURUHNYA, sampai promonya habis. Habis sekali, tidak diisi ulang:
-- yang menaikkannya lagi harus orang, supaya promo yang berakhir tidak
-- diam-diam hidup kembali tengah malam.
--
-- Keduanya bisa dipakai bersamaan, dan itulah kasus ketiga yang
-- diminta: kuota total 5, tapi satu nota paling banyak 2.
--
-- ── Dihitung, bukan disimpan ─────────────────────────────────────────
--
-- `max_qty_total` adalah batasnya; pemakaiannya TIDAK disimpan sebagai
-- angka yang dinaikkan tiap transaksi. Alasannya sudah ditulis di
-- `discount.dart` untuk `quota`, dan berlaku sama di sini: angka yang
-- disimpan terpisah akan berpisah dari kenyataannya suatu hari, dan
-- yang menemukannya adalah pelanggan yang ditolak padahal jatahnya
-- masih ada.
--
-- Efek sampingnya persis yang diminta: pesanan yang dibatalkan berhenti
-- berstatus 'paid', jadi unitnya kembali ke kuota dengan sendirinya —
-- tanpa satu baris pun kode pengembalian.

alter table public.discounts
  add column if not exists max_qty_total integer not null default 0;

alter table public.discounts drop constraint if exists
  discounts_max_qty_total_check;
alter table public.discounts add constraint discounts_max_qty_total_check
  check (max_qty_total >= 0);

comment on column public.discounts.max_qty_total is
  'Batas unit menu yang kebagian potongan seumur promo. 0 tanpa batas. '
  'Pemakaiannya dihitung dari pesanan berstatus paid, tidak disimpan.';

-- ── View pemakaian ───────────────────────────────────────────────────
--
-- Dijatuhkan lalu dibuat ulang, bukan `create or replace`: kolom
-- barunya tidak di urutan terakhir, dan `replace` menolak perubahan
-- urutan kolom.

drop view if exists public.diskon_terpakai;

-- `security_invoker` menyalakan pemeriksaan hak milik PEMBACA, bukan
-- pembuat view.
--
-- Tanpa ini, view berjalan dengan hak pembuatnya: RLS tabel di bawahnya
-- dilewati, dan siapa pun yang boleh membaca view ini melihat hitungan
-- SELURUH merchant, bukan merchantnya sendiri. Seluruh view lain di
-- proyek ini sudah memakainya; yang ini tertinggal.
create view public.diskon_terpakai with (security_invoker = on) as
with pakai as (
  select
    d.id as discount_id,
    o.id as order_id,
    -- Unit yang benar-benar kebagian potongan di nota ini: jumlah yang
    -- dipesan, dipotong batas per notanya kalau ada.
    coalesce((
      select sum(
        case
          when coalesce((pr ->> 'max_qty')::int, 0) > 0
               and unit.qty > (pr ->> 'max_qty')::int
          then (pr ->> 'max_qty')::int
          else unit.qty
        end
      )
      from jsonb_array_elements(coalesce(d.product_rules, '[]'::jsonb)) pr
      cross join lateral (
        select coalesce(sum((i ->> 'quantity')::int), 0) as qty
          from jsonb_array_elements(coalesce(o.items, '[]'::jsonb)) i
         where i ->> 'productId' = pr ->> 'product_id'
      ) unit
    ), 0) as qty
  from discounts d
  join orders o
    on o.discount_id = d.id
   and o.payment_status = 'paid'
)
select
  d.id                              as discount_id,
  d.resto_id,
  d.quota,
  d.max_qty_total,
  count(p.order_id)                 as terpakai,
  coalesce(sum(p.qty), 0)           as terpakai_qty,
  case when d.quota <= 0 then null
       else greatest(d.quota - count(p.order_id), 0)
  end                               as sisa,
  case when d.max_qty_total <= 0 then null
       else greatest(d.max_qty_total - coalesce(sum(p.qty), 0), 0)
  end                               as sisa_qty
from discounts d
left join pakai p on p.discount_id = d.id
group by d.id, d.resto_id, d.quota, d.max_qty_total;

grant select on public.diskon_terpakai to authenticated, anon;
