-- KaataGo — log callback GDCPay.
--
-- Satu baris per callback yang masuk: apa yang datang, dan apa jawaban
-- kami. Inilah yang dibaca orang saat ada uang masuk yang tidak jelas
-- mendarat di mana, jadi muatannya disimpan utuh — bukan diringkas.
--
-- Jalankan sekali:
--   supabase db query --linked -f supabase/gdc_callback_log.sql

begin;

create table if not exists gdc_callback_log (
  id uuid primary key default gen_random_uuid(),
  received_at timestamptz not null default now(),

  -- Penanda transaksi dari GDC. Boleh null: callback yang cacat pun
  -- tetap dicatat, dan justru itu yang perlu dilihat saat ada
  -- pembayaran yang hilang.
  trx_id text,

  -- Muatan apa adanya. Disimpan jsonb, bukan text, supaya bisa
  -- ditanyai per field saat menelusuri satu pembayaran tertentu.
  muatan jsonb,

  -- Jawaban kami: kode HTTP yang dikirim balik ke GDC.
  http_status integer,

  -- Kenapa jawabannya begitu, dalam satu frasa.
  catatan text
);

create index if not exists idx_gdc_callback_log_waktu
  on gdc_callback_log (received_at desc);

create index if not exists idx_gdc_callback_log_trx
  on gdc_callback_log (trx_id);

-- Tidak ada kebijakan RLS yang mengizinkan siapa pun membacanya.
--
-- Tabel ini hanya ditulis service_role dari edge function, dan dibaca
-- lewat SQL Editor saat ada yang perlu ditelusuri. Muatannya memuat
-- nomor VA dan nominal pembayaran; tidak ada alasan satu merchant pun
-- bisa membaca milik merchant lain.
alter table gdc_callback_log enable row level security;

commit;
