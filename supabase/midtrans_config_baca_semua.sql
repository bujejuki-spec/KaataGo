-- Setelan jalur tagihan harus bisa DIBACA pemilik merchant.
--
-- ── Kejadian yang membuat berkas ini ada ────────────────────────────
--
-- `midtrans_config` hanya boleh dibaca super admin. Pemilik merchant
-- bukan super admin, jadi `select()` dari aplikasi memulangkan KOSONG
-- -- bukan galat, karena RLS menyaring barisnya, bukan menolak
-- kuerinya. `maybeSingle()` memulangkan null, dan layar Tagihan jatuh
-- ke nilai bawaan `jalur = 'core'`.
--
-- Akibatnya layar menampilkan dialog pilih bank dan tombol "Buat VA",
-- padahal edge function-nya memakai service_role, membaca jalur yang
-- SEBENARNYA, dan menerbitkan tautan pembayaran. Bank yang dipilih
-- pemilik dibuang begitu saja. Tampilannya berbohong tentang apa yang
-- dikerjakannya -- dan itu jenis kebohongan yang membuat orang
-- melapor "ko masih generate VA" padahal tautannya sudah terbit.
--
-- Isinya tidak ada yang rahasia: bank_aktif dan jalur adalah setelan
-- operasional, dan kunci Midtrans hidup di Supabase secrets, tidak
-- pernah di tabel ini. Yang tetap dikunci: MENGUBAHNYA -- kebijakan
-- UPDATE tidak disentuh berkas ini, jadi hanya super admin yang bisa
-- memindahkan jalur atau mengubah daftar bank.
drop policy if exists midtrans_config_baca on public.midtrans_config;

create policy midtrans_config_baca on public.midtrans_config
  for select
  to authenticated
  using (true);
