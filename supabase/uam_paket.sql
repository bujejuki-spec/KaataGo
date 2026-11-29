-- KaataGo — UAM per PAKET langganan.
--
-- Aman diulang.
--
-- ── Kenapa terpisah dari menu_access ─────────────────────────────────
--
-- `menu_access` menjawab "siapa boleh apa di merchant ini": satu baris
-- per (resto, peran, menu). Yang diatur di sana keputusan tentang ORANG
-- — kasir cabang ini tidak boleh melihat Jurnal GL.
--
-- Tabel ini menjawab pertanyaan yang berbeda: "paket ini dapat apa".
-- Keputusannya tentang PRODUK, sama untuk setiap merchant yang membeli
-- paket itu, dan tidak ada hubungannya dengan peran siapa pun.
--
-- Disatukan, keduanya akan saling menimpa: menaikkan paket sebuah
-- merchant harus mengubah ratusan baris per-peran miliknya, dan
-- menurunkannya harus mengembalikannya. Terpisah, menaikkan paket cuma
-- mengubah satu angka di langganannya.
--
-- ── Yang berlaku: yang paling membatasi ──────────────────────────────
--
-- Akses akhir seseorang adalah yang TERSEMPIT antara keduanya. Paket
-- Basic yang tidak membeli Jurnal GL berarti tidak ada seorang pun di
-- merchant itu yang melihatnya, setinggi apa pun perannya — dan owner
-- yang bisa menembus batas paketnya membuat paket berhenti berarti.
--
-- Sebaliknya juga: paket yang membuka sebuah menu tidak membatalkan
-- pembatasan per-peran. Premium membuka Jurnal GL untuk merchant itu,
-- tapi kasirnya tetap tidak melihatnya kalau KaataGo Admin menutupnya.

begin;

create table if not exists paket_menu_access (
  -- 'basic' | 'premium'
  paket text not null,

  -- Nama menunya, apa adanya seperti yang tertulis di aplikasi — sama
  -- dengan menu_access. Bukan kode tersendiri: kode berarti dua nama
  -- untuk satu hal, dan yang kedua selalu tertinggal saat yang pertama
  -- diganti.
  menu_key text not null,

  -- 'none' | 'view' | 'edit'
  level text not null default 'edit',

  updated_by text,
  updated_at timestamptz not null default now(),

  primary key (paket, menu_key)
);

alter table paket_menu_access drop constraint if exists paket_menu_access_paket_check;
alter table paket_menu_access add constraint paket_menu_access_paket_check
  check (paket in ('basic', 'premium'));

alter table paket_menu_access drop constraint if exists paket_menu_access_level_check;
alter table paket_menu_access add constraint paket_menu_access_level_check
  check (level in ('none', 'view', 'edit'));

alter table paket_menu_access enable row level security;

-- Dibaca siapa pun yang sudah masuk.
--
-- Aplikasi di tangan kasir perlu tahu menu apa yang dibeli merchantnya,
-- dan yang menanyakannya perangkat orang itu. Isinya bukan rahasia:
-- daftar fitur tiap paket memang tertulis di halaman harga.
drop policy if exists "paket_menu_access: baca" on paket_menu_access;
create policy "paket_menu_access: baca" on paket_menu_access
  for select using (auth.uid() is not null);

-- Ditulis KaataGo Admin saja. Merchant yang bisa mengatur isi paketnya
-- sendiri berarti tidak membeli apa pun.
drop policy if exists "paket_menu_access: super admin ubah" on paket_menu_access;
create policy "paket_menu_access: super admin ubah" on paket_menu_access
  for all using (is_super_admin()) with check (is_super_admin());

grant select on paket_menu_access to authenticated;
grant insert, update, delete on paket_menu_access to authenticated;

commit;
