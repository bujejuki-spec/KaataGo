-- Memulihkan total pesanan yang diubah kasir antara 3.31.2 dan 3.33.0.
--
-- ── Apa yang rusak ───────────────────────────────────────────────────
--
-- `HitunganPesanan` dipakai dua jalur yang memberi arti berbeda pada
-- `pajak.total`. Layar Ubah Pesanan memanggil `calculateCharges`
-- DENGAN pembulatan; checkout kasir memanggilnya TANPA, karena
-- pembulatan harus terjadi sesudah potongan. 3.31.2 membuat `total`
-- membaca `pajak.total` — benar untuk jalur pertama, salah untuk yang
-- kedua.
--
-- Akibatnya pesanan yang diubah lalu dibayar di kasir tersimpan dengan
-- total SEBELUM dibulatkan: Rp 47.120, padahal kasir menerima uang
-- sesuai Rp 47.000 dan memberi kembalian sesuai itu juga.
--
-- ── Kenapa server tidak menangkapnya ─────────────────────────────────
--
-- `trg_z_set_order_rounding` adalah `before insert`, bukan `update`.
-- Pesanan yang diubah kasir tidak pernah dirapikan server, jadi apa
-- pun yang dikirim perangkat masuk apa adanya. Menambahkan `update`
-- ke pemicunya adalah perbaikan terpisah, dan TIDAK dilakukan di sini:
-- ia akan menghitung ulang setiap baris yang tersentuh, termasuk yang
-- sedang dipulihkan skrip ini.
--
-- ── Jurnalnya ikut ───────────────────────────────────────────────────
--
-- `log_order_paid_journal` mencatat `new.total` saat pesanan jadi
-- lunas. Memperbaiki `orders` saja meninggalkan baris jurnal yang
-- tidak cocok dengan pesanannya — dan yang mencocokkan setoran akhir
-- hari menemukan selisihnya tanpa tahu sebabnya. Keduanya diperbaiki
-- bersama, dalam satu transaksi.
--
-- ── Yang sengaja TIDAK disentuh ──────────────────────────────────────
--
-- Hanya baris yang selisihnya PERSIS sebesar pembulatannya yang
-- diperbaiki — tanda bahwa pembulatan memang tidak terpakai. Selisih
-- lain punya sebab lain, dan menuliskannya sebagai pembulatan berarti
-- mengarang penjelasan untuk sesuatu yang belum diperiksa.
--
-- `cash_received` dibiarkan apa adanya: itu uang yang benar-benar
-- diserahkan pelanggan, dan tidak ada yang salah dengannya.
--
-- ── SUDAH DIJALANKAN: 2 Januari 2027 ─────────────────────────────────
--
-- 5 pesanan, 29 Desember – 2 Januari, kelebihan Rp 773 seluruhnya
-- (satu baris Rp 293, empat baris Rp 120). Jurnal GL-nya ikut
-- diperbaiki di transaksi yang sama, dan penjaganya lolos: tidak ada
-- lagi baris orders yang rinciannya tidak berjumlah ke totalnya.
--
-- Disimpan, bukan dihapus. Selama `trg_z_set_order_rounding` masih
-- `before insert` saja, jalur UPDATE tidak punya pengaman apa pun di
-- server — dan blok PERIKSA di bawah menemukan jejaknya tanpa perlu
-- tahu tarif yang berlaku saat pesanannya dibuat.

-- ════════════════════════════════════════════════════════════════════
-- PERIKSA — tidak mengubah apa pun
-- ════════════════════════════════════════════════════════════════════

