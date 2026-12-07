-- ─────────────────────────────────────────────────────────────────────
-- Nomor tagihan yang bisa dibaca: INV-{merchant}-{Bulan}-{Tahun}
-- ─────────────────────────────────────────────────────────────────────
--
-- Sebelumnya: INV-A1B2C3D4E5, sepuluh digit md5 dari id resto dan
-- tanggal jatuh temponya. Unik, dan tidak memberi tahu apa pun. Yang
-- mencocokkan tagihan dengan transfer masuk harus membuka tiap nomor
-- satu per satu untuk tahu ia periode apa.
--
-- Sekarang: INV-Periode-November-2026-c81b.
--
-- ── Kenapa ada empat digit di ujungnya ───────────────────────────────
--
-- `billing_invoices.id` adalah primary key, dan ia dipakai langsung
-- sebagai `order_id` Midtrans -- yang harus unik di seluruh akun,
-- selamanya.
--
-- Jadi INV-Periode-November-2026 saja tidak bisa: ketujuh belas
-- merchant yang ditagih bulan yang sama memperebutkan satu nomor. Yang
-- pertama mendapatkannya, sisanya terpaksa diberi akhiran -2 sampai
-- -17 menurut urutan loop generator -- akhiran yang tidak berarti apa
-- pun, dan bisa berbeda tiap bulan untuk merchant yang sama.
--
-- Empat digit terakhir uuid merchant tidak punya masalah itu: ia tetap
-- sama setiap bulan, jadi nomor tagihan satu merchant berderet rapi
-- sepanjang tahun. Diperiksa ke data yang ada: 17 merchant, 17 kode
-- berbeda.
--
-- ── Panjangnya ───────────────────────────────────────────────────────
--
-- 'INV-Periode-' (12) + nama bulan terpanjang 'September' (9) + '-2026'
-- (5) + '-' + 4 digit = 31 karakter, selalu. Midtrans membatasi
-- order_id 50, dan permintaan VA kedua untuk tagihan yang sama menambah
-- '.2' -- jadi 33 dari 50. Nama merchant tidak ikut, jadi tidak ada
-- nama sepanjang apa pun yang bisa mempengaruhinya.
--
-- ── Nomor yang sudah ada TIDAK diubah ────────────────────────────────
--
-- `billing_invoices.id` dirujuk `gl_journal_entries.reference_id`,
-- order_id di Midtrans, dan catatan pembayaran. Menamai ulang yang
-- sudah ada akan meninggalkan baris jurnal yang menunjuk nomor yang
-- tidak ada lagi -- dan pembayaran yang datang untuk order_id lama
-- tidak akan menemukan tagihannya. Hanya tagihan BARU memakai bentuk
-- ini.
--
-- Jalankan sekali:  supabase db query --linked -f supabase/nomor_tagihan_merchant.sql

begin;

-- Jalanan sebelumnya berkas ini memasang _slug_merchant, untuk bentuk
-- nomor yang memuat nama merchant. Bentuknya diganti sebelum ada
-- tagihan yang terbit dengannya, jadi fungsi itu sekarang mati.
--
-- Dibuang, bukan dibiarkan: fungsi tak terpakai di database adalah
-- fungsi yang suatu saat dipanggil seseorang karena namanya terdengar
-- benar.
drop function if exists _slug_merchant(text);

-- ─────────────────────────────────────────────────────────────────────
-- 1. Nama bulan Indonesia
-- ─────────────────────────────────────────────────────────────────────
--
-- Ditulis sebagai daftar, BUKAN to_char(d, 'TMMonth').
--
-- to_char dengan TM mengikuti lc_time server. Di Supabase itu bukan
-- id_ID, jadi yang keluar "December" -- dan kalau suatu hari lc_time
-- diubah, nomor tagihan bulan berikutnya berganti bahasa di tengah
-- tahun tanpa ada yang mengubah kode apa pun.
create or replace function _nama_bulan_id(p_tanggal date)
returns text
language sql
immutable
as $$
  select (array[
    'Januari','Februari','Maret','April','Mei','Juni',
    'Juli','Agustus','September','Oktober','November','Desember'
  ])[extract(month from p_tanggal)::int];
$$;

