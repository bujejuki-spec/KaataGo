-- KaataGo — mengganti rahasia push, lalu mencetak yang baru.
--
-- ── Kenapa diganti ───────────────────────────────────────────────────
--
-- Yang lama sempat tercetak di keluaran terminal yang terkirim ke luar.
-- Sejauh ini ia belum pernah menjaga apa pun — variabel PUSH_HOOK_SECRET
-- di Edge Function memang belum diisi, jadi pemeriksaannya dilewati —
-- tapi sebentar lagi ia jadi satu-satunya penjaga pintu. Rahasia yang
-- pernah terlihat tidak pantas memikul itu.
--
-- Diganti sekarang, saat kedua tempat memang harus disentuh, lebih
-- murah daripada diganti nanti saat semuanya sudah jalan.
--
-- ── Urutan ──────────────────────────────────────────────────────────
--
--   1. Jalankan berkas ini. Salin nilai yang tercetak.
--   2. supabase secrets set PUSH_HOOK_SECRET=<nilai> --project-ref ...
--   3. supabase functions deploy send-push --project-ref ...
--
-- Di antara langkah 1 dan 3 push memang berhenti — dan itu tidak
-- mengubah apa-apa, karena sekarang pun ia sudah berhenti.
--
-- Jangan tempel nilainya ke mana pun selain perintah di langkah 2.

begin;

-- 32 byte acak dari pgcrypto, dibuat aman untuk header HTTP: base64
-- biasa memuat '+' dan '/' yang bisa disalahartikan di jalan, dan '='
-- di ujungnya kerap hilang saat disalin.
update push_config
   set secret = translate(
         encode(gen_random_bytes(32), 'base64'),
         '+/=', '-_')
 where id = 1;

commit;

select 'rahasia baru — salin ini' as bagian, secret as nilai
  from push_config where id = 1;