with timpang as (
  select
    o.id,
    o.created_at,
    r.name as resto,
    o.total as total_tersimpan,
    o.rounding_amount,
    o.cash_received,
    (coalesce(o.base_amount, 0)
     - coalesce(o.discount_amount, 0)
     + coalesce(o.service_amount, 0)
     + coalesce(o.ppn_amount, 0)
     + coalesce(o.app_fee_amount, 0)
     + coalesce(o.rounding_amount, 0)
     - coalesce(o.voucher_amount, 0)) as total_seharusnya
  from orders o
  join restaurants r on r.id = o.resto_id
  where o.base_amount is not null
    and o.created_at >= timestamptz '2026-12-28 00:00+07'
)
select
  count(*) as jumlah_pesanan,
  min(created_at) as paling_lama,
  max(created_at) as paling_baru,
  sum(total_tersimpan - total_seharusnya) as total_kelebihan
from timpang
where total_tersimpan <> total_seharusnya
  and total_tersimpan - total_seharusnya = -rounding_amount
  and rounding_amount < 0;

-- Rinciannya satu per satu — ganti query di atas dengan ini kalau mau
-- melihat pesanannya sebelum memutuskan:
--
-- select id, created_at, resto, total_tersimpan, total_seharusnya,
--        rounding_amount, cash_received
--   from timpang
--  where total_tersimpan <> total_seharusnya
--  order by created_at desc;

-- ════════════════════════════════════════════════════════════════════
-- PERBAIKI — jalankan setelah angka di atas masuk akal
-- ════════════════════════════════════════════════════════════════════

-- begin;
--
-- create temp table _perbaikan on commit drop as
-- select
--   o.id,
--   o.total as total_lama,
--   (coalesce(o.base_amount, 0)
--    - coalesce(o.discount_amount, 0)
--    + coalesce(o.service_amount, 0)
--    + coalesce(o.ppn_amount, 0)
--    + coalesce(o.app_fee_amount, 0)
--    + coalesce(o.rounding_amount, 0)
--    - coalesce(o.voucher_amount, 0)) as total_baru
-- from orders o
-- where o.base_amount is not null
--   and o.created_at >= timestamptz '2026-12-28 00:00+07'
--   and o.rounding_amount < 0
--   and o.total <> (coalesce(o.base_amount, 0)
--                   - coalesce(o.discount_amount, 0)
--                   + coalesce(o.service_amount, 0)
--                   + coalesce(o.ppn_amount, 0)
--                   + coalesce(o.app_fee_amount, 0)
--                   + coalesce(o.rounding_amount, 0)
--                   - coalesce(o.voucher_amount, 0))
--   and o.total - (coalesce(o.base_amount, 0)
--                  - coalesce(o.discount_amount, 0)
--                  + coalesce(o.service_amount, 0)
--                  + coalesce(o.ppn_amount, 0)
--                  + coalesce(o.app_fee_amount, 0)
--                  + coalesce(o.rounding_amount, 0)
--                  - coalesce(o.voucher_amount, 0)) = -o.rounding_amount;
--
-- update orders o
--    set total = p.total_baru
--   from _perbaikan p
--  where o.id = p.id;
--
-- -- Jurnalnya menyusul, dengan angka yang sama.
-- update gl_journal_entries j
--    set amount = p.total_baru
--   from _perbaikan p
--  where j.reference_type = 'order'
--    and j.reference_id = p.id::text
--    and j.entry_type = 'credit'
--    and j.amount = p.total_lama;
--
-- -- Penjaga: sesudah perbaikan tidak boleh ada lagi pesanan yang
-- -- rinciannya tidak berjumlah ke totalnya.
-- do $$
-- declare v_sisa integer;
-- begin
--   select count(*) into v_sisa
--     from orders o
--    where o.base_amount is not null
--      and o.total <> (coalesce(o.base_amount, 0)
--                      - coalesce(o.discount_amount, 0)
--                      + coalesce(o.service_amount, 0)
--                      + coalesce(o.ppn_amount, 0)
--                      + coalesce(o.app_fee_amount, 0)
--                      + coalesce(o.rounding_amount, 0)
--                      - coalesce(o.voucher_amount, 0));
--   if v_sisa > 0 then
--     raise exception 'masih ada % pesanan yang rinciannya timpang', v_sisa;
--   end if;
-- end $$;
--
-- select id, total_lama, total_baru from _perbaikan order by total_lama;
--
-- commit;
