-- KaataGo — menutup baris push_outbox yang sudah basi.
--
-- Jalankan sekali. Aman diulang.
--
-- ── Kenapa ───────────────────────────────────────────────────────────
--
-- Ada 15 baris tertahan dari 15 Agustus 2026, berisi order_new,
-- order_cooking, dan order_ready. Pesanannya sudah selesai berbulan-
-- bulan lalu. Selama ini tidak berbahaya karena tidak ada yang pernah
-- mengirim ulang isi outbox — tapi "selama ini tidak ada yang" bukan
-- penjagaan, itu kebetulan.
--
-- Begitu push hidup lagi, satu perintah kirim-ulang akan membunyikan
-- HP dapur dengan pesanan yang tamunya sudah pulang sejak musim lalu.
--
-- ── Ditandai, bukan dihapus ─────────────────────────────────────────
--
-- sent_at diisi supaya ia tidak lagi terbaca sebagai antrean, dan error
-- menyebut alasannya supaya yang membacanya nanti tidak mengira ia
-- pernah benar-benar terkirim.
--
-- Dua baris announcement hari ini TIDAK disentuh: itu pengumuman yang
-- memang belum sampai, dan masih pantas dikirim.

begin;

update push_outbox
   set sent_at = now(),
       error = 'dibatalkan: tertahan sejak 2026-08-15, sudah tidak relevan',
       attempts = coalesce(attempts, 0)
 where sent_at is null
   and created_at < '2026-09-01';

commit;

-- ─────────────────────────────────────────────────────────────────────
-- Laporan
-- ─────────────────────────────────────────────────────────────────────
select 'masih tertahan' as bagian,
       count(*)::text as jumlah,
       coalesce(string_agg(distinct event, ', '), '-') as isinya
  from push_outbox
 where sent_at is null
union all
select 'ditutup barusan',
       count(*)::text,
       coalesce(string_agg(distinct event, ', '), '-')
  from push_outbox
 where error like 'dibatalkan: tertahan sejak%';
