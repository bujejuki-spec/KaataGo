-- Diskon yang berhenti sendiri sesudah sekian transaksi.
--
-- "Sepuluh pembeli pertama" tidak bisa dinyatakan sekarang: promo
-- berlaku sampai tanggalnya habis atau sampai ada yang mematikannya
-- dengan tangan — dan yang mematikan dengan tangan selalu terlambat,
-- karena ia baru tahu kuotanya habis sesudah melihat laporannya.
--
-- ── Dihitung, bukan disimpan ────────────────────────────────────────
--
-- Tidak ada kolom "sudah_terpakai" yang dinaikkan tiap transaksi.
-- Angka yang disimpan terpisah akan berpisah dari kenyataannya suatu
-- hari — pesanan yang dibatalkan, baris yang gagal tersimpan, dua
-- kasir yang menekan bersamaan — dan yang menemukannya adalah
-- pelanggan yang ditolak padahal kuotanya masih ada.
--
-- Sumber kebenarannya orders.discount_id, satu-satunya tempat yang
-- memang tahu promo mana dipakai di transaksi mana.
--
-- Yang dihitung hanya pesanan yang DIBAYAR. payment_status di tabel
-- ini berisi paid, cancelled, expired, dan pending — tiga yang
-- terakhir bukan pembelian. Promo yang kuotanya habis oleh pesanan
-- yang tidak jadi adalah promo yang hangus tanpa ada seorang pun yang
-- pernah menikmatinya.

alter table discounts
  add column if not exists quota int not null default 0;

comment on column discounts.quota is
  'Batas jumlah transaksi. 0 berarti tanpa batas.';

-- Berapa kali tiap promo sudah terpakai.
create or replace view diskon_terpakai as
select
  d.id            as discount_id,
  d.resto_id,
  d.quota,
  count(o.id)     as terpakai,
  case
    when d.quota <= 0 then null
    else greatest(d.quota - count(o.id), 0)
  end             as sisa
from discounts d
left join orders o
  on o.discount_id = d.id
 and o.payment_status = 'paid'
group by d.id, d.resto_id, d.quota;

grant select on diskon_terpakai to authenticated, anon;

-- Bukti.
select
  count(*) filter (where quota > 0)              as berkuota,
  count(*) filter (where quota > 0 and sisa = 0) as sudah_habis,
  count(*)                                       as diskon
from diskon_terpakai;
