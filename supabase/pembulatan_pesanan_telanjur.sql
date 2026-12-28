-- Memulihkan rounding_amount pesanan yang telanjur diubah kasir.
--
-- ── Apa yang rusak ───────────────────────────────────────────────────
--
-- Sampai 3.31.1, `hitungUlangPesanan` membulatkan total yang SUDAH
-- dibulatkan `calculateCharges`. Angka yang sudah bulat habis dibagi,
-- jadi hasilnya selalu nol — dan nol itulah yang dikirim sebagai
-- `p_rounding_amount` ke `ubah_pesanan_tertunda`.
--
-- Totalnya tidak pernah salah: ia datang dari `pajak.total`, yang sudah
-- memuat pembulatannya. Yang salah cuma rinciannya. Struk pelanggan
-- menghitung subtotal MUNDUR dari total, jadi pembulatan yang tidak
-- tercatat itu termakan dari subtotal — Rp 39.880 di tempat yang
-- seharusnya Rp 40.000.
--
-- ── Kenapa aman dihitung mundur ──────────────────────────────────────
--
-- Invarian strukmya satu arah:
--
--     base - discount + service + ppn + app_fee + rounding = total + voucher
--
-- Lima suku kirinya tersimpan benar; cuma `rounding` yang nol. Jadi
-- nilainya yang hilang adalah SELISIHNYA, dan tidak perlu menebak
-- tarif, menghitung ulang item, atau tahu `rounding_step` yang berlaku
-- saat itu. Totalnya TIDAK disentuh sama sekali — tidak ada uang yang
-- berubah, tidak ada jurnal yang perlu dibetulkan.
--
-- ── Yang sengaja TIDAK diperbaiki ────────────────────────────────────
--
-- Selisih yang POSITIF dibiarkan. Pembulatan ke bawah tidak pernah
-- menaikkan yang dibayar pelanggan, jadi selisih positif berarti
-- sebabnya bukan bug ini — dan menuliskannya sebagai "pembulatan"
-- berarti mengarang penjelasan untuk sesuatu yang belum diperiksa.
--
-- Selisih yang besarnya >= 1000 juga dibiarkan: pembulatan terbesar
-- yang diizinkan adalah ke kelipatan 1000, jadi ia tidak pernah
-- melebihi 999. Yang lebih besar dari itu punya sebab lain.
--
-- ── SUDAH DIJALANKAN: 28 Desember 2026 ───────────────────────────────
--
-- 6 pesanan, 21–28 Desember, pembulatan hilang Rp 2.053 seluruhnya
-- (rata-rata Rp 342 — rentang yang wajar untuk kelipatan 1000).
-- Penjaganya lolos: tidak ada lagi satu pun baris orders yang
-- rinciannya tidak berjumlah ke totalnya.
--
-- Disimpan karena jebakannya bisa terulang: siapa pun yang menambah
-- kolom rincian baru dan lupa mengirimnya akan meninggalkan jejak yang
-- sama, dan blok PERIKSA di bawah menemukannya tanpa perlu tahu tarif
-- yang berlaku saat itu.

-- ════════════════════════════════════════════════════════════════════
-- PERIKSA — tidak mengubah apa pun
-- ════════════════════════════════════════════════════════════════════

with terdampak as (
  select
    o.id,
    o.created_at,
    r.name as resto,
    r.rounding_step,
    o.total,
    o.base_amount,
    o.discount_amount,
    o.service_amount,
    o.ppn_amount,
    o.app_fee_amount,
    o.voucher_amount,
    o.rounding_amount,
    (o.total + coalesce(o.voucher_amount, 0))
      - (coalesce(o.base_amount, 0)
         - coalesce(o.discount_amount, 0)
         + coalesce(o.service_amount, 0)
         + coalesce(o.ppn_amount, 0)
         + coalesce(o.app_fee_amount, 0)) as pembulatan_seharusnya
  from orders o
  join restaurants r on r.id = o.resto_id
  where coalesce(o.rounding_amount, 0) = 0
    and o.base_amount is not null
)
select
  count(*) as jumlah_pesanan,
  min(created_at) as paling_lama,
  max(created_at) as paling_baru,
  sum(pembulatan_seharusnya) as total_pembulatan_hilang
from terdampak
where pembulatan_seharusnya < 0
  and pembulatan_seharusnya > -1000;

-- Rinciannya, kalau mau dilihat satu per satu:
--
-- select id, created_at, resto, total, base_amount,
--        pembulatan_seharusnya
--   from terdampak
--  where pembulatan_seharusnya <> 0
--  order by created_at desc;

-- ════════════════════════════════════════════════════════════════════
-- PERBAIKI — jalankan setelah angka di atas masuk akal
-- ════════════════════════════════════════════════════════════════════

-- begin;
--
-- with terdampak as (
--   select
--     o.id,
--     (o.total + coalesce(o.voucher_amount, 0))
--       - (coalesce(o.base_amount, 0)
--          - coalesce(o.discount_amount, 0)
--          + coalesce(o.service_amount, 0)
--          + coalesce(o.ppn_amount, 0)
--          + coalesce(o.app_fee_amount, 0)) as pembulatan
--   from orders o
--   where coalesce(o.rounding_amount, 0) = 0
--     and o.base_amount is not null
-- )
-- update orders o
--    set rounding_amount = t.pembulatan
--   from terdampak t
--  where o.id = t.id
--    and t.pembulatan < 0
--    and t.pembulatan > -1000
-- returning o.id, o.total, o.rounding_amount;
--
-- -- Penjaga: sesudah perbaikan, tidak boleh ada lagi yang timpang.
-- do $$
-- declare v_sisa integer;
-- begin
--   select count(*) into v_sisa
--     from orders o
--    where o.base_amount is not null
--      and (coalesce(o.base_amount, 0)
--           - coalesce(o.discount_amount, 0)
--           + coalesce(o.service_amount, 0)
--           + coalesce(o.ppn_amount, 0)
--           + coalesce(o.app_fee_amount, 0)
--           + coalesce(o.rounding_amount, 0))
--          <> (o.total + coalesce(o.voucher_amount, 0))
--      and abs((o.total + coalesce(o.voucher_amount, 0))
--              - (coalesce(o.base_amount, 0)
--                 - coalesce(o.discount_amount, 0)
--                 + coalesce(o.service_amount, 0)
--                 + coalesce(o.ppn_amount, 0)
--                 + coalesce(o.app_fee_amount, 0)
--                 + coalesce(o.rounding_amount, 0))) < 1000;
--   if v_sisa > 0 then
--     raise exception 'masih ada % pesanan yang rinciannya timpang', v_sisa;
--   end if;
-- end $$;
--
-- commit;
