-- KaataGo — konfigurasi GDCPay yang boleh disunting dari KaataGo Admin.
--
-- HANYA penanda dan alamat. DUA kunci sungguhan tidak pernah masuk ke
-- sini dan tetap di Supabase Secrets:
--
--   GDC_CLIENT_SECRET   kunci HMAC — pemegangnya bisa menandatangani
--                       transaksi apa pun atas nama kita
--   GDC_PRIVATE_KEY     kunci RSA — kalau ia boleh keluar dari server,
--                       tidak ada gunanya memakai kunci asimetris
--
-- Pembatasnya: yang boleh berubah tanpa deploy masuk tabel, yang tidak
-- boleh bocor sekalipun tetap di Secrets.
--
-- Jalankan sekali:
--   supabase db query --linked -f supabase/gdc_config.sql

begin;

create table if not exists gdc_config (
  -- Satu baris, selalu. Tanpa penjaga ini, dua baris berarti dua
  -- konfigurasi dan tidak ada yang tahu mana yang sedang dipakai —
  -- dan "mana yang dipakai" di sini berarti ke rekening siapa uang
  -- tagihan mendarat.
  id boolean primary key default true,
  constraint gdc_config_satu_baris check (id = true),

  base_url text not null default 'https://neo-sandbox-api.gdc.co.id',
  client_key text not null default '',
  partner_id text not null default '',
  channel_id text not null default '',

  updated_at timestamptz not null default now(),
  -- Siapa yang terakhir mengubahnya. Konfigurasi yang menentukan jalur
  -- uang harus punya jejak; tanpa ini, perubahan yang keliru tidak
  -- punya siapa pun untuk ditanyai.
  updated_by text
);

-- ── Penjaga alamat ───────────────────────────────────────────────────
--
-- Inilah penjaga yang paling penting di berkas ini.
--
-- Base URL yang bisa disunting dari layar berarti akun super admin yang
-- bocor bisa mengarahkan panggilan pembayaran ke mana saja — termasuk
-- ke server penyerang yang menjawab "token oke, VA terbit" sambil
-- mencatat setiap nominal dan nomor tagihan yang lewat.
--
-- Dibatasi ke domain GDC saja. Dengan begitu kewenangan terburuk yang
-- bisa disalahgunakan super admin cuma berpindah antara sandbox dan
-- produksi GDC — bukan mengalihkan seluruh jalur uang keluar.
--
-- https wajib: http berarti seluruh tanda tangan dan nomor VA lewat
-- jaringan tanpa sampul.
do $$
begin
  if not exists (
    select 1 from pg_constraint where conname = 'gdc_config_alamat_gdc_saja'
  ) then
    alter table gdc_config add constraint gdc_config_alamat_gdc_saja
      check (base_url ~ '^https://[a-z0-9.-]+\.gdc\.co\.id$');
  end if;
end $$;

insert into gdc_config (id) values (true) on conflict (id) do nothing;

-- ── RLS ──────────────────────────────────────────────────────────────
--
-- TIDAK ADA kebijakan baca untuk umum. Bandingkan dengan
-- setelan_platform yang kebijakan bacanya `USING (true)` — tabel itu
-- bisa dibaca siapa pun yang memegang anon key, dan anon key tertanam
-- di dalam APK. Satu kebijakan `true` di sini akan menerbitkan Client
-- Key dan Partner ID ke setiap orang yang mengunduh aplikasi.
--
-- Edge function membacanya memakai service_role, yang melewati RLS —
-- jadi fungsinya tetap jalan tanpa satu pun kebijakan baca untuk
-- pengguna biasa.
alter table gdc_config enable row level security;

drop policy if exists "gdc_config: super admin baca" on gdc_config;
create policy "gdc_config: super admin baca" on gdc_config
  for select using (public.is_super_admin());

drop policy if exists "gdc_config: super admin ubah" on gdc_config;
create policy "gdc_config: super admin ubah" on gdc_config
  for update using (public.is_super_admin())
  with check (public.is_super_admin());

-- Tidak ada kebijakan INSERT maupun DELETE, dengan sengaja: barisnya
-- sudah ada dan memang cuma boleh satu. Yang perlu dilakukan layar
-- admin hanya UPDATE.

commit;
