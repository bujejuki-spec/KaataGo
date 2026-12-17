-- KaataGo — penyedia pembayaran tagihan, per merchant.
--
-- SATU kolom berisi nama penyedianya, bukan dua saklar boleh-nyala.
-- Dengan begitu "dua-duanya aktif" bukan sekadar keadaan yang dilarang,
-- melainkan keadaan yang tidak bisa diungkapkan — tidak ada baris yang
-- bisa menyatakannya, jadi tidak ada layar atau kode yang perlu
-- mencegahnya.
--
-- Bawaannya midtrans: itu yang sudah berjalan dan terbukti. Resto
-- pindah ke gdc satu per satu, lewat KaataGo Admin, setelah GDCPay
-- terbukti di sandbox.
--
-- Jalankan sekali:
--   supabase db query --linked -f supabase/penyedia_tagihan.sql

begin;

-- Di resto_billing, bukan restaurants: tabel inilah yang memang berisi
-- setelan tagihan per resto, dan dialog setelan di KaataGo Admin sudah
-- menyuntingnya. Menaruhnya di restaurants memaksa satu dialog
-- menyimpan ke dua tabel tanpa alasan.
alter table resto_billing
  add column if not exists penyedia_tagihan text not null default 'midtrans';

-- Nilai di luar kedua ini ditolak database, bukan cuma dihindari kode.
-- Salah ketik di SQL Editor tidak boleh berakhir sebagai resto yang
-- tagihannya tidak bisa dibuatkan VA oleh penyedia mana pun.
do $$
begin
  if not exists (
    select 1 from pg_constraint where conname = 'resto_billing_penyedia_tagihan_sah'
  ) then
    alter table resto_billing
      add constraint resto_billing_penyedia_tagihan_sah
      check (penyedia_tagihan in ('midtrans', 'gdc'));
  end if;
end $$;

comment on column resto_billing.penyedia_tagihan is
  'Penyedia VA tagihan: midtrans atau gdc. Tepat satu, tidak pernah dua.';

commit;
