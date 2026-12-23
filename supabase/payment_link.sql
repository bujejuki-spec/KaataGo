-- Jalur pembayaran Midtrans: Core API atau Payment Link.
--
-- Akun yang belum dibuka untuk Core API menolak SETIAP kanal dengan
-- 402 "Payment channel is not activated" -- bukan hanya bank tertentu,
-- dan bukan karena payload-nya kurang; payload minimal dari
-- dokumentasi Midtrans sendiri ditolak dengan galat yang sama, dan
-- GoPay pun ikut ditolak. Yang masih terbuka di akun seperti itu
-- adalah Payment Link API, yang memakai Server Key yang sama persis.
--
-- Disimpan sebagai setelan, bukan ditebak dari galat. Mencoba Core API
-- lebih dulu lalu diam-diam berpindah saat ditolak membuat merchant
-- kadang melihat nomor VA dan kadang melihat tautan, tanpa pola yang
-- bisa dijelaskan kepadanya.
alter table midtrans_config
  add column if not exists jalur text not null default 'core';

alter table midtrans_config
  drop constraint if exists midtrans_config_jalur_check;

alter table midtrans_config
  add constraint midtrans_config_jalur_check
  check (jalur in ('core', 'payment_link'));

-- Tautan pembayaran yang sudah terbit untuk satu tagihan.
--
-- Dipakai ulang selama masih berlaku, dengan alasan yang sama seperti
-- nomor VA: resto yang menutup layarnya lalu kembali tidak boleh
-- mendapat tautan baru, karena tautan lama yang sudah terlanjur
-- disimpan atau diteruskan akan diam-diam berhenti berlaku.
--
-- Masa berlakunya ikut kolom va_expires_at, bukan kolom sendiri:
-- tautan dan nomor VA tidak pernah hidup bersamaan pada satu tagihan.
alter table billing_invoices
  add column if not exists payment_url text;