-- ─────────────────────────────────────────────────────────────────────
-- 2. Nomor tagihan, dijamin belum terpakai
-- ─────────────────────────────────────────────────────────────────────
--
-- Bulannya diambil dari period_start, bukan dari hari penerbitannya:
-- tagihan terbit tanggal 1 untuk periode bulan SEBELUMNYA, dan nomor
-- bertuliskan bulan terbitnya akan menyebut bulan yang isinya belum
-- ditagih.
--
-- Pengulangan di ujungnya untuk dua merchant yang namanya sama sesudah
-- dibersihkan -- "Kopi Maman" dan "Kopi, Maman" memberi slug yang sama.
-- Tanpa ini, yang kedua gagal insert dengan galat kunci ganda, dan
-- tagihannya tidak terbit sama sekali bulan itu.
create or replace function _nomor_tagihan(p_resto_id uuid, p_period_start date)
returns text
language plpgsql
stable
set search_path = public
as $$
declare
  v_dasar text;
  v_calon text;
  i integer := 1;
begin
  v_dasar := 'INV-Periode-'
          || _nama_bulan_id(p_period_start) || '-'
          || extract(year from p_period_start)::text || '-'
          || right(p_resto_id::text, 4);

  -- Pengulangan ini seharusnya tidak pernah berputar.
  --
  -- Empat digit hex memberi 65.536 kemungkinan, dan merchant yang
  -- ditagih jauh lebih sedikit. Tapi "seharusnya tidak pernah" bukan
  -- jaminan: dua merchant yang kebetulan berakhiran sama akan membuat
  -- insert kedua gagal dengan galat kunci ganda, dan tagihannya tidak
  -- terbit sama sekali bulan itu -- kegagalan yang tidak akan terlihat
  -- sampai ada yang bertanya kenapa satu merchant tidak pernah ditagih.
  v_calon := v_dasar;
  while exists (select 1 from billing_invoices where id = v_calon) loop
    i := i + 1;
    v_calon := v_dasar || '-' || i::text;
  end loop;

  return v_calon;
end;
$$;

-- ─────────────────────────────────────────────────────────────────────
-- 3. Generator memakai nomor itu
-- ─────────────────────────────────────────────────────────────────────
--
-- Ditulis ulang dari definisi yang BERJALAN, satu potong teks ditukar.
-- Menyalin seluruh fungsinya ke berkas ini berarti versi di sini
-- bersaing dengan versi di berkas aslinya, dan yang dijalankan terakhir
-- menang -- pola yang sudah pernah memundurkan batasan di database ini.
do $$
declare
  v_def text;
  v_lama text := '''INV-'' || upper(substr(md5(b.resto_id || v_due::text), 1, 10))';
  v_baru text := '_nomor_tagihan(b.resto_id, v_mulai)';
begin
  select pg_get_functiondef(p.oid) into v_def
  from pg_proc p
  join pg_namespace ns on ns.oid = p.pronamespace
  where ns.nspname = 'public' and p.proname = 'generate_billing_invoices';

  if v_def is null then
    raise exception 'generate_billing_invoices tidak ada';
  end if;

  if position(v_lama in v_def) = 0 then
    -- Sudah ditukar sebelumnya, atau bentuknya berubah. Keduanya harus
    -- dibedakan: yang pertama aman diabaikan, yang kedua tidak.
    if position(v_baru in v_def) > 0 then
      raise notice 'generate_billing_invoices sudah memakai _nomor_tagihan';
      return;
    end if;
    raise exception 'bentuk nomor lama tidak ditemukan; periksa fungsinya dulu';
  end if;

  execute replace(v_def, v_lama, v_baru);
  raise notice 'generate_billing_invoices ditulis ulang';
end $$;

commit;

-- ─────────────────────────────────────────────────────────────────────
-- 4. Laporan: bentuk nomornya untuk tiap merchant yang ditagih
-- ─────────────────────────────────────────────────────────────────────
--
-- Panjangnya ikut diperiksa. Midtrans membatasi order_id 50 karakter,
-- dan permintaan VA kedua untuk tagihan yang sama menambah ".2" -- jadi
-- 48 adalah batas yang masih aman.

select
  r.name as merchant,
  _nomor_tagihan(r.id, (date_trunc('month', current_date) - interval '1 month')::date)
    as contoh_nomor,
  length(_nomor_tagihan(r.id,
    (date_trunc('month', current_date) - interval '1 month')::date)) as panjang
from restaurants r
order by panjang desc, r.name;
