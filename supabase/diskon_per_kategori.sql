-- KaataGo — diskon yang menyasar kategori, bukan menu satu per satu.
--
-- ── Kategori jadi JENIS ATURAN, bukan basis baru ─────────────────────
--
-- Satu baris `product_rules` kini boleh menyebut `category` sebagai
-- ganti `product_id`. Artinya "N buah dari kategori ini", sejajar
-- dengan "N buah menu ini".
--
-- Dibuat begini, bukan sebagai `basis` ketiga, supaya aturan bundling
-- yang sudah ada tidak perlu disentuh: promo tetap menuntut SELURUH
-- barisnya terpenuhi, jadi "1 kopi + 1 dari kategori Snack" bisa
-- dinyatakan tanpa satu pun cabang baru. Kedua batas yang baru dipasang
-- — `max_qty` per nota dan `max_qty_total` seumur promo — langsung
-- berlaku untuk kategori juga, tanpa ditulis ulang.
--
-- ── Syarat sasaran dilonggarkan ──────────────────────────────────────
--
-- `discounts_target_check` dulu menuntut `product_ids` tidak kosong
-- untuk basis 'products'. Promo yang menyasar kategori saja tidak punya
-- satu pun id menu — dan menuliskan seluruh isi kategorinya ke sana
-- justru salah: isi kategori berubah tiap kali menu ditambah, dan
-- daftar yang dibekukan saat promo dibuat akan berhenti mengikuti
-- kategorinya.

alter table public.discounts
  add column if not exists categories jsonb not null default '[]'::jsonb;

comment on column public.discounts.categories is
  'Daftar nama kategori yang disasar promo ini. Disimpan juga di dalam '
  'product_rules[].category; kolom ini untuk disaring di SQL.';

alter table public.discounts drop constraint if exists discounts_target_check;
alter table public.discounts add constraint discounts_target_check
  check (
    (basis = 'products' and (
        jsonb_array_length(product_ids) > 0
     or jsonb_array_length(categories) > 0
    ))
    or (basis = 'min_purchase' and min_purchase > 0)
  );

-- ── View pemakaian ikut mengenal kategori ────────────────────────────
--
-- Aturan berkategori dihitung dari isi kategorinya SAAT INI, lewat
-- `products`. Itu memang yang dimaksud: menu yang baru masuk kategori
-- Snack ikut promo Snack tanpa promonya perlu disunting.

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
         where
           -- Aturan per menu: id-nya cocok.
           (pr ->> 'category' is null and i ->> 'productId' = pr ->> 'product_id')
           -- Aturan per kategori: menunya ada di kategori itu.
           or (pr ->> 'category' is not null and exists (
                 select 1 from products p
                  where p.id::text = i ->> 'productId'
                    and p.category = pr ->> 'category'
              ))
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
