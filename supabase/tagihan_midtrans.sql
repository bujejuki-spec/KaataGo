-- KaataGo — tagihan langganan pindah dari Xendit ke Midtrans.
--
-- Jalankan sekali:
--   supabase db query --linked -f supabase/tagihan_midtrans.sql
--
-- ── Yang pindah, dan yang TIDAK ─────────────────────────────────────
--
-- Yang pindah hanya tagihan langganan — satu-satunya aliran uang yang
-- tujuannya rekening KaataGo sendiri.
--
-- QRIS pelanggan TETAP di Xendit. Di sana tiap resto punya sub-akun
-- Xendit, dan uangnya cair ke rekening resto, bukan ke rekening kami.
-- Berkas ini tidak menyentuhnya sama sekali.

begin;

-- ── 1. Kolom yang menyebut satu penyedia ────────────────────────────
--
-- `xendit_payment_id` dinamai ulang, bukan ditambahi kolom baru di
-- sebelahnya. Dua kolom yang artinya sama akan terisi setengah-setengah
-- — sebagian baris di yang lama, sebagian di yang baru — dan yang
-- menelusuri pembayaran harus tahu lebih dulu baris ini zaman apa.
--
-- Aplikasi tidak membaca kolom ini (hanya `va_number` dan `paid_via`),
-- jadi penggantian namanya tidak terlihat dari layar mana pun.

alter table billing_invoices
  rename column xendit_payment_id to gateway_payment_id;

-- ── 2. Jalur pelunasan yang diizinkan ───────────────────────────────
--
-- Tanpa ini seluruh perpindahan GAGAL DI SAAT UANG SUDAH MASUK:
-- `paid_via` punya CHECK yang hanya mengizinkan 'xendit_va', 'manual',
-- dan 'waived'. Pelunasan Midtrans pertama akan ditolak basis datanya,
-- webhook-nya menjawab 500, Midtrans mengulanginya terus, dan tagihan
-- yang uangnya sudah diterima tetap tercatat belum lunas.
--
-- 'xendit_va' tetap diizinkan, bukan dibuang: baris yang sudah terlanjur
-- lunas lewat Xendit masih memakainya, dan membuangnya membuat tabel
-- lama gagal divalidasi ulang.

alter table billing_invoices
  drop constraint if exists billing_invoices_paid_via_check;

alter table billing_invoices
  add constraint billing_invoices_paid_via_check
  check (paid_via is null
         or paid_via in ('midtrans_va', 'xendit_va', 'manual', 'waived'));

-- ── 3. Pelunasan tidak lagi menyebut penyedianya sendiri ────────────
--
-- Sebelumnya fungsi ini menulis 'xendit_va' dan 'xendit' sebagai nilai
-- tetap di dalam badannya. Yang memanggilnya webhook, dan webhook-lah
-- yang tahu penyedianya — bukan fungsi ini.
--
-- Nilai bawaannya 'midtrans_va' supaya pemanggil lama tetap jalan tanpa
-- diubah, dan tidak ada baris yang tercatat dilunasi penyedia yang
-- sudah tidak dipakai.

create or replace function settle_billing_va(
  p_invoice_id text,
  p_amount bigint,
  p_payment_id text,
  p_via text default 'midtrans_va')
returns text
language plpgsql
security definer
set search_path to 'public'
as $fn$
declare
  v_inv billing_invoices;
begin
  select * into v_inv from billing_invoices where id = p_invoice_id;

  -- Empat jawaban berbeda, bukan satu "gagal".
  --
  -- Ketiga kegagalannya sama-sama berarti "tidak dilunasi", tapi
  -- artinya jauh berbeda saat ditelusuri: tagihan yang tidak ditemukan
  -- menunjuk ke nomor yang salah, kurang bayar menunjuk ke uang yang
  -- benar-benar masuk tapi kurang. Menyatukan keduanya di bawah satu
  -- pesan membuat penelusuran uang berangkat ke arah yang salah — dan
  -- ini catatan yang dibaca justru saat ada uang yang tidak jelas
  -- rimbanya.
  if v_inv.id is null then
    return 'not_found';
  end if;

  -- Midtrans mengulang notifikasinya sampai dijawab 200, dan percobaan
  -- kedua tidak boleh menimpa catatan siapa yang melunasi.
  if v_inv.status in ('paid', 'waived') then
    return 'already_paid';
  end if;

  -- VA Midtrans lahir dari transaksi bernominal tetap, jadi ini
  -- seharusnya tidak pernah terjadi — dan justru karena itu, kalau
  -- terjadi, ia layak berhenti di sini alih-alih diam-diam membuka
  -- kunci.
  if p_amount < v_inv.amount then
    return 'underpaid';
  end if;

  update billing_invoices
  set status = 'paid',
      paid_via = p_via,
      gateway_payment_id = p_payment_id,
      confirmed_by = split_part(p_via, '_', 1),
      confirmed_at = now(),
      reject_reason = null
  where id = p_invoice_id;

  return 'paid';
end;
$fn$;

commit;

-- ── Sesudah ini ─────────────────────────────────────────────────────
--
--   1. supabase secrets set MIDTRANS_SERVER_KEY=...
--   2. supabase functions deploy create-billing-va
--   3. supabase functions deploy midtrans-billing-webhook --no-verify-jwt
--   4. Dashboard Midtrans → Settings → Configuration →
--      Payment Notification URL:
--      https://rqxuwcylaackdoojjycv.supabase.co/functions/v1/midtrans-billing-webhook
--   5. supabase functions delete xendit-billing-webhook
--      Fungsinya sudah dihapus dari repo, tapi yang sudah terdeploy
--      tetap hidup sampai dihapus — dan selama hidup, ia masih bisa
--      melunasi tagihan.
--
-- Terakhir, dan hanya setelah satu tagihan uji benar-benar lunas:
-- ubah `_vaSiap` di lib/screens/billing_screen.dart jadi true.

select
  count(*) filter (where paid_via = 'xendit_va')   as lunas_lewat_xendit,
  count(*) filter (where paid_via = 'midtrans_va') as lunas_lewat_midtrans,
  count(*) filter (where va_number is not null
                     and status not in ('paid', 'waived')) as va_masih_hidup
from billing_invoices;
