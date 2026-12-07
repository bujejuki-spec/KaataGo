-- ─────────────────────────────────────────────────────────────────────
-- Catatan kiriman webhook Midtrans
-- ─────────────────────────────────────────────────────────────────────
--
-- Webhook yang tidak mendarat adalah kegagalan paling mahal di seluruh
-- jalur pembayaran: uang masuk, tagihan tetap tertulis belum dibayar,
-- restonya terkunci. Dan sampai sekarang kami tidak punya cara
-- membedakan dua sebab yang penanganannya berlawanan:
--
--   Midtrans tidak memanggil      → URL-nya salah atau belum terdaftar
--   Midtrans memanggil, kami tolak → tanda tangannya tidak cocok,
--                                    atau pelunasannya gagal di DB
--
-- Keduanya terlihat sama dari sisi tagihan: statusnya tidak berubah.
-- Menebaknya berarti memperbaiki yang bukan sebabnya.
--
-- Tabel ini dicatat SEBELUM tanda tangannya diperiksa, jadi kiriman yang
-- ditolak pun meninggalkan jejak. Tidak ada baris sama sekali berarti
-- Midtrans memang tidak memanggil.
--
-- ── Yang TIDAK disimpan ──────────────────────────────────────────────
--
-- signature_key tidak ikut dicatat. Ia SHA-512 dari order_id,
-- status_code, gross_amount, dan Server Key kami -- tiga yang pertama
-- ada di baris ini juga, jadi menyimpan hash-nya bersama ketiganya
-- memberi siapa pun yang bisa membaca tabel ini bahan untuk menyerang
-- Server Key itu secara offline. Yang dicatat cukup untuk menelusuri:
-- apa yang datang, dan apa jawaban kami.
--
-- Jalankan sekali:  supabase db query --linked -f supabase/webhook_log.sql

begin;

create table if not exists midtrans_webhook_log (
  id uuid primary key default gen_random_uuid(),
  received_at timestamptz not null default now(),
  order_id text,
  transaction_status text,
  fraud_status text,

  -- Jawaban kami: kode HTTP yang dikirim balik ke Midtrans.
  http_status integer,

  -- Kenapa jawabannya begitu, dalam satu frasa pendek.
  catatan text
);

create index if not exists idx_midtrans_webhook_log_waktu
  on midtrans_webhook_log (received_at desc);

create index if not exists idx_midtrans_webhook_log_order
  on midtrans_webhook_log (order_id);

alter table midtrans_webhook_log enable row level security;

-- Tidak ada kebijakan untuk siapa pun kecuali service_role.
--
-- service_role melewati RLS sepenuhnya, jadi Edge Function tetap bisa
-- menulis. Yang tidak boleh membacanya: merchant. Baris di sini
-- menyebut order_id dan nominal tagihan merchant lain, dan tidak ada
-- satu pun layar merchant yang membutuhkannya.
--
-- Memakai is_super_admin(), helper yang sudah dipakai kebijakan lain di
-- skema ini. Menuliskan syaratnya sendiri di sini berarti dua definisi
-- "super admin" yang suatu hari berpisah -- dan yang berpisah diam-diam
-- adalah yang lebih longgar.
drop policy if exists "superadmin baca webhook log" on midtrans_webhook_log;
create policy "superadmin baca webhook log"
  on midtrans_webhook_log for select
  using (is_super_admin());

commit;

-- ─────────────────────────────────────────────────────────────────────
-- Laporan
-- ─────────────────────────────────────────────────────────────────────

select
  (select count(*) from midtrans_webhook_log) as kiriman_tercatat,
  (select count(*) from pg_policies
   where tablename = 'midtrans_webhook_log') as kebijakan;
