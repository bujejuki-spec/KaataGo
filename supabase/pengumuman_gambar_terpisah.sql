-- Gambar pengumuman: ditanya hanya kalau mau dilihat.
--
-- ── Angkanya ────────────────────────────────────────────────────────
--
-- 148 pengumuman. EMPAT di antaranya punya gambar, dan empat itu
-- menyumbang 2,02 MB dari 2,15 MB seluruh tabel.
--
-- Kotak masuk mengambil 100 baris sekaligus dengan select() polos, jadi
-- tiap kali pelanggan membukanya, dua megabita gambar ikut terbang —
-- untuk empat gambar yang ditampilkan sebagai thumbnail 56 piksel.
--
-- ── Kenapa kolom bentukan, bukan sekadar tidak dipilih ──────────────
--
-- Daftarnya perlu tahu MANA yang punya gambar, supaya thumbnail-nya
-- tetap muncul tanpa mengangkut gambarnya. PostgREST tidak bisa
-- menghitung ekspresi di dalam select, jadi jawabannya harus sudah ada
-- sebagai kolom.
--
-- Bentukan dan tersimpan (`stored`), bukan diisi aplikasi: nilainya
-- tidak mungkin melenceng dari isi kolomnya, dan tidak ada jalur tulis
-- yang bisa lupa memperbaruinya.

alter table app_announcements
  add column if not exists has_image boolean
  generated always as (coalesce(image_base64, '') <> '') stored;

-- Bukti.
select
  count(*) as total,
  count(*) filter (where has_image) as punya_gambar,
  pg_size_pretty(sum(pg_column_size(x.*))::bigint) as berat_semua,
  pg_size_pretty(
    sum(pg_column_size(to_jsonb(x) - 'image_base64'))::bigint) as berat_tanpa_gambar
from app_announcements x;
