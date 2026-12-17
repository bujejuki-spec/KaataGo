-- KaataGo — setelan Midtrans yang boleh disunting dari KaataGo Admin.
--
-- Isinya cuma satu hal, dan itu disengaja.
--
-- Midtrans dalam pemakaian kita cuma punya SATU nilai: Server Key. Ia
-- bukan penanda melainkan kunci — yang memegangnya bisa menagih dan
-- membatalkan atas nama KaataGo — jadi tempatnya Supabase Secrets, bukan
-- sebuah layar. Tidak ada Client Key, Partner ID, atau Channel ID
-- seperti di GDCPay yang standarnya SNAP.
--
-- Alamat API-nya juga tidak di sini. Midtrans cuma punya dua, keduanya
-- tetap, dan yang dipakai DITURUNKAN dari awalan Server Key:
-- 'SB-Mid-server-' berarti sandbox. Itu lebih aman daripada saklar
-- terpisah — kunci sandbox tidak akan pernah menagih uang sungguhan
-- karena ada yang salah menyetel mode, dan mengganti kuncinya ke
-- produksi sudah cukup untuk memindahkannya.
--
-- Yang tersisa, dan memang berguna disetel tanpa deploy: bank mana yang
-- ditawarkan ke merchant. Saat satu bank bermasalah, mematikannya dari
-- sini jauh lebih cepat daripada menunggu rilis.
--
-- Jalankan sekali:
--   supabase db query --linked -f supabase/midtrans_config.sql

begin;

create table if not exists midtrans_config (
  id boolean primary key default true,
  constraint midtrans_config_satu_baris check (id = true),

  -- MANDIRI ikut di sini meski bukan VA melainkan Bill Payment: yang
  -- diberikan ke pembayar adalah kode biller dan kode bayar, bukan satu
  -- nomor rekening. Bedanya ditangani kode, tapi bagi yang menyetel ia
  -- tetap "bank yang bisa dipakai bayar".
  bank_aktif text[] not null
    default array['BCA', 'BNI', 'BRI', 'CIMB', 'PERMATA', 'BSI', 'MANDIRI'],

  updated_at timestamptz not null default now(),
  updated_by text
);

insert into midtrans_config (id) values (true) on conflict (id) do nothing;

do $$
begin
  -- Daftar kosong berarti tidak satu pun bank ditawarkan: merchant
  -- menekan minta VA dan tidak ada pilihan apa pun yang muncul.
  if not exists (
    select 1 from pg_constraint where conname = 'midtrans_config_bank_tidak_kosong'
  ) then
    alter table midtrans_config add constraint midtrans_config_bank_tidak_kosong
      -- cardinality, BUKAN array_length.
      --
      -- array_length(x, 1) mengembalikan NULL untuk array kosong, dan
      -- CHECK yang berbunyi NULL dianggap LOLOS. Penjaga ini sempat
      -- ditulis begitu dan tidak menolak apa pun — ketahuan hanya
      -- karena dicoba sungguhan ke database, bukan dibaca ulang.
      check (cardinality(bank_aktif) >= 1);
  end if;

  -- Bank di luar yang didukung Midtrans berarti permintaan VA yang
  -- ditolak penyedianya, dan merchant melihat galat tanpa sebab yang
  -- bisa ia perbaiki sendiri.
  if not exists (
    select 1 from pg_constraint where conname = 'midtrans_config_bank_sah'
  ) then
    alter table midtrans_config add constraint midtrans_config_bank_sah
      check (bank_aktif <@ array[
        'BCA', 'BNI', 'BRI', 'CIMB', 'PERMATA', 'BSI', 'MANDIRI']);
  end if;
end $$;

alter table midtrans_config enable row level security;

-- Tidak ada kebijakan INSERT maupun DELETE: barisnya tepat satu dan
-- sudah dibuat di atas. Tidak ada `using (true)` di mana pun — pola itu
-- yang membuat setelan_platform terbaca siapa pun pemegang anon key,
-- dan anon key tertanam di dalam APK.
drop policy if exists midtrans_config_baca on midtrans_config;
create policy midtrans_config_baca on midtrans_config
  for select using (public.is_super_admin());

drop policy if exists midtrans_config_ubah on midtrans_config;
create policy midtrans_config_ubah on midtrans_config
  for update using (public.is_super_admin())
  with check (public.is_super_admin());

comment on table midtrans_config is
  'Setelan Midtrans yang boleh disunting dari KaataGo Admin. Server Key '
  'TIDAK di sini: ia kunci penagihan, tempatnya Supabase Secrets.';

commit;
