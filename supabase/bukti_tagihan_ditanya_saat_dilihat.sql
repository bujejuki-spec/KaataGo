-- Bukti bayar tagihan: ditanya hanya kalau mau dilihat.
--
-- ── Angkanya ────────────────────────────────────────────────────────
--
-- billing_invoices.proof_base64 rata-rata 83 kB per baris. Layar Super
-- Admin membacanya dengan `select('*, restaurants(name)')` dan
-- limit(300) untuk tagihan berjalan, limit(500) untuk yang sudah lunas.
--
-- Tiga ratus tagihan x 83 kB = sampai 25 MB sekali buka, untuk layar
-- yang sebagian besar isinya nama resto dan nominal.
--
-- ── Kenapa kolom bentukan ───────────────────────────────────────────
--
-- Daftarnya perlu tahu MANA yang punya bukti, supaya kotak pratinjaunya
-- tetap digambar. PostgREST tidak bisa menghitung ekspresi di dalam
-- select, jadi jawabannya harus sudah ada sebagai kolom.
--
-- Bentukan dan tersimpan, bukan diisi aplikasi: nilainya tidak mungkin
-- melenceng dari isi kolomnya, dan tidak ada jalur tulis — termasuk RPC
-- unggah bukti — yang bisa lupa memperbaruinya.

alter table billing_invoices
  add column if not exists has_proof boolean
  generated always as (coalesce(proof_base64, '') <> '') stored;

-- Bukti.
select
  count(*) as tagihan,
  count(*) filter (where has_proof) as punya_bukti,
  pg_size_pretty(sum(pg_column_size(x.*))::bigint) as berat_semua,
  pg_size_pretty(
    sum(pg_column_size(to_jsonb(x) - 'proof_base64'))::bigint) as berat_tanpa_bukti
from billing_invoices x;
