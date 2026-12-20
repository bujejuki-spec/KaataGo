-- ═══════════════════════════════════════════════════════════════════
-- KaataGo — seluruh migrasi yang tertunda, dalam satu berkas.
--
-- DIHASILKAN OLEH scripts/gabung_sql.sh — jangan disunting di sini.
-- Suntingannya akan hilang saat berkas ini dibuat ulang; sunting berkas
-- aslinya di supabase/ lalu jalankan skripnya lagi.
--
-- Cara pakai: salin seluruh isinya ke SQL Editor Supabase, jalankan.
-- Aman dijalankan berulang kali.
--
-- Tiap bagian punya begin/commit sendiri. Artinya kalau ada satu bagian
-- yang gagal, bagian sebelumnya tetap tersimpan — yang perlu diulang
-- hanya bagian yang gagal itu dan sesudahnya. Perhatikan pesan galat
-- Supabase: nomor bagiannya tertulis di komentar pemisah di bawah.
-- ═══════════════════════════════════════════════════════════════════



-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 1 dari 122 — master_bank.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo — Master Bank, dipindahkan dari kode ke basis data.
--
-- ── Kenapa ───────────────────────────────────────────────────────────
--
-- Daftar bank berubah karena merger, ganti nama, dan bank baru — bukan
-- karena aplikasinya berubah. Selama daftarnya tertanam di APK, satu
-- bank berganti nama berarti rilis baru, dan tiap merchant harus
-- memasang ulang sebelum bisa memilihnya.
--
-- Sekarang masternya di sini dan diurus dari KaataGo Admin.
--
-- ── Daftar bawaan di kode TETAP ADA ─────────────────────────────────
--
-- Sebagai cadangan, bukan sebagai sumber. KaataGo offline-first:
-- pemilik yang mengisi rekening di tempat tanpa sinyal tidak boleh
-- mendapat droplist kosong. Aplikasi memakai yang dari sini begitu
-- terbaca, menyimpannya, dan jatuh ke daftar bawaan kalau belum pernah
-- berhasil membacanya.
--
-- ── Sandi boleh kosong, dan itu disengaja ────────────────────────────
--
-- Bank yang sandinya belum terverifikasi tetap bisa dipilih; yang
-- hilang cuma keterangan "Kode 014" di bawah namanya. Memaksa sandi
-- ada berarti bank yang sah tidak bisa didaftarkan hanya karena satu
-- kolom keterangan belum terisi.
--
-- Sandi TIDAK unik: SMBC Indonesia dan Jenius sama-sama 213, karena
-- memang satu bank.

create table if not exists public.bank_codes (
  id         uuid primary key default gen_random_uuid(),
  nama       text not null,
  sandi      text,
  bic        text,
  aktif      boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- Nama unik tanpa peduli besar-kecil huruf.
--
-- Keunikan rekening merchant ditentukan pasangan `lower(bank_name)` dan
-- nomor rekening. Membiarkan "BCA" dan "bca" hidup berdampingan di
-- master berarti rekening yang sama bisa berakhir sebagai dua baris
-- dengan mutasi tertaut sebagian — kekeliruan yang tidak pernah muncul
-- sebagai galat, cuma sebagai rekonsiliasi yang tidak pernah cocok.
create unique index if not exists bank_codes_nama_unik
  on public.bank_codes (lower(nama));

alter table public.bank_codes drop constraint if exists bank_codes_sandi_check;
alter table public.bank_codes add constraint bank_codes_sandi_check
  check (sandi is null or sandi ~ '^[0-9]{3}$');

alter table public.bank_codes enable row level security;

-- Dibaca siapa pun. Daftar bank bukan rahasia, dan yang membutuhkannya
-- adalah layar rekening merchant — termasuk sebelum sesinya penuh
-- terbentuk.
drop policy if exists "bank_codes: semua boleh baca" on public.bank_codes;
create policy "bank_codes: semua boleh baca" on public.bank_codes
  for select using (true);

-- Ditulis hanya KaataGo. Ini master lintas-merchant: satu merchant yang
-- bisa menyuntingnya mengubah daftar milik semua merchant lain.
drop policy if exists "bank_codes: super admin kelola" on public.bank_codes;
create policy "bank_codes: super admin kelola" on public.bank_codes
  for all using (is_super_admin()) with check (is_super_admin());

create or replace function public.bank_codes_sentuh()
returns trigger language plpgsql as $fn$
begin
  new.updated_at := now();
  return new;
end;
$fn$;

drop trigger if exists trg_bank_codes_sentuh on public.bank_codes;
create trigger trg_bank_codes_sentuh before update on public.bank_codes
  for each row execute function public.bank_codes_sentuh();

-- Seed. Aman diulang: yang sudah ada DIBIARKAN apa adanya, karena
-- KaataGo Admin boleh sudah membetulkannya sejak seed ini ditulis.
insert into public.bank_codes (nama, sandi, bic)
values
    ('Allo Bank', '567', 'ALOBIDJA'),
    ('Artha Graha', '037', 'ARTGIDJA'),
    ('Bali', '129', 'ABALIDBS'),
    ('BCA', '014', 'CENAIDJA'),
    ('BJB', '110', 'PDJBIDJA'),
    ('Blu BCA Digital', '501', 'BBLUIDJA'),
    ('BNI', '009', 'BNINIDJA'),
    ('BRI', '002', 'BRINIDJA'),
    ('BSI', '451', 'BSMDIDJA'),
    ('BTN', '200', 'BTANIDJA'),
    ('Bukopin', '441', 'BBUKIDJA'),
    ('CIMB Niaga', '022', 'BNIAIDJA'),
    ('Citibank Indonesia', '031', 'CITIIDJX'),
    ('Danamon', '011', 'BDINIDJA'),
    ('DBS Indonesia', '046', 'DBSBIDJA'),
    ('DKI', '111', 'BDKIIDJ1'),
    ('HSBC Indonesia', '087', 'HSBCIDJA'),
    ('Jago', '542', 'JAGBIDJA'),
    ('Jateng', '113', 'PDJGIDJ1'),
    ('Jatim', '114', 'PDJTIDJ1'),
    ('Kalbar', '123', 'PDKBIDJ1'),
    ('Kalsel', '122', 'PDKSIDJ1'),
    ('Kaltimtara', '124', 'PDKTIDJ1'),
    ('Krom', '459', 'BUSTIDJ1'),
    ('Mandiri', '008', 'BMRIIDJA'),
    ('Maybank', '016', 'IBBKIDJA'),
    ('Mega', '426', 'MEGAIDJA'),
    ('Muamalat', '147', 'MUABIDJA'),
    ('Nagari', '118', 'PDSBIDJ1'),
    ('Neo Commerce', '490', 'YUDBIDJ1'),
    ('NTB Syariah', '128', 'PDNBIDJ1'),
    ('OCBC', '028', 'NISPIDJA'),
    ('Panin', '019', 'PINBIDJA'),
    ('Papua', '132', 'PDIJIDJ1'),
    ('Permata', '013', 'BBBAIDJA'),
    ('Riau Kepri Syariah', '119', 'PDRIIDJA'),
    ('Seabank', '535', 'SSPIIDJA'),
    ('Sinarmas', '153', 'SBJKIDJA'),
    ('SMBC', '213', 'SUNIIDJA'),
    ('Standard Chartered', '050', 'SCBLIDJX'),
    ('Sulselbar', '126', 'PDWSIDJA'),
    ('Sumsel Babel', '120', 'BSSPIDSP'),
    ('Sumut', '117', 'PDSUIDJ1'),
    ('Superbank', '562', 'FAMAIDJ1'),
    ('UOB Indonesia', '023', 'BBIJIDJA')
on conflict do nothing;

select count(*)::text || ' bank di master' as hasil from public.bank_codes;


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 2 dari 122 — employee_surrogate_key.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo — email karyawan jadi bisa diubah.
--
-- Jalankan SETELAH owner_multi_resto.sql. Aman dijalankan berulang kali.
--
-- Selama ini baris karyawan dikenali dari emailnya sendiri, jadi
-- mengubah email berarti mengubah identitas barisnya — yang bukan
-- "mengubah", melainkan membuat orang baru dan meninggalkan yang lama.
-- Karena itu kolomnya dikunci di layar admin.
--
-- Sekarang barisnya punya id sendiri yang tidak berarti apa-apa selain
-- "baris ini". Email kembali menjadi data biasa: boleh salah ketik saat
-- didaftarkan, boleh diperbaiki nanti, tanpa kehilangan riwayat apa pun
-- yang menempel pada baris itu.

begin;

-- Kolom baru terisi otomatis untuk baris yang sudah ada, karena
-- defaultnya dihitung per baris saat kolomnya ditambahkan.
alter table employees add column if not exists id uuid not null default gen_random_uuid();

do $$
begin
  if not exists (
    select 1 from pg_constraint
    where conrelid = 'employees'::regclass and contype = 'p'
  ) then
    alter table employees add constraint employees_pkey primary key (id);
  end if;
end $$;

-- Pasangan (email, resto_id) tetap unik: satu orang tetap tidak boleh
-- terdaftar dua kali di resto yang sama. Yang berubah hanya soal apa
-- yang menjadi identitas barisnya.
do $$
begin
  begin
    create unique index if not exists employees_email_resto_uidx
      on employees (email, resto_id) nulls not distinct;
  exception when syntax_error or feature_not_supported then
    create unique index if not exists employees_email_resto_uidx
      on employees (email, resto_id);
  end;
end $$;

commit;


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 3 dari 122 — promo_banner.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo — banner promo per resto.
--
-- Jalankan kapan saja setelah schema.sql. Aman dijalankan berulang kali.
--
-- Bannernya milik resto, bukan milik KaataGo: tiap resto memasang
-- promonya sendiri, dan customer hanya melihat banner resto yang sedang
-- dia buka.

begin;

create table if not exists promo_banners (
  id uuid primary key default gen_random_uuid(),
  resto_id uuid not null references restaurants(id),

  -- Gambar disimpan langsung sebagai base64 di barisnya, sama seperti
  -- logo resto dan foto produk. Tidak ada storage bucket baru yang perlu
  -- disiapkan dan dijaga izinnya — dan banner jumlahnya sedikit, tidak
  -- seperti foto struk yang tumbuh tiap hari.
  image_base64 text not null,

  title text,
  description text,

  -- Nonaktif berarti disimpan tapi tidak ditampilkan. Promo musiman
  -- biasanya kembali dipakai tahun depan, jadi menghapusnya berarti
  -- mengunggah ulang gambar yang sama.
  active boolean not null default true,

  -- Urutan tampil. Promo utama harus bisa ditaruh di depan tanpa
  -- menghapus dan mengunggah ulang yang lain.
  sort_order integer not null default 0,

  created_by text,
  created_at timestamptz not null default now()
);

create index if not exists idx_promo_banners_resto
  on promo_banners(resto_id, active, sort_order);

alter table promo_banners enable row level security;

-- Dibaca siapa saja, termasuk tamu: banner promo justru ditujukan untuk
-- orang yang belum punya akun.
drop policy if exists "promo_banners: public read" on promo_banners;
create policy "promo_banners: public read" on promo_banners
  for select using (true);

-- Yang mengelola hanya admin restonya sendiri (dan owner, yang lolos
-- setiap pemeriksaan peran lewat is_resto_employee), atau super_admin.
drop policy if exists "promo_banners: admin manage" on promo_banners;
create policy "promo_banners: admin manage" on promo_banners
  for all
  using (is_super_admin() or is_resto_employee(resto_id, array['owner','admin']))
  with check (is_super_admin() or is_resto_employee(resto_id, array['owner','admin']));

commit;


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 4 dari 122 — rilis_setor_petty_inbox.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo — setoran & top up petty cash berjenjang, GL Suspense, dan
-- kotak masuk pengumuman.
--
-- SATU file untuk seluruh rilis ini; menggantikan deposit_approval.sql
-- dan inbox_and_petty_approval.sql yang sebelumnya terpisah. Aman
-- dijalankan berulang kali.
--
-- Alurnya:
--   Kasir/Admin mencatat  → status 'pending', uang ditampung di GL
--                           Suspense (setoran dan petty cash punya
--                           akun suspense masing-masing).
--   Finance mengonfirmasi → dipindah dari suspense ke akun tujuannya.
--   Finance menolak       → dikembalikan ke akun asalnya.
--
-- Mengonfirmasi hanya milik Finance (dan Owner, yang lolos setiap
-- pemeriksaan peran). Admin disamakan dengan kasir: keduanya mengajukan,
-- bukan memutuskan — persetujuan atas permintaan sendiri tidak berarti
-- apa-apa.

-- ARAH JURNAL. Aplikasi ini memakai satu kesepakatan di seluruh
-- layarnya: **kredit = uang masuk ke akun itu, debit = uang keluar**.
-- Penjualan mengkredit akun pemasukan, dan panah di layar Jurnal GL
-- mengikuti aturan yang sama.
--
-- Kesepakatan akuntansi aset yang biasa (aset bertambah = debit) adalah
-- kebalikannya, dan sempat terpakai di sini — akibatnya setoran tunai
-- menambah sisi yang sama dengan penjualan alih-alih menguranginya, dan
-- di layar terbaca seolah GL Suspense yang mengeluarkan uang.

begin;


-- ── 1. Status persetujuan ────────────────────────────────────────────
alter table cash_deposits add column if not exists status text not null default 'pending';
alter table cash_deposits add column if not exists reviewed_by text;
alter table cash_deposits add column if not exists reviewed_at timestamptz;
alter table cash_deposits add column if not exists review_note text;

alter table cash_deposits drop constraint if exists cash_deposits_status_check;
alter table cash_deposits add constraint cash_deposits_status_check
  check (status in ('pending', 'approved', 'rejected'));

-- Setoran yang sudah terlanjur tercatat sebelum alur ini ada memang sudah
-- masuk GL Total Saldo, jadi statusnya disamakan dengan 'approved' —
-- menandainya 'pending' akan meminta Finance menyetujui sesuatu yang
-- uangnya sudah lama diakui.
update cash_deposits set status = 'approved' where status = 'pending' and created_at < now() - interval '1 second';

create index if not exists idx_cash_deposits_status on cash_deposits(resto_id, status);

-- ── 2. GL Suspense ───────────────────────────────────────────────────
-- Batasan payment_method dipasang sekali saja, di bagian GL Suspense
-- Petty Cash di bawah — daftarnya sudah memuat 'suspense' sekaligus
-- 'suspense_petty'. Memasang daftar yang lebih pendek lebih dulu membuat
-- file ini menolak dirinya sendiri saat dijalankan ulang, karena baris
-- 'suspense_petty' yang dibuatnya sudah ada.

-- ── 3. Jurnal saat setoran diajukan ──────────────────────────────────
-- Uang meninggalkan laci, tapi berhenti dulu di Suspense.
create or replace function log_cash_deposit_journal()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_cash_gl record;
  v_suspense_gl record;
  v_date date := (now() at time zone 'Asia/Jakarta')::date;
  v_time time := (now() at time zone 'Asia/Jakarta')::time;
  v_ref text := upper(substr(new.id::text, 1, 8));
begin
  select * into v_cash_gl from _gl_account_for(new.resto_id, 'cash');
  if v_cash_gl.gl_code is not null and v_cash_gl.gl_code <> '' then
    insert into gl_journal_entries (
      resto_id, entry_date, entry_time, gl_code, gl_name,
      reference_type, reference_id, amount, entry_type, description
    ) values (
      new.resto_id, v_date, v_time,
      v_cash_gl.gl_code, v_cash_gl.gl_name, 'cash_deposit', new.id::text,
      new.amount, 'debit', 'Setor tunai #' || v_ref || ' (menunggu approval)'
    );
  end if;

  select * into v_suspense_gl from _gl_account_for(new.resto_id, 'suspense');
  if v_suspense_gl.gl_code is not null and v_suspense_gl.gl_code <> '' then
    insert into gl_journal_entries (
      resto_id, entry_date, entry_time, gl_code, gl_name,
      reference_type, reference_id, amount, entry_type, description
    ) values (
      new.resto_id, v_date, v_time,
      v_suspense_gl.gl_code, v_suspense_gl.gl_name, 'cash_deposit', new.id::text,
      new.amount, 'credit', 'Titipan setoran #' || v_ref
    );
  end if;

  return new;
end;
$$;

-- ── 4. Jurnal saat disetujui / ditolak ───────────────────────────────
-- Dipicu oleh perubahan status, dan hanya untuk baris yang berubah, jadi
-- setoran lain yang masih menunggu tidak ikut terbawa.
create or replace function log_cash_deposit_review()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_suspense_gl record;
  v_target_gl record;
  v_date date := (now() at time zone 'Asia/Jakarta')::date;
  v_time time := (now() at time zone 'Asia/Jakarta')::time;
  v_ref text := upper(substr(new.id::text, 1, 8));
  v_target text;
  v_note text;
begin
  if new.status = old.status or old.status <> 'pending' then
    return new;
  end if;

  select * into v_suspense_gl from _gl_account_for(new.resto_id, 'suspense');
  if v_suspense_gl.gl_code is not null and v_suspense_gl.gl_code <> '' then
    insert into gl_journal_entries (
      resto_id, entry_date, entry_time, gl_code, gl_name,
      reference_type, reference_id, amount, entry_type, description
    ) values (
      new.resto_id, v_date, v_time,
      v_suspense_gl.gl_code, v_suspense_gl.gl_name, 'cash_deposit', new.id::text,
      new.amount, 'debit', 'Titipan setoran #' || v_ref || ' dilepas'
    );
  end if;

  if new.status = 'approved' then
    v_target := 'total_balance';
    v_note := 'Setoran #' || v_ref || ' disetujui';
  else
    -- Ditolak: uangnya kembali menjadi tanggung jawab laci kasir.
    v_target := 'cash';
    v_note := 'Setoran #' || v_ref || ' ditolak, kembali ke kas';
  end if;

  select * into v_target_gl from _gl_account_for(new.resto_id, v_target);
  if v_target_gl.gl_code is not null and v_target_gl.gl_code <> '' then
    insert into gl_journal_entries (
      resto_id, entry_date, entry_time, gl_code, gl_name,
      reference_type, reference_id, amount, entry_type, description
    ) values (
      new.resto_id, v_date, v_time,
      v_target_gl.gl_code, v_target_gl.gl_name, 'cash_deposit', new.id::text,
      new.amount, 'credit', v_note
    );
  end if;

  return new;
end;
$$;

drop trigger if exists trg_log_cash_deposit_review on cash_deposits;
create trigger trg_log_cash_deposit_review
  after update of status on cash_deposits
  for each row execute function log_cash_deposit_review();

-- ── 5. Hanya Finance/Admin/Owner yang boleh menyetujui ───────────────
-- Kasir dan Admin tetap boleh menambah setoran, tapi tidak boleh
-- mengubah statusnya sendiri. Owner ikut lolos lewat klausa 'owner' di
-- dalam is_resto_employee.
drop policy if exists "cash_deposits: finance review" on cash_deposits;
create policy "cash_deposits: finance review" on cash_deposits
  for update
  using (is_resto_employee(resto_id, array['finance']))
  with check (is_resto_employee(resto_id, array['finance']));


-- ─────────────────────────────────────────────────────────────────────
-- 1. Rekening tujuan pada setoran tunai
-- ─────────────────────────────────────────────────────────────────────
-- Tanpa ini, "sudah disetor" tidak menyebut ke mana. Saat Finance
-- memeriksa mutasi bank, tidak ada yang bisa dicocokkan selain nominal.
alter table cash_deposits add column if not exists bank_name text;
alter table cash_deposits add column if not exists account_number text;
alter table cash_deposits add column if not exists account_holder text;

-- ─────────────────────────────────────────────────────────────────────
-- 2. Approval top up petty cash
-- ─────────────────────────────────────────────────────────────────────
-- Kasir kini boleh mengajukan top up, tapi uangnya belum diakui masuk
-- petty cash sampai Finance menyetujui. Selama menunggu, nilainya
-- ditampung di GL Suspense Petty Cash — sengaja terpisah dari suspense
-- setoran bank, supaya Finance bisa melihat berapa yang tertahan pada
-- masing-masing alur tanpa harus memilahnya satu per satu.
alter table petty_cash_entries add column if not exists status text not null default 'approved';
alter table petty_cash_entries add column if not exists requested_by text;
alter table petty_cash_entries add column if not exists reviewed_by text;
alter table petty_cash_entries add column if not exists reviewed_at timestamptz;
alter table petty_cash_entries add column if not exists review_note text;

alter table petty_cash_entries drop constraint if exists petty_cash_entries_status_check;
alter table petty_cash_entries add constraint petty_cash_entries_status_check
  check (status in ('pending', 'approved', 'rejected'));

-- Baris lama dibuat oleh Finance sendiri, jadi memang sudah setara
-- disetujui — default kolomnya 'approved' supaya riwayat tidak
-- tiba-tiba minta persetujuan ulang.
create index if not exists idx_petty_cash_status on petty_cash_entries(resto_id, status);

-- Kasir boleh mengajukan dan melihat, tapi tidak boleh menyetujui —
-- persetujuan atas permintaannya sendiri tidak berarti apa-apa.
drop policy if exists "petty_cash_entries: kasir request" on petty_cash_entries;
create policy "petty_cash_entries: kasir request" on petty_cash_entries
  for insert with check (is_resto_employee(resto_id, array['admin', 'finance', 'kasir']));

drop policy if exists "petty_cash_entries: staff read" on petty_cash_entries;
create policy "petty_cash_entries: staff read" on petty_cash_entries
  for select using (is_resto_employee(resto_id, array['admin', 'finance', 'kasir']));

-- ─────────────────────────────────────────────────────────────────────
-- 3. GL Suspense Petty Cash
-- ─────────────────────────────────────────────────────────────────────
-- Daftarnya sengaja sama persis di semua berkas yang menyentuh batasan
-- ini, bukan hanya sepanjang yang dibutuhkan berkas ini sendiri.
--
-- Sebelumnya tiap berkas menuliskan daftar sepanjang zamannya, dan
-- itu berjalan baik tepat satu kali — saat dijalankan berurutan pada
-- database kosong. Menjalankan ulang berkas yang lebih tua sesudah
-- yang lebih baru berarti menyempitkan daftarnya lagi, dan barisan
-- akun yang terlanjur dibuat berkas yang lebih baru langsung
-- melanggarnya:
--
--   check constraint "gl_accounts_payment_method_check" is violated
--   by some row
--
-- Padahal tidak ada satu pun data yang salah. Yang salah adalah
-- batasannya yang mundur. Satu daftar untuk semua menutup itu.
alter table gl_accounts drop constraint if exists gl_accounts_payment_method_check;
alter table gl_accounts add constraint gl_accounts_payment_method_check
  check (
    payment_method in
    ('cash', 'qris', 'qris_static', 'transfer', 'petty_cash',
     'income_aggregate', 'total_balance',
     'ppn', 'service', 'app_fee', 'suspense', 'suspense_petty', 'gateway_fee', 'discount',
     'subscription', 'subscription_discount', 'voucher', 'voucher_redeem',
     'capital', 'cash_variance', 'other_income',
     'cash_pickup', 'company_cash', 'company_bank', 'opening_balance'));

-- ─────────────────────────────────────────────────────────────────────
-- 4. Jurnal petty cash mengikuti statusnya
-- ─────────────────────────────────────────────────────────────────────
-- Saat diajukan: sumbernya berkurang, nilainya mengendap di Suspense
-- Petty Cash. Saat disetujui: berpindah dari suspense ke petty cash.
-- Saat ditolak: dikembalikan ke sumbernya semula.
create or replace function log_petty_cash_journal()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_petty_gl record;
  v_source_gl record;
  v_suspense_gl record;
  v_date date := (now() at time zone 'Asia/Jakarta')::date;
  v_time time := (now() at time zone 'Asia/Jakarta')::time;
  v_ref text := upper(substr(new.id::text, 1, 8));
  v_label text;
begin
  v_label := case new.source
    when 'cash_withdrawal' then 'Saldo Cash'
    when 'income_withdrawal' then 'Saldo Non Cash'
    else null
  end;

  -- Sumbernya berkurang begitu diajukan, apa pun statusnya: uangnya
  -- memang sudah diambil dari sana. Top up manual adalah modal dari
  -- luar, jadi tidak punya lawan akun.
  if v_label is not null then
    select * into v_source_gl from _gl_account_for(
      new.resto_id,
      case when new.source = 'cash_withdrawal' then 'cash' else 'income_aggregate' end
    );
    if v_source_gl.gl_code is not null and v_source_gl.gl_code <> '' then
      insert into gl_journal_entries (
        resto_id, entry_date, entry_time, gl_code, gl_name,
        reference_type, reference_id, amount, entry_type, description
      ) values (
        new.resto_id, v_date, v_time,
        v_source_gl.gl_code, v_source_gl.gl_name, 'petty_cash', new.id::text,
        new.amount, 'debit', 'Dipindah ke Petty Cash #' || v_ref
      );
    end if;
  end if;

  if new.status = 'pending' then
    -- Menunggu persetujuan: berhenti dulu di suspense.
    select * into v_suspense_gl from _gl_account_for(new.resto_id, 'suspense_petty');
    if v_suspense_gl.gl_code is not null and v_suspense_gl.gl_code <> '' then
      insert into gl_journal_entries (
        resto_id, entry_date, entry_time, gl_code, gl_name,
        reference_type, reference_id, amount, entry_type, description
      ) values (
        new.resto_id, v_date, v_time,
        v_suspense_gl.gl_code, v_suspense_gl.gl_name, 'petty_cash', new.id::text,
        new.amount, 'credit', 'Titipan top up petty cash #' || v_ref
      );
    end if;
  else
    -- Dibuat langsung oleh Finance: tidak perlu singgah di suspense.
    select * into v_petty_gl from _gl_account_for(new.resto_id, 'petty_cash');
    if v_petty_gl.gl_code is not null and v_petty_gl.gl_code <> '' then
      insert into gl_journal_entries (
        resto_id, entry_date, entry_time, gl_code, gl_name,
        reference_type, reference_id, amount, entry_type, description
      ) values (
        new.resto_id, v_date, v_time,
        v_petty_gl.gl_code, v_petty_gl.gl_name, 'petty_cash', new.id::text,
        new.amount, 'credit',
        coalesce('Top Up Petty Cash dari ' || v_label, 'Top Up Petty Cash (Manual)')
      );
    end if;
  end if;

  return new;
end;
$$;

create or replace function log_petty_cash_review()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_suspense_gl record;
  v_target_gl record;
  v_date date := (now() at time zone 'Asia/Jakarta')::date;
  v_time time := (now() at time zone 'Asia/Jakarta')::time;
  v_ref text := upper(substr(new.id::text, 1, 8));
  v_target text;
  v_note text;
begin
  if new.status = old.status or old.status <> 'pending' then
    return new;
  end if;

  select * into v_suspense_gl from _gl_account_for(new.resto_id, 'suspense_petty');
  if v_suspense_gl.gl_code is not null and v_suspense_gl.gl_code <> '' then
    insert into gl_journal_entries (
      resto_id, entry_date, entry_time, gl_code, gl_name,
      reference_type, reference_id, amount, entry_type, description
    ) values (
      new.resto_id, v_date, v_time,
      v_suspense_gl.gl_code, v_suspense_gl.gl_name, 'petty_cash', new.id::text,
      new.amount, 'debit', 'Titipan top up #' || v_ref || ' dilepas'
    );
  end if;

  if new.status = 'approved' then
    v_target := 'petty_cash';
    v_note := 'Top up petty cash #' || v_ref || ' disetujui';
  else
    -- Ditolak: uangnya kembali ke sumber asalnya.
    v_target := case when new.source = 'cash_withdrawal' then 'cash' else 'income_aggregate' end;
    v_note := 'Top up petty cash #' || v_ref || ' ditolak';
  end if;

  select * into v_target_gl from _gl_account_for(new.resto_id, v_target);
  if v_target_gl.gl_code is not null and v_target_gl.gl_code <> '' then
    insert into gl_journal_entries (
      resto_id, entry_date, entry_time, gl_code, gl_name,
      reference_type, reference_id, amount, entry_type, description
    ) values (
      new.resto_id, v_date, v_time,
      v_target_gl.gl_code, v_target_gl.gl_name, 'petty_cash', new.id::text,
      new.amount, 'credit', v_note
    );
  end if;

  return new;
end;
$$;

drop trigger if exists trg_log_petty_cash_review on petty_cash_entries;
create trigger trg_log_petty_cash_review
  after update of status on petty_cash_entries
  for each row execute function log_petty_cash_review();

drop policy if exists "petty_cash_entries: finance review" on petty_cash_entries;
create policy "petty_cash_entries: finance review" on petty_cash_entries
  for update
  using (is_resto_employee(resto_id, array['finance']))
  with check (is_resto_employee(resto_id, array['finance']));

-- ─────────────────────────────────────────────────────────────────────
-- 5. Inbox pengumuman
-- ─────────────────────────────────────────────────────────────────────
-- Pengumumannya disimpan sekali, bukan disalin ke tiap penerima. Menyalin
-- berarti orang yang mendaftar besok tidak akan pernah melihat
-- pengumuman hari ini, dan setiap blast menambah ribuan baris kembar.
-- Yang per orang hanyalah keadaannya: sudah dibaca, atau sudah dihapus.
create table if not exists app_announcements (
  id uuid primary key default gen_random_uuid(),
  title text not null,
  body text not null,
  -- Versi aplikasi yang diumumkan. Dipakai layar tamu untuk tahu apakah
  -- aplikasinya sudah usang, tanpa perlu punya akun.
  version text,
  download_url text,
  created_by text,
  created_at timestamptz not null default now()
);
create index if not exists idx_announcements_created on app_announcements(created_at desc);

alter table app_announcements enable row level security;

-- Boleh dibaca siapa saja, termasuk tamu: pemberitahuan versi baru justru
-- paling dibutuhkan orang yang belum punya akun.
drop policy if exists "announcements: public read" on app_announcements;
create policy "announcements: public read" on app_announcements
  for select using (true);

drop policy if exists "announcements: super_admin write" on app_announcements;
create policy "announcements: super_admin write" on app_announcements
  for all using (is_super_admin()) with check (is_super_admin());

create table if not exists inbox_states (
  email text not null,
  announcement_id uuid not null references app_announcements(id) on delete cascade,
  read_at timestamptz,
  deleted_at timestamptz,
  primary key (email, announcement_id)
);

alter table inbox_states enable row level security;

-- Setiap orang hanya menyentuh barisnya sendiri. Inbox milik orang lain
-- bukan urusan siapa pun, termasuk admin.
drop policy if exists "inbox_states: own rows" on inbox_states;
create policy "inbox_states: own rows" on inbox_states
  for all
  using (email = auth.jwt()->>'email')
  with check (email = auth.jwt()->>'email');

-- ─────────────────────────────────────────────────────────────────────
-- 6. Titik lokasi resto
-- ─────────────────────────────────────────────────────────────────────
-- Alamat berupa teks cukup untuk dicetak di struk, tapi tidak cukup
-- untuk mengantar orang ke sana. Koordinatnya disimpan terpisah supaya
-- alamat tetap bisa disunting sedetail yang dibutuhkan ("ruko blok C
-- no. 4") tanpa merusak titik petanya.
alter table restaurants add column if not exists latitude double precision;
alter table restaurants add column if not exists longitude double precision;

-- ─────────────────────────────────────────────────────────────────────
-- 7. Membetulkan baris jurnal yang terlanjur terbalik
-- ─────────────────────────────────────────────────────────────────────
-- Setoran dan top up petty cash yang sudah tercatat sebelum perbaikan di
-- atas memakai arah yang salah. Barisnya tidak dihapus — riwayat jurnal
-- tidak boleh hilang — hanya arahnya yang dibalik.
--
-- Dijaga supaya hanya berjalan sekali. Menjalankannya dua kali akan
-- mengembalikan keadaan yang justru sedang diperbaiki, dan file ini
-- memang dirancang untuk boleh dijalankan berulang kali.
create table if not exists applied_migrations (
  name text primary key,
  applied_at timestamptz not null default now()
);

do $$
begin
  if not exists (select 1 from applied_migrations where name = 'flip_transfer_journal_direction') then
    update gl_journal_entries
       set entry_type = case entry_type when 'debit' then 'credit' else 'debit' end
     where reference_type in ('cash_deposit', 'petty_cash');

    insert into applied_migrations (name) values ('flip_transfer_journal_direction');
  end if;
end $$;


commit;


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 5 dari 122 — customer_cash_payment.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo — pelanggan boleh memilih bayar tunai di kasir.
--
-- Jalankan SETELAH orders_gl_code.sql. Aman dijalankan berulang kali.
--
-- Sampai sekarang pesanan mandiri dari HP pelanggan selalu QRIS, dan itu
-- dianggap benar di banyak tempat sekaligus. Yang berubah di sini cuma
-- satu: kalau pesanannya sudah menyebut cara bayarnya sendiri, sebutan
-- itu yang dipakai — bukan diganti QRIS karena kebetulan datang dari
-- pelanggan.

begin;

-- Uang yang diserahkan pelanggan di meja kasir.
--
-- Kembaliannya tidak ikut disimpan: itu selalu bisa dihitung ulang dari
-- uang yang diterima dikurangi totalnya, dan menyimpan dua angka yang
-- saling terikat berarti membuka peluang keduanya tidak lagi cocok.
alter table orders add column if not exists cash_received bigint;

-- Sebelumnya: pesanan mana pun dari pelanggan langsung dipetakan ke
-- 'qris' tanpa melihat apa pun. Akibatnya pesanan tunai akan tercatat
-- masuk ke GL QRIS — uangnya benar jumlahnya, tapi salah kantong, dan
-- Finance baru sadar saat mencocokkan mutasi QRIS yang tidak pernah ada.
--
-- Baris pelanggan lama tidak pernah mengisi payment_method, jadi
-- pemetaan lamanya tetap berlaku persis untuk mereka.
create or replace function _normalize_payment_method(p_source text, p_payment_method text)
returns text
language sql
immutable
as $$
  select case
    when p_payment_method in ('cash', 'qris', 'transfer') then p_payment_method
    when p_payment_method = 'QRIS' then 'qris'
    when p_payment_method = 'Transfer' then 'transfer'
    when p_payment_method = 'Tunai' then 'cash'
    when p_source = 'customer' then 'qris'
    else 'cash'
  end;
$$;

-- Setoran dan top up ikut disiarkan realtime.
--
-- Tanpa ini, kasir baru tahu pengajuannya disetujui kalau kebetulan
-- membuka layarnya lagi — padahal justru itu yang bikin orang tidak
-- membukanya: tidak ada yang memberi tahu ada yang perlu dilihat.
do $$
begin
  alter publication supabase_realtime add table cash_deposits;
exception when duplicate_object then null;
end $$;

do $$
begin
  alter publication supabase_realtime add table petty_cash_entries;
exception when duplicate_object then null;
end $$;

-- Pesanan tunai pelanggan diselesaikan kasir lewat UPDATE biasa —
-- kebijakan "orders: employees update" sudah mengizinkannya, dan RPC
-- mark_order_paid memang khusus untuk tamu yang tidak punya sesi login.
-- Tidak ada yang perlu ditambahkan di sini.

commit;


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 6 dari 122 — push_notifications.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo — notifikasi yang tetap sampai walau aplikasinya tertutup.
--
-- Jalankan SETELAH customer_cash_payment.sql. Aman dijalankan berulang
-- kali.
--
-- Notifikasi yang sudah ada dibangkitkan aplikasinya sendiri dari aliran
-- realtime, dan itu hanya hidup selama prosesnya hidup. Berkas ini
-- menyiapkan sisi servernya: daftar perangkat yang boleh diketuk, dan
-- pemicu yang memberi tahu Edge Function bahwa ada yang perlu
-- dikabarkan.

begin;

-- ─────────────────────────────────────────────────────────────────────
-- 1. Daftar perangkat
-- ─────────────────────────────────────────────────────────────────────

-- Satu baris per perangkat, bukan per orang: satu orang bisa memegang HP
-- dan tablet sekaligus, dan satu HP bisa berpindah tangan antar shift.
-- Tokennya sendiri yang jadi kunci — itu satu-satunya hal yang benar-
-- benar mewakili "tempat notifikasi ini akan mendarat".
create table if not exists device_tokens (
  token text primary key,

  -- Siapa yang sedang memakainya. Semuanya boleh kosong: pelanggan tamu
  -- tidak punya email, dan perangkat yang belum memilih resto belum
  -- terikat ke mana pun.
  email text,
  resto_id uuid references restaurants (id) on delete cascade,
  role text,

  -- Pengenal pelanggan tamu. Tamu adalah sebagian besar pelanggan resto;
  -- tanpa kolom ini fitur ini hanya bekerja untuk yang paling jarang
  -- membutuhkannya.
  session_id text,

  platform text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists device_tokens_resto_role_idx
  on device_tokens (resto_id, role);
create index if not exists device_tokens_email_idx on device_tokens (email);
create index if not exists device_tokens_session_idx on device_tokens (session_id);

alter table device_tokens enable row level security;

-- Siapa pun boleh mendaftarkan tokennya sendiri, termasuk tamu yang
-- tidak punya sesi login sama sekali — sama seperti kebijakan `orders`,
-- yang memang harus menerima pesanan dari orang tanpa akun.
--
-- Yang dijaga bukan siapa yang boleh menulis, tapi siapa yang boleh
-- membaca: daftar token adalah daftar "ke mana notifikasi bisa
-- dikirim", dan itu tidak boleh bisa dibaca dari aplikasi sama sekali.
-- Edge Function membacanya dengan service role, yang melewati RLS.
drop policy if exists "device_tokens: public upsert" on device_tokens;
create policy "device_tokens: public upsert" on device_tokens
  for insert with check (true);

drop policy if exists "device_tokens: update own" on device_tokens;
create policy "device_tokens: update own" on device_tokens
  for update using (true) with check (true);

drop policy if exists "device_tokens: delete own" on device_tokens;
create policy "device_tokens: delete own" on device_tokens
  for delete using (true);

-- Sengaja tidak ada kebijakan select untuk peran mana pun.

-- ─────────────────────────────────────────────────────────────────────
-- 2. Antrean kabar
-- ─────────────────────────────────────────────────────────────────────

-- Kejadian ditulis ke tabel dulu, baru dikirim.
--
-- Memanggil FCM langsung dari trigger berarti transaksi database
-- menunggu jaringan pihak lain: FCM lambat sedetik, dan kasir menunggu
-- sedetik itu sebelum pesanannya tersimpan. Lebih buruk lagi, FCM
-- gagal berarti seluruh transaksinya batal — pesanan yang sah hilang
-- gara-gara notifikasinya tidak terkirim.
--
-- Dengan antrean, kejadiannya tercatat dulu dan dikirim menyusul. Yang
-- gagal terkirim tetap tercatat di sini berikut galatnya, jadi
-- "notifikasinya tidak sampai" berhenti jadi tebakan.
create table if not exists push_outbox (
  id uuid primary key default gen_random_uuid(),
  resto_id uuid,
  event text not null,
  payload jsonb not null,
  created_at timestamptz not null default now(),
  sent_at timestamptz,
  error text,
  attempts int not null default 0
);

create index if not exists push_outbox_pending_idx
  on push_outbox (created_at) where sent_at is null;

alter table push_outbox enable row level security;
-- Tidak ada kebijakan apa pun: hanya trigger dan service role yang
-- menyentuhnya.

-- ─────────────────────────────────────────────────────────────────────
-- 3. Pemicu — pesanan
-- ─────────────────────────────────────────────────────────────────────

create or replace function queue_push_order()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_ref text := upper(substr(new.id::text, 1, 8));
  v_where text;
begin
  v_where := case
    when new.table_number is not null and new.table_number <> ''
      then 'Meja ' || new.table_number
    when coalesce(new.customer_name, '') <> ''
      then 'Take Away · ' || new.customer_name
    else 'Take Away'
  end;

  -- Pesanan baru → dapur.
  if tg_op = 'INSERT' then
    insert into push_outbox (resto_id, event, payload) values (
      new.resto_id, 'order_new',
      jsonb_build_object(
        'audience', 'role', 'roles', array['chef'],
        'title', 'Pesanan baru masuk',
        'body', v_where || ' · #' || v_ref
      )
    );
    return new;
  end if;

  -- Dapur bergerak → pelanggannya, dan kasir yang menginput.
  if new.kitchen_status is distinct from old.kitchen_status then
    if new.kitchen_status = 'onProgress' then
      insert into push_outbox (resto_id, event, payload) values (
        new.resto_id, 'order_cooking',
        jsonb_build_object(
          'audience', 'order_owner',
          'email', new.customer_label,
          'session_id', new.session_id,
          'title', 'Pesanan kamu lagi dimasak 👨‍🍳',
          'body', 'Dapur sudah mulai. Tunggu sebentar ya — #' || v_ref
        )
      );
    elsif new.kitchen_status = 'done' then
      insert into push_outbox (resto_id, event, payload) values (
        new.resto_id, 'order_ready',
        jsonb_build_object(
          'audience', 'order_owner',
          'email', new.customer_label,
          'session_id', new.session_id,
          'title', 'Pesanan kamu siap! 🎉',
          'body', 'Selamat menikmati — #' || v_ref
        )
      );
    end if;
  end if;

  return new;
end;
$$;

drop trigger if exists trg_queue_push_order_insert on orders;
create trigger trg_queue_push_order_insert
  after insert on orders
  for each row execute function queue_push_order();

drop trigger if exists trg_queue_push_order_update on orders;
create trigger trg_queue_push_order_update
  after update on orders
  for each row execute function queue_push_order();

-- Pesanan tunai dari HP pelanggan yang menunggu dibayar — kasir, admin,
-- dan owner perlu tahu ada orang berdiri di depan kasir.
create or replace function queue_push_pending_payment()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.source = 'customer'
     and new.payment_status = 'pending'
     and new.payment_method = 'cash' then
    insert into push_outbox (resto_id, event, payload) values (
      new.resto_id, 'pending_payment',
      jsonb_build_object(
        'audience', 'role', 'roles', array['kasir', 'admin', 'owner'],
        'title', 'Pesanan menunggu dibayar',
        'body', 'Pelanggan memilih bayar tunai di kasir — #'
                || upper(substr(new.id::text, 1, 8))
      )
    );
  end if;
  return new;
end;
$$;

drop trigger if exists trg_queue_push_pending_payment on orders;
create trigger trg_queue_push_pending_payment
  after insert on orders
  for each row execute function queue_push_pending_payment();

-- ─────────────────────────────────────────────────────────────────────
-- 4. Pemicu — setoran & petty cash
-- ─────────────────────────────────────────────────────────────────────

create or replace function queue_push_deposit()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_amount text := 'Rp ' || to_char(new.amount, 'FM999G999G999');
begin
  -- Pengajuan baru → yang memutuskan.
  if tg_op = 'INSERT' and new.status = 'pending' then
    insert into push_outbox (resto_id, event, payload) values (
      new.resto_id, 'deposit_pending',
      jsonb_build_object(
        'audience', 'role', 'roles', array['finance', 'owner'],
        'title', 'Setoran tunai menunggu konfirmasi',
        'body', v_amount || ' dari ' || coalesce(new.created_by, 'kasir')
      )
    );
    return new;
  end if;

  -- Sudah diputus → yang mengajukan.
  if tg_op = 'UPDATE' and new.status is distinct from old.status then
    insert into push_outbox (resto_id, event, payload) values (
      new.resto_id, 'deposit_reviewed',
      jsonb_build_object(
        'audience', 'email', 'email', new.created_by,
        'title', case new.status
                   when 'approved' then 'Setoran tunai dikonfirmasi ✅'
                   else 'Setoran tunai ditolak' end,
        'body', case new.status
                  when 'approved' then v_amount || ' sudah masuk rekening merchant.'
                  else v_amount || ' dikembalikan ke Saldo Cash'
                       || coalesce(' — ' || nullif(trim(new.review_note), ''), '.')
                end
      )
    );
  end if;
  return new;
end;
$$;

drop trigger if exists trg_queue_push_deposit_insert on cash_deposits;
create trigger trg_queue_push_deposit_insert
  after insert on cash_deposits
  for each row execute function queue_push_deposit();

drop trigger if exists trg_queue_push_deposit_update on cash_deposits;
create trigger trg_queue_push_deposit_update
  after update of status on cash_deposits
  for each row execute function queue_push_deposit();

create or replace function queue_push_petty()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_amount text := 'Rp ' || to_char(new.amount, 'FM999G999G999');
begin
  if tg_op = 'INSERT' and new.status = 'pending' then
    insert into push_outbox (resto_id, event, payload) values (
      new.resto_id, 'petty_pending',
      jsonb_build_object(
        'audience', 'role', 'roles', array['finance', 'owner'],
        'title', 'Top up petty cash menunggu persetujuan',
        'body', v_amount || ' dari ' || coalesce(new.created_by, 'kasir')
      )
    );
    return new;
  end if;

  if tg_op = 'UPDATE' and new.status is distinct from old.status then
    insert into push_outbox (resto_id, event, payload) values (
      new.resto_id, 'petty_reviewed',
      jsonb_build_object(
        'audience', 'email', 'email', new.created_by,
        'title', case new.status
                   when 'approved' then 'Top up petty cash disetujui ✅'
                   else 'Top up petty cash ditolak' end,
        'body', case new.status
                  when 'approved' then v_amount || ' sudah masuk saldo petty cash.'
                  else v_amount || ' tidak jadi ditambahkan'
                       || coalesce(' — ' || nullif(trim(new.review_note), ''), '.')
                end
      )
    );
  end if;
  return new;
end;
$$;

drop trigger if exists trg_queue_push_petty_insert on petty_cash_entries;
create trigger trg_queue_push_petty_insert
  after insert on petty_cash_entries
  for each row execute function queue_push_petty();

drop trigger if exists trg_queue_push_petty_update on petty_cash_entries;
create trigger trg_queue_push_petty_update
  after update of status on petty_cash_entries
  for each row execute function queue_push_petty();

commit;

-- ─────────────────────────────────────────────────────────────────────
-- Langkah berikutnya, di luar berkas ini
-- ─────────────────────────────────────────────────────────────────────
--
-- 1. Deploy Edge Function-nya:
--        supabase functions deploy send-push --project-ref rqxuwcylaackdoojjycv
--
-- 2. Pasang Database Webhook di Dashboard → Database → Webhooks:
--        tabel  : push_outbox
--        event  : Insert
--        tipe   : Supabase Edge Function → send-push
--
--    Webhook dipilih, bukan pg_net di dalam trigger, supaya kegagalan
--    jaringan tidak pernah bisa membatalkan transaksi yang menulis
--    pesanannya.
--
-- 3. Periksa hasilnya kapan pun:
--        select event, created_at, sent_at, error, attempts
--        from push_outbox order by created_at desc limit 20;
--
--    Baris ber-sent_at berarti benar-benar terkirim. Yang ber-error
--    menyebutkan sebabnya. Tidak perlu menebak lagi.


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 7 dari 122 — announcement_categories.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo — pengumuman dibagi dua jenis, dan admin resto boleh mengirim.
--
-- Jalankan SETELAH rilis_setor_petty_inbox.sql. Aman dijalankan
-- berulang kali.
--
-- Sampai sekarang kotak masuk cuma berisi satu jenis pesan: pemberitahuan
-- versi baru, dan hanya Super Admin yang boleh mengirimnya. Dua hal
-- berubah di sini — pengumuman punya jenis, dan pengumuman umum boleh
-- diterbitkan admin resto untuk restonya sendiri.

begin;

-- 'update' = pemberitahuan versi baru, 'general' = pengumuman biasa
-- termasuk promo. Baris lama semuanya pemberitahuan versi, jadi
-- defaultnya itu — dan karena kolomnya baru, seluruh baris lama terisi
-- benar tanpa perlu ditebak satu-satu.
alter table app_announcements
  add column if not exists category text not null default 'update';

alter table app_announcements
  drop constraint if exists app_announcements_category_check;
alter table app_announcements
  add constraint app_announcements_category_check
  check (category in ('update', 'general'));

-- Null berarti untuk semua resto — itulah pengumuman dari Super Admin.
-- Terisi berarti hanya untuk resto itu.
alter table app_announcements
  add column if not exists resto_id uuid references restaurants (id) on delete cascade;

-- Gambar promo sebagai base64, sependekatan dengan banner promo dan logo
-- resto. Menyimpannya di kolom, bukan di object storage, membuat satu
-- pengumuman tetap satu baris — dan pengumuman yang gambarnya hilang
-- karena berkasnya terhapus terpisah adalah jenis kerusakan yang tidak
-- perlu diciptakan.
alter table app_announcements
  add column if not exists image_base64 text;

create index if not exists idx_announcements_category
  on app_announcements (category, created_at desc);
create index if not exists idx_announcements_resto
  on app_announcements (resto_id);

-- ─────────────────────────────────────────────────────────────────────
-- Siapa boleh menerbitkan apa
-- ─────────────────────────────────────────────────────────────────────
--
-- Super Admin: apa saja, untuk resto mana saja.
--
-- Admin dan Owner: hanya 'general', hanya untuk restonya sendiri.
-- Pemberitahuan versi sengaja tetap milik Super Admin — itu menyangkut
-- APK yang dia terbitkan, dan admin resto tidak punya cara mengetahui
-- versi mana yang sebenarnya sudah rilis.
--
-- Batasnya ditegakkan di sini, bukan hanya di aplikasi: tombol yang
-- disembunyikan cuma menghalangi orang yang memakai aplikasinya.

drop policy if exists "announcements: super_admin write" on app_announcements;
drop policy if exists "announcements: super_admin all" on app_announcements;
create policy "announcements: super_admin all" on app_announcements
  for all using (is_super_admin()) with check (is_super_admin());

drop policy if exists "announcements: resto admin general" on app_announcements;
create policy "announcements: resto admin general" on app_announcements
  for insert
  with check (
    category = 'general'
    and resto_id is not null
    and is_resto_employee(resto_id, array['owner','admin'])
  );

-- Menghapus pengumuman sendiri: yang salah kirim harus bisa ditarik,
-- tapi hanya miliknya sendiri dan hanya yang umum.
drop policy if exists "announcements: resto admin delete own" on app_announcements;
create policy "announcements: resto admin delete own" on app_announcements
  for delete
  using (
    category = 'general'
    and resto_id is not null
    and is_resto_employee(resto_id, array['owner','admin'])
  );

commit;


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 8 dari 122 — fix_device_tokens_rls.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo — pendaftaran token push lewat fungsi, bukan tulis langsung.
--
-- Jalankan SETELAH push_notifications.sql. Aman dijalankan berulang kali.
--
-- Gejalanya: aplikasi mendapat token FCM, tapi menyimpannya ditolak
-- dengan 42501 "new row violates row-level security policy for table
-- device_tokens" — padahal kebijakan INSERT-nya berbunyi `with check
-- (true)`, yang secara logika tidak mungkin gagal.
--
-- Sebabnya bukan kebijakan INSERT-nya. Pendaftarannya berupa upsert,
-- dan `insert ... on conflict do update` mengharuskan Postgres MEMBACA
-- baris yang bentrok lebih dulu — jadi butuh kebijakan SELECT. Tabel ini
-- sengaja dibuat tanpa kebijakan SELECT, karena daftar token tidak perlu
-- terbaca aplikasi. Niatnya benar, akibatnya upsert-nya mustahil lolos.
--
-- Menambahkan kebijakan SELECT akan membuka seluruh daftar token —
-- berikut email karyawan dan resto tempatnya bekerja — kepada siapa pun
-- yang punya anon key, dan kunci itu memang tertanam di dalam APK.
--
-- Jalan keluarnya membalik arah: tabelnya ditutup rapat dari aplikasi,
-- dan pendaftarannya lewat satu fungsi SECURITY DEFINER yang tugasnya
-- cuma itu. Aplikasi tidak lagi bisa membaca, mengubah, atau menghapus
-- baris mana pun — dia hanya bisa menitipkan tokennya sendiri.

begin;

-- ─────────────────────────────────────────────────────────────────────
-- 1. Tutup akses langsung
-- ─────────────────────────────────────────────────────────────────────
alter table device_tokens enable row level security;

drop policy if exists "device_tokens: public upsert" on device_tokens;
drop policy if exists "device_tokens: update own" on device_tokens;
drop policy if exists "device_tokens: delete own" on device_tokens;
drop policy if exists "device_tokens: insert" on device_tokens;
drop policy if exists "device_tokens: update" on device_tokens;
drop policy if exists "device_tokens: delete" on device_tokens;

revoke all on table device_tokens from anon, authenticated;

-- Tanpa kebijakan apa pun dan tanpa hak akses, tabel ini tidak bisa
-- disentuh dari aplikasi sama sekali. Yang menyentuhnya cuma fungsi di
-- bawah dan Edge Function (service role).

-- ─────────────────────────────────────────────────────────────────────
-- 2. Satu-satunya pintu masuk
-- ─────────────────────────────────────────────────────────────────────

create or replace function register_device_token(
  p_token text,
  p_email text default null,
  p_resto_id uuid default null,
  p_role text default null,
  p_session_id text default null,
  p_platform text default null
)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  if p_token is null or length(trim(p_token)) = 0 then
    return;
  end if;

  insert into device_tokens (
    token, email, resto_id, role, session_id, platform, updated_at
  ) values (
    p_token, p_email, p_resto_id, p_role, p_session_id, p_platform, now()
  )
  on conflict (token) do update set
    -- Seluruh kolom ditimpa, bukan digabung. Satu HP bisa berpindah
    -- tangan antar shift, dan pemilik lama yang tertinggal di barisnya
    -- berarti kasir yang sudah logout tetap menerima kabar setoran
    -- penggantinya.
    email = excluded.email,
    resto_id = excluded.resto_id,
    role = excluded.role,
    session_id = excluded.session_id,
    platform = excluded.platform,
    updated_at = now();
end;
$$;

create or replace function unregister_device_token(p_token text)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  delete from device_tokens where token = p_token;
end;
$$;

-- Tamu memakai anon, karyawan yang login memakai authenticated —
-- keduanya harus bisa mendaftarkan perangkatnya.
grant execute on function register_device_token(text, text, text, text, text, text)
  to anon, authenticated;
grant execute on function unregister_device_token(text) to anon, authenticated;

commit;

-- ─────────────────────────────────────────────────────────────────────
-- Memastikan
-- ─────────────────────────────────────────────────────────────────────
-- Setelah berkas ini jalan, aplikasi versi 1.37.0 ke atas akan memakai
-- fungsi di atas. Buka Tes Notifikasi di HP; barisnya harus berbunyi
-- "Push aktif". Lalu:
--
--   select email, role, resto_id, platform, updated_at
--   from device_tokens order by updated_at desc;


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 9 dari 122 — push_trigger_pg_net.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo — panggil Edge Function langsung dari database, tanpa webhook.
--
-- Jalankan SETELAH fix_device_tokens_rls.sql. Aman dijalankan berulang
-- kali.
--
-- Rencana semula memakai Database Webhook, tapi tipe "Supabase Edge
-- Function" tidak tersedia di Dashboard proyek ini. pg_net melakukan hal
-- yang sama dari sisi database, dan sebetulnya lebih sedikit bagian yang
-- bisa rusak: satu tempat yang mengatur, bukan dua.
--
-- pg_net mengirim permintaannya secara asinkron — dititipkan ke antrean,
-- bukan ditunggu. Itu penting: transaksi yang menulis pesanan tidak
-- boleh menunggu jaringan pihak lain, dan kegagalan mengirim notifikasi
-- tidak boleh membatalkan pesanan yang sah.

begin;

create extension if not exists pg_net with schema extensions;

-- ─────────────────────────────────────────────────────────────────────
-- 1. Alamat dan kunci pemanggilnya
-- ─────────────────────────────────────────────────────────────────────
--
-- Disimpan di tabel, bukan ditanam di badan fungsi: kunci yang tertanam
-- di definisi fungsi ikut terbaca siapa pun yang boleh melihat skema.
-- Tabel ini tidak punya kebijakan RLS satu pun, jadi tidak bisa disentuh
-- dari aplikasi — yang membacanya cuma trigger di bawah, yang berjalan
-- sebagai pemiliknya.
create table if not exists push_config (
  id int primary key default 1,
  function_url text not null,
  secret text not null,
  constraint push_config_single_row check (id = 1)
);

alter table push_config enable row level security;
revoke all on table push_config from anon, authenticated;

insert into push_config (id, function_url, secret) values (
  1,
  'https://rqxuwcylaackdoojjycv.supabase.co/functions/v1/send-push',
  'fBFcxm-9uT-rQ3ha8I29_i4Y4xm_vq3a-oE1gOFEHhM'
)
on conflict (id) do update set
  function_url = excluded.function_url,
  secret = excluded.secret;

-- ─────────────────────────────────────────────────────────────────────
-- 2. Pemicunya
-- ─────────────────────────────────────────────────────────────────────

create or replace function notify_push_outbox()
returns trigger
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_config push_config;
begin
  select * into v_config from push_config where id = 1;
  if v_config.function_url is null then
    return new;
  end if;

  -- Barisnya dikirim utuh dalam bentuk yang sama dengan yang dikirim
  -- Database Webhook, supaya Edge Function-nya tidak perlu tahu dari
  -- mana panggilannya datang.
  perform net.http_post(
    url := v_config.function_url,
    headers := jsonb_build_object(
      'Content-Type', 'application/json',
      'x-kaata-hook-secret', v_config.secret
    ),
    body := jsonb_build_object(
      'record', jsonb_build_object(
        'id', new.id,
        'resto_id', new.resto_id,
        'event', new.event,
        'payload', new.payload
      )
    )
  );
  return new;
end;
$$;

drop trigger if exists trg_notify_push_outbox on push_outbox;
create trigger trg_notify_push_outbox
  after insert on push_outbox
  for each row execute function notify_push_outbox();

commit;

-- ─────────────────────────────────────────────────────────────────────
-- Memastikan
-- ─────────────────────────────────────────────────────────────────────
-- Buat satu pesanan, lalu:
--
--   select event, created_at, sent_at, error from push_outbox
--   order by created_at desc limit 5;
--
-- sent_at terisi berarti benar-benar terkirim. Kalau masih kosong,
-- lihat antrean pg_net-nya — di situ tercatat jawaban HTTP-nya:
--
--   select id, created, status_code, content from net._http_response
--   order by created desc limit 5;


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 10 dari 122 — payment_gateway.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo — QRIS sungguhan lewat Xendit.
--
-- Jalankan SETELAH customer_cash_payment.sql. Aman dijalankan berulang
-- kali.
--
-- Sampai sekarang QRIS-nya simulasi: kodenya dibangkitkan sendiri dan
-- yang menandai lunas adalah tombol yang ditekan pelanggan. Berkas ini
-- menyiapkan sisi database untuk pembayaran yang benar-benar terjadi —
-- tagihannya dibuat di server, dan yang menyatakannya lunas adalah
-- webhook dari Xendit, bukan siapa pun yang memegang HP.

begin;

-- ─────────────────────────────────────────────────────────────────────
-- 1. Tagihan yang dibuat di penyedia
-- ─────────────────────────────────────────────────────────────────────

-- Satu baris per tagihan, bukan kolom tambahan di `orders`.
--
-- Sebuah pesanan bisa punya lebih dari satu tagihan: QR yang kedaluwarsa
-- sebelum dibayar harus dibuatkan yang baru, dan yang lama tetap perlu
-- tercatat — kalau ternyata dibayar juga di detik terakhir, webhooknya
-- datang menyebut tagihan yang mana.
create table if not exists payment_charges (
  id uuid primary key default gen_random_uuid(),

  order_id uuid not null references orders (id) on delete cascade,
  resto_id uuid references restaurants (id) on delete cascade,

  provider text not null default 'xendit',

  -- Pengenal yang kita kirim ke penyedia, dan yang dikembalikan lagi di
  -- webhooknya. Unik, karena itulah yang dipakai mencocokkan kembali.
  reference_id text not null unique,

  -- Pengenal milik penyedia.
  provider_charge_id text,

  -- Isi QR-nya. Disimpan supaya layar yang dibuka ulang menampilkan QR
  -- yang sama persis, bukan membuat tagihan baru tiap kali orangnya
  -- kembali ke layar itu.
  qr_string text,

  amount bigint not null,
  status text not null default 'pending',
  expires_at timestamptz,
  paid_at timestamptz,

  -- Jawaban mentah dari penyedia, apa adanya. Saat ada selisih uang,
  -- inilah satu-satunya keterangan yang tidak bisa dibantah.
  raw jsonb,

  created_at timestamptz not null default now()
);

alter table payment_charges
  drop constraint if exists payment_charges_status_check;
alter table payment_charges add constraint payment_charges_status_check
  check (status in ('pending', 'paid', 'expired', 'failed'));

create index if not exists payment_charges_order_idx on payment_charges (order_id);
create index if not exists payment_charges_status_idx on payment_charges (status, created_at desc);

alter table payment_charges enable row level security;

-- Tidak ada kebijakan apa pun untuk aplikasi. Yang membuat tagihan dan
-- yang menandainya lunas sama-sama Edge Function dengan service role.
-- Membiarkan aplikasi menulis ke sini berarti membiarkan siapa pun yang
-- memegang anon key menyatakan tagihannya sendiri lunas.
revoke all on table payment_charges from anon, authenticated;

-- ─────────────────────────────────────────────────────────────────────
-- 2. Pelunasan, hanya dari webhook
-- ─────────────────────────────────────────────────────────────────────

-- Dipanggil Edge Function penerima webhook. Satu fungsi, satu tugas:
-- menandai tagihan dan pesanannya lunas, sekali saja.
--
-- Webhook penyedia bisa datang dua kali untuk pembayaran yang sama —
-- itu perilaku normal, bukan kesalahan. Tanpa penjagaan di sini,
-- pesanan yang sama akan masuk jurnal dua kali dan pemasukan hari itu
-- tercatat dobel.
create or replace function settle_gateway_payment(
  p_reference_id text,
  p_provider_charge_id text default null,
  p_raw jsonb default null
)
returns text
language plpgsql
security definer
set search_path = public
as $$
declare
  v_charge payment_charges;
begin
  select * into v_charge from payment_charges
  where reference_id = p_reference_id for update;

  if v_charge.id is null then
    return 'tagihan tidak dikenal';
  end if;

  if v_charge.status = 'paid' then
    return 'sudah lunas sebelumnya';
  end if;

  update payment_charges set
    status = 'paid',
    paid_at = now(),
    provider_charge_id = coalesce(p_provider_charge_id, provider_charge_id),
    raw = coalesce(p_raw, raw)
  where id = v_charge.id;

  -- Pesanannya sendiri hanya disentuh kalau memang masih menunggu.
  -- Pesanan yang sudah dilunasi lewat jalan lain — misalnya pelanggan
  -- akhirnya membayar tunai di kasir — tidak boleh ikut tertimpa.
  update orders set payment_status = 'paid'
  where id = v_charge.order_id and payment_status = 'pending';

  return 'lunas';
end;
$$;

-- Tidak diberikan ke anon maupun authenticated. Hanya service role, yang
-- memang melewati pemeriksaan hak akses.

commit;

-- ─────────────────────────────────────────────────────────────────────
-- Langkah berikutnya, di luar berkas ini
-- ─────────────────────────────────────────────────────────────────────
--
--   supabase secrets set --project-ref rqxuwcylaackdoojjycv \
--     XENDIT_SECRET_KEY='xnd_development_...' \
--     XENDIT_CALLBACK_TOKEN='...'
--
--   supabase functions deploy create-qris    --project-ref rqxuwcylaackdoojjycv
--   supabase functions deploy xendit-webhook --project-ref rqxuwcylaackdoojjycv --no-verify-jwt
--
-- Lalu daftarkan URL webhooknya di Dashboard Xendit → Settings →
-- Callbacks → QR Code payment:
--
--   https://rqxuwcylaackdoojjycv.supabase.co/functions/v1/xendit-webhook
--
-- Memeriksa hasilnya kapan pun:
--
--   select reference_id, amount, status, expires_at, paid_at
--   from payment_charges order by created_at desc limit 20;


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 11 dari 122 — gateway_settlement.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo — pencairan dana dari payment gateway.
--
-- Jalankan SETELAH payment_gateway.sql. Aman dijalankan berulang kali.
--
-- Sampai sekarang pesanan QRIS dicatat penuh dan seketika ke GL QRIS,
-- seolah uangnya langsung ada di rekening. Dengan gateway sungguhan itu
-- tidak benar dua kali:
--
--   1. Yang benar-benar masuk rekening adalah nominal DIKURANGI MDR
--      (sekitar 0,7%).
--   2. Masuknya BARU T+1 atau T+2, bukan saat pelanggan membayar.
--
-- Kalau dibiarkan, GL QRIS akan terus bertambah tanpa pernah cocok
-- dengan mutasi bank mana pun, dan selisihnya menumpuk tiap hari sampai
-- tidak ada yang berani menutup buku.
--
-- Yang berubah di sini bukan pencatatan pemasukannya — itu tetap seperti
-- sekarang. GL QRIS-nya sendiri yang berubah arti: bukan "uang di
-- rekening", melainkan "uang yang ditahan penyedia dan akan cair".
-- Berkas ini menambahkan kejadian keduanya: saat dananya benar-benar
-- cair.

begin;

-- ─────────────────────────────────────────────────────────────────────
-- 1. Akun biaya MDR
-- ─────────────────────────────────────────────────────────────────────

alter table gl_accounts drop constraint if exists gl_accounts_payment_method_check;
alter table gl_accounts add constraint gl_accounts_payment_method_check
  check (
    payment_method in
    ('cash', 'qris', 'qris_static', 'transfer', 'petty_cash',
     'income_aggregate', 'total_balance',
     'ppn', 'service', 'app_fee', 'suspense', 'suspense_petty', 'gateway_fee', 'discount',
     'subscription', 'subscription_discount', 'voucher', 'voucher_redeem',
     'capital', 'cash_variance', 'other_income',
     'cash_pickup', 'company_cash', 'company_bank', 'opening_balance'));

-- ─────────────────────────────────────────────────────────────────────
-- 2. Catatan pencairan
-- ─────────────────────────────────────────────────────────────────────

-- Bruto, biaya, dan neto disimpan ketiganya, walaupun yang satu bisa
-- dihitung dari dua lainnya.
--
-- Ini bukan penyimpanan berlebih: yang tertulis di mutasi bank adalah
-- neto, yang tertulis di laporan penyedia adalah bruto dan biaya, dan
-- saat keduanya tidak cocok — pembulatan, biaya tambahan, penyesuaian —
-- yang dibutuhkan justru ketiganya apa adanya. Menghitung ulang salah
-- satunya berarti menghapus bukti bahwa mereka pernah berbeda.
create table if not exists gateway_settlements (
  id uuid primary key default gen_random_uuid(),
  resto_id uuid not null references restaurants (id) on delete cascade,

  settled_on date not null default (now() at time zone 'Asia/Jakarta')::date,

  gross_amount bigint not null,
  fee_amount bigint not null default 0,
  net_amount bigint not null,

  provider text not null default 'xendit',
  note text,
  created_by text,
  created_at timestamptz not null default now()
);

create index if not exists gateway_settlements_resto_idx
  on gateway_settlements (resto_id, settled_on desc);

alter table gateway_settlements enable row level security;

drop policy if exists "gateway_settlements: finance read" on gateway_settlements;
create policy "gateway_settlements: finance read" on gateway_settlements
  for select using (is_resto_employee(resto_id, array['finance', 'admin']));

-- Hanya Finance yang mencatatnya. Ini bukan pengajuan yang butuh
-- persetujuan seperti setoran tunai — Finance sedang menyalin apa yang
-- sudah terjadi di rekening, bukan meminta sesuatu terjadi.
drop policy if exists "gateway_settlements: finance write" on gateway_settlements;
create policy "gateway_settlements: finance write" on gateway_settlements
  for all using (is_resto_employee(resto_id, array['finance']))
  with check (is_resto_employee(resto_id, array['finance']));

-- ─────────────────────────────────────────────────────────────────────
-- 3. Jurnalnya
-- ─────────────────────────────────────────────────────────────────────

-- Tiga kaki, dan ketiganya harus seimbang:
--
--   GL QRIS         debit  bruto   uang meninggalkan penampungan penyedia
--   GL Total Saldo  credit neto    yang benar-benar masuk rekening
--   GL Biaya MDR    credit biaya   potongan penyedia, diakui sebagai beban
--
-- Debit = uang keluar dari akun, credit = uang masuk ke akun — konvensi
-- yang sama dengan seluruh jurnal KaataGo lainnya.
create or replace function log_gateway_settlement_journal()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_qris_gl record;
  v_total_gl record;
  v_fee_gl record;
  v_date date := (now() at time zone 'Asia/Jakarta')::date;
  v_time time := (now() at time zone 'Asia/Jakarta')::time;
  v_ref text := upper(substr(new.id::text, 1, 8));
begin
  select * into v_qris_gl from _gl_account_for(new.resto_id, 'qris');
  if v_qris_gl.gl_code is not null and v_qris_gl.gl_code <> '' then
    insert into gl_journal_entries (
      resto_id, entry_date, entry_time, gl_code, gl_name,
      reference_type, reference_id, amount, entry_type, description
    ) values (
      new.resto_id, v_date, v_time,
      v_qris_gl.gl_code, v_qris_gl.gl_name, 'gateway_settlement', new.id::text,
      new.gross_amount, 'debit', 'Pencairan gateway #' || v_ref
    );
  end if;

  select * into v_total_gl from _gl_account_for(new.resto_id, 'total_balance');
  if v_total_gl.gl_code is not null and v_total_gl.gl_code <> '' then
    insert into gl_journal_entries (
      resto_id, entry_date, entry_time, gl_code, gl_name,
      reference_type, reference_id, amount, entry_type, description
    ) values (
      new.resto_id, v_date, v_time,
      v_total_gl.gl_code, v_total_gl.gl_name, 'gateway_settlement', new.id::text,
      new.net_amount, 'credit', 'Dana gateway masuk rekening #' || v_ref
    );
  end if;

  -- Biaya nol tidak dijurnal sama sekali. Baris bernilai nol bukan
  -- keterangan, cuma derau yang harus dilewati mata setiap kali.
  if new.fee_amount > 0 then
    select * into v_fee_gl from _gl_account_for(new.resto_id, 'gateway_fee');
    if v_fee_gl.gl_code is not null and v_fee_gl.gl_code <> '' then
      insert into gl_journal_entries (
        resto_id, entry_date, entry_time, gl_code, gl_name,
        reference_type, reference_id, amount, entry_type, description
      ) values (
        new.resto_id, v_date, v_time,
        v_fee_gl.gl_code, v_fee_gl.gl_name, 'gateway_settlement', new.id::text,
        new.fee_amount, 'credit', 'Biaya MDR pencairan #' || v_ref
      );
    end if;
  end if;

  return new;
end;
$$;

drop trigger if exists trg_log_gateway_settlement on gateway_settlements;
create trigger trg_log_gateway_settlement
  after insert on gateway_settlements
  for each row execute function log_gateway_settlement_journal();

commit;

-- ─────────────────────────────────────────────────────────────────────
-- Setelah menjalankan ini
-- ─────────────────────────────────────────────────────────────────────
--
-- Isi nomor GL untuk "GL Biaya MDR" di Finance → Mapping GL Account.
-- Tanpa itu, biayanya tidak akan tercatat dan jurnal pencairannya jadi
-- timpang sebesar potongan penyedia.
--
-- Memeriksa keseimbangannya kapan pun:
--
--   select reference_id,
--          sum(case when entry_type = 'debit'  then amount else 0 end) as debit,
--          sum(case when entry_type = 'credit' then amount else 0 end) as kredit
--   from gl_journal_entries
--   where reference_type = 'gateway_settlement'
--   group by reference_id;


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 12 dari 122 — resto_payment_accounts.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo — pencairan langsung ke rekening masing-masing resto.
--
-- Jalankan SETELAH payment_gateway.sql. Aman dijalankan berulang kali.
--
-- Sampai sekarang seluruh pembayaran QRIS masuk ke satu akun penyedia:
-- yang kuncinya terpasang di server. Untuk resto milik sendiri itu tidak
-- masalah. Untuk resto milik orang lain, itu berarti uang mereka mampir
-- dulu ke rekening KaataGo — dan menampung lalu meneruskan dana milik
-- pihak lain bukan sekadar urusan pembukuan.
--
-- Jalan keluarnya sub-akun: tiap resto punya akunnya sendiri di
-- penyedia, dan pembayarannya dibuat atas nama akun itu. Dananya cair
-- langsung ke rekening restonya, tanpa pernah lewat rekening KaataGo.
--
-- Yang disimpan di sini hanya PENGENAL sub-akunnya, bukan kuncinya.
-- Menyimpan secret key milik resto lain berarti satu kebocoran database
-- membuka seluruh akun penyedia mereka sekaligus — kerugian yang bukan
-- milik kita tapi kita yang menyebabkannya.

begin;

create table if not exists resto_payment_accounts (
  resto_id uuid primary key references restaurants (id) on delete cascade,

  provider text not null default 'xendit',

  -- Pengenal sub-akun di penyedia. Dikirim sebagai header saat membuat
  -- tagihan, dan itu yang menentukan ke rekening siapa dananya cair.
  account_id text not null,

  -- Sekadar catatan supaya Finance tahu ini akun yang mana tanpa harus
  -- membuka dashboard penyedia.
  account_label text,

  active boolean not null default true,
  updated_by text,
  updated_at timestamptz not null default now()
);

alter table resto_payment_accounts enable row level security;

-- Tidak terbaca pelanggan. Tabel `settings` disiarkan realtime ke layar
-- pembayaran pelanggan, jadi pengenal ini sengaja tidak dititipkan di
-- sana — bukan karena rahasia, tapi karena tidak ada gunanya di HP
-- pelanggan dan yang tidak berguna di sana sebaiknya tidak ada di sana.
drop policy if exists "resto_payment_accounts: staff read" on resto_payment_accounts;
create policy "resto_payment_accounts: staff read" on resto_payment_accounts
  for select using (
    is_super_admin() or is_resto_employee(resto_id, array['finance', 'admin'])
  );

drop policy if exists "resto_payment_accounts: staff write" on resto_payment_accounts;
create policy "resto_payment_accounts: staff write" on resto_payment_accounts
  for all using (
    is_super_admin() or is_resto_employee(resto_id, array['finance'])
  ) with check (
    is_super_admin() or is_resto_employee(resto_id, array['finance'])
  );

commit;

-- ─────────────────────────────────────────────────────────────────────
-- Setelah menjalankan ini
-- ─────────────────────────────────────────────────────────────────────
--
-- 1. Aktifkan xenPlatform di akun Xendit KaataGo (butuh verifikasi
--    badan usaha; di mode uji bisa langsung dicoba).
--
-- 2. Buat sub-akun untuk tiap resto — lewat Dashboard atau API:
--
--      curl -X POST https://api.xendit.co/v2/accounts \
--        -u 'xnd_development_...:' -H 'Content-Type: application/json' \
--        -d '{"email":"resto@contoh.com","type":"OWNED",
--             "public_profile":{"business_name":"Kaata Resto Dago"}}'
--
--    Jawabannya memuat "id" berawalan angka/huruf — itu yang diisikan
--    ke aplikasi lewat Finance → Pengaturan Pembayaran.
--
-- 3. Tiap resto melengkapi rekening banknya sendiri di sub-akun itu.
--    Sampai itu selesai, dananya tertahan di saldo sub-akun — tidak
--    hilang, tapi juga tidak cair.
--
-- Memeriksa resto mana yang sudah terpasang:
--
--   select r.name, a.account_id, a.active
--   from restaurants r
--   left join resto_payment_accounts a on a.resto_id = r.id;


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 13 dari 122 — counter_charge.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo — tagihan QRIS di meja kasir.
--
-- Jalankan SETELAH payment_gateway.sql. Aman dijalankan berulang kali.
--
-- Pesanan yang diinput kasir baru dibuat SETELAH pembayarannya diterima,
-- bukan sebelum — itu urutan yang sudah ada sejak awal, dan mengubahnya
-- berarti membongkar alur checkout beserta pengurangan stoknya. Jadi
-- tagihannya boleh berdiri tanpa pesanan: yang menghubungkannya nanti
-- adalah transaksi yang tercatat sesudahnya.

begin;

alter table payment_charges alter column order_id drop not null;

-- Status tagihan, untuk ditanyakan aplikasi kasir sambil menunggu.
--
-- Lewat fungsi, bukan membaca tabelnya langsung: tabel tagihan tetap
-- tertutup rapat dari aplikasi. Yang boleh diketahui cuma satu kata —
-- sudah dibayar atau belum — dan bukan seluruh isinya.
create or replace function gateway_charge_status(p_reference_id text)
returns text
language sql
security definer
set search_path = public
as $$
  select status from payment_charges where reference_id = p_reference_id;
$$;

grant execute on function gateway_charge_status(text) to anon, authenticated;

commit;


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 14 dari 122 — announcement_push.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo — pengumuman ikut membunyikan HP.
--
-- Selama ini pengumuman hanya duduk di Kotak Masuk. Kotak Masuk baru
-- dilihat orang kalau dia membuka aplikasinya, dan orang membuka
-- aplikasinya kalau ada yang memanggil. Pengumuman yang menunggu
-- dibuka adalah pengumuman yang dibaca seminggu kemudian — atau tidak
-- sama sekali.
--
-- Jangkauannya mengikuti resto_id pengumuman itu sendiri, aturan yang
-- sama dengan yang sudah dipakai saat menampilkannya:
--   resto_id kosong  → dari Super Admin, kabar versi baru, untuk semua
--   resto_id terisi  → dari admin resto itu, hanya perangkat restonya
--                      — pelanggan maupun karyawan, apa pun perannya.
--
-- Jalankan di SQL Editor Supabase.

begin;

create or replace function queue_push_announcement()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  insert into push_outbox (resto_id, event, payload) values (
    new.resto_id, 'announcement',
    jsonb_build_object(
      'audience', 'all',
      'title', new.title,
      -- Isi pengumuman bisa sepanjang apa pun; baris notifikasi tidak.
      -- Dipotong di sini supaya yang sampai di layar kunci adalah
      -- kalimat pembuka yang utuh, bukan paragraf yang dipenggal
      -- Android di tempat sembarang.
      'body', case
                when length(new.body) > 160
                  then left(new.body, 157) || '...'
                else new.body
              end
    )
  );
  return new;
end;
$$;

drop trigger if exists trg_queue_push_announcement on app_announcements;
create trigger trg_queue_push_announcement
  after insert on app_announcements
  for each row execute function queue_push_announcement();

commit;


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 15 dari 122 — cash_payment_expiry.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo — pesanan tunai yang tidak dilunasi di kasir hangus sendiri.
--
-- Pelanggan yang memesan dari HP lalu memilih bayar tunai diarahkan ke
-- meja kasir. Sebagian tidak pernah sampai ke sana: berubah pikiran,
-- salah pencet, atau memang tidak berniat datang. Tanpa batas waktu,
-- pesanan itu menetap selamanya di layar Pending Payment dan di dapur —
-- dan tiap hari sisanya bertambah sedikit, sampai layarnya tidak lagi
-- bisa dipakai membaca apa yang benar-benar sedang ditunggu.
--
-- Tiga puluh menit dihitung dari pesanannya dibuat. Angka yang sama
-- ditulis di HP pelanggan (CustomerOrder.paymentWindow) — kalau salah
-- satunya diubah, keduanya harus diubah.
--
-- Butuh pg_cron. Kalau belum aktif: Dashboard → Database → Extensions →
-- cari "pg_cron" → Enable. Aman dijalankan berulang kali.

begin;

create extension if not exists pg_cron with schema extensions;

-- 'expired' — dibatalkan karena tidak dibayar. Dibedakan dari 'pending'
-- supaya hilang dari antrean kasir dan dapur, dan dibedakan dari 'paid'
-- supaya tidak pernah ikut terhitung sebagai pendapatan.
--
-- Daftarnya ditulis lengkap — termasuk 'cancelled' yang baru
-- diperkenalkan berkas lain. Berkas yang menuliskan daftar sepanjang
-- zamannya sendiri berjalan baik tepat sekali: saat dijalankan berurutan
-- di database kosong. Menjalankan ulang yang lebih tua sesudah yang
-- lebih baru menyempitkan daftarnya lagi, dan baris yang terlanjur
-- memakai nilai baru langsung melanggarnya:
--
--   check constraint "orders_payment_status_check" is violated by some row
--
-- Tidak ada satu pun data yang salah di sana. Yang salah adalah
-- batasannya yang mundur.
alter table orders drop constraint if exists orders_payment_status_check;
alter table orders add constraint orders_payment_status_check
  check (payment_status in ('pending', 'paid', 'expired', 'cancelled'));

create or replace function expire_unpaid_cash_orders()
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
  v_count integer;
begin
  with hangus as (
    update orders
    set payment_status = 'expired'
    where payment_status = 'pending'
      and source = 'customer'
      -- Hanya yang tunai. Pesanan QRIS punya tenggangnya sendiri di sisi
      -- penyedia pembayaran, dan membatalkannya dari sini berarti
      -- membatalkan pesanan yang uangnya mungkin sedang dalam perjalanan.
      and _normalize_payment_method(source, payment_method) = 'cash'
      and created_at <= now() - interval '30 minutes'
    returning 1
  )
  select count(*) into v_count from hangus;
  return v_count;
end;
$$;

-- Tiap menit. Tenggangnya tetap 30 menit — yang diputuskan di sini cuma
-- seberapa cepat pesanan yang sudah lewat tenggang benar-benar hilang
-- dari layar, dan menitan sudah cukup rapat untuk itu.
select cron.unschedule('expire-unpaid-cash-orders')
where exists (
  select 1 from cron.job where jobname = 'expire-unpaid-cash-orders'
);

select cron.schedule(
  'expire-unpaid-cash-orders',
  '* * * * *',
  $$select expire_unpaid_cash_orders();$$
);

commit;


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 16 dari 122 — level_groups.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo — tiap resto menyusun sendiri kelompok levelnya.
--
-- Jalankan SETELAH product_level_groups.sql. Aman diulang.
--
-- Sebelumnya daftarnya tertanam di dalam aplikasi: lima kelompok tetap
-- (Level Pedas, Level Gula, Level Es, Suhu, Ukuran), sama untuk semua
-- resto. Cukup untuk warung nasi dan kedai kopi, dan langsung kurang
-- untuk yang berikutnya — tingkat kematangan steak, pilihan topping,
-- jenis susu. Resto yang butuh satu kelompok di luar lima itu tidak
-- punya jalan apa pun selain menyuruh pelanggannya mengetik di kolom
-- catatan, yang tidak terbaca sebagai pilihan oleh dapur maupun kasir.
--
-- Produk tetap menyandang NAMA kelompoknya (products.level_groups),
-- bukan id-nya. Sengaja: itu yang sudah tersimpan di ribuan baris
-- produk dan pesanan, dan mengubahnya jadi id berarti membongkar
-- riwayat pesanan yang sudah terjadi hanya demi kerapian.

begin;

create table if not exists level_groups (
  id text primary key,
  resto_id uuid not null references restaurants (id) on delete cascade,

  -- Namanya yang mengikat produk ke kelompok ini, jadi tidak boleh
  -- kembar di dalam satu resto.
  name text not null,

  options jsonb not null default '[]'::jsonb,

  -- Urutan tampilnya di layar pesan. Kelompok yang paling sering
  -- dipakai pantas berada di atas, dan itu berbeda tiap resto.
  sort_order integer not null default 0,

  created_at timestamptz not null default now(),
  unique (resto_id, name)
);

create index if not exists idx_level_groups_resto on level_groups (resto_id);

alter table level_groups enable row level security;

-- Dibaca siapa saja, termasuk pelanggan tamu yang belum login: tanpa
-- ini dropdown level di layar pesan kosong, dan pesanan pedas tidak
-- bisa dibedakan dari yang tidak.
drop policy if exists "level_groups: public read" on level_groups;
create policy "level_groups: public read" on level_groups
  for select using (true);

drop policy if exists "level_groups: admin write" on level_groups;
create policy "level_groups: admin write" on level_groups
  for all using (
    is_super_admin() or is_resto_employee(resto_id, array['owner','admin'])
  ) with check (
    is_super_admin() or is_resto_employee(resto_id, array['owner','admin'])
  );

-- ─────────────────────────────────────────────────────────────────────
-- Bibit: lima kelompok yang selama ini tertanam di aplikasi
-- ─────────────────────────────────────────────────────────────────────
--
-- Disemaikan ke tiap resto yang sudah ada, sekali. Tanpa ini semua resto
-- membuka tab Level yang kosong dan produk mereka yang sudah menyandang
-- "Level Pedas" menunjuk kelompok yang tidak ada lagi.
--
-- `on conflict do nothing` yang membuatnya aman diulang: resto yang
-- sudah menyunting "Level Pedas"-nya sendiri tidak dikembalikan ke
-- bentuk bawaan hanya karena berkas ini dijalankan dua kali.

insert into level_groups (id, resto_id, name, options, sort_order)
select
  r.id || ':' || b.name,
  r.id,
  b.name,
  b.options,
  b.sort_order
from restaurants r
cross join (values
  ('Level Pedas',
   '["Tidak Pedas","Sedang","Pedas","Extra Pedas"]'::jsonb, 0),
  ('Level Gula',
   '["Normal","Kurang Manis","Setengah Manis","Tanpa Gula"]'::jsonb, 1),
  ('Level Es',
   '["Normal","Less Ice","No Ice"]'::jsonb, 2),
  ('Suhu',
   '["Panas","Dingin"]'::jsonb, 3),
  ('Ukuran',
   '["Regular","Large"]'::jsonb, 4)
) as b(name, options, sort_order)
on conflict (resto_id, name) do nothing;

commit;

-- Resto yang dibuat SESUDAH ini tetap perlu bibitnya. Pemicu di bawah
-- yang mengurusnya, supaya tidak ada yang harus ingat menjalankan
-- berkas ini lagi tiap kali ada resto baru.
create or replace function seed_level_groups()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  insert into level_groups (id, resto_id, name, options, sort_order)
  select new.id || ':' || b.name, new.id, b.name, b.options, b.sort_order
  from (values
    ('Level Pedas', '["Tidak Pedas","Sedang","Pedas","Extra Pedas"]'::jsonb, 0),
    ('Level Gula', '["Normal","Kurang Manis","Setengah Manis","Tanpa Gula"]'::jsonb, 1),
    ('Level Es', '["Normal","Less Ice","No Ice"]'::jsonb, 2),
    ('Suhu', '["Panas","Dingin"]'::jsonb, 3),
    ('Ukuran', '["Regular","Large"]'::jsonb, 4)
  ) as b(name, options, sort_order)
  on conflict (resto_id, name) do nothing;
  return new;
end;
$$;

drop trigger if exists trg_seed_level_groups on restaurants;
create trigger trg_seed_level_groups
  after insert on restaurants
  for each row execute function seed_level_groups();


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 17 dari 122 — resto_order_types.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo — resto menentukan sendiri melayani Dine In, Take Away, atau
-- keduanya.
--
-- Aman dijalankan berulang kali.
--
-- Selama ini kedua pilihan selalu ditawarkan di layar checkout, di
-- semua resto. Padahal tidak semua resto melayani keduanya: gerai food
-- court dan cloud kitchen tidak punya meja sama sekali. Selama
-- pilihannya tetap ada, pesanan yang tidak bisa dilayani tetap masuk —
-- dan yang harus menolaknya adalah orang, di depan pelanggan yang sudah
-- membayar.
--
-- Keduanya true untuk semua resto yang sudah ada. Mematikan salah
-- satunya harus jadi keputusan yang diambil sengaja, bukan akibat kolom
-- baru yang belum sempat diisi.

begin;

alter table restaurants
  add column if not exists dine_in_enabled boolean not null default true;
alter table restaurants
  add column if not exists take_away_enabled boolean not null default true;

-- Resto yang tidak melayani keduanya tidak bisa menerima pesanan apa
-- pun — layar checkoutnya tidak punya satu pun pilihan yang bisa
-- ditekan. Itu bukan konfigurasi, itu resto yang tutup, dan untuk itu
-- sudah ada kolom `active`.
alter table restaurants drop constraint if exists restaurants_order_type_check;
alter table restaurants add constraint restaurants_order_type_check
  check (dine_in_enabled or take_away_enabled);

commit;


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 18 dari 122 — product_out_of_stock.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo — ketersediaan produk ditandai, bukan dihitung.
--
-- Aman dijalankan berulang kali.
--
-- Sampai sekarang produk hilang dari menu begitu stoknya 0. Itu memaksa
-- tiap resto mengurus angka yang sebagian besar tidak pernah mereka
-- hitung: nasi goreng tidak punya "sisa 7 porsi", yang ada cuma "masih
-- ada" atau "bahannya habis". Resto yang membiarkan stoknya 0 karena
-- angkanya memang tidak relevan justru kehilangan seluruh menunya, dan
-- tidak pernah tahu kenapa.
--
-- Sekarang angka stok jadi catatan biasa — boleh diisi, boleh tidak —
-- dan yang menentukan bisa dipesan atau tidak cuma kolom ini, yang
-- dinyatakan sengaja oleh orang yang tahu keadaan dapurnya.

begin;

alter table products
  add column if not exists out_of_stock boolean not null default false;

-- Stok tidak lagi wajib. Produk yang tidak diisi angkanya bukan produk
-- yang habis — cuma produk yang tidak dihitung.
alter table products alter column stock drop not null;
alter table products alter column stock set default 0;

-- Produk lama dianggap tersedia, termasuk yang stoknya 0.
--
-- Sebagian dari mereka memang benar-benar habis, dan menyalakannya
-- kembali berarti resto harus menandainya lagi satu per satu. Itu
-- disengaja: resto jauh lebih cepat menandai barang yang habis daripada
-- menemukan sendiri kenapa separuh menunya tidak pernah muncul.
update products set out_of_stock = false where out_of_stock is null;

commit;

-- Catatan: fungsi decrement_stock tetap dipakai — angkanya masih
-- berguna buat resto yang memang menghitung. Yang berubah cuma
-- artinya: mencapai nol tidak lagi menyembunyikan produknya.


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 19 dari 122 — discounts.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo — diskon: per menu (termasuk bundling) atau minimum belanja.
--
-- Jalankan SETELAH gl_journal.sql dan orders_gl_code.sql. Aman diulang.
--
-- Diskon bukan sekadar angka yang dikurangi di layar kasir. Uang yang
-- tidak jadi diterima tetap harus terlihat di pembukuan — kalau tidak,
-- Penghasilan resto tercatat sebesar harga daftar sementara uang yang
-- masuk lebih kecil, dan selisihnya muncul sebagai kas yang hilang
-- tanpa sebab. Karena itu diskon punya GL-nya sendiri sebagai pengurang
-- pendapatan.

begin;

create table if not exists discounts (
  id text primary key,
  resto_id uuid not null references restaurants (id) on delete cascade,
  name text not null,

  -- 'products'     → berlaku untuk menu yang disebut di product_ids
  -- 'min_purchase' → berlaku untuk seluruh tagihan yang mencapai ambang
  basis text not null default 'products'
    check (basis in ('products', 'min_purchase')),

  -- 'percent' → value 1..100, 'amount' → value dalam rupiah
  kind text not null default 'percent'
    check (kind in ('percent', 'amount')),
  value integer not null check (value > 0),

  -- Lebih dari satu menu dalam satu aturan: itulah cara bundling
  -- dinyatakan. Potongannya dihitung dari jumlah seluruh menu yang ikut,
  -- bukan per baris — kalau per baris, diskon rupiah tetap akan
  -- terkalikan sebanyak menu yang ikut promo.
  product_ids jsonb not null default '[]'::jsonb,

  min_purchase bigint not null default 0,

  -- '>' atau '>='. Dipilih sendiri karena keduanya berbeda di telinga
  -- pelanggan, dan transaksi yang nilainya pas di batas adalah yang
  -- paling sering jadi perselisihan di meja kasir.
  compare_mode text not null default 'at_least'
    check (compare_mode in ('at_least', 'more_than')),

  -- Masa berlaku. Tanggal, bukan timestamp: resto berpikir dalam hari,
  -- dan "sampai 31 Agustus" berarti sampai tutup toko tanggal 31.
  starts_on date,
  ends_on date,

  active boolean not null default true,
  created_by text,
  created_at timestamptz not null default now(),

  -- Yang berakhir sebelum dimulai bukan promo, itu salah ketik. Ditolak
  -- di sini juga, bukan hanya di formulirnya: aturan yang cuma dijaga
  -- aplikasi akan bocor lewat jalan lain suatu hari.
  constraint discounts_period_check
    check (ends_on is null or starts_on is null or ends_on > starts_on),

  -- Diskon berbasis menu tanpa satu pun menu tidak pernah mengenai apa
  -- pun; diskon minimum belanja dengan ambang nol mengenai semuanya,
  -- termasuk tagihan seribu rupiah.
  constraint discounts_target_check check (
    (basis = 'products' and jsonb_array_length(product_ids) > 0)
    or (basis = 'min_purchase' and min_purchase > 0)
  ),

  constraint discounts_percent_check
    check (kind <> 'percent' or value between 1 and 100)
);

create index if not exists idx_discounts_resto on discounts (resto_id, active);

alter table discounts enable row level security;

-- Dibaca siapa saja termasuk pelanggan tamu: promonya harus terlihat di
-- layar pesan, bukan baru muncul di struk.
drop policy if exists "discounts: public read" on discounts;
create policy "discounts: public read" on discounts for select using (true);

-- Ditulis kasir, admin, dan owner — sesuai menunya.
drop policy if exists "discounts: staff write" on discounts;
create policy "discounts: staff write" on discounts
  for all using (
    is_super_admin() or is_resto_employee(resto_id, array['admin', 'kasir', 'owner'])
  ) with check (
    is_super_admin() or is_resto_employee(resto_id, array['admin', 'kasir', 'owner'])
  );

-- ─────────────────────────────────────────────────────────────────────
-- Diskon pada pesanan
-- ─────────────────────────────────────────────────────────────────────
--
-- Disimpan di barisnya sendiri, bukan dihitung ulang saat dibaca.
-- Aturan diskonnya bisa diubah atau dihapus besok, sementara struk
-- pesanan hari ini harus tetap menyebut potongan yang benar-benar
-- diberikan saat itu.

alter table orders add column if not exists discount_amount bigint not null default 0;
alter table orders add column if not exists discount_id text;
alter table orders add column if not exists discount_name text;

-- ─────────────────────────────────────────────────────────────────────
-- GL Diskon
-- ─────────────────────────────────────────────────────────────────────
--
-- Sebagai pengurang pendapatan, bukan sebagai biaya. Diskon tidak
-- pernah menjadi uang yang keluar dari resto — ia adalah uang yang
-- tidak pernah masuk. Mencatatnya sebagai biaya membuat Pengeluaran
-- terlihat naik pada bulan promo, padahal tidak ada satu rupiah pun
-- yang berpindah.

alter table gl_accounts drop constraint if exists gl_accounts_payment_method_check;
alter table gl_accounts add constraint gl_accounts_payment_method_check
  check (
    payment_method in
    ('cash', 'qris', 'qris_static', 'transfer', 'petty_cash',
     'income_aggregate', 'total_balance',
     'ppn', 'service', 'app_fee', 'suspense', 'suspense_petty', 'gateway_fee', 'discount',
     'subscription', 'subscription_discount', 'voucher', 'voucher_redeem',
     'capital', 'cash_variance', 'other_income',
     'cash_pickup', 'company_cash', 'company_bank', 'opening_balance'));

insert into gl_accounts (resto_id, payment_method, gl_code, gl_name)
select r.id, 'discount', '2200002', 'GL Diskon Penjualan'
from restaurants r
on conflict (resto_id, payment_method) do nothing;

-- Jenis rujukan baru. Daftarnya ditulis lengkap di tiap berkas yang
-- menyentuhnya — sama alasannya dengan gl_accounts: berkas lama yang
-- dijalankan ulang sesudah yang baru akan menyempitkan daftarnya lagi
-- dan menolak baris yang sudah terlanjur ada.
alter table gl_journal_entries drop constraint if exists gl_journal_entries_reference_type_check;
alter table gl_journal_entries add constraint gl_journal_entries_reference_type_check
  check (
    reference_type in
    ('order', 'order_discount', 'expense', 'petty_cash', 'cash_deposit',
     'billing', 'billing_discount', 'voucher', 'capital', 'cash_variance',
     'other_income', 'company_deposit', 'opening_balance'));

-- Jurnal diskon.
--
-- Ditambahkan sebagai pemicu terpisah, bukan dengan menulis ulang
-- log_order_paid_journal(): fungsi itu sudah ditimpa oleh empat berkas
-- berbeda sepanjang umur proyek ini, dan menimpanya sekali lagi dari
-- sini berarti urutan menjalankan berkas menentukan versi mana yang
-- akhirnya berlaku. Pemicu sendiri tidak punya masalah itu.
--
-- Didebit, bukan dikredit. Kesepakatan aplikasi ini: kredit = uang
-- masuk ke akun itu, debit = uang keluar. Diskon adalah pendapatan yang
-- tidak jadi diterima, jadi ia mengurangi — dan panah di layar Jurnal
-- GL akan menunjuk arah yang sama dengan yang dilihat Finance.
create or replace function log_order_discount_journal()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_gl record;
  v_now timestamptz := now();
  v_ref text := upper(substr(new.id::text, 1, 8));
begin
  if new.payment_status <> 'paid' or coalesce(new.discount_amount, 0) <= 0 then
    return new;
  end if;

  -- Sudah pernah dicatat? Pesanan bisa berpindah status lebih dari
  -- sekali — dilunasi di kasir, lalu diperbaiki cara bayarnya — dan
  -- tiap perpindahan tidak boleh menambah satu baris diskon lagi.
  if exists (
    select 1 from gl_journal_entries
    where reference_type = 'order_discount' and reference_id = new.id::text
  ) then
    return new;
  end if;

  select * into v_gl from _gl_account_for(new.resto_id, 'discount');
  if v_gl.gl_code is not null and v_gl.gl_code <> '' then
    insert into gl_journal_entries (
      resto_id, entry_date, entry_time, gl_code, gl_name,
      reference_type, reference_id, amount, entry_type, description
    ) values (
      new.resto_id,
      (v_now at time zone 'Asia/Jakarta')::date,
      (v_now at time zone 'Asia/Jakarta')::time,
      v_gl.gl_code, v_gl.gl_name,
      'order_discount', new.id::text, new.discount_amount, 'debit',
      coalesce(nullif(new.discount_name, ''), 'Diskon') || ' — pesanan #' || v_ref
    );
  end if;
  return new;
end;
$$;

drop trigger if exists trg_log_order_discount_insert on orders;
create trigger trg_log_order_discount_insert
  after insert on orders
  for each row execute function log_order_discount_journal();

drop trigger if exists trg_log_order_discount_update on orders;
create trigger trg_log_order_discount_update
  after update of payment_status on orders
  for each row execute function log_order_discount_journal();

commit;


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 20 dari 122 — promo_banner_period.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo — banner promo punya masa berlaku.
--
-- Aman dijalankan berulang kali.
--
-- Sebelumnya banner hanya punya saklar aktif/nonaktif, dan itu berarti
-- ada orang yang harus ingat mematikannya. Promo Ramadan yang masih
-- terpasang di bulan Juli bukan sekadar salah — ia menjanjikan harga
-- yang sudah tidak berlaku kepada orang yang sedang memesan.
--
-- Tanggal, bukan timestamp: resto berpikir dalam hari, dan "sampai 31
-- Agustus" berarti sampai tutup toko tanggal 31.

begin;

alter table promo_banners add column if not exists starts_on date;
alter table promo_banners add column if not exists ends_on date;

alter table promo_banners drop constraint if exists promo_banners_period_check;
alter table promo_banners add constraint promo_banners_period_check
  check (ends_on is null or starts_on is null or ends_on > starts_on);

commit;


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 21 dari 122 — default_gl_accounts.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo — resto baru langsung punya bagan akun dan tarif pajaknya.
--
-- Aman dijalankan berulang kali.
--
-- Sampai sekarang resto yang baru dibuat lahir tanpa satu pun GL
-- account. Akibatnya bukan sekadar merepotkan: pemicu jurnal melewatkan
-- baris yang GL-nya kosong, jadi transaksi hari-hari pertama benar-benar
-- terjadi, uangnya benar-benar diterima, tapi tidak pernah masuk Jurnal
-- GL. Yang menemukan lubangnya adalah Finance, berminggu-minggu
-- kemudian, saat mencari ke mana perginya penjualan minggu pembukaan.
--
-- Semua yang diisi di sini tetap bisa diubah Finance lewat Mapping GL
-- Account. Yang diberikan cuma titik berangkat yang masuk akal.
--
-- Pengelompokan nomornya:
--
--   195xxxx  Pemasukan (tunai, QRIS, transfer, agregat)
--   196xxxx  Pajak & service
--   198xxxx  Petty cash
--   199xxxx  Total saldo
--   210xxxx  Suspense & pengeluaran
--   220xxxx  Payment gateway & diskon

begin;

-- ─────────────────────────────────────────────────────────────────────
-- 1. Tarif bawaan
-- ─────────────────────────────────────────────────────────────────────
--
-- PPN 11% dan service 5% — yang paling lazim dipakai restoran di
-- Indonesia. Nol sebagai bawaan terlihat aman, tapi artinya tiap resto
-- baru menjual dengan harga yang belum memuat pajak sampai ada yang
-- ingat menyetelnya, dan selisih itu tidak bisa ditagih ulang ke
-- pelanggan yang sudah pulang.
--
-- Hanya berlaku untuk resto yang dibuat SESUDAH ini. Resto yang sudah
-- ada tidak disentuh: mengubah tarif pajak resto yang sedang berjalan
-- akan mengubah harga jual seluruh menunya dalam satu perintah.
alter table restaurants alter column ppn_percent set default 11;
alter table restaurants alter column service_percent set default 5;

-- ─────────────────────────────────────────────────────────────────────
-- 2. Bagan akun bawaan
-- ─────────────────────────────────────────────────────────────────────

create or replace function _default_gl_accounts()
returns table (payment_method text, gl_code text, gl_name text)
language sql
immutable
as $$
  values
    -- Pemasukan
    ('cash',             '1950001', 'GL Kas Tunai'),
    ('qris',             '1950002', 'GL Penerimaan QRIS'),
    ('transfer',         '1950003', 'GL Penerimaan Transfer'),
    ('income_aggregate', '1950000', 'GL Pemasukan'),
    -- Pajak & service
    ('ppn',              '1960001', 'GL PPN Keluaran'),
    ('service',          '1960002', 'GL Biaya Service'),
    -- Petty cash
    ('petty_cash',       '1980001', 'GL Petty Cash'),
    -- Total saldo
    ('total_balance',    '1990001', 'GL Total Saldo'),
    -- Uang yang benar-benar sudah dipegang perusahaan
    ('company_cash',     '1990002', 'GL Saldo Cash Perusahaan'),
    -- Lawan akun saat saldo disamakan dengan mutasi bank
    ('opening_balance',  '1990004', 'GL Saldo Awal'),
    -- Suspense — titipan yang belum diakui masuk ke mana pun
    ('suspense',         '2100001', 'GL Suspense Setoran'),
    ('suspense_petty',   '2100002', 'GL Suspense Petty Cash'),
    -- Uang yang sudah dijemput petugas dan belum diserahkan
    ('cash_pickup',      '2100004', 'GL Cash Pickup'),
    -- Payment gateway & diskon
    ('gateway_fee',      '2200001', 'GL Biaya Payment Gateway'),
    ('discount',         '2200002', 'GL Diskon Penjualan');
$$;

-- Akun biaya bawaan. Terpisah dari yang di atas karena pengeluaran
-- memang berkategori banyak, dan tiap resto akan menambah sendiri
-- sesudahnya.
create or replace function _default_expense_gl_accounts()
returns table (gl_code text, gl_name text)
language sql
immutable
as $$
  values
    ('2101001', 'GL Biaya Operasional'),
    ('2101002', 'GL Biaya Bahan Baku'),
    ('2101003', 'GL Biaya Gaji'),
    ('2101004', 'GL Biaya Sewa'),
    ('2101005', 'GL Biaya Listrik & Air'),
    ('2101009', 'GL Biaya Lain-lain');
$$;

create or replace function seed_gl_accounts(p_resto_id uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  -- `do nothing`, bukan `do update`: resto yang sudah menyetel
  -- nomornya sendiri tidak boleh dikembalikan ke bawaan hanya karena
  -- berkas ini dijalankan lagi. Yang diisi cuma yang belum ada.
  insert into gl_accounts (resto_id, payment_method, gl_code, gl_name)
  select p_resto_id, d.payment_method, d.gl_code, d.gl_name
  from _default_gl_accounts() d
  on conflict (resto_id, payment_method) do nothing;

  insert into expense_gl_accounts (resto_id, gl_code, gl_name)
  select p_resto_id, d.gl_code, d.gl_name
  from _default_expense_gl_accounts() d
  where not exists (
    select 1 from expense_gl_accounts e
    where e.resto_id = p_resto_id and e.gl_code = d.gl_code
  );
end;
$$;

-- ─────────────────────────────────────────────────────────────────────
-- 3. Resto baru langsung terisi
-- ─────────────────────────────────────────────────────────────────────
--
-- Lewat pemicu, bukan lewat aplikasi. Resto bisa dibuat dari layar Super
-- Admin, dari SQL saat memulihkan data, atau dari alat lain nanti — dan
-- yang lahir tanpa bagan akun akan diam-diam kehilangan jurnalnya.
create or replace function seed_gl_accounts_for_new_resto()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  perform seed_gl_accounts(new.id);
  return new;
end;
$$;

drop trigger if exists trg_seed_gl_accounts on restaurants;
create trigger trg_seed_gl_accounts
  after insert on restaurants
  for each row execute function seed_gl_accounts_for_new_resto();

-- ─────────────────────────────────────────────────────────────────────
-- 4. Resto yang sudah ada ikut dilengkapi
-- ─────────────────────────────────────────────────────────────────────
--
-- Hanya yang belum punya. Nomor yang sudah disetel Finance tetap seperti
-- adanya — lihat `do nothing` di atas.
do $$
declare
  r record;
begin
  for r in select id from restaurants loop
    perform seed_gl_accounts(r.id);
  end loop;
end $$;

commit;

-- Memeriksa hasilnya:
--
--   select r.name, count(g.*) as akun
--   from restaurants r
--   left join gl_accounts g on g.resto_id = r.id
--   group by r.name order by akun;


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 22 dari 122 — gateway_account_super_admin.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo — pengenal sub-akun Xendit jadi urusan Super Admin saja.
--
-- Jalankan SETELAH resto_payment_accounts.sql. Aman diulang.
--
-- Sebelumnya Finance resto boleh membaca dan mengubah pengenal ini dari
-- Pengaturan Pembayaran. Itu keliru dari dua sisi.
--
-- Yang pertama: dia tidak punya cara mengetahui nilainya. Sub-akunnya
-- dibuat di akun Xendit milik KaataGo dan pengenalnya ditentukan
-- Xendit — bukan sesuatu yang bisa dicari orang resto di mana pun.
-- Kolom isian yang jawabannya tidak dimiliki siapa pun yang melihatnya
-- hanya mengundang tebakan.
--
-- Yang kedua, dan ini yang berbahaya: salah ketik satu huruf mengirim
-- seluruh pembayaran QRIS resto ini ke sub-akun resto lain. Uangnya
-- tidak hilang — tapi cair ke rekening orang lain, dan yang menemukan
-- selisihnya adalah kedua resto sekaligus, berhari-hari kemudian.
--
-- Batasnya ditegakkan di sini, bukan hanya dengan menyembunyikan
-- kolomnya di aplikasi: kolom yang disembunyikan cuma menghalangi orang
-- yang memakai aplikasinya.
--
-- Edge Function create-qris tetap bisa membacanya — dia memakai service
-- role, yang memang melewati RLS.

begin;

drop policy if exists "resto_payment_accounts: staff read" on resto_payment_accounts;
drop policy if exists "resto_payment_accounts: staff write" on resto_payment_accounts;

drop policy if exists "resto_payment_accounts: super_admin all" on resto_payment_accounts;
create policy "resto_payment_accounts: super_admin all" on resto_payment_accounts
  for all using (is_super_admin()) with check (is_super_admin());

commit;


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 23 dari 122 — announcement_audience.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo — pengumuman resto memilih sasarannya: karyawan, pelanggan,
-- atau keduanya.
--
-- Jalankan SETELAH announcement_categories.sql dan announcement_push.sql.
-- Aman dijalankan berulang kali.
--
-- Sebelumnya satu pengumuman resto pergi ke semua orang yang terkait
-- resto itu. Dua kebutuhan yang sangat berbeda terpaksa memakai jalur
-- yang sama: promo yang justru harus dibaca pelanggan, dan pengumuman
-- internal — jadwal shift, rapat, aturan baru dapur — yang tidak ada
-- urusannya dengan pelanggan dan sering tidak pantas dibaca mereka.
--
-- Tanpa pilihan, yang terjadi bisa ditebak: pengumuman internal berhenti
-- ditulis di sini dan pindah ke grup chat, lalu kotak masuknya kosong
-- dan tidak ada yang membukanya lagi.

begin;

alter table app_announcements
  add column if not exists audience text not null default 'all';

alter table app_announcements drop constraint if exists app_announcements_audience_check;
alter table app_announcements add constraint app_announcements_audience_check
  check (audience in ('employees', 'customers', 'all'));

-- Pengumuman lama tetap 'all' — itu memang perilakunya selama ini, dan
-- mengubahnya surut berarti menyembunyikan kabar yang sudah terlanjur
-- dibaca sebagian orang.

-- ─────────────────────────────────────────────────────────────────────
-- Notifikasinya ikut menyempit
-- ─────────────────────────────────────────────────────────────────────
--
-- Sasaran yang dipilih dititipkan ke antrean push, supaya Edge Function
-- tidak perlu membaca ulang barisnya. Nama audience-nya sendiri
-- ('all') sengaja tidak dipakai ulang untuk ini — itu jenis penerima
-- di antrean push, bukan sasaran pengumuman.
create or replace function queue_push_announcement()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  insert into push_outbox (resto_id, event, payload) values (
    new.resto_id, 'announcement',
    jsonb_build_object(
      'audience', 'all',
      'target', coalesce(new.audience, 'all'),
      'title', new.title,
      'body', case
                when length(new.body) > 160
                  then left(new.body, 157) || '...'
                else new.body
              end
    )
  );
  return new;
end;
$$;

drop trigger if exists trg_queue_push_announcement on app_announcements;
create trigger trg_queue_push_announcement
  after insert on app_announcements
  for each row execute function queue_push_announcement();

commit;


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 24 dari 122 — kasir_journal_read.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo — kasir boleh melihat jurnal dari catatan yang dia buat.
--
-- Aman dijalankan berulang kali.
--
-- Layar Saldo & Pengeluaran memang sudah dibuka untuk kasir: dia
-- mencatat pengeluaran dari petty cash dan mengajukan top up, dan
-- keduanya terlihat di sana. Yang tertinggal cuma satu — mengetuk salah
-- satu catatan untuk melihat jurnalnya.
--
-- Karena hak bacanya berhenti di admin dan finance, jawabannya selalu
-- kosong, dan layarnya menyimpulkan yang paling masuk akal dari data
-- kosong: "akun GL-nya belum dipetakan". Kasir lalu mencari kesalahan
-- pemetaan yang tidak pernah ada, sementara di layar Finance jurnal yang
-- sama muncul lengkap.
--
-- Tidak ada yang baru yang terbuka: barisnya menjelaskan catatan yang
-- sudah boleh dia lihat isinya. Menulis tetap tertutup untuk semua peran
-- — seluruh baris jurnal ditulis oleh pemicu, tidak pernah oleh
-- aplikasi.

begin;

drop policy if exists "gl_journal_entries: finance/admin read" on gl_journal_entries;
drop policy if exists "gl_journal_entries: staff read" on gl_journal_entries;
create policy "gl_journal_entries: staff read" on gl_journal_entries
  for select using (
    is_resto_employee(resto_id, array['admin', 'finance', 'kasir'])
  );

commit;


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 25 dari 122 — cancel_order.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo — pelanggan boleh membatalkan pesanannya sendiri selama
-- pembayarannya belum diterima.
--
-- Jalankan SETELAH cash_payment_expiry.sql. Aman dijalankan berulang.
--
-- Sampai sekarang pesanan yang terlanjur dibuat cuma punya dua jalan
-- keluar: dibayar, atau menunggu tiga puluh menit sampai hangus
-- sendiri. Yang berubah pikiran satu menit setelah memesan tetap
-- terlihat di layar kasir dan di dapur selama setengah jam, dan yang
-- harus menjelaskannya adalah pramusaji.
--
-- Dibatalkan berbeda dari hangus, dan keduanya sengaja dibedakan:
-- 'expired' adalah pesanan yang ditinggalkan, 'cancelled' adalah
-- pesanan yang ditarik. Yang pertama pertanda pelanggan hilang, yang
-- kedua tidak — dan resto yang membaca angkanya nanti berhak tahu
-- bedanya.

begin;

alter table orders drop constraint if exists orders_payment_status_check;
alter table orders add constraint orders_payment_status_check
  check (payment_status in ('pending', 'paid', 'expired', 'cancelled'));

-- Lewat fungsi, bukan UPDATE langsung.
--
-- rls_hardening.sql menutup UPDATE pada orders untuk siapa pun selain
-- karyawan, dan itu benar: tanpa itu, siapa pun yang punya anon key
-- bisa menandai pesanan orang lain sudah dibayar. Pengaman
-- pembatalannya ditanam di dalam fungsi ini, bukan dengan membuka
-- kembali pintunya.
create or replace function cancel_my_order(
  p_order_id uuid,
  p_session_id text default null,
  p_email text default null
)
returns text
language plpgsql
security definer
set search_path = public
as $$
declare
  v_order orders%rowtype;
begin
  select * into v_order from orders where id = p_order_id;
  if not found then
    return 'Pesanan tidak ditemukan.';
  end if;

  -- Miliknya sendiri. Pelanggan yang login dikenali dari emailnya, tamu
  -- dari session id yang tersimpan di HP-nya. Tanpa pemeriksaan ini,
  -- nomor pesanan yang terbaca dari struk orang lain sudah cukup untuk
  -- membatalkan pesanannya.
  if not (
    (p_email is not null and v_order.customer_label = p_email)
    or (p_session_id is not null and v_order.session_id = p_session_id)
  ) then
    return 'Pesanan ini bukan milikmu.';
  end if;

  if v_order.source <> 'customer' then
    return 'Pesanan yang diinput kasir dibatalkan lewat kasir.';
  end if;

  if v_order.payment_status = 'paid' then
    return 'Pesanan sudah dibayar. Hubungi kasir untuk pembatalan.';
  end if;

  if v_order.payment_status <> 'pending' then
    return 'Pesanan ini sudah tidak aktif.';
  end if;

  -- Dapur sudah mulai memasak berarti bahannya sudah terpakai.
  -- Membatalkannya sepihak dari HP memindahkan kerugiannya ke resto,
  -- dan yang menanggungnya bukan pihak yang membuat keputusannya.
  if v_order.kitchen_status <> 'waiting' then
    return 'Pesanan sudah mulai dimasak. Hubungi kasir kalau mau batal.';
  end if;

  update orders set payment_status = 'cancelled' where id = p_order_id;
  return null;
end;
$$;

grant execute on function cancel_my_order(uuid, text, text) to anon, authenticated;

commit;


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 26 dari 122 — settled_at_counter.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo — menandai pesanan mandiri yang uangnya diterima di meja
-- kasir, alih-alih menebaknya dari cara bayarnya.
--
-- Aman dijalankan berulang kali.
--
-- Riwayat Kasir berisi dua hal: pesanan yang diinput kasir, dan pesanan
-- mandiri pelanggan yang dilunasi di meja kasir. Yang kedua sampai
-- sekarang dikenali dengan menebak — "cara bayarnya tunai berarti
-- dibayar di kasir".
--
-- Tebakan itu benar selama tunai adalah satu-satunya cara melunasi di
-- meja kasir. Sejak layar Pending Payment bisa mengganti cara bayar ke
-- QRIS atau transfer, tebakannya jadi salah: begitu kasir memilih
-- QRIS, cara bayarnya berubah, tebakannya tidak lagi cocok, dan
-- pesanannya menghilang dari Riwayat Kasir — padahal uangnya baru saja
-- diterima orang yang sedang berdiri di sana.
--
-- Uang yang masuk laci tapi tidak muncul di riwayat adalah selisih yang
-- ditemukan saat tutup shift, oleh orang yang tidak tahu sebabnya.
--
-- Yang ditambahkan di sini adalah catatan tegas: siapa yang menerima,
-- dan kapan. Tidak ada lagi yang perlu ditebak.

begin;

alter table orders add column if not exists settled_by text;
alter table orders add column if not exists settled_at timestamptz;

-- Baris lama tidak diisi surut.
--
-- Yang lama semuanya dilunasi tunai — satu-satunya cara yang ada saat
-- itu — jadi tebakan lamanya masih benar untuk mereka, dan aplikasi
-- tetap memakainya sebagai cadangan. Menuliskan nama penerima yang
-- tidak pernah tercatat justru mengarang riwayat.

commit;


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 27 dari 122 — discount_min_qty.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo — diskon dengan syarat jumlah pembelian.
--
-- Jalankan SETELAH discounts.sql. Aman diulang.
--
-- "Beli 2 Mont Blanc diskon 30%" adalah bentuk promo yang paling sering
-- dipakai resto, dan sampai sekarang tidak bisa dinyatakan: aturan
-- diskon hanya menyebut menunya, tidak berapa banyak. Akibatnya promo
-- yang dimaksudkan untuk mendorong pembelian kedua ikut terpakai oleh
-- yang membeli satu — persis kebalikan dari maksudnya.
--
-- Bawaannya 1, jadi seluruh diskon yang sudah ada berlaku persis
-- seperti sebelumnya.

begin;

alter table discounts add column if not exists min_qty integer not null default 1;

-- Nol atau negatif tidak punya arti; yang dimaksud "tanpa syarat
-- jumlah" adalah 1.
alter table discounts drop constraint if exists discounts_min_qty_check;
alter table discounts add constraint discounts_min_qty_check
  check (min_qty >= 1);

commit;


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 28 dari 122 — discount_product_rules.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo — syarat jumlah menempel di tiap menu, bukan di promonya.
--
-- Jalankan SETELAH discounts.sql dan discount_min_qty.sql. Aman diulang.
--
-- min_qty menyimpan satu angka untuk seluruh promo, dan itu terlalu
-- longgar untuk bundling: promo "Nasi Goreng + Es Teh, beli 2" berlaku
-- untuk keranjang berisi dua Nasi Goreng dan segelas kopi. Paket yang
-- dijanjikan spanduknya tidak pernah benar-benar dibeli, tapi restonya
-- tetap membayar potongannya.
--
-- Sekarang tiap menu membawa syaratnya sendiri, dan seluruhnya harus
-- terpenuhi:
--
--   [{"product_id": "abc", "qty": 2, "mode": "exactly"},
--    {"product_id": "def", "qty": 1, "mode": "at_least"}]
--
-- 'exactly' untuk paket yang isinya sudah pasti — tiga ayam bukan lagi
-- paket "2 ayam + 1 nasi", dan kalau tetap diberi potongan, harga
-- paketnya tidak berarti apa-apa.

begin;

alter table discounts add column if not exists product_rules jsonb not null default '[]'::jsonb;

-- Promo yang sudah ada dipindahkan apa adanya: tiap menunya memakai
-- min_qty yang berlaku untuknya selama ini. Yang belum punya aturan
-- saja — supaya menjalankan ulang berkas ini tidak menimpa aturan yang
-- sudah disunting Admin.
update discounts
set product_rules = (
  select jsonb_agg(jsonb_build_object(
    'product_id', id,
    'qty', greatest(coalesce(min_qty, 1), 1),
    'mode', 'at_least'
  ))
  from jsonb_array_elements_text(product_ids) as t(id)
)
where basis = 'products'
  and jsonb_array_length(product_ids) > 0
  and jsonb_array_length(product_rules) = 0;

-- min_qty sengaja TIDAK dihapus. Aplikasi versi 1.45.3 masih
-- membacanya, dan kolom yang hilang membuat layar diskonnya gagal
-- memuat — bukan menampilkan promo tanpa syarat jumlah, tapi tidak
-- menampilkan apa-apa. Dibiarkan sampai versi itu tidak lagi terpasang.

commit;


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 29 dari 122 — billing.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo — langganan bulanan resto.
--
-- Jalankan SETELAH schema.sql, rls_hardening.sql, dan super_admin.sql.
-- Aman dijalankan berulang. Butuh pg_cron.
--
-- Resto membayar biaya langganan bulanan. Harganya dan tanggal
-- tagihannya ditentukan per resto oleh Super Admin — bukan satu angka
-- untuk semuanya, karena resto yang baru buka dan jaringan sepuluh
-- cabang tidak pernah dinilai sama.
--
-- Tiga hari sebelum jatuh tempo, restonya diingatkan. Lewat satu hari
-- dari jatuh tempo dan tagihannya belum lunas, restonya terkunci.
--
-- ── Kenapa penguncian ditegakkan di sini, bukan di aplikasi ──────────
--
-- Aplikasi ini berbicara langsung ke Postgres tanpa server perantara.
-- Layar yang terkunci hanyalah layar: siapa pun yang memegang kunci
-- publik proyek bisa memanggil API-nya langsung dan tetap membuat
-- pesanan. Karena itu penguncian dipasang sebagai kebijakan RLS
-- restrictive — yang tidak bisa dilewati lewat jalan mana pun, termasuk
-- jalan yang belum terpikirkan hari ini.
--
-- ── Yang sengaja TIDAK dikunci ───────────────────────────────────────
--
-- Membaca tagihan sendiri dan mengunggah bukti bayar tetap terbuka.
-- Mengunci itu berarti mengunci satu-satunya jalan keluar dari
-- penguncian — resto yang sudah membayar tidak punya cara memberi tahu
-- siapa pun.

begin;

create extension if not exists pg_cron with schema extensions;

-- ─────────────────────────────────────────────────────────────────────
-- Setelan langganan per resto
-- ─────────────────────────────────────────────────────────────────────

create table if not exists resto_billing (
  resto_id uuid primary key references restaurants (id) on delete cascade,

  -- Rupiah per bulan. Nol berarti gratis — dipakai untuk masa percobaan
  -- dan resto milik sendiri, dan resto bernilai nol tidak pernah
  -- terkunci.
  monthly_price bigint not null default 0 check (monthly_price >= 0),

  -- Tanggal jatuh tempo tiap bulan. Dibatasi 1–28 supaya artinya sama
  -- di bulan mana pun: "tanggal 31" tidak ada di bulan Februari, dan
  -- menggesernya diam-diam ke 28 membuat tagihan datang di hari yang
  -- tidak dijanjikan.
  billing_day smallint not null default 1
    check (billing_day between 1 and 28),

  -- Tenggang sesudah jatuh tempo sebelum restonya terkunci.
  grace_days smallint not null default 1 check (grace_days >= 0),

  -- Dimatikan berarti resto ini tidak pernah ditagih dan tidak pernah
  -- terkunci, apa pun isi tabel tagihannya.
  active boolean not null default true,

  started_on date not null default current_date,
  note text,
  updated_at timestamptz not null default now()
);

-- Resto baru langsung punya barisnya, gratis, sampai Super Admin
-- menetapkan harganya. Bawaan yang menagih sebelum ada yang menyepakati
-- harganya akan mengunci resto yang belum pernah diberi tahu.
create or replace function seed_resto_billing()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  insert into resto_billing (resto_id, monthly_price, billing_day)
  values (new.id, 0, 1)
  on conflict (resto_id) do nothing;
  return new;
end;
$$;

drop trigger if exists trg_seed_resto_billing on restaurants;
create trigger trg_seed_resto_billing
  after insert on restaurants
  for each row execute function seed_resto_billing();

insert into resto_billing (resto_id, monthly_price, billing_day)
select r.id, 0, 1 from restaurants r
on conflict (resto_id) do nothing;

-- ─────────────────────────────────────────────────────────────────────
-- Tagihan
-- ─────────────────────────────────────────────────────────────────────

create table if not exists billing_invoices (
  id text primary key,
  resto_id uuid not null references restaurants (id) on delete cascade,

  period_start date not null,
  period_end date not null,
  due_date date not null,
  amount bigint not null check (amount >= 0),

  -- unpaid  → belum dibayar
  -- review  → resto sudah mengunggah bukti, menunggu diperiksa KaataGo
  -- paid    → diterima
  -- waived  → dibebaskan (masa percobaan, kompensasi gangguan)
  status text not null default 'unpaid'
    check (status in ('unpaid', 'review', 'paid', 'waived')),

  proof_base64 text,
  paid_note text,
  submitted_at timestamptz,

  confirmed_by text,
  confirmed_at timestamptz,
  reject_reason text,

  created_at timestamptz not null default now(),

  -- Satu tagihan per resto per periode. Tanpa ini, pembangkit yang
  -- kebetulan berjalan dua kali menagih dua kali — dan yang menemukannya
  -- adalah restonya, bukan kita.
  constraint billing_invoices_period_unique unique (resto_id, period_start)
);

create index if not exists idx_billing_invoices_resto
  on billing_invoices (resto_id, due_date desc);
create index if not exists idx_billing_invoices_open
  on billing_invoices (due_date) where status in ('unpaid', 'review');

-- ─────────────────────────────────────────────────────────────────────
-- Penerbitan tagihan
-- ─────────────────────────────────────────────────────────────────────

-- Jatuh tempo berikutnya bagi sebuah tanggal.
create or replace function _billing_due_on(p_day smallint, p_from date)
returns date
language sql
immutable
as $$
  select case
    when extract(day from p_from) <= p_day
      then make_date(extract(year from p_from)::int,
                     extract(month from p_from)::int, p_day)
    else (make_date(extract(year from p_from)::int,
                    extract(month from p_from)::int, p_day)
          + interval '1 month')::date
  end;
$$;

-- Diterbitkan tujuh hari sebelum jatuh tempo, supaya pengingat H-3
-- punya tagihan yang bisa ditunjuk — pengingat membayar tanpa nominal
-- dan nomor tagihan bukan pengingat, cuma kabar cemas.
create or replace function generate_billing_invoices()
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
  v_count integer := 0;
  b record;
  v_due date;
begin
  for b in
    select * from resto_billing
    where active = true and monthly_price > 0
  loop
    v_due := _billing_due_on(b.billing_day, current_date);
    continue when v_due - current_date > 7;

    insert into billing_invoices (
      id, resto_id, period_start, period_end, due_date, amount
    ) values (
      'INV-' || upper(substr(md5(b.resto_id || v_due::text), 1, 10)),
      b.resto_id,
      (v_due - interval '1 month')::date,
      (v_due - interval '1 day')::date,
      v_due,
      b.monthly_price
    )
    on conflict (resto_id, period_start) do nothing;

    if found then
      v_count := v_count + 1;
    end if;
  end loop;
  return v_count;
end;
$$;

select cron.unschedule('generate-billing-invoices')
where exists (
  select 1 from cron.job where jobname = 'generate-billing-invoices'
);

-- Sekali sehari, lewat tengah malam WIB (17:00 UTC).
select cron.schedule(
  'generate-billing-invoices',
  '5 17 * * *',
  $$select generate_billing_invoices();$$
);

-- ─────────────────────────────────────────────────────────────────────
-- Keadaan langganan sebuah resto
-- ─────────────────────────────────────────────────────────────────────

-- Satu sumber kebenaran, dipakai RLS maupun layar aplikasi. Dua
-- perhitungan terpisah akan berpisah, dan yang terlihat adalah layar
-- yang mengaku aman sementara database menolak menyimpan apa pun.
-- Dibuang dulu, bukan langsung `create or replace`.
--
-- `billing_due_day.sql` menambah kolom `next_due_date` ke kembaliannya,
-- dan Postgres menolak `create or replace` yang mengubah tipe
-- kembalian. Di basis data yang sudah menjalankan berkas itu, berkas
-- ini akan gagal dengan 42P13 — dan berkas yang tidak aman dijalankan
-- ulang berhenti jadi berkas yang bisa dipercaya (lihat TSD §11.2).
drop function if exists resto_billing_state(text);

create or replace function resto_billing_state(p_resto_id uuid)
returns table (
  locked boolean,
  due_date date,
  days_left integer,
  amount bigint,
  invoice_id text,
  invoice_status text,
  monthly_price bigint,
  billing_day smallint,
  active boolean
)
language sql
security definer
set search_path = public
stable
as $$
  with setelan as (
    select * from resto_billing where resto_id = p_resto_id
  ),
  tertunggak as (
    select i.* from billing_invoices i
    where i.resto_id = p_resto_id
      and i.status in ('unpaid', 'review')
    order by i.due_date
    limit 1
  )
  select
    -- Terkunci hanya kalau tagihannya benar-benar lewat tenggang DAN
    -- belum diserahkan buktinya. Resto yang sudah mengunggah bukti
    -- diberi kesempatan sampai diperiksa — mengunci orang yang sudah
    -- membayar adalah kesalahan yang paling mahal di seluruh fitur ini.
    coalesce(
      s.active
      and s.monthly_price > 0
      and t.id is not null
      and t.status = 'unpaid'
      and current_date > t.due_date + s.grace_days,
      false
    ),
    t.due_date,
    (t.due_date - current_date)::integer,
    t.amount,
    t.id,
    t.status,
    coalesce(s.monthly_price, 0),
    coalesce(s.billing_day, 1::smallint),
    coalesce(s.active, false)
  from setelan s
  left join tertunggak t on true;
$$;

-- Bentuk ringkas untuk RLS. Super Admin tidak pernah terkunci: dialah
-- yang membuka kuncinya.
create or replace function is_resto_billing_locked(p_resto_id uuid)
returns boolean
language sql
security definer
set search_path = public
stable
as $$
  select case
    when is_super_admin() then false
    else coalesce((select locked from resto_billing_state(p_resto_id)), false)
  end;
$$;

-- ─────────────────────────────────────────────────────────────────────
-- Penguncian
-- ─────────────────────────────────────────────────────────────────────
--
-- Kebijakan RESTRICTIVE, bukan permissive. Kebijakan permissive
-- digabung dengan OR — menambah satu lagi justru MELONGGARKAN aksesnya.
-- Yang restrictive digabung dengan AND, dan itulah satu-satunya bentuk
-- yang benar-benar menutup pintu tanpa menyentuh kebijakan yang sudah
-- ada.

drop policy if exists "orders: billing lock" on orders;
create policy "orders: billing lock" on orders
  as restrictive for insert
  with check (not is_resto_billing_locked(resto_id));

drop policy if exists "orders: billing lock update" on orders;
create policy "orders: billing lock update" on orders
  as restrictive for update
  using (not is_resto_billing_locked(resto_id));

-- Katalog ikut dibekukan. Tanpa ini, resto terkunci masih bisa
-- mengubah harga dan menu — pekerjaan yang hasilnya tidak bisa dijual.
drop policy if exists "products: billing lock" on products;
create policy "products: billing lock" on products
  as restrictive for all
  using (not is_resto_billing_locked(resto_id))
  with check (not is_resto_billing_locked(resto_id));

-- ─────────────────────────────────────────────────────────────────────
-- RLS tabel langganan
-- ─────────────────────────────────────────────────────────────────────

alter table resto_billing enable row level security;
alter table billing_invoices enable row level security;

-- Resto boleh melihat setelannya sendiri — orang berhak tahu berapa
-- yang ditagihkan kepadanya dan kapan. Yang mengubah hanya Super Admin.
drop policy if exists "resto_billing: read" on resto_billing;
create policy "resto_billing: read" on resto_billing
  for select using (
    is_super_admin()
    or is_resto_employee(resto_id, array['owner', 'admin', 'finance'])
  );

drop policy if exists "resto_billing: super admin write" on resto_billing;
create policy "resto_billing: super admin write" on resto_billing
  for all using (is_super_admin()) with check (is_super_admin());

drop policy if exists "billing_invoices: read" on billing_invoices;
create policy "billing_invoices: read" on billing_invoices
  for select using (
    is_super_admin()
    or is_resto_employee(resto_id, array['owner', 'admin', 'finance', 'kasir', 'chef'])
  );

drop policy if exists "billing_invoices: super admin write" on billing_invoices;
create policy "billing_invoices: super admin write" on billing_invoices
  for all using (is_super_admin()) with check (is_super_admin());

-- Resto mengunggah bukti bayar lewat RPC, bukan UPDATE langsung —
-- kalau langsung, tidak ada yang mencegahnya menulis status 'paid'
-- sendiri.
create or replace function submit_billing_payment(
  p_invoice_id text,
  p_proof_base64 text,
  p_note text default null
)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_resto text;
begin
  select resto_id into v_resto from billing_invoices where id = p_invoice_id;
  if v_resto is null then
    raise exception 'Tagihan tidak ditemukan';
  end if;

  if not (is_super_admin()
          or is_resto_employee(v_resto, array['owner', 'admin', 'finance'])) then
    raise exception 'Tidak berwenang atas tagihan ini';
  end if;

  update billing_invoices
  set status = 'review',
      proof_base64 = coalesce(p_proof_base64, proof_base64),
      paid_note = p_note,
      submitted_at = now(),
      reject_reason = null
  where id = p_invoice_id
    and status in ('unpaid', 'review');
end;
$$;

-- Hanya KaataGo yang menyatakan lunas. Itu satu-satunya cara membuka
-- kunci, jadi wewenangnya tidak dibagi.
create or replace function review_billing_payment(
  p_invoice_id text,
  p_accept boolean,
  p_reason text default null
)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  if not is_super_admin() then
    raise exception 'Hanya Super Admin yang dapat memutuskan';
  end if;

  update billing_invoices
  set status = case when p_accept then 'paid' else 'unpaid' end,
      confirmed_by = auth.jwt() ->> 'email',
      confirmed_at = now(),
      reject_reason = case when p_accept then null else p_reason end
  where id = p_invoice_id;
end;
$$;

commit;


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 30 dari 122 — billing_va.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo — tagihan langganan dibayar lewat Virtual Account Xendit.
--
-- Jalankan SETELAH billing.sql. Aman diulang.
--
-- Sebelumnya resto mengunggah foto bukti transfer dan menunggu
-- diperiksa manusia. Itu bekerja, tapi menaruh jeda berjam-jam — kadang
-- semalam — antara uang yang sudah dikirim dan kunci yang dibuka. Yang
-- menanggung jeda itu adalah resto yang tidak bisa berjualan.
--
-- Virtual Account menutup jeda itu: nomornya tetap, nominalnya terkunci,
-- dan begitu ditransfer, Xendit mengabari kita dalam hitungan detik.
--
-- ── Perbedaan penting dari QRIS pesanan ──────────────────────────────
--
-- QRIS pesanan dibuat atas nama sub-akun restonya, supaya dananya cair
-- ke rekening resto itu. VA langganan justru kebalikannya: dibuat atas
-- nama akun platform, karena inilah satu-satunya aliran uang yang
-- tujuannya memang rekening KaataGo.
--
-- Salah memasang `for-user-id` di sini berarti resto membayar tagihan
-- langganan ke rekeningnya sendiri — dan tidak ada satu pun galat yang
-- muncul saat itu terjadi.

begin;

alter table billing_invoices add column if not exists va_bank text;
alter table billing_invoices add column if not exists va_number text;
alter table billing_invoices add column if not exists va_id text;
alter table billing_invoices add column if not exists va_expires_at timestamptz;
alter table billing_invoices add column if not exists xendit_payment_id text;

-- Bagaimana tagihannya akhirnya lunas. Dibedakan karena keduanya punya
-- tingkat kepercayaan yang berbeda: 'xendit_va' berarti uangnya benar
-- benar masuk dan terkonfirmasi mesin, 'manual' berarti ada orang yang
-- memutuskan berdasarkan foto.
alter table billing_invoices add column if not exists paid_via text;
alter table billing_invoices drop constraint if exists billing_invoices_paid_via_check;
alter table billing_invoices add constraint billing_invoices_paid_via_check
  check (paid_via is null or paid_via in ('midtrans_va', 'xendit_va', 'manual', 'waived'));

create index if not exists idx_billing_invoices_va
  on billing_invoices (va_id) where va_id is not null;

-- Dipakai webhook untuk menemukan tagihannya dari nomor VA-nya.
create index if not exists idx_billing_invoices_va_number
  on billing_invoices (va_number) where va_number is not null;

-- ─────────────────────────────────────────────────────────────────────
-- Bank yang tersedia
-- ─────────────────────────────────────────────────────────────────────
--
-- Disimpan sebagai batasan, bukan daftar bebas: kode bank yang salah
-- ketik baru ketahuan saat Xendit menolaknya, dan yang melihat
-- penolakan itu adalah resto yang sedang mencoba membayar.
alter table billing_invoices drop constraint if exists billing_invoices_va_bank_check;
alter table billing_invoices add constraint billing_invoices_va_bank_check
  check (va_bank is null or va_bank in
    ('BCA', 'BNI', 'BRI', 'MANDIRI', 'PERMATA', 'BSI', 'CIMB'));

-- ─────────────────────────────────────────────────────────────────────
-- Pelunasan oleh mesin
-- ─────────────────────────────────────────────────────────────────────
--
-- Dipanggil fungsi edge pemroses callback Xendit, memakai service role.
-- Ditulis sebagai fungsi, bukan UPDATE lepas di dalam fungsi edge,
-- supaya syaratnya — nominal cukup, tagihan belum lunas — hidup di satu
-- tempat yang sama dengan aturan lainnya.
-- Dibuang dulu, bukan sekadar `create or replace`.
--
-- Versi pertama fungsi ini mengembalikan boolean; sekarang text.
-- Postgres menolak `create or replace` yang mengubah tipe kembalian —
-- dan penolakannya baru terlihat di database yang sudah pernah
-- menjalankan versi lama, bukan di database kosong tempat berkas ini
-- biasanya diuji:
--
--   ERROR: cannot change return type of existing function
--
-- Tanda tangannya ditulis lengkap supaya yang dibuang persis fungsi
-- ini, bukan fungsi bernama sama dengan argumen berbeda.
drop function if exists settle_billing_va(text, bigint, text);

create or replace function settle_billing_va(
  p_invoice_id text,
  p_amount bigint,
  p_payment_id text
)
returns text
language plpgsql
security definer
set search_path = public
as $$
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

  -- Xendit mengulang callback-nya sampai dijawab 200, dan percobaan
  -- kedua tidak boleh menimpa catatan siapa yang melunasi.
  if v_inv.status in ('paid', 'waived') then
    return 'already_paid';
  end if;

  -- VA-nya dibuat tertutup di nominal tagihan, jadi ini seharusnya
  -- tidak pernah terjadi — dan justru karena itu, kalau terjadi, ia
  -- layak berhenti di sini alih-alih diam-diam membuka kunci.
  if p_amount < v_inv.amount then
    return 'underpaid';
  end if;

  update billing_invoices
  set status = 'paid',
      paid_via = 'xendit_va',
      xendit_payment_id = p_payment_id,
      confirmed_by = 'xendit',
      confirmed_at = now(),
      reject_reason = null
  where id = p_invoice_id;

  return 'paid';
end;
$$;

-- Pelunasan manual ikut menandai jalurnya, supaya laporan bisa
-- membedakan mana yang terkonfirmasi mesin dan mana yang keputusan
-- orang.
create or replace function review_billing_payment(
  p_invoice_id text,
  p_accept boolean,
  p_reason text default null
)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  if not is_super_admin() then
    raise exception 'Hanya Super Admin yang dapat memutuskan';
  end if;

  update billing_invoices
  set status = case when p_accept then 'paid' else 'unpaid' end,
      paid_via = case when p_accept then 'manual' else null end,
      confirmed_by = auth.jwt() ->> 'email',
      confirmed_at = now(),
      reject_reason = case when p_accept then null else p_reason end
  where id = p_invoice_id;
end;
$$;

commit;


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 31 dari 122 — platform_finance.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo — keuangan KaataGo sendiri, terpisah dari keuangan resto.
--
-- Jalankan SETELAH billing.sql dan billing_va.sql. Aman diulang.
--
-- Sampai sekarang seluruh pembukuan di aplikasi ini milik resto: uang
-- yang masuk ke mereka, pengeluaran mereka, kas kecil mereka. Pendapatan
-- KaataGo sendiri — biaya langganan yang dibayarkan resto — tidak
-- tercatat di mana pun kecuali sebagai baris tagihan berstatus lunas.
--
-- ── Kenapa memakai "resto" sendiri, bukan tabel baru ─────────────────
--
-- Seluruh mesin pembukuan yang sudah ada — bagan akun, jurnal,
-- pengeluaran, kas kecil, berikut pemicu dan kebijakannya — bekerja per
-- resto. Menyalinnya jadi tabel platform_* berarti dua salinan aturan
-- yang sama, dan dua salinan akan berpisah: perbaikan yang dipasang di
-- satu sisi tidak pernah ikut ke sisi lain, dan yang menemukannya
-- adalah selisih angka berbulan-bulan kemudian.
--
-- Jadi KaataGo diberi satu barisnya sendiri di tabel restaurants,
-- ditandai is_platform. Seluruh layar keuangan yang sudah ada langsung
-- bekerja untuknya.
--
-- Konsekuensinya harus dijaga: baris itu tidak boleh muncul di daftar
-- resto mana pun yang dilihat pelanggan atau karyawan.

begin;

-- ─────────────────────────────────────────────────────────────────────
-- Penyewa platform
-- ─────────────────────────────────────────────────────────────────────

alter table restaurants add column if not exists is_platform boolean not null default false;

-- active = false supaya ia lolos dari setiap saringan yang sudah ada:
-- daftar resto pelanggan, pemilih resto, dan pencarian semuanya sudah
-- menyaring yang tidak aktif. Penandanya sendiri (is_platform) dipakai
-- untuk menyaring di tempat yang tidak melihat `active` — daftar resto
-- di Super Admin, dan daftar langganan.
insert into restaurants (id, name, address, active, is_platform)
values ('kaatago', 'KaataGo', 'Pembukuan internal KaataGo', false, true)
on conflict (id) do update set is_platform = true;

-- Ia bukan pelanggan dirinya sendiri.
update resto_billing set active = false, monthly_price = 0
where resto_id = 'kaatago';

-- ─────────────────────────────────────────────────────────────────────
-- Bagan akun KaataGo
-- ─────────────────────────────────────────────────────────────────────
--
-- Nomor 11xxxxx dipakai supaya berbeda jelas dari 19xxxxx milik resto.
-- Selisih golongan itu yang membuat satu baris jurnal bisa dikenali
-- pemiliknya hanya dari nomornya, tanpa menelusuri restonya lebih dulu.

insert into gl_accounts (resto_id, payment_method, gl_code, gl_name)
values
  ('kaatago', 'subscription',          '1100001', 'GL Pendapatan Langganan'),
  ('kaatago', 'subscription_discount', '1100002', 'GL Diskon Langganan'),
  ('kaatago', 'cash',                  '1100010', 'GL Kas Tunai KaataGo'),
  ('kaatago', 'transfer',              '1100011', 'GL Rekening KaataGo'),
  ('kaatago', 'qris',                  '1100012', 'GL Penerimaan QRIS KaataGo'),
  ('kaatago', 'income_aggregate',      '1100020', 'GL Pendapatan KaataGo'),
  ('kaatago', 'petty_cash',            '1100030', 'GL Petty Cash KaataGo'),
  ('kaatago', 'total_balance',         '1100040', 'GL Total Saldo KaataGo'),
  ('kaatago', 'suspense',              '1100050', 'GL Suspense KaataGo'),
  ('kaatago', 'suspense_petty',        '1100051', 'GL Suspense Petty KaataGo'),
  ('kaatago', 'gateway_fee',           '1100060', 'GL Biaya Gateway KaataGo'),
  ('kaatago', 'ppn',                   '1100070', 'GL PPN KaataGo'),
  ('kaatago', 'service',               '1100071', 'GL Biaya Service KaataGo'),
  ('kaatago', 'discount',              '1100072', 'GL Diskon Lain KaataGo')
on conflict (resto_id, payment_method) do nothing;

insert into expense_gl_accounts (resto_id, gl_code, gl_name)
select 'kaatago', d.gl_code, d.gl_name
from _default_expense_gl_accounts() d
where not exists (
  select 1 from expense_gl_accounts e
  where e.resto_id = 'kaatago' and e.gl_code = d.gl_code
);

-- ─────────────────────────────────────────────────────────────────────
-- Diskon langganan
-- ─────────────────────────────────────────────────────────────────────
--
-- Potongan harga langganan untuk resto tertentu — masa percobaan,
-- promo pembukaan, kompensasi gangguan. Dipilih per resto, bukan
-- berlaku untuk semuanya: yang sering terjadi justru satu-dua resto
-- yang perlu diperlakukan berbeda.

create table if not exists billing_discounts (
  id text primary key,
  name text not null,

  kind text not null default 'percent' check (kind in ('percent', 'amount')),
  value bigint not null check (value > 0),

  -- Resto yang dikenai. Kosong berarti tidak mengenai siapa pun —
  -- diskon tanpa sasaran bukan diskon, itu setengah jadi.
  resto_ids jsonb not null default '[]'::jsonb,

  starts_on date,
  ends_on date,
  active boolean not null default true,

  created_by text,
  created_at timestamptz not null default now(),

  constraint billing_discounts_period_check
    check (ends_on is null or starts_on is null or ends_on > starts_on),
  constraint billing_discounts_percent_check
    check (kind <> 'percent' or value between 1 and 100)
);

alter table billing_discounts enable row level security;

drop policy if exists "billing_discounts: super admin" on billing_discounts;
create policy "billing_discounts: super admin" on billing_discounts
  for all using (is_super_admin()) with check (is_super_admin());

-- Resto boleh melihat diskon yang mengenai dirinya — potongan yang
-- muncul di tagihan tanpa nama dan alasan terbaca sebagai salah hitung.
drop policy if exists "billing_discounts: resto read" on billing_discounts;
create policy "billing_discounts: resto read" on billing_discounts
  for select using (
    is_super_admin()
    or exists (
      select 1 from jsonb_array_elements_text(resto_ids) t(rid)
      where is_resto_employee(t.rid, array['owner', 'admin', 'finance'])
    )
  );

alter table billing_invoices add column if not exists discount_id text;
alter table billing_invoices add column if not exists discount_name text;
alter table billing_invoices add column if not exists discount_amount bigint not null default 0;
alter table billing_invoices add column if not exists gross_amount bigint;

-- Potongan terbaik untuk sebuah resto hari ini.
--
-- Satu diskon, bukan ditumpuk — alasannya sama dengan diskon menu di
-- resto: dua potongan yang kebetulan berlaku bersamaan bisa melebihi
-- harga langganannya sendiri.
create or replace function _best_billing_discount(p_resto_id uuid, p_price bigint)
returns table (id text, name text, amount bigint)
language sql
stable
as $$
  select d.id, d.name,
    least(
      case when d.kind = 'percent' then p_price * d.value / 100 else d.value end,
      p_price
    )::bigint as amount
  from billing_discounts d
  where d.active
    and (d.starts_on is null or d.starts_on <= current_date)
    and (d.ends_on is null or d.ends_on >= current_date)
    and d.resto_ids ? p_resto_id
  order by amount desc
  limit 1;
$$;

-- ─────────────────────────────────────────────────────────────────────
-- Penerbitan tagihan berikut diskonnya
-- ─────────────────────────────────────────────────────────────────────

create or replace function generate_billing_invoices()
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
  v_count integer := 0;
  b record;
  v_due date;
  v_disc record;
  v_amount bigint;
begin
  for b in
    select * from resto_billing
    where active = true and monthly_price > 0
  loop
    v_due := _billing_due_on(b.billing_day, current_date);
    continue when v_due - current_date > 7;

    select * into v_disc from _best_billing_discount(b.resto_id, b.monthly_price);
    v_amount := b.monthly_price - coalesce(v_disc.amount, 0);

    insert into billing_invoices (
      id, resto_id, period_start, period_end, due_date,
      amount, gross_amount, discount_id, discount_name, discount_amount
    ) values (
      'INV-' || upper(substr(md5(b.resto_id || v_due::text), 1, 10)),
      b.resto_id,
      (v_due - interval '1 month')::date,
      (v_due - interval '1 day')::date,
      v_due,
      v_amount,
      b.monthly_price,
      v_disc.id,
      v_disc.name,
      coalesce(v_disc.amount, 0)
    )
    on conflict (resto_id, period_start) do nothing;

    if found then
      v_count := v_count + 1;
    end if;
  end loop;
  return v_count;
end;
$$;

-- ─────────────────────────────────────────────────────────────────────
-- Jurnal pendapatan langganan
-- ─────────────────────────────────────────────────────────────────────
--
-- Dicatat di buku KaataGo, bukan di buku restonya. Bagi resto, biaya
-- langganan adalah pengeluaran mereka — dan mereka mencatatnya sendiri
-- lewat menu Pengeluaran kalau mau. Menuliskannya ke jurnal mereka dari
-- sini berarti kami menulis di pembukuan orang lain.

alter table gl_journal_entries drop constraint if exists gl_journal_entries_reference_type_check;
alter table gl_journal_entries add constraint gl_journal_entries_reference_type_check
  check (
    reference_type in
    ('order', 'order_discount', 'expense', 'petty_cash', 'cash_deposit',
     'billing', 'billing_discount', 'voucher', 'capital', 'cash_variance',
     'other_income', 'company_deposit', 'opening_balance'));

create or replace function log_billing_journal()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_gl record;
  v_now timestamptz := now();
  v_resto text;
begin
  if new.status <> 'paid' then
    return new;
  end if;

  -- Sudah pernah dicatat? Tagihan bisa berpindah status lebih dari
  -- sekali — ditolak lalu diterima lagi — dan tiap perpindahan tidak
  -- boleh menambah pendapatan sekali lagi.
  if exists (
    select 1 from gl_journal_entries
    where reference_type = 'billing' and reference_id = new.id
  ) then
    return new;
  end if;

  select name into v_resto from restaurants where id = new.resto_id;

  -- Pendapatan: kredit, karena uang masuk.
  select * into v_gl from _gl_account_for('kaatago', 'subscription');
  if v_gl.gl_code is not null and v_gl.gl_code <> '' then
    insert into gl_journal_entries (
      resto_id, entry_date, entry_time, gl_code, gl_name,
      reference_type, reference_id, amount, entry_type, description
    ) values (
      'kaatago',
      (v_now at time zone 'Asia/Jakarta')::date,
      (v_now at time zone 'Asia/Jakarta')::time,
      v_gl.gl_code, v_gl.gl_name,
      'billing', new.id, new.amount, 'credit',
      'Langganan ' || coalesce(v_resto, new.resto_id) || ' — ' || new.id
    );
  end if;

  -- Diskon: debit, karena pendapatan yang tidak jadi diterima.
  if coalesce(new.discount_amount, 0) > 0 then
    select * into v_gl from _gl_account_for('kaatago', 'subscription_discount');
    if v_gl.gl_code is not null and v_gl.gl_code <> '' then
      insert into gl_journal_entries (
        resto_id, entry_date, entry_time, gl_code, gl_name,
        reference_type, reference_id, amount, entry_type, description
      ) values (
        'kaatago',
        (v_now at time zone 'Asia/Jakarta')::date,
        (v_now at time zone 'Asia/Jakarta')::time,
        v_gl.gl_code, v_gl.gl_name,
        'billing_discount', new.id, new.discount_amount, 'debit',
        coalesce(nullif(new.discount_name, ''), 'Diskon langganan')
          || ' — ' || coalesce(v_resto, new.resto_id)
      );
    end if;
  end if;

  return new;
end;
$$;

drop trigger if exists trg_log_billing_journal on billing_invoices;
create trigger trg_log_billing_journal
  after update of status on billing_invoices
  for each row execute function log_billing_journal();

drop trigger if exists trg_log_billing_journal_insert on billing_invoices;
create trigger trg_log_billing_journal_insert
  after insert on billing_invoices
  for each row execute function log_billing_journal();

-- ─────────────────────────────────────────────────────────────────────
-- Akses Super Admin ke seluruh pembukuan
-- ─────────────────────────────────────────────────────────────────────
--
-- Ditambahkan sebagai kebijakan BARU, bukan dengan menulis ulang yang
-- sudah ada. Kebijakan permissive digabung dengan OR, jadi menambah satu
-- cukup untuk memberi akses — dan menulis ulang yang lama berarti
-- menyalin ulang syaratnya, yang suatu hari akan tersalin tidak lengkap.

drop policy if exists "gl_accounts: super admin" on gl_accounts;
create policy "gl_accounts: super admin" on gl_accounts
  for all using (is_super_admin()) with check (is_super_admin());

drop policy if exists "expense_gl_accounts: super admin" on expense_gl_accounts;
create policy "expense_gl_accounts: super admin" on expense_gl_accounts
  for all using (is_super_admin()) with check (is_super_admin());

drop policy if exists "expenses: super admin" on expenses;
create policy "expenses: super admin" on expenses
  for all using (is_super_admin()) with check (is_super_admin());

drop policy if exists "petty_cash_entries: super admin" on petty_cash_entries;
create policy "petty_cash_entries: super admin" on petty_cash_entries
  for all using (is_super_admin()) with check (is_super_admin());

-- Jurnal: BACA SAJA, lintas seluruh resto.
--
-- Sengaja tanpa insert/update/delete. Tiap baris jurnal ditulis pemicu
-- yang mengikuti kejadian nyata di orders/expenses; tangan yang bisa
-- menulis langsung ke sini adalah tangan yang bisa membuat pembukuan
-- berbeda dari yang benar-benar terjadi — dan itu berlaku untuk Super
-- Admin persis seperti untuk yang lain.
drop policy if exists "gl_journal_entries: super admin read" on gl_journal_entries;
create policy "gl_journal_entries: super admin read" on gl_journal_entries
  for select using (is_super_admin());

-- Pesanan dan setoran ikut terbaca, supaya layar Pemasukan dan rincian
-- jurnal lintas resto punya isinya.
drop policy if exists "orders: super admin read" on orders;
create policy "orders: super admin read" on orders
  for select using (is_super_admin());

drop policy if exists "cash_deposits: super admin read" on cash_deposits;
create policy "cash_deposits: super admin read" on cash_deposits
  for select using (is_super_admin());

commit;


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 32 dari 122 — resto_soft_delete.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo — menghapus resto tanpa membuang datanya.
--
-- Jalankan SETELAH platform_finance.sql. Aman diulang.
--
-- `delete from restaurants` akan bekerja — dan membawa serta seluruh
-- isinya, karena hampir semua tabel menggantung padanya dengan
-- `on delete cascade`. Termasuk jurnal GL-nya.
--
-- Itu bukan yang dimaksud orang saat menghapus resto dari daftar.
-- Restonya berhenti berjualan, tapi pembukuan tahun berjalan masih
-- harus bisa dibaca, tagihan langganannya masih harus bisa ditelusuri,
-- dan kalau ternyata salah pencet — resto yang mirip namanya — harus
-- ada jalan kembali.
--
-- Jadi yang dihapus cuma penandanya.

begin;

alter table restaurants add column if not exists is_deleted boolean not null default false;
alter table restaurants add column if not exists deleted_at timestamptz;
alter table restaurants add column if not exists deleted_by text;

create index if not exists idx_restaurants_hidup
  on restaurants (id) where is_deleted = false;

-- ─────────────────────────────────────────────────────────────────────
-- Yang terhapus benar-benar berhenti
-- ─────────────────────────────────────────────────────────────────────
--
-- Menyembunyikannya dari daftar saja tidak cukup. Pelanggan yang
-- terlanjur menyimpan tautan mejanya, atau memindai QR meja yang masih
-- tertempel, akan tetap sampai ke menunya — dan memesan dari resto yang
-- sudah tidak melayani siapa pun.
--
-- RESTRICTIVE, sama alasannya dengan penguncian tagihan: kebijakan
-- permissive digabung dengan OR, jadi menambah satu justru
-- melonggarkan. Yang restrictive digabung dengan AND.

create or replace function is_resto_deleted(p_resto_id uuid)
returns boolean
language sql
security definer
set search_path = public
stable
as $$
  select coalesce((select is_deleted from restaurants where id = p_resto_id), false);
$$;

drop policy if exists "orders: deleted resto" on orders;
create policy "orders: deleted resto" on orders
  as restrictive for insert
  with check (not is_resto_deleted(resto_id));

drop policy if exists "products: deleted resto" on products;
create policy "products: deleted resto" on products
  as restrictive for all
  using (not is_resto_deleted(resto_id))
  with check (not is_resto_deleted(resto_id));

-- ─────────────────────────────────────────────────────────────────────
-- Berhenti ditagih
-- ─────────────────────────────────────────────────────────────────────
--
-- Resto yang sudah dihapus tidak boleh menerima tagihan bulan depan.
-- Tagihan yang sudah terbit dibiarkan apa adanya — itu utang yang
-- benar-benar pernah ada, dan menghapusnya berarti menghapus catatan
-- pendapatan yang mungkin sudah masuk.

create or replace function generate_billing_invoices()
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
  v_count integer := 0;
  b record;
  v_due date;
  v_disc record;
  v_amount bigint;
begin
  for b in
    select rb.* from resto_billing rb
    join restaurants r on r.id = rb.resto_id
    where rb.active = true
      and rb.monthly_price > 0
      and r.is_deleted = false
  loop
    v_due := _billing_due_on(b.billing_day, current_date);
    continue when v_due - current_date > 7;

    select * into v_disc from _best_billing_discount(b.resto_id, b.monthly_price);
    v_amount := b.monthly_price - coalesce(v_disc.amount, 0);

    insert into billing_invoices (
      id, resto_id, period_start, period_end, due_date,
      amount, gross_amount, discount_id, discount_name, discount_amount
    ) values (
      'INV-' || upper(substr(md5(b.resto_id || v_due::text), 1, 10)),
      b.resto_id,
      (v_due - interval '1 month')::date,
      (v_due - interval '1 day')::date,
      v_due,
      v_amount,
      b.monthly_price,
      v_disc.id,
      v_disc.name,
      coalesce(v_disc.amount, 0)
    )
    on conflict (resto_id, period_start) do nothing;

    if found then
      v_count := v_count + 1;
    end if;
  end loop;
  return v_count;
end;
$$;

-- Resto terhapus juga tidak dikunci karena tagihan: layar penguncian
-- menawarkan membayar, dan tidak ada gunanya menagih resto yang sudah
-- kita hentikan sendiri.
create or replace function is_resto_billing_locked(p_resto_id uuid)
returns boolean
language sql
security definer
set search_path = public
stable
as $$
  select case
    when is_super_admin() then false
    when is_resto_deleted(p_resto_id) then false
    else coalesce((select locked from resto_billing_state(p_resto_id)), false)
  end;
$$;

-- ─────────────────────────────────────────────────────────────────────
-- Menghapus dan mengembalikan
-- ─────────────────────────────────────────────────────────────────────
--
-- Lewat RPC, bukan UPDATE langsung: penandanya ikut mencatat siapa dan
-- kapan. Penghapusan tanpa jejak siapa yang melakukannya adalah
-- pertanyaan yang tidak akan pernah terjawab saat ada yang menanyakannya
-- enam bulan kemudian.

create or replace function set_resto_deleted(p_resto_id uuid, p_deleted boolean)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  if not is_super_admin() then
    raise exception 'Hanya Super Admin yang dapat menghapus merchant';
  end if;

  if p_resto_id = 'kaatago' then
    raise exception 'Penyewa platform tidak dapat dihapus';
  end if;

  update restaurants
  set is_deleted = p_deleted,
      deleted_at = case when p_deleted then now() else null end,
      deleted_by = case when p_deleted then auth.jwt() ->> 'email' else null end,
      -- Ikut dinonaktifkan supaya seluruh saringan `active` yang sudah
      -- ada di aplikasi langsung berlaku, tanpa menunggu tiap layar
      -- diajari mengenali penanda baru ini.
      active = case when p_deleted then false else active end
  where id = p_resto_id;
end;
$$;

commit;


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 33 dari 122 — billing_discount_apply.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo — diskon ikut memotong tagihan yang sudah terbit.
--
-- Jalankan SETELAH resto_soft_delete.sql. Aman diulang.
--
-- Tagihan diterbitkan tujuh hari sebelum jatuh tempo. Diskon yang dibuat
-- sesudah itu tidak pernah sampai ke tagihan yang sudah ada: penerbitnya
-- memakai `on conflict do nothing`, yang memang menjaga satu tagihan per
-- periode — tapi juga membekukan nominalnya sejak detik pertama.
--
-- Yang terlihat: harga langganan di kartu paket sudah turun, sementara
-- tagihannya masih penuh. Orang yang membacanya menyimpulkan diskonnya
-- tidak berlaku, dan itu kesimpulan yang wajar.
--
-- ── Nomor VA harus ikut dibuang ──────────────────────────────────────
--
-- VA-nya tertutup di nominal tagihan (`is_closed` + `expected_amount`).
-- Kalau nominalnya berubah sementara nomor VA lamanya dibiarkan,
-- transfer sebesar nominal baru akan DITOLAK bank — resto membayar
-- jumlah yang benar dan tetap dianggap belum bayar. Karena itu nomornya
-- dikosongkan tiap kali nominalnya berubah, supaya yang berikutnya
-- diterbitkan ulang dengan nominal yang benar.

begin;

create or replace function generate_billing_invoices()
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
  v_count integer := 0;
  b record;
  v_due date;
  v_disc record;
  v_amount bigint;
begin
  for b in
    select rb.* from resto_billing rb
    join restaurants r on r.id = rb.resto_id
    where rb.active = true
      and rb.monthly_price > 0
      and r.is_deleted = false
  loop
    v_due := _billing_due_on(b.billing_day, current_date);
    continue when v_due - current_date > 7;

    select * into v_disc from _best_billing_discount(b.resto_id, b.monthly_price);
    v_amount := b.monthly_price - coalesce(v_disc.amount, 0);

    insert into billing_invoices (
      id, resto_id, period_start, period_end, due_date,
      amount, gross_amount, discount_id, discount_name, discount_amount
    ) values (
      'INV-' || upper(substr(md5(b.resto_id || v_due::text), 1, 10)),
      b.resto_id,
      (v_due - interval '1 month')::date,
      (v_due - interval '1 day')::date,
      v_due,
      v_amount,
      b.monthly_price,
      v_disc.id,
      v_disc.name,
      coalesce(v_disc.amount, 0)
    )
    on conflict (resto_id, period_start) do nothing;

    if found then
      v_count := v_count + 1;
    end if;

    -- Menyegarkan tagihan yang sudah ada, selama belum dibayar.
    --
    -- Hanya yang berstatus 'unpaid'. Yang sudah 'review' berarti restonya
    -- sudah mentransfer sejumlah tertentu dan sedang menunggu diperiksa —
    -- mengubah nominalnya di bawah kaki orang yang sudah membayar adalah
    -- cara tercepat membuat pembayaran yang benar terlihat kurang.
    update billing_invoices i
    set amount = v_amount,
        gross_amount = b.monthly_price,
        discount_id = v_disc.id,
        discount_name = v_disc.name,
        discount_amount = coalesce(v_disc.amount, 0),
        -- Nomor VA dibuang begitu nominalnya berubah. Lihat catatan di
        -- kepala berkas: VA tertutup akan menolak transfer sebesar
        -- nominal baru.
        va_bank = null,
        va_number = null,
        va_id = null,
        va_expires_at = null
    where i.resto_id = b.resto_id
      and i.period_start = (v_due - interval '1 month')::date
      and i.status = 'unpaid'
      and i.amount <> v_amount;
  end loop;
  return v_count;
end;
$$;

-- Menyegarkan satu tagihan sekarang juga.
--
-- Dipakai layar Super Admin sesudah menyunting diskon: menunggu
-- penjadwal harian berarti resto melihat tagihan penuh sampai besok,
-- dan yang menjelaskan selisihnya adalah orang yang menerima telepon.
create or replace function refresh_billing_invoice(p_invoice_id text)
returns bigint
language plpgsql
security definer
set search_path = public
as $$
declare
  v_inv billing_invoices;
  v_price bigint;
  v_disc record;
  v_amount bigint;
begin
  if not is_super_admin() then
    raise exception 'Hanya Super Admin yang dapat menyegarkan tagihan';
  end if;

  select * into v_inv from billing_invoices where id = p_invoice_id;
  if v_inv.id is null then
    raise exception 'Tagihan tidak ditemukan';
  end if;
  if v_inv.status <> 'unpaid' then
    return v_inv.amount;
  end if;

  select monthly_price into v_price from resto_billing where resto_id = v_inv.resto_id;
  if v_price is null then
    return v_inv.amount;
  end if;

  select * into v_disc from _best_billing_discount(v_inv.resto_id, v_price);
  v_amount := v_price - coalesce(v_disc.amount, 0);

  update billing_invoices
  set amount = v_amount,
      gross_amount = v_price,
      discount_id = v_disc.id,
      discount_name = v_disc.name,
      discount_amount = coalesce(v_disc.amount, 0),
      va_bank = case when v_amount <> v_inv.amount then null else va_bank end,
      va_number = case when v_amount <> v_inv.amount then null else va_number end,
      va_id = case when v_amount <> v_inv.amount then null else va_id end,
      va_expires_at =
        case when v_amount <> v_inv.amount then null else va_expires_at end
  where id = p_invoice_id;

  return v_amount;
end;
$$;

-- Tagihan lama yang terbit sebelum kolom diskon ada belum punya
-- gross_amount. Diisi dari nominalnya sendiri, supaya rincian di layar
-- tidak menampilkan "harga langganan Rp 0".
update billing_invoices
set gross_amount = amount
where gross_amount is null;

commit;


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 34 dari 122 — billing_journal_gross.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo — pendapatan langganan dicatat sebesar harga penuh.
--
-- Jalankan SETELAH billing_discount_apply.sql. Aman diulang.
--
-- ── Kesalahannya ─────────────────────────────────────────────────────
--
-- Pemicu jurnal mengkredit `amount`, yaitu nominal yang SUDAH dipotong
-- diskon, lalu mendebit diskonnya sekali lagi. Untuk tagihan 230.000
-- dengan diskon 50%, jurnalnya jadi:
--
--     kredit  Pendapatan Langganan   115.000
--     debit   Diskon Langganan       115.000
--     ────────────────────────────────────── +
--     bersih                               0
--
-- Padahal uang yang benar-benar masuk 115.000. Diskonnya terhitung dua
-- kali: sekali dengan mengecilkan pendapatannya, sekali lagi sebagai
-- debit tersendiri.
--
-- Yang benar: pendapatan dicatat sebesar harga daftarnya, dan diskon
-- menguranginya.
--
--     kredit  Pendapatan Langganan   230.000
--     debit   Diskon Langganan       115.000
--     ────────────────────────────────────── +
--     bersih                          115.000
--
-- Bukan sekadar supaya angka bersihnya benar. Dengan cara ini, "berapa
-- harga daftar yang kita jual" dan "berapa yang kita berikan sebagai
-- potongan" jadi dua angka yang bisa dibaca terpisah — dan pertanyaan
-- "berapa besar diskon kita tahun ini" punya jawabannya sendiri, bukan
-- angka yang harus dikira-kira dari selisih.

begin;

create or replace function log_billing_journal()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_gl record;
  v_now timestamptz := now();
  v_resto text;
  v_gross bigint;
begin
  if new.status <> 'paid' then
    return new;
  end if;

  if exists (
    select 1 from gl_journal_entries
    where reference_type = 'billing' and reference_id = new.id
  ) then
    return new;
  end if;

  select name into v_resto from restaurants where id = new.resto_id;

  -- Harga daftarnya. Tagihan lama yang terbit sebelum kolom diskon ada
  -- tidak punya gross_amount — untuk mereka, nominalnya sendiri memang
  -- harga penuhnya.
  v_gross := coalesce(new.gross_amount, new.amount);

  select * into v_gl from _gl_account_for('kaatago', 'subscription');
  if v_gl.gl_code is not null and v_gl.gl_code <> '' then
    insert into gl_journal_entries (
      resto_id, entry_date, entry_time, gl_code, gl_name,
      reference_type, reference_id, amount, entry_type, description
    ) values (
      'kaatago',
      (v_now at time zone 'Asia/Jakarta')::date,
      (v_now at time zone 'Asia/Jakarta')::time,
      v_gl.gl_code, v_gl.gl_name,
      'billing', new.id, v_gross, 'credit',
      'Langganan ' || coalesce(v_resto, new.resto_id) || ' — ' || new.id
    );
  end if;

  if coalesce(new.discount_amount, 0) > 0 then
    select * into v_gl from _gl_account_for('kaatago', 'subscription_discount');
    if v_gl.gl_code is not null and v_gl.gl_code <> '' then
      insert into gl_journal_entries (
        resto_id, entry_date, entry_time, gl_code, gl_name,
        reference_type, reference_id, amount, entry_type, description
      ) values (
        'kaatago',
        (v_now at time zone 'Asia/Jakarta')::date,
        (v_now at time zone 'Asia/Jakarta')::time,
        v_gl.gl_code, v_gl.gl_name,
        'billing_discount', new.id, new.discount_amount, 'debit',
        coalesce(nullif(new.discount_name, ''), 'Diskon langganan')
          || ' — ' || coalesce(v_resto, new.resto_id)
      );
    end if;
  end if;

  return new;
end;
$$;

-- ─────────────────────────────────────────────────────────────────────
-- Memperbaiki jurnal yang sudah terlanjur salah
-- ─────────────────────────────────────────────────────────────────────
--
-- Barisnya TIDAK diubah dan TIDAK dihapus. Jurnal hanya bertambah —
-- aturan yang sama dengan pembalikan pengeluaran, dan alasannya sama:
-- pembukuan yang barisnya bisa disunting belakangan tidak bisa dipakai
-- membuktikan apa pun.
--
-- Yang ditambahkan adalah selisihnya, sebagai baris koreksi tersendiri
-- yang menyebut dirinya koreksi. Orang yang membacanya enam bulan lagi
-- akan melihat kesalahannya sekaligus perbaikannya, bukan pembukuan yang
-- terlihat selalu benar.

insert into gl_journal_entries (
  resto_id, entry_date, entry_time, gl_code, gl_name,
  reference_type, reference_id, amount, entry_type, description
)
select
  'kaatago',
  (now() at time zone 'Asia/Jakarta')::date,
  (now() at time zone 'Asia/Jakarta')::time,
  j.gl_code, j.gl_name,
  'billing', i.id,
  i.gross_amount - i.amount, 'credit',
  'Koreksi pencatatan diskon — ' || i.id
    || ' (pendapatan semula dicatat sesudah potongan)'
from billing_invoices i
join gl_journal_entries j
  on j.reference_type = 'billing'
 and j.reference_id = i.id
 and j.entry_type = 'credit'
where i.gross_amount is not null
  and i.gross_amount > i.amount
  and j.amount = i.amount
  and not exists (
    select 1 from gl_journal_entries k
    where k.reference_type = 'billing'
      and k.reference_id = i.id
      and k.description like 'Koreksi pencatatan diskon%'
  );

commit;


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 35 dari 122 — gl_discount_backfill.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo — GL Diskon terisi bawaannya di tiap resto.
--
-- Jalankan SETELAH billing_journal_gross.sql. Aman diulang.
--
-- Akun diskon lahir bersama fitur promo menu, dan disemai untuk seluruh
-- resto yang ada saat itu. Tapi barisnya bisa hilang di tiga jalan:
-- resto yang dibuat sebelum berkas promonya dijalankan, resto yang
-- barisnya terhapus saat merapikan pemetaan, dan resto yang barisnya ada
-- tapi nomornya dikosongkan.
--
-- Ketiganya berakhir sama: pemicu jurnal diam-diam melewatkan diskonnya.
-- Transaksinya tetap terjadi, potongannya tetap diberikan, tapi tidak
-- ada satu baris pun di GL Diskon — dan pertanyaan "berapa yang kita
-- berikan sebagai potongan bulan ini" tidak punya jawaban di mana pun.
--
-- Nomornya tetap bisa diubah Finance lewat Mapping GL Account. Yang
-- dijamin di sini cuma satu: tidak ada resto yang berjalan tanpa akun
-- diskon sama sekali.

begin;

-- Resto biasa: 2200002, sederet dengan akun pengurang pendapatan lain.
insert into gl_accounts (resto_id, payment_method, gl_code, gl_name)
select r.id, 'discount', '2200002', 'GL Diskon Penjualan'
from restaurants r
where r.is_platform = false
on conflict (resto_id, payment_method) do nothing;

-- Baris yang ada tapi nomornya kosong ikut diisi. `on conflict do
-- nothing` di atas tidak menyentuhnya — dan baris kosong persis sama
-- akibatnya dengan baris yang tidak ada.
update gl_accounts
set gl_code = '2200002',
    gl_name = coalesce(nullif(gl_name, ''), 'GL Diskon Penjualan')
where payment_method = 'discount'
  and coalesce(gl_code, '') = ''
  and resto_id in (select id from restaurants where is_platform = false);

-- KaataGo memakai golongan 11xxxxx untuk pembukuannya sendiri.
insert into gl_accounts (resto_id, payment_method, gl_code, gl_name)
values
  ('kaatago', 'discount',              '1100072', 'GL Diskon Lain KaataGo'),
  ('kaatago', 'subscription_discount', '1100002', 'GL Diskon Langganan')
on conflict (resto_id, payment_method) do nothing;

update gl_accounts
set gl_code = '1100002',
    gl_name = coalesce(nullif(gl_name, ''), 'GL Diskon Langganan')
where resto_id = 'kaatago'
  and payment_method = 'subscription_discount'
  and coalesce(gl_code, '') = '';

-- Resto baru sesudah ini sudah terurus oleh seed_gl_accounts_for_new_resto,
-- yang membaca _default_gl_accounts() — dan 'discount' sudah ada di sana.

commit;


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 36 dari 122 — platform_gl_renumber.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo — nomor akun penyewa platform dipindah ke golongan 11xxxxx.
--
-- Jalankan SETELAH gl_discount_backfill.sql. Aman diulang.
--
-- ── Kenapa nomornya tidak sesuai ─────────────────────────────────────
--
-- Baris 'kaatago' dimasukkan ke tabel restaurants, dan pemicu
-- seed_gl_accounts_for_new_resto langsung menyemai bagan akun BAWAAN
-- RESTO untuknya — 195xxxx, 196xxxx, 199xxxx, dan seterusnya. Nomor
-- 11xxxxx yang dimaksudkan untuk platform baru disisipkan sesudah itu,
-- dan `on conflict do nothing` membuatnya tidak melakukan apa-apa.
--
-- Akibatnya bukan sekadar angka yang berbeda dari dokumen. Janjinya
-- adalah satu baris jurnal bisa dikenali pemiliknya hanya dari nomor
-- akunnya — dan dengan KaataGo memakai 199xxxx yang sama dengan resto,
-- janji itu tidak berlaku. Orang yang membaca ekspor gabungan tidak
-- punya cara membedakan mana pendapatan resto dan mana pendapatan kami.
--
-- ── Yang tidak disentuh ──────────────────────────────────────────────
--
-- Hanya nomor yang masih sama persis dengan bawaan resto yang dipindah.
-- Nomor yang sudah disunting sendiri lewat Mapping GL dibiarkan: itu
-- keputusan orang, dan menimpanya berarti mengembalikan pekerjaannya ke
-- bawaan tanpa dia tahu.
--
-- Jurnal yang sudah tercatat ikut dipindahkan nomornya, supaya baris
-- lama dan baru menunjuk akun yang sama. Yang diubah cuma label
-- akunnya; nominal, arah, dan rujukannya tidak disentuh sama sekali.

begin;

-- Pasangan nomor bawaan resto → nomor platform.
--
-- Ditulis sebagai daftar sebaris di dalam tiap pernyataan, bukan tabel
-- sementara. Tabel sementara hanya hidup di satu sesi, dan SQL Editor
-- Supabase bisa menjalankan tiap pernyataan lewat koneksi yang berbeda:
--
--   ERROR: relation "_peta_gl" does not exist
--
-- Galatnya muncul di pernyataan kedua, bukan pada yang membuat tabelnya
-- — jadi yang membacanya menyangka ada yang salah pada UPDATE-nya.

-- Jurnal lebih dulu, selagi nomor lamanya masih bisa dicocokkan.
update gl_journal_entries j
set gl_code = p.ke,
    gl_name = p.nama
from (values
  ('cash',             '1950001', '1100010', 'GL Kas Tunai KaataGo'),
  ('qris',             '1950002', '1100012', 'GL Penerimaan QRIS KaataGo'),
  ('transfer',         '1950003', '1100011', 'GL Rekening KaataGo'),
  ('income_aggregate', '1950010', '1100020', 'GL Pendapatan KaataGo'),
  ('ppn',              '1960001', '1100070', 'GL PPN KaataGo'),
  ('service',          '1960002', '1100071', 'GL Biaya Service KaataGo'),
  ('petty_cash',       '1980001', '1100030', 'GL Petty Cash KaataGo'),
  ('total_balance',    '1990001', '1100040', 'GL Total Saldo KaataGo'),
  ('suspense',         '2100001', '1100050', 'GL Suspense KaataGo'),
  ('suspense_petty',   '2100002', '1100051', 'GL Suspense Petty KaataGo'),
  ('gateway_fee',      '2200001', '1100060', 'GL Biaya Gateway KaataGo'),
  ('discount',         '2200002', '1100072', 'GL Diskon Lain KaataGo')
) as p(payment_method, dari, ke, nama)
where j.resto_id = 'kaatago'
  and j.gl_code = p.dari;

update gl_accounts a
set gl_code = p.ke,
    gl_name = p.nama
from (values
  ('cash',             '1950001', '1100010', 'GL Kas Tunai KaataGo'),
  ('qris',             '1950002', '1100012', 'GL Penerimaan QRIS KaataGo'),
  ('transfer',         '1950003', '1100011', 'GL Rekening KaataGo'),
  ('income_aggregate', '1950010', '1100020', 'GL Pendapatan KaataGo'),
  ('ppn',              '1960001', '1100070', 'GL PPN KaataGo'),
  ('service',          '1960002', '1100071', 'GL Biaya Service KaataGo'),
  ('petty_cash',       '1980001', '1100030', 'GL Petty Cash KaataGo'),
  ('total_balance',    '1990001', '1100040', 'GL Total Saldo KaataGo'),
  ('suspense',         '2100001', '1100050', 'GL Suspense KaataGo'),
  ('suspense_petty',   '2100002', '1100051', 'GL Suspense Petty KaataGo'),
  ('gateway_fee',      '2200001', '1100060', 'GL Biaya Gateway KaataGo'),
  ('discount',         '2200002', '1100072', 'GL Diskon Lain KaataGo')
) as p(payment_method, dari, ke, nama)
where a.resto_id = 'kaatago'
  and a.payment_method = p.payment_method
  and a.gl_code = p.dari;

-- Dua akun yang memang hanya milik platform. Disisipkan kalau pemicunya
-- tidak pernah membuatnya — ia hanya menyemai bawaan resto, dan
-- langganan bukan salah satunya.
insert into gl_accounts (resto_id, payment_method, gl_code, gl_name)
values
  ('kaatago', 'subscription',          '1100001', 'GL Pendapatan Langganan'),
  ('kaatago', 'subscription_discount', '1100002', 'GL Diskon Langganan')
on conflict (resto_id, payment_method) do nothing;

commit;


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 37 dari 122 — product_toppings.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo — topping per menu, berikut harga dan batas pilihnya.
--
-- Jalankan SETELAH platform_gl_renumber.sql. Aman diulang.
--
-- Topping berbeda bentuk dari level/varian, dan itu sebabnya ia tidak
-- menumpang di sana: level dipilih SATU dari beberapa ("Pedas" atau
-- "Tidak Pedas"), topping dipilih BEBERAPA sekaligus ("Keju dan
-- Telur"). Memaksakan keduanya jadi satu bentuk berarti salah satunya
-- harus berpura-pura jadi yang lain, dan yang berpura-pura selalu bocor
-- di tempat yang tidak terduga.
--
-- Bentuknya:
--
--   [{"name": "Keju", "price": 5000}, {"name": "Telur", "price": 3000}]
--
-- Harga disimpan di sini, bukan dikirim bersama pilihan dari HP: harga
-- yang datang dari aplikasi bisa diubah siapa pun yang ingin menambahkan
-- keju seharga nol rupiah.

begin;

alter table products add column if not exists toppings jsonb not null default '[]'::jsonb;

-- Paling banyak berapa yang boleh dipilih sekaligus. Nol berarti tanpa
-- batas — sebanyak yang ditawarkan.
--
-- Batasnya ada bukan cuma soal harga: dapur punya ruang terbatas di atas
-- satu porsi, dan "semua topping sekaligus" adalah pesanan yang tidak
-- bisa dibuat.
alter table products add column if not exists max_toppings smallint not null default 0;

alter table products drop constraint if exists products_max_toppings_check;
alter table products add constraint products_max_toppings_check
  check (max_toppings >= 0);

commit;


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 38 dari 122 — vouchers.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo — voucher untuk pelanggan, dananya benar-benar berpindah.
--
-- Jalankan SETELAH product_toppings.sql. Aman diulang.
--
-- Voucher di sini bukan sekadar aturan potongan seperti diskon resto.
-- Ia dompet: Super Admin mengalokasikan sejumlah uang, uang itu berhenti
-- jadi saldo bebas, dan baru kembali kalau vouchernya hangus. Tiap
-- perpindahannya tercatat.
--
-- ── Empat keadaan uangnya ────────────────────────────────────────────
--
--   1. Diterbitkan   GL Total Saldo  →  GL Voucher
--      Super Admin mengalokasikan Rp 1.000.000 jadi 10 voucher @100.000.
--
--   2. Ditebus       GL Voucher      →  GL Voucher Redeem
--      Pelanggan memasukkan kodenya. Yang ke-11 ditolak: kuotanya habis.
--
--   3. Dipakai       GL Voucher Redeem  →  GL resto
--      Dipakai membayar di resto. Restonya menerima uangnya dari kami,
--      bukan kehilangan pendapatan.
--
--   4. Hangus        GL Voucher / Redeem  →  GL Total Saldo
--      Tidak ditebus sampai kedaluwarsa, atau ditebus tapi tidak dipakai.
--
-- Kenapa serepot ini, dan bukan sekadar mengurangi tagihan: tanpa
-- perpindahan yang tercatat, pertanyaan "berapa uang kami yang sedang
-- menggantung di tangan pelanggan" tidak punya jawaban di mana pun. Itu
-- uang yang sudah dijanjikan keluar tapi belum keluar, dan saldo yang
-- menghitungnya sebagai milik sendiri akan menyesatkan tiap keputusan
-- yang memakainya.

begin;

-- ─────────────────────────────────────────────────────────────────────
-- Bagan akun voucher
-- ─────────────────────────────────────────────────────────────────────
--
-- Sederet dengan GL Diskon Lain (1100072): keduanya sama-sama uang yang
-- diberikan, bukan uang yang dibelanjakan.

insert into gl_accounts (resto_id, payment_method, gl_code, gl_name)
values
  ('kaatago', 'voucher',        '1100073', 'GL Voucher'),
  ('kaatago', 'voucher_redeem', '1100074', 'GL Voucher Redeem')
on conflict (resto_id, payment_method) do nothing;

-- Nomor lama dari rancangan sebelumnya dipindahkan, bukan ditinggalkan
-- jadi akun kembar yang tidak pernah dipakai lagi.
update gl_accounts
set gl_code = '1100073', gl_name = 'GL Voucher'
where resto_id = 'kaatago' and payment_method = 'voucher'
  and gl_code = '1100080';

-- ─────────────────────────────────────────────────────────────────────
-- Batch voucher
-- ─────────────────────────────────────────────────────────────────────

create table if not exists vouchers (
  id text primary key,

  -- Satu kode untuk seluruh batch, dan sengaja begitu: kodenya diumumkan
  -- ke banyak orang sekaligus lewat pengumuman, dan kode yang berbeda per
  -- orang tidak bisa diumumkan.
  code text not null unique,
  name text not null,

  -- Yang dialokasikan, dan dipecah jadi berapa.
  total_amount bigint not null check (total_amount > 0),
  quantity integer not null check (quantity > 0),

  -- Nilai tiap voucher. Disimpan, bukan dihitung ulang tiap dibaca:
  -- total dibagi jumlah bisa menyisakan pecahan, dan pembagian yang
  -- diulang di dua tempat akan membulatkannya berbeda.
  amount bigint not null check (amount > 0),

  expires_on date not null,

  min_purchase bigint not null default 0 check (min_purchase >= 0),

  -- Resto tempat voucher ini bisa dipakai. Kosong berarti semua resto.
  resto_ids jsonb not null default '[]'::jsonb,

  active boolean not null default true,

  -- Sisa yang belum ditebus sudah dikembalikan ke saldo.
  settled_at timestamptz,

  created_by text,
  created_at timestamptz not null default now()
);

create index if not exists idx_vouchers_kadaluarsa
  on vouchers (expires_on) where settled_at is null;

-- ─────────────────────────────────────────────────────────────────────
-- Voucher yang sudah ditebus pelanggan
-- ─────────────────────────────────────────────────────────────────────

create table if not exists voucher_claims (
  id text primary key,
  voucher_id text not null references vouchers (id) on delete cascade,

  -- Email pelanggan. Voucher menempel pada orang, bukan pada perangkat:
  -- yang menebusnya di HP lama harus tetap menemukannya di HP baru.
  customer_label text not null,
  amount bigint not null check (amount > 0),

  -- claimed → ditebus, belum dipakai
  -- used    → sudah dipakai membayar
  -- expired → kedaluwarsa tanpa dipakai, dananya sudah dikembalikan
  status text not null default 'claimed'
    check (status in ('claimed', 'used', 'expired')),

  order_id uuid,
  resto_id uuid references restaurants (id) on delete set null,
  used_at timestamptz,
  expired_at timestamptz,
  created_at timestamptz not null default now(),

  -- Satu orang satu voucher per batch. Tanpa ini, orang pertama yang
  -- membaca pengumumannya bisa menebus kesepuluhnya sekaligus.
  constraint voucher_claims_sekali unique (voucher_id, customer_label)
);

create index if not exists idx_claims_pemilik
  on voucher_claims (customer_label, status);
create index if not exists idx_claims_voucher
  on voucher_claims (voucher_id);

alter table orders add column if not exists voucher_claim_id text;
alter table orders add column if not exists voucher_code text;
alter table orders add column if not exists voucher_amount bigint not null default 0;

-- Kolom dari rancangan sebelumnya, dilepas dari pemakaian tapi tidak
-- dibuang: aplikasi versi lama masih menulisinya, dan kolom yang hilang
-- membuat pesanannya gagal tersimpan sama sekali.
alter table orders add column if not exists voucher_id text;

-- ─────────────────────────────────────────────────────────────────────
-- Alat bantu jurnal
-- ─────────────────────────────────────────────────────────────────────

create or replace function _jurnal_kaatago(
  p_method text,
  p_ref_id text,
  p_amount bigint,
  p_type text,
  p_desc text
)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_gl record;
  v_now timestamptz := now();
begin
  select * into v_gl from _gl_account_for('kaatago', p_method);
  if v_gl.gl_code is null or v_gl.gl_code = '' then
    return;
  end if;
  insert into gl_journal_entries (
    resto_id, entry_date, entry_time, gl_code, gl_name,
    reference_type, reference_id, amount, entry_type, description
  ) values (
    'kaatago',
    (v_now at time zone 'Asia/Jakarta')::date,
    (v_now at time zone 'Asia/Jakarta')::time,
    v_gl.gl_code, v_gl.gl_name,
    'voucher', p_ref_id, p_amount, p_type, p_desc
  );
end;
$$;

alter table gl_journal_entries drop constraint if exists gl_journal_entries_reference_type_check;
alter table gl_journal_entries add constraint gl_journal_entries_reference_type_check
  check (
    reference_type in
    ('order', 'order_discount', 'expense', 'petty_cash', 'cash_deposit',
     'billing', 'billing_discount', 'voucher', 'capital', 'cash_variance',
     'other_income', 'company_deposit', 'opening_balance'));

-- ─────────────────────────────────────────────────────────────────────
-- 1. Menerbitkan batch
-- ─────────────────────────────────────────────────────────────────────

create or replace function generate_voucher_batch(
  p_code text,
  p_name text,
  p_total bigint,
  p_quantity integer,
  p_expires_on date,
  p_min_purchase bigint default 0,
  p_resto_ids jsonb default '[]'::jsonb
)
returns text
language plpgsql
security definer
set search_path = public
as $$
declare
  v_id text;
  v_amount bigint;
  v_code text := upper(trim(p_code));
begin
  if not is_super_admin() then
    raise exception 'Hanya Super Admin yang dapat menerbitkan voucher';
  end if;

  if p_quantity <= 0 or p_total <= 0 then
    raise exception 'Nominal dan jumlah voucher harus lebih dari nol';
  end if;

  v_amount := p_total / p_quantity;
  if v_amount <= 0 then
    raise exception 'Nominal per voucher jadi nol — kurangi jumlahnya';
  end if;

  if p_expires_on <= current_date then
    raise exception 'Tanggal kedaluwarsa minimal besok';
  end if;

  v_id := 'VC-' || upper(substr(md5(v_code || now()::text), 1, 10));

  insert into vouchers (
    id, code, name, total_amount, quantity, amount, expires_on,
    min_purchase, resto_ids, created_by
  ) values (
    v_id, v_code, p_name,
    -- Yang dicatat keluar adalah yang benar-benar bisa ditebus. Sisa
    -- pembagian tidak pernah jadi voucher, jadi mencatatnya sebagai uang
    -- yang keluar berarti saldo berkurang untuk sesuatu yang tidak ada.
    v_amount * p_quantity,
    p_quantity, v_amount, p_expires_on,
    p_min_purchase, coalesce(p_resto_ids, '[]'::jsonb),
    auth.jwt() ->> 'email'
  );

  -- Uang berpindah dari saldo bebas ke kantong voucher.
  perform _jurnal_kaatago('total_balance', v_id, v_amount * p_quantity,
    'debit', 'Terbit voucher ' || v_code || ' — ' || p_quantity || ' × ' || v_amount);
  perform _jurnal_kaatago('voucher', v_id, v_amount * p_quantity,
    'credit', 'Alokasi voucher ' || v_code);

  return v_id;
end;
$$;

-- ─────────────────────────────────────────────────────────────────────
-- 2. Menebus
-- ─────────────────────────────────────────────────────────────────────

create or replace function claim_voucher(p_code text)
returns table (claim_id text, amount bigint, reason text)
language plpgsql
security definer
set search_path = public
as $$
declare
  v vouchers;
  v_email text := auth.jwt() ->> 'email';
  v_terpakai integer;
  v_id text;
begin
  if coalesce(v_email, '') = '' then
    return query select null::text, 0::bigint,
      'Masuk dulu dengan akun supaya vouchernya tersimpan';
    return;
  end if;

  select * into v from vouchers where vouchers.code = upper(trim(p_code));

  if v.id is null then
    return query select null::text, 0::bigint, 'Kode voucher tidak ditemukan';
    return;
  end if;
  if not v.active then
    return query select null::text, 0::bigint, 'Voucher ini sudah ditutup';
    return;
  end if;
  if v.expires_on < current_date then
    return query select null::text, 0::bigint, 'Voucher ini sudah kedaluwarsa';
    return;
  end if;

  if exists (
    select 1 from voucher_claims
    where voucher_id = v.id and customer_label = v_email
  ) then
    return query select null::text, 0::bigint, 'Voucher ini sudah kamu tebus';
    return;
  end if;

  -- Dihitung di dalam transaksi yang sama dengan penyisipannya, dan
  -- baris uniknya jadi penjaga terakhir: dua orang yang menekan tombol
  -- di detik yang sama tidak boleh sama-sama lolos sebagai penebus
  -- terakhir.
  select count(*) into v_terpakai
  from voucher_claims where voucher_id = v.id;

  if v_terpakai >= v.quantity then
    return query select null::text, 0::bigint, 'Voucher ini sudah habis';
    return;
  end if;

  v_id := 'VCL-' || upper(substr(md5(v.id || v_email), 1, 12));

  insert into voucher_claims (id, voucher_id, customer_label, amount)
  values (v_id, v.id, v_email, v.amount);

  perform _jurnal_kaatago('voucher', v_id, v.amount,
    'debit', 'Ditebus ' || v.code || ' — ' || v_email);
  perform _jurnal_kaatago('voucher_redeem', v_id, v.amount,
    'credit', 'Voucher ditebus ' || v.code);

  return query select v_id, v.amount, null::text;
end;
$$;

-- ─────────────────────────────────────────────────────────────────────
-- 3. Dipakai membayar
-- ─────────────────────────────────────────────────────────────────────
--
-- Lewat pemicu pada pesanan, bukan panggilan terpisah: panggilan
-- terpisah bisa gagal atau tidak pernah dikirim, dan yang tertinggal
-- adalah voucher yang memotong tagihan tanpa pernah berpindah akun.

create or replace function log_voucher_use()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_claim voucher_claims;
  v_gl record;
  v_now timestamptz := now();
  v_ref text := upper(substr(new.id::text, 1, 8));
begin
  if new.voucher_claim_id is null or coalesce(new.voucher_amount, 0) <= 0 then
    return new;
  end if;

  select * into v_claim from voucher_claims where id = new.voucher_claim_id;
  if v_claim.id is null or v_claim.status <> 'claimed' then
    return new;
  end if;

  update voucher_claims
  set status = 'used', order_id = new.id, resto_id = new.resto_id,
      used_at = v_now
  where id = v_claim.id;

  -- Uangnya keluar dari kantong voucher yang sudah ditebus.
  perform _jurnal_kaatago('voucher_redeem', v_claim.id, new.voucher_amount,
    'debit', 'Voucher dipakai di pesanan #' || v_ref);

  -- Dan masuk ke resto: bagi mereka ini uang masuk, bukan pendapatan
  -- yang hilang. Restonya tidak menanggung promo yang tidak dia buat.
  select * into v_gl from _gl_account_for(new.resto_id, 'transfer');
  if v_gl.gl_code is not null and v_gl.gl_code <> '' then
    insert into gl_journal_entries (
      resto_id, entry_date, entry_time, gl_code, gl_name,
      reference_type, reference_id, amount, entry_type, description
    ) values (
      new.resto_id,
      (v_now at time zone 'Asia/Jakarta')::date,
      (v_now at time zone 'Asia/Jakarta')::time,
      v_gl.gl_code, v_gl.gl_name,
      'voucher', v_claim.id, new.voucher_amount, 'credit',
      'Voucher KaataGo ' || coalesce(new.voucher_code, '') ||
        ' — pesanan #' || v_ref
    );
  end if;

  return new;
end;
$$;

drop trigger if exists trg_log_voucher_redemption on orders;
drop trigger if exists trg_log_voucher_use on orders;
create trigger trg_log_voucher_use
  after insert on orders
  for each row execute function log_voucher_use();

-- ─────────────────────────────────────────────────────────────────────
-- 4. Hangus — dananya pulang
-- ─────────────────────────────────────────────────────────────────────

create or replace function expire_vouchers()
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
  v_count integer := 0;
  c record;
  v record;
  v_sisa bigint;
begin
  -- Yang sudah ditebus tapi tidak pernah dipakai.
  for c in
    select cl.* from voucher_claims cl
    join vouchers vc on vc.id = cl.voucher_id
    where cl.status = 'claimed' and vc.expires_on < current_date
  loop
    update voucher_claims
    set status = 'expired', expired_at = now()
    where id = c.id;

    perform _jurnal_kaatago('voucher_redeem', c.id, c.amount,
      'debit', 'Voucher hangus tanpa dipakai');
    perform _jurnal_kaatago('total_balance', c.id, c.amount,
      'credit', 'Dana voucher hangus kembali ke saldo');
    v_count := v_count + 1;
  end loop;

  -- Sisa yang tidak pernah ditebus sama sekali. Dihitung sekali per
  -- batch — `settled_at` yang menjaganya, bukan ingatan penjadwal.
  for v in
    select * from vouchers
    where expires_on < current_date and settled_at is null
  loop
    select v.amount * (v.quantity - count(*)) into v_sisa
    from voucher_claims where voucher_id = v.id;

    if v_sisa > 0 then
      perform _jurnal_kaatago('voucher', v.id, v_sisa,
        'debit', 'Sisa voucher ' || v.code || ' tidak ditebus');
      perform _jurnal_kaatago('total_balance', v.id, v_sisa,
        'credit', 'Sisa voucher ' || v.code || ' kembali ke saldo');
    end if;

    update vouchers set settled_at = now() where id = v.id;
    v_count := v_count + 1;
  end loop;

  return v_count;
end;
$$;

select cron.unschedule('expire-vouchers')
where exists (select 1 from cron.job where jobname = 'expire-vouchers');

-- Sekali sehari lewat tengah malam WIB.
select cron.schedule('expire-vouchers', '10 17 * * *',
  $$select expire_vouchers();$$);

-- ─────────────────────────────────────────────────────────────────────
-- RLS
-- ─────────────────────────────────────────────────────────────────────

alter table vouchers enable row level security;
alter table voucher_claims enable row level security;

-- Batch-nya dibaca siapa saja: pelanggan perlu melihat nominal dan masa
-- berlakunya sebelum menebus.
drop policy if exists "vouchers: public read" on vouchers;
create policy "vouchers: public read" on vouchers for select using (true);

drop policy if exists "vouchers: super admin write" on vouchers;
create policy "vouchers: super admin write" on vouchers
  for all using (is_super_admin()) with check (is_super_admin());

-- Penebusan hanya terlihat oleh pemiliknya, Super Admin, dan resto tempat
-- ia dipakai.
drop policy if exists "voucher_claims: read" on voucher_claims;
create policy "voucher_claims: read" on voucher_claims
  for select using (
    customer_label = auth.jwt() ->> 'email'
    or is_super_admin()
    or is_resto_employee(resto_id, array['owner', 'admin', 'finance'])
  );

-- Tidak ada kebijakan tulis untuk siapa pun. Menebus lewat RPC, memakai
-- lewat pemicu — tangan yang bisa menulis langsung ke sini adalah tangan
-- yang bisa membuat voucher dari udara.

commit;


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 39 dari 122 — voucher_payouts.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo — voucher yang dipakai pelanggan dibayarkan sungguhan ke resto.
--
-- Jalankan SETELAH vouchers.sql dan resto_payment_accounts.sql.
-- Aman dijalankan berulang kali.
--
-- Sampai sekarang tahap ketiga voucher hanya berupa jurnal: GL Voucher
-- Redeem didebit, GL Transfer restonya dikredit. Pembukuannya benar,
-- tapi tidak ada satu rupiah pun yang berpindah. Resto menyerahkan
-- makanan seharga seratus ribu, menerima nol dari pelanggan, dan yang
-- didapatnya cuma satu baris di layar.
--
-- Berkas ini yang membuat barisnya diikuti uang.
--
-- ── Kenapa transfer antar-akun, bukan pencairan ke rekening ──────────
--
-- Xendit punya dua cara mengirim uang keluar. Pencairan (disbursement)
-- menembak nomor rekening bank langsung — dan untuk itu kita harus
-- menyimpan nomor rekening tiap resto. Kita sengaja tidak menyimpannya
-- (lihat resto_payment_accounts.sql): data rekening milik orang lain
-- yang kita tampung adalah kerugian yang bukan milik kita tapi kita
-- yang menyebabkannya kalau bocor.
--
-- Transfer antar-akun memindahkan saldo dari akun KaataGo ke sub-akun
-- restonya di dalam xenPlatform. Tujuannya cukup disebut dengan
-- pengenal sub-akun yang memang sudah kita simpan. Dari sana dananya
-- ikut jadwal pencairan resto itu sendiri, ke rekening yang mereka
-- daftarkan sendiri, yang tidak pernah kita lihat.
--
-- ── Kenapa antrean, bukan panggilan langsung dari pemicu ─────────────
--
-- Pemicu berjalan di dalam transaksi yang menyimpan pesanan. Memanggil
-- Xendit dari sana berarti pesanan pelanggan gagal tersimpan setiap
-- kali Xendit lambat atau mati — pelanggan yang sudah antre di kasir
-- menanggung akibat dari gangguan pihak ketiga. Dan kalau panggilannya
-- terlanjur sampai lalu transaksinya dibatalkan, uangnya sudah pindah
-- untuk pesanan yang tidak pernah ada.
--
-- Jadi pemicunya cuma menulis satu baris "harus dibayar". Yang
-- membayarnya berjalan belakangan, boleh gagal, dan boleh diulang.

begin;

create table if not exists voucher_payouts (
  id uuid primary key default gen_random_uuid(),

  -- Satu klaim satu pencairan. Ini batasan basis data, bukan
  -- pemeriksaan di kode: penjadwal yang berjalan dua kali, atau
  -- pemicu yang entah bagaimana menyala dua kali, tidak boleh bisa
  -- membayar voucher yang sama dua kali.
  claim_id text not null unique references voucher_claims (id) on delete cascade,

  resto_id uuid not null references restaurants (id) on delete cascade,
  order_id uuid,
  amount bigint not null check (amount > 0),

  -- pending → sent, atau pending → failed lalu dicoba lagi.
  status text not null default 'pending'
    check (status in ('pending', 'sent', 'failed')),

  -- Yang dikembalikan Xendit, supaya baris ini bisa dicocokkan dengan
  -- mutasi di dashboard mereka tanpa menebak-nebak.
  transfer_id text,

  -- Alasan gagalnya, apa adanya dari penyedia. Disimpan supaya yang
  -- memeriksa besok pagi tidak perlu membuka log fungsi edge.
  last_error text,
  attempts integer not null default 0,

  created_at timestamptz not null default now(),
  sent_at timestamptz
);

create index if not exists voucher_payouts_pending_idx
  on voucher_payouts (created_at) where status <> 'sent';

create index if not exists voucher_payouts_resto_idx
  on voucher_payouts (resto_id, created_at desc);

alter table voucher_payouts enable row level security;

-- Resto boleh melihat yang jadi haknya; Super Admin melihat semuanya.
drop policy if exists "voucher_payouts: read" on voucher_payouts;
create policy "voucher_payouts: read" on voucher_payouts
  for select using (
    is_super_admin() or is_resto_employee(resto_id, array['finance', 'owner', 'admin'])
  );

-- Tidak ada kebijakan tulis untuk siapa pun. Yang menulis ke sini
-- adalah pemicu pemakaian voucher dan fungsi pencairannya, keduanya
-- SECURITY DEFINER. Tangan yang bisa menulis langsung ke tabel ini
-- adalah tangan yang bisa memerintahkan uang sungguhan berpindah.

commit;

-- ─────────────────────────────────────────────────────────────────────
-- Pemicunya sekarang juga mengantre pencairan
-- ─────────────────────────────────────────────────────────────────────

create or replace function log_voucher_use()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_claim voucher_claims;
  v_gl record;
  v_now timestamptz := now();
  v_ref text := upper(substr(new.id::text, 1, 8));
begin
  if new.voucher_claim_id is null or coalesce(new.voucher_amount, 0) <= 0 then
    return new;
  end if;

  select * into v_claim from voucher_claims where id = new.voucher_claim_id;
  if v_claim.id is null or v_claim.status <> 'claimed' then
    return new;
  end if;

  update voucher_claims
  set status = 'used', order_id = new.id, resto_id = new.resto_id,
      used_at = v_now
  where id = v_claim.id;

  -- Uangnya keluar dari kantong voucher yang sudah ditebus.
  perform _jurnal_kaatago('voucher_redeem', v_claim.id, new.voucher_amount,
    'debit', 'Voucher dipakai di pesanan #' || v_ref);

  -- Dan masuk ke resto: bagi mereka ini uang masuk, bukan pendapatan
  -- yang hilang. Restonya tidak menanggung promo yang tidak dia buat.
  select * into v_gl from _gl_account_for(new.resto_id, 'transfer');
  if v_gl.gl_code is not null and v_gl.gl_code <> '' then
    insert into gl_journal_entries (
      resto_id, entry_date, entry_time, gl_code, gl_name,
      reference_type, reference_id, amount, entry_type, description
    ) values (
      new.resto_id,
      (v_now at time zone 'Asia/Jakarta')::date,
      (v_now at time zone 'Asia/Jakarta')::time,
      v_gl.gl_code, v_gl.gl_name,
      'voucher', v_claim.id, new.voucher_amount, 'credit',
      'Voucher KaataGo ' || coalesce(new.voucher_code, '') ||
        ' — pesanan #' || v_ref
    );
  end if;

  -- Uang sungguhannya menyusul. Baris ini yang membuat jurnal di atas
  -- bukan sekadar janji.
  insert into voucher_payouts (claim_id, resto_id, order_id, amount)
  values (v_claim.id, new.resto_id, new.id, new.voucher_amount)
  on conflict (claim_id) do nothing;

  return new;
end;
$$;

-- ─────────────────────────────────────────────────────────────────────
-- Yang dibaca dan ditulis fungsi pencairannya
-- ─────────────────────────────────────────────────────────────────────

-- Antrean yang siap dibayar, lengkap dengan tujuannya.
--
-- Resto yang belum punya sub-akun aktif tidak ikut terangkut: tidak
-- ada tujuan untuk dikirimi, dan mencobanya cuma menaikkan `attempts`
-- sampai barisnya terlihat seperti gangguan Xendit padahal yang kurang
-- ada di sisi kita.
-- Tipe kembaliannya pernah salah menyebut claim_id sebagai uuid.
-- `create or replace` tidak bisa mengubah tipe kembalian, jadi yang
-- lama harus dibuang dulu — di basis data yang belum pernah
-- menjalankannya, baris ini tidak melakukan apa-apa.
drop function if exists voucher_payouts_due(integer);

create or replace function voucher_payouts_due(p_limit integer default 50)
returns table (
  payout_id uuid,
  claim_id text,
  resto_id uuid,
  resto_name text,
  account_id text,
  amount bigint
)
language sql
security definer
set search_path = public
as $$
  select p.id, p.claim_id, p.resto_id, r.name, a.account_id, p.amount
  from voucher_payouts p
  join resto_payment_accounts a
    on a.resto_id = p.resto_id and a.active and a.account_id <> ''
  left join restaurants r on r.id = p.resto_id
  where p.status <> 'sent'
  order by p.created_at
  limit greatest(1, least(coalesce(p_limit, 50), 200));
$$;

revoke all on function voucher_payouts_due(integer) from public, anon, authenticated;

-- Menandai hasilnya. Hanya menambah dan menandai — tidak pernah
-- menghapus barisnya, karena baris pencairan yang hilang adalah uang
-- yang berpindah tanpa jejak.
create or replace function mark_voucher_payout(
  p_payout_id uuid,
  p_ok boolean,
  p_transfer_id text default null,
  p_error text default null
)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  update voucher_payouts
  set status      = case when p_ok then 'sent' else 'failed' end,
      transfer_id = coalesce(p_transfer_id, transfer_id),
      last_error  = case when p_ok then null else p_error end,
      attempts    = attempts + 1,
      sent_at     = case when p_ok then now() else sent_at end
  where id = p_payout_id
    and status <> 'sent';   -- yang sudah terkirim tidak bisa dibatalkan
end;
$$;

revoke all on function mark_voucher_payout(uuid, boolean, text, text) from public, anon, authenticated;

-- ─────────────────────────────────────────────────────────────────────
-- Mengantre yang sudah terlanjur dipakai sebelum berkas ini ada
-- ─────────────────────────────────────────────────────────────────────
--
-- Voucher yang sudah dipakai kemarin tetap utang yang belum dibayar.
-- Tanggal berkas ini dijalankan bukan garis pemisah antara utang dan
-- bukan utang.

insert into voucher_payouts (claim_id, resto_id, order_id, amount)
select c.id, c.resto_id, c.order_id, c.amount
from voucher_claims c
where c.status = 'used' and c.resto_id is not null and c.amount > 0
on conflict (claim_id) do nothing;

-- ─────────────────────────────────────────────────────────────────────
-- Penjadwalnya
-- ─────────────────────────────────────────────────────────────────────
--
-- Antrean yang tidak pernah dijalankan sama saja dengan tidak ada.
-- Tapi alamat fungsi dan kuncinya berbeda antara proyek uji dan
-- produksi, jadi berkas ini tidak menebaknya — selama barisnya belum
-- diisi, penjadwalnya berjalan dan tidak melakukan apa-apa.

create table if not exists voucher_payout_config (
  id integer primary key default 1 check (id = 1),
  function_url text,
  service_key text,
  updated_at timestamptz not null default now()
);

insert into voucher_payout_config (id) values (1) on conflict (id) do nothing;

alter table voucher_payout_config enable row level security;
-- Tidak ada kebijakan apa pun: isinya kunci layanan, dan tidak ada
-- peran di aplikasi yang punya alasan membacanya.

create or replace function run_voucher_payouts()
returns void
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_cfg voucher_payout_config;
begin
  select * into v_cfg from voucher_payout_config where id = 1;
  if v_cfg.function_url is null or v_cfg.service_key is null then
    return;
  end if;

  perform net.http_post(
    url := v_cfg.function_url,
    headers := jsonb_build_object(
      'Content-Type', 'application/json',
      'Authorization', 'Bearer ' || v_cfg.service_key
    ),
    body := jsonb_build_object('limit', 50)
  );
end;
$$;

revoke all on function run_voucher_payouts() from public, anon, authenticated;

-- Tiap 15 menit. Resto tidak perlu menunggu semalam untuk menerima
-- uang yang sudah jadi haknya sejak pesanannya selesai.
select cron.unschedule('settle-voucher-payouts')
where exists (select 1 from cron.job where jobname = 'settle-voucher-payouts');

select cron.schedule('settle-voucher-payouts', '*/15 * * * *',
  $cron$select run_voucher_payouts();$cron$);

-- ─────────────────────────────────────────────────────────────────────
-- Setelah menjalankan ini
-- ─────────────────────────────────────────────────────────────────────
--
-- 1. Deploy fungsinya:
--
--      supabase functions deploy settle-voucher-payouts \
--        --project-ref rqxuwcylaackdoojjycv
--
-- 2. Isi secret pengenal akun KaataGo sendiri di Xendit — transfer
--    butuh tahu dari akun mana uangnya diambil:
--
--      supabase secrets set XENDIT_ACCOUNT_ID=...
--
--    Nomornya ada di Dashboard Xendit → Settings → Developers, atau:
--
--      curl https://api.xendit.co/balance -u 'xnd_...:' -v
--
-- 3. Isi alamat fungsi dan kunci layanan supaya penjadwalnya hidup:
--
--      update voucher_payout_config set
--        function_url = 'https://rqxuwcylaackdoojjycv.supabase.co/functions/v1/settle-voucher-payouts',
--        service_key  = '<service_role key>',
--        updated_at   = now()
--      where id = 1;
--
-- 4. Periksa antreannya kapan saja:
--
--      select p.status, p.attempts, p.amount, r.name, p.last_error
--      from voucher_payouts p left join restaurants r on r.id = p.resto_id
--      order by p.created_at desc;
--
-- Resto yang belum punya sub-akun akan menumpuk sebagai `pending` tanpa
-- pernah dicoba. Itu disengaja — dan cara melihatnya:
--
--   select r.name, count(*), sum(p.amount)
--   from voucher_payouts p
--   left join restaurants r on r.id = p.resto_id
--   left join resto_payment_accounts a on a.resto_id = p.resto_id
--   where p.status <> 'sent' and (a.resto_id is null or not a.active)
--   group by r.name;


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 40 dari 122 — voucher_announcement.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo — voucher yang terbit langsung mengabari pelanggan.
--
-- Jalankan SETELAH vouchers.sql, announcement_audience.sql, dan
-- announcement_categories.sql. Aman dijalankan berulang kali.
--
-- Voucher yang diterbitkan tapi tidak diumumkan adalah uang yang sudah
-- keluar dari saldo KaataGo untuk sesuatu yang tidak ada yang tahu.
-- Kuotanya habis oleh siapa pun yang kebetulan membuka layar Voucher
-- Saya, dan sisanya hangus tanpa pernah dilihat orang.
--
-- Pengumumannya ditulis di sini, di dalam transaksi yang sama dengan
-- penerbitannya. Dua langkah terpisah yang harus diingat berurutan
-- berarti suatu saat yang kedua terlewat.
--
-- Push-nya menyusul sendiri: `trg_queue_push_announcement` sudah
-- menyala pada setiap baris baru di app_announcements, jadi berkas ini
-- tidak perlu tahu apa-apa soal FCM.

begin;

create or replace function generate_voucher_batch(
  p_code text,
  p_name text,
  p_total bigint,
  p_quantity integer,
  p_expires_on date,
  p_min_purchase bigint default 0,
  p_resto_ids jsonb default '[]'::jsonb
)
returns text
language plpgsql
security definer
set search_path = public
as $$
declare
  v_id text;
  v_amount bigint;
  v_code text := upper(trim(p_code));
  v_nilai text;
begin
  if not is_super_admin() then
    raise exception 'Hanya Super Admin yang dapat menerbitkan voucher';
  end if;

  if p_quantity <= 0 or p_total <= 0 then
    raise exception 'Nominal dan jumlah voucher harus lebih dari nol';
  end if;

  v_amount := p_total / p_quantity;
  if v_amount <= 0 then
    raise exception 'Nominal per voucher jadi nol — kurangi jumlahnya';
  end if;

  if p_expires_on <= current_date then
    raise exception 'Tanggal kedaluwarsa minimal besok';
  end if;

  v_id := 'VC-' || upper(substr(md5(v_code || now()::text), 1, 10));

  insert into vouchers (
    id, code, name, total_amount, quantity, amount, expires_on,
    min_purchase, resto_ids, created_by
  ) values (
    v_id, v_code, p_name,
    -- Yang dicatat keluar adalah yang benar-benar bisa ditebus. Sisa
    -- pembagian tidak pernah jadi voucher, jadi mencatatnya sebagai uang
    -- yang keluar berarti saldo berkurang untuk sesuatu yang tidak ada.
    v_amount * p_quantity,
    p_quantity, v_amount, p_expires_on,
    p_min_purchase, coalesce(p_resto_ids, '[]'::jsonb),
    auth.jwt() ->> 'email'
  );

  -- Uang berpindah dari saldo bebas ke kantong voucher.
  perform _jurnal_kaatago('total_balance', v_id, v_amount * p_quantity,
    'debit', 'Terbit voucher ' || v_code || ' — ' || p_quantity || ' × ' || v_amount);
  perform _jurnal_kaatago('voucher', v_id, v_amount * p_quantity,
    'credit', 'Alokasi voucher ' || v_code);

  -- Rp 100.000, bukan 100000. Angka telanjang di notifikasi terbaca
  -- salah sekilas, dan sekilas adalah satu-satunya waktu yang dipunya
  -- notifikasi.
  v_nilai := 'Rp ' || to_char(v_amount, 'FM999G999G999G999');

  -- Kabarnya masuk Kotak Masuk tab Umum, dan pemicu push mengantarnya
  -- ke layar kunci. Kodenya ikut di badan pesan supaya bisa disalin
  -- tanpa membuka aplikasi.
  insert into app_announcements (title, body, category, audience, created_by)
  values (
    'Voucher ' || v_nilai || ' dari KaataGo',
    'Buruan tebus, kuotanya cuma ' || p_quantity || ' dan siapa cepat dia dapat! ' ||
    'Kode voucher: ' || v_code || E'\n\n' ||
    'Tiap voucher bernilai ' || v_nilai ||
    case when p_min_purchase > 0
      then ', minimal belanja Rp ' || to_char(p_min_purchase, 'FM999G999G999G999')
      else '' end ||
    '. Berlaku sampai ' || to_char(p_expires_on, 'DD Mon YYYY') || '. ' ||
    'Tebus di menu Voucher Saya — satu akun cuma bisa sekali, jadi jangan sampai keduluan.',
    'general',
    'customers',
    auth.jwt() ->> 'email'
  );

  return v_id;
end;
$$;

commit;

-- ─────────────────────────────────────────────────────────────────────
-- Memeriksanya
-- ─────────────────────────────────────────────────────────────────────
--
--   select title, category, audience, created_at
--   from app_announcements where audience = 'customers'
--   order by created_at desc limit 5;
--
-- Kalau barisnya ada tapi push-nya tidak sampai, yang bermasalah bukan
-- berkas ini — periksa antrean push-nya:
--
--   select event, created_at, sent_at, error
--   from push_outbox order by created_at desc limit 10;


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 41 dari 122 — voucher_manage.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo — banner voucher, dan menghapus batch yang tidak jadi.
--
-- Jalankan SETELAH voucher_announcement.sql. Aman dijalankan berulang.

begin;

-- Gambar 16:9 sebagai base64, sependekatan dengan banner promo resto
-- dan gambar pengumuman. Menyimpannya di kolom, bukan object storage,
-- membuat satu voucher tetap satu baris — pengumuman yang gambarnya
-- hilang karena berkasnya terhapus terpisah adalah jenis kerusakan yang
-- tidak perlu diciptakan.
alter table vouchers add column if not exists banner_base64 text;

commit;

-- ─────────────────────────────────────────────────────────────────────
-- Terbit — sekarang membawa bannernya ke kotak masuk
-- ─────────────────────────────────────────────────────────────────────

create or replace function generate_voucher_batch(
  p_code text,
  p_name text,
  p_total bigint,
  p_quantity integer,
  p_expires_on date,
  p_min_purchase bigint default 0,
  p_resto_ids jsonb default '[]'::jsonb,
  p_banner text default null
)
returns text
language plpgsql
security definer
set search_path = public
as $$
declare
  v_id text;
  v_amount bigint;
  v_code text := upper(trim(p_code));
  v_nilai text;
begin
  if not is_super_admin() then
    raise exception 'Hanya Super Admin yang dapat menerbitkan voucher';
  end if;

  if p_quantity <= 0 or p_total <= 0 then
    raise exception 'Nominal dan jumlah voucher harus lebih dari nol';
  end if;

  v_amount := p_total / p_quantity;
  if v_amount <= 0 then
    raise exception 'Nominal per voucher jadi nol — kurangi jumlahnya';
  end if;

  if p_expires_on <= current_date then
    raise exception 'Tanggal kedaluwarsa minimal besok';
  end if;

  v_id := 'VC-' || upper(substr(md5(v_code || now()::text), 1, 10));

  insert into vouchers (
    id, code, name, total_amount, quantity, amount, expires_on,
    min_purchase, resto_ids, banner_base64, created_by
  ) values (
    v_id, v_code, p_name,
    -- Yang dicatat keluar adalah yang benar-benar bisa ditebus. Sisa
    -- pembagian tidak pernah jadi voucher, jadi mencatatnya sebagai uang
    -- yang keluar berarti saldo berkurang untuk sesuatu yang tidak ada.
    v_amount * p_quantity,
    p_quantity, v_amount, p_expires_on,
    p_min_purchase, coalesce(p_resto_ids, '[]'::jsonb),
    nullif(p_banner, ''),
    auth.jwt() ->> 'email'
  );

  perform _jurnal_kaatago('total_balance', v_id, v_amount * p_quantity,
    'debit', 'Terbit voucher ' || v_code || ' — ' || p_quantity || ' × ' || v_amount);
  perform _jurnal_kaatago('voucher', v_id, v_amount * p_quantity,
    'credit', 'Alokasi voucher ' || v_code);

  v_nilai := 'Rp ' || to_char(v_amount, 'FM999G999G999G999');

  insert into app_announcements (
    title, body, category, audience, image_base64, created_by
  ) values (
    'Voucher ' || v_nilai || ' dari KaataGo',
    'Buruan tebus, kuotanya cuma ' || p_quantity || ' dan siapa cepat dia dapat! ' ||
    'Kode voucher: ' || v_code || E'\n\n' ||
    'Tiap voucher bernilai ' || v_nilai ||
    case when p_min_purchase > 0
      then ', minimal belanja Rp ' || to_char(p_min_purchase, 'FM999G999G999G999')
      else '' end ||
    '. Berlaku sampai ' || to_char(p_expires_on, 'DD Mon YYYY') || '. ' ||
    'Tebus di menu Voucher Saya — satu akun cuma bisa sekali, jadi jangan sampai keduluan.',
    'general',
    'customers',
    nullif(p_banner, ''),
    auth.jwt() ->> 'email'
  );

  return v_id;
end;
$$;

-- ─────────────────────────────────────────────────────────────────────
-- Menghapus batch yang tidak jadi
-- ─────────────────────────────────────────────────────────────────────
--
-- Dua syarat, dan keduanya soal uang.
--
-- Harus ditutup dulu. Batch yang masih berjalan sedang diumumkan ke
-- orang banyak; menghapusnya berarti kode yang sudah tersebar tiba-tiba
-- tidak ada, dan yang menemukannya adalah pelanggan yang mengetik kode
-- dari notifikasi lalu diberi tahu kodenya tidak ditemukan.
--
-- Harus belum ada yang menebus. Klaim adalah uang yang sudah menggantung
-- di tangan orang; barisnya juga yang dirujuk jurnal penebusan dan
-- antrean pencairan. Menghapus batch-nya membuat catatan itu kehilangan
-- namanya, dan yang tersisa adalah angka di buku besar tanpa keterangan
-- dari mana asalnya.
--
-- Dananya dikembalikan lebih dulu, bukan lenyap bersama barisnya. Batch
-- yang dihapus tanpa mengembalikan alokasinya adalah saldo KaataGo yang
-- berkurang selamanya untuk voucher yang tidak pernah ada.

create or replace function delete_voucher_batch(p_id text)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v vouchers;
  v_klaim integer;
begin
  if not is_super_admin() then
    raise exception 'Hanya Super Admin yang dapat menghapus voucher';
  end if;

  select * into v from vouchers where id = p_id;
  if v.id is null then
    raise exception 'Voucher tidak ditemukan';
  end if;

  if v.active then
    raise exception 'Tutup dulu vouchernya sebelum dihapus';
  end if;

  select count(*) into v_klaim from voucher_claims where voucher_id = v.id;
  if v_klaim > 0 then
    raise exception 'Sudah ada % pelanggan yang menebus — batch ini tidak bisa dihapus', v_klaim;
  end if;

  -- Alokasinya pulang ke saldo bebas, kecuali sudah pernah pulang lewat
  -- penjadwal kedaluwarsa.
  if v.settled_at is null then
    perform _jurnal_kaatago('voucher', v.id, v.total_amount,
      'debit', 'Batal voucher ' || v.code);
    perform _jurnal_kaatago('total_balance', v.id, v.total_amount,
      'credit', 'Dana voucher ' || v.code || ' kembali — batch dihapus');
  end if;

  -- Pengumumannya ikut dicabut. Kabar yang menyuruh menebus kode yang
  -- sudah tidak ada adalah kabar yang lebih buruk daripada tidak ada
  -- kabar sama sekali.
  delete from app_announcements
  where audience = 'customers'
    and category = 'general'
    and body like '%Kode voucher: ' || v.code || '%';

  delete from vouchers where id = v.id;
end;
$$;

revoke all on function delete_voucher_batch(text) from public, anon;

-- ─────────────────────────────────────────────────────────────────────
-- Memeriksanya
-- ─────────────────────────────────────────────────────────────────────
--
--   select code, active, settled_at,
--          (select count(*) from voucher_claims c where c.voucher_id = v.id) as penebus
--   from vouchers v order by created_at desc;


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 42 dari 122 — market_report.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo — laporan pasar untuk Super Admin.
--
-- Jalankan kapan saja setelah schema.sql. Aman diulang.
--
-- Empat pertanyaan yang selama ini hanya bisa dijawab dengan membuka
-- satu per satu resto: siapa pelanggan yang paling sering memakai
-- KaataGo, siapa yang mendaftar lalu tidak pernah memesan, resto mana
-- yang paling menghasilkan, dan resto mana yang belum menghasilkan
-- sama sekali.
--
-- ── Kenapa dihitung di server ────────────────────────────────────────
--
-- Menghitungnya di aplikasi berarti mengunduh seluruh pesanan seluruh
-- resto ke sebuah HP. Batas 1.000 baris PostgREST akan memotongnya
-- diam-diam, dan yang muncul di layar adalah peringkat yang salah tanpa
-- satu pun tanda bahwa ada yang hilang.
--
-- ── Apa yang dihitung sebagai transaksi ──────────────────────────────
--
-- Hanya pesanan yang benar-benar dibayar. Pesanan yang batal atau
-- kedaluwarsa pernah ada di layar kasir, tapi tidak pernah jadi uang —
-- memasukkannya membuat resto yang banyak pesanan batal terlihat lebih
-- besar daripada resto yang benar-benar berjualan.
--
-- Resto platform (KaataGo sendiri) dan resto yang sudah dihapus tidak
-- ikut: keduanya bukan pasar.

-- Layar ini menampilkan lima teratas, tapi fungsinya menerima batas
-- sendiri — angka yang dipatok di dalam fungsi memaksa penulisan ulang
-- di server hanya untuk mengubah tampilan.
create or replace function report_top_customers(p_limit integer default 5)
returns table (
  customer_label text,
  customer_name text,
  orders_count bigint,
  total_amount bigint
)
language sql
security definer
set search_path = public
as $$
  select o.customer_label,
         coalesce(c.name, o.customer_label),
         count(*),
         coalesce(sum(o.total), 0)::bigint
  from orders o
  join restaurants r on r.id = o.resto_id
  left join customers c on c.email = o.customer_label
  where is_super_admin()
    and o.payment_status = 'paid'
    and coalesce(r.is_platform, false) = false
    and coalesce(r.is_deleted, false) = false
    -- Hanya akun terdaftar. Pesanan kasir memakai nama tamu yang
    -- diketik di tempat, dan dua tamu bernama "Budi" di dua resto
    -- berbeda bukan satu orang — memeringkatnya sebagai satu orang
    -- adalah angka yang salah, bukan angka yang kasar.
    and exists (select 1 from customers c2 where c2.email = o.customer_label)
  group by o.customer_label, c.name
  order by coalesce(sum(o.total), 0) desc, count(*) desc
  limit greatest(1, least(coalesce(p_limit, 5), 100));
$$;

-- Pelanggan yang mendaftar tapi belum pernah memesan.
--
-- Ini yang paling berguna dari keempatnya: orang yang sudah memasang
-- aplikasinya dan berhenti di situ. Mereka sudah melewati bagian
-- tersulit dan cuma belum punya alasan untuk kembali.
create or replace function report_idle_customers(p_limit integer default 100)
returns table (
  email text,
  customer_name text,
  phone text
)
language sql
security definer
set search_path = public
as $$
  select c.email, c.name, c.phone
  from customers c
  where is_super_admin()
    and not exists (
      select 1 from orders o
      where o.customer_label = c.email and o.payment_status = 'paid'
    )
  order by c.name
  limit greatest(1, least(coalesce(p_limit, 100), 500));
$$;

create or replace function report_top_restos(p_limit integer default 5)
returns table (
  resto_id uuid,
  resto_name text,
  orders_count bigint,
  total_amount bigint
)
language sql
security definer
set search_path = public
as $$
  select r.id, r.name, count(o.id),
         coalesce(sum(o.total), 0)::bigint
  from restaurants r
  join orders o on o.resto_id = r.id and o.payment_status = 'paid'
  where is_super_admin()
    and coalesce(r.is_platform, false) = false
    and coalesce(r.is_deleted, false) = false
  group by r.id, r.name
  order by coalesce(sum(o.total), 0) desc
  limit greatest(1, least(coalesce(p_limit, 5), 100));
$$;

-- Resto yang belum menghasilkan sama sekali.
--
-- Dipakai LEFT JOIN, bukan NOT IN: resto yang seluruh pesanannya batal
-- punya baris di orders tapi nol rupiah, dan itu justru yang paling
-- perlu ditengok — mereka mencoba memakainya dan gagal menyelesaikan.
create or replace function report_idle_restos(p_limit integer default 200)
returns table (
  resto_id uuid,
  resto_name text,
  orders_count bigint
)
language sql
security definer
set search_path = public
as $$
  select r.id, r.name,
         count(o.id) filter (where o.id is not null)
  from restaurants r
  left join orders o on o.resto_id = r.id and o.payment_status = 'paid'
  where is_super_admin()
    and coalesce(r.is_platform, false) = false
    and coalesce(r.is_deleted, false) = false
  group by r.id, r.name
  having coalesce(sum(o.total), 0) = 0
  order by r.name
  limit greatest(1, least(coalesce(p_limit, 200), 500));
$$;

revoke all on function report_top_customers(integer) from public, anon;
revoke all on function report_idle_customers(integer) from public, anon;
revoke all on function report_top_restos(integer) from public, anon;
revoke all on function report_idle_restos(integer) from public, anon;

-- ─────────────────────────────────────────────────────────────────────
-- Catatan
-- ─────────────────────────────────────────────────────────────────────
--
-- Keempatnya SECURITY DEFINER, jadi `is_super_admin()` di klausa WHERE
-- bukan hiasan — tanpa itu fungsinya membocorkan seluruh pasar KaataGo
-- ke siapa pun yang bisa memanggil RPC. Ditulis sebagai syarat WHERE,
-- bukan RAISE, supaya yang bukan Super Admin menerima daftar kosong
-- alih-alih pesan yang mengonfirmasi bahwa datanya ada.


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 43 dari 122 — billing_due_day.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo — tanggal tagih 29, 30, 31, dan jatuh tempo berikutnya.
--
-- Jalankan SETELAH billing.sql. Aman dijalankan berulang kali.
--
-- Sampai sekarang `billing_day` dibatasi 1–28. Batas itu memang
-- menghindari pertanyaan "tanggal 31 di bulan Februari itu kapan",
-- tapi menghindarinya dengan cara melarang resto memilih tanggal
-- tagihnya sendiri — dan resto yang siklus kasnya jatuh di akhir bulan
-- terpaksa menagih di tanggal yang bukan tanggalnya.
--
-- Sekarang pertanyaannya dijawab, bukan dilarang: tanggal yang melebihi
-- umur bulannya jatuh di hari terakhir bulan itu. Tanggal 31 jadi 30 di
-- April, 28 di Februari biasa, dan 29 di Februari kabisat — bulannya
-- yang dilihat, bukan angka yang dipatok.

begin;

alter table resto_billing drop constraint if exists resto_billing_billing_day_check;
alter table resto_billing add constraint resto_billing_billing_day_check
  check (billing_day between 1 and 31);

commit;

-- ─────────────────────────────────────────────────────────────────────
-- Jatuh tempo, dengan tanggal yang menyesuaikan umur bulannya
-- ─────────────────────────────────────────────────────────────────────

-- Tanggal tagih di dalam sebuah bulan.
--
-- Dipotong ke hari terakhir kalau bulannya lebih pendek. Perhitungannya
-- dari awal bulan + 1 bulan − 1 hari, bukan daftar panjang hari per
-- bulan: tabel semacam itu benar sampai seseorang lupa tahun kabisat.
create or replace function _billing_day_in_month(p_day smallint, p_month date)
returns date
language sql
immutable
as $$
  select make_date(
    extract(year from p_month)::int,
    extract(month from p_month)::int,
    least(
      greatest(coalesce(p_day, 1), 1),
      extract(day from (date_trunc('month', p_month)
                        + interval '1 month - 1 day'))::int
    )
  );
$$;

-- Jatuh tempo berikutnya bagi sebuah tanggal.
--
-- Kalau tanggal tagihnya belum lewat bulan ini, ya bulan ini. Kalau
-- sudah lewat, bulan depan — dan tanggalnya dihitung ulang di bulan
-- depan itu, bukan digeser sekian hari. 31 Januari yang digeser satu
-- bulan bukan 28 Februari di semua penanggalan.
create or replace function _billing_due_on(p_day smallint, p_from date)
returns date
language sql
immutable
as $$
  select case
    when p_from <= _billing_day_in_month(p_day, p_from)
      then _billing_day_in_month(p_day, p_from)
    else _billing_day_in_month(
           p_day, (date_trunc('month', p_from) + interval '1 month')::date)
  end;
$$;

-- ─────────────────────────────────────────────────────────────────────
-- Kapan tagihan berikutnya
-- ─────────────────────────────────────────────────────────────────────
--
-- Ditambahkan sebagai kolom baru, bukan dihitung di aplikasi. Aturan
-- pemotongan tanggal di atas ada di satu tempat; menyalinnya ke Dart
-- berarti dua perhitungan yang suatu saat berpisah, dan yang terlihat
-- adalah layar yang menjanjikan tanggal berbeda dari yang benar-benar
-- ditagih.

drop function if exists resto_billing_state(text);

create or replace function resto_billing_state(p_resto_id uuid)
returns table (
  locked boolean,
  due_date date,
  days_left integer,
  amount bigint,
  invoice_id text,
  invoice_status text,
  monthly_price bigint,
  billing_day smallint,
  active boolean,
  next_due_date date
)
language sql
security definer
set search_path = public
stable
as $$
  with setelan as (
    select * from resto_billing where resto_id = p_resto_id
  ),
  tertunggak as (
    select i.* from billing_invoices i
    where i.resto_id = p_resto_id
      and i.status in ('unpaid', 'review')
    order by i.due_date
    limit 1
  )
  select
    coalesce(
      s.active
      and s.monthly_price > 0
      and t.id is not null
      and t.status = 'unpaid'
      and current_date > t.due_date + s.grace_days,
      false
    ),
    t.due_date,
    (t.due_date - current_date)::integer,
    t.amount,
    t.id,
    t.status,
    coalesce(s.monthly_price, 0),
    coalesce(s.billing_day, 1::smallint),
    coalesce(s.active, false),
    -- Yang masih menunggak: tagihan berikutnya adalah sebulan sesudah
    -- yang belum dibayar itu. Menyebut tanggal yang lebih jauh sementara
    -- ada yang belum lunas membuat resto mengira dia punya waktu sampai
    -- tanggal itu.
    case
      when not coalesce(s.active, false) or coalesce(s.monthly_price, 0) = 0
        then null
      when t.id is not null
        then _billing_day_in_month(
               s.billing_day,
               (date_trunc('month', t.due_date) + interval '1 month')::date)
      else _billing_due_on(s.billing_day, current_date + 1)
    end
  from setelan s
  left join tertunggak t on true;
$$;

-- ─────────────────────────────────────────────────────────────────────
-- Memeriksanya
-- ─────────────────────────────────────────────────────────────────────
--
--   select _billing_due_on(31::smallint, date '2026-01-31');  -- 2026-01-31
--   select _billing_due_on(31::smallint, date '2026-02-01');  -- 2026-02-28
--   select _billing_due_on(31::smallint, date '2028-02-01');  -- 2028-02-29
--   select _billing_due_on(31::smallint, date '2026-04-01');  -- 2026-04-30
--   select _billing_due_on(18::smallint, date '2026-08-19');  -- 2026-09-18


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 44 dari 122 — balance_topup.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo — setoran modal ke saldo utama.
--
-- Jalankan SETELAH vouchers.sql dan platform_finance.sql. Aman diulang.
--
-- Ada satu jenis uang masuk yang selama ini tidak punya tempat: modal.
-- Investor menyetor ke KaataGo, atau pemilik resto menaruh uang awal
-- supaya kasnya tidak minus di hari pertama. Keduanya uang sungguhan
-- yang benar-benar masuk, tapi bukan penjualan dan bukan langganan —
-- jadi tidak ada pemicu yang menjurnalnya, dan saldonya berbunyi nol
-- padahal uangnya ada.
--
-- Mencatatnya sebagai "penghasilan" akan lebih buruk daripada tidak
-- mencatatnya: laporan penjualan jadi memuat uang yang tidak pernah
-- dijual, dan resto yang menyetor modal besar akan terlihat seperti
-- resto yang laris.

begin;

-- Akunnya sendiri, terpisah dari pendapatan.
alter table gl_accounts drop constraint if exists gl_accounts_payment_method_check;
alter table gl_accounts add constraint gl_accounts_payment_method_check
  check (
    payment_method in
    ('cash', 'qris', 'qris_static', 'transfer', 'petty_cash',
     'income_aggregate', 'total_balance',
     'ppn', 'service', 'app_fee', 'suspense', 'suspense_petty', 'gateway_fee', 'discount',
     'subscription', 'subscription_discount', 'voucher', 'voucher_redeem',
     'capital', 'cash_variance', 'other_income',
     'cash_pickup', 'company_cash', 'company_bank', 'opening_balance'));

-- Untuk KaataGo — sederet dengan akun platform lainnya.
insert into gl_accounts (resto_id, payment_method, gl_code, gl_name)
values ('kaatago', 'capital', '1100003', 'GL Setoran Modal')
on conflict (resto_id, payment_method) do nothing;

-- Untuk tiap resto.
insert into gl_accounts (resto_id, payment_method, gl_code, gl_name)
select r.id, 'capital', '1940001', 'GL Setoran Modal'
from restaurants r
where coalesce(r.is_platform, false) = false
on conflict (resto_id, payment_method) do nothing;

-- Jenis rujukan barunya. Daftarnya ditulis utuh, bukan ditambahi:
-- berkas lama yang dijalankan belakangan akan menyempitkannya lagi, dan
-- baris yang sudah memakai nilai baru jadi melanggar.
alter table gl_journal_entries drop constraint if exists gl_journal_entries_reference_type_check;
alter table gl_journal_entries add constraint gl_journal_entries_reference_type_check
  check (
    reference_type in
    ('order', 'order_discount', 'expense', 'petty_cash', 'cash_deposit',
     'billing', 'billing_discount', 'voucher', 'capital', 'cash_variance',
     'other_income', 'company_deposit', 'opening_balance'));

create table if not exists balance_topups (
  id uuid primary key default gen_random_uuid(),
  resto_id uuid not null references restaurants (id) on delete cascade,
  amount bigint not null check (amount > 0),

  -- Dari siapa, dan keterangannya. Setoran modal tanpa nama penyetor
  -- adalah uang yang tidak bisa dipertanggungjawabkan ke siapa pun.
  source text not null,
  note text,

  -- Bukti transfer, base64. Boleh kosong untuk setoran tunai langsung.
  proof_base64 text,

  created_by text,
  created_at timestamptz not null default now()
);

create index if not exists balance_topups_resto_idx
  on balance_topups (resto_id, created_at desc);

alter table balance_topups enable row level security;

drop policy if exists "balance_topups: read" on balance_topups;
create policy "balance_topups: read" on balance_topups
  for select using (
    is_super_admin()
    or is_resto_employee(resto_id, array['owner', 'finance', 'admin', 'kasir'])
  );

-- Mencatatnya hanya Owner, Finance, dan Super Admin.
--
-- Kasir boleh melihat — angkanya memengaruhi saldo yang dia
-- pertanggungjawabkan — tapi tidak boleh menambah. Baris yang menaikkan
-- saldo tanpa uang sungguhan adalah cara paling rapi menutupi selisih
-- laci.
drop policy if exists "balance_topups: write" on balance_topups;
create policy "balance_topups: write" on balance_topups
  for insert with check (
    is_super_admin() or is_resto_employee(resto_id, array['owner', 'finance'])
  );

-- Tidak ada kebijakan ubah maupun hapus. Setoran yang salah diperbaiki
-- dengan setoran koreksi, bukan dengan menghapus jejaknya — jurnalnya
-- hanya pernah ditambah, tidak pernah disunting.

commit;

-- ─────────────────────────────────────────────────────────────────────
-- Jurnalnya
-- ─────────────────────────────────────────────────────────────────────
--
-- Satu baris: kredit GL Setoran Modal. Kredit berarti uang masuk, dan
-- akunnya sendiri yang membedakannya dari pendapatan penjualan.
--
-- Bukan dua baris. Sempat ditulis sebagai kredit GL Total Saldo
-- berpasangan debit GL Setoran Modal — dan pasangan yang saling
-- menghapus itu membuat setoran modal tidak menaikkan saldo sama
-- sekali, karena saldo dihitung dari selisih seluruh kredit dan debit.
--
-- Polanya mengikuti pendapatan langganan, yang juga satu baris kredit
-- ke akunnya sendiri. Yang berpasangan hanyalah perpindahan antar
-- kantong — dan setoran modal bukan perpindahan: uangnya datang dari
-- luar.

create or replace function log_balance_topup()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_modal record;
  v_now timestamptz := now();
begin
  select * into v_modal from _gl_account_for(new.resto_id, 'capital');
  if v_modal.gl_code is null or v_modal.gl_code = '' then
    return new;
  end if;

  insert into gl_journal_entries (
    resto_id, entry_date, entry_time, gl_code, gl_name,
    reference_type, reference_id, amount, entry_type, description
  ) values (
    new.resto_id,
    (v_now at time zone 'Asia/Jakarta')::date,
    (v_now at time zone 'Asia/Jakarta')::time,
    v_modal.gl_code, v_modal.gl_name,
    'capital', new.id::text, new.amount, 'credit',
    'Setoran modal dari ' || new.source
  );

  return new;
end;
$$;

drop trigger if exists trg_log_balance_topup on balance_topups;
create trigger trg_log_balance_topup
  after insert on balance_topups
  for each row execute function log_balance_topup();

-- ─────────────────────────────────────────────────────────────────────
-- Memeriksanya
-- ─────────────────────────────────────────────────────────────────────
--
--   select t.created_at, r.name, t.amount, t.source
--   from balance_topups t left join restaurants r on r.id = t.resto_id
--   order by t.created_at desc;
--
--   select gl_code, gl_name, entry_type, amount, description
--   from gl_journal_entries where reference_type = 'capital'
--   order by created_at desc limit 10;


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 45 dari 122 — voucher_new_customer.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo — voucher khusus pengguna baru.
--
-- Jalankan SETELAH voucher_manage.sql. Aman dijalankan berulang kali.
--
-- Voucher promosi paling mahal adalah yang ditebus orang yang memang
-- sudah pasti memesan. Batasan ini membuat anggarannya jatuh ke orang
-- yang belum pernah mencoba sama sekali.

begin;

alter table vouchers
  add column if not exists new_customers_only boolean not null default false;

commit;

-- ─────────────────────────────────────────────────────────────────────
-- Siapa yang terhitung "pengguna baru"
-- ─────────────────────────────────────────────────────────────────────
--
-- Yang belum pernah punya pesanan **terbayar** di resto mana pun.
--
-- Pesanan batal tidak dihitung: orang yang memesan lalu membatalkannya
-- belum pernah benar-benar memakai KaataGo, dan menutup pintu untuknya
-- justru menutup pintu bagi orang yang paling ingin dibujuk kembali.
--
-- Batasnya seluruh KaataGo, bukan per resto. Voucher ini promo KaataGo,
-- dan orang yang sudah rutin memesan di resto sebelah bukan pengguna
-- baru hanya karena belum pernah masuk resto ini.
create or replace function _pelanggan_baru(p_email text)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select not exists (
    select 1 from orders
    where customer_label = p_email
      and payment_status = 'paid'
  );
$$;

-- ─────────────────────────────────────────────────────────────────────
-- Penebusan memeriksanya
-- ─────────────────────────────────────────────────────────────────────

create or replace function claim_voucher(p_code text)
returns table (claim_id text, amount bigint, reason text)
language plpgsql
security definer
set search_path = public
as $$
declare
  v vouchers;
  v_email text := auth.jwt() ->> 'email';
  v_terpakai integer;
  v_id text;
begin
  if coalesce(v_email, '') = '' then
    return query select null::text, 0::bigint,
      'Masuk dulu dengan akun supaya vouchernya tersimpan';
    return;
  end if;

  select * into v from vouchers where vouchers.code = upper(trim(p_code));

  if v.id is null then
    return query select null::text, 0::bigint, 'Kode voucher tidak ditemukan';
    return;
  end if;
  if not v.active then
    return query select null::text, 0::bigint, 'Voucher ini sudah ditutup';
    return;
  end if;
  if v.expires_on < current_date then
    return query select null::text, 0::bigint, 'Voucher ini sudah kedaluwarsa';
    return;
  end if;

  if exists (
    select 1 from voucher_claims
    where voucher_id = v.id and customer_label = v_email
  ) then
    return query select null::text, 0::bigint, 'Voucher ini sudah kamu tebus';
    return;
  end if;

  -- Diperiksa sebelum kuota. Orang yang tidak berhak menebusnya sama
  -- sekali tidak boleh menghabiskan jatah orang yang berhak — dan
  -- alasan penolakannya harus yang sebenarnya, bukan "sudah habis".
  if v.new_customers_only and not _pelanggan_baru(v_email) then
    return query select null::text, 0::bigint,
      'Voucher ini hanya untuk pengguna baru KaataGo';
    return;
  end if;

  -- Dihitung di dalam transaksi yang sama dengan penyisipannya, dan
  -- baris uniknya jadi penjaga terakhir: dua orang yang menekan tombol
  -- di detik yang sama tidak boleh sama-sama lolos sebagai penebus
  -- terakhir.
  select count(*) into v_terpakai
  from voucher_claims where voucher_id = v.id;

  if v_terpakai >= v.quantity then
    return query select null::text, 0::bigint, 'Voucher ini sudah habis';
    return;
  end if;

  v_id := 'VCL-' || upper(substr(md5(v.id || v_email), 1, 12));

  insert into voucher_claims (id, voucher_id, customer_label, amount)
  values (v_id, v.id, v_email, v.amount);

  perform _jurnal_kaatago('voucher', v_id, v.amount,
    'debit', 'Ditebus ' || v.code || ' — ' || v_email);
  perform _jurnal_kaatago('voucher_redeem', v_id, v.amount,
    'credit', 'Voucher ditebus ' || v.code);

  return query select v_id, v.amount, null::text;
end;
$$;

-- ─────────────────────────────────────────────────────────────────────
-- Menerbitkannya
-- ─────────────────────────────────────────────────────────────────────

create or replace function generate_voucher_batch(
  p_code text,
  p_name text,
  p_total bigint,
  p_quantity integer,
  p_expires_on date,
  p_min_purchase bigint default 0,
  p_resto_ids jsonb default '[]'::jsonb,
  p_banner text default null,
  p_new_customers_only boolean default false
)
returns text
language plpgsql
security definer
set search_path = public
as $$
declare
  v_id text;
  v_amount bigint;
  v_code text := upper(trim(p_code));
  v_nilai text;
  v_syarat text;
begin
  if not is_super_admin() then
    raise exception 'Hanya Super Admin yang dapat menerbitkan voucher';
  end if;

  if p_quantity <= 0 or p_total <= 0 then
    raise exception 'Nominal dan jumlah voucher harus lebih dari nol';
  end if;

  v_amount := p_total / p_quantity;
  if v_amount <= 0 then
    raise exception 'Nominal per voucher jadi nol — kurangi jumlahnya';
  end if;

  if p_expires_on <= current_date then
    raise exception 'Tanggal kedaluwarsa minimal besok';
  end if;

  v_id := 'VC-' || upper(substr(md5(v_code || now()::text), 1, 10));

  insert into vouchers (
    id, code, name, total_amount, quantity, amount, expires_on,
    min_purchase, resto_ids, banner_base64, new_customers_only, created_by
  ) values (
    v_id, v_code, p_name,
    -- Yang dicatat keluar adalah yang benar-benar bisa ditebus. Sisa
    -- pembagian tidak pernah jadi voucher, jadi mencatatnya sebagai uang
    -- yang keluar berarti saldo berkurang untuk sesuatu yang tidak ada.
    v_amount * p_quantity,
    p_quantity, v_amount, p_expires_on,
    p_min_purchase, coalesce(p_resto_ids, '[]'::jsonb),
    nullif(p_banner, ''), coalesce(p_new_customers_only, false),
    auth.jwt() ->> 'email'
  );

  perform _jurnal_kaatago('total_balance', v_id, v_amount * p_quantity,
    'debit', 'Terbit voucher ' || v_code || ' — ' || p_quantity || ' × ' || v_amount);
  perform _jurnal_kaatago('voucher', v_id, v_amount * p_quantity,
    'credit', 'Alokasi voucher ' || v_code);

  v_nilai := 'Rp ' || to_char(v_amount, 'FM999G999G999G999');

  -- Syaratnya disebutkan di pengumumannya, bukan disimpan sampai orang
  -- menekan Tebus. Ditolak sesudah bersemangat lebih menjengkelkan
  -- daripada tahu sejak awal bahwa ini bukan untuk dirinya.
  v_syarat := case
    when coalesce(p_new_customers_only, false)
      then ' Khusus pengguna baru yang belum pernah memesan lewat KaataGo.'
    else '' end;

  insert into app_announcements (
    title, body, category, audience, image_base64, created_by
  ) values (
    'Voucher ' || v_nilai || ' dari KaataGo',
    'Buruan tebus, kuotanya cuma ' || p_quantity || ' dan siapa cepat dia dapat! ' ||
    'Kode voucher: ' || v_code || E'\n\n' ||
    'Tiap voucher bernilai ' || v_nilai ||
    case when p_min_purchase > 0
      then ', minimal belanja Rp ' || to_char(p_min_purchase, 'FM999G999G999G999')
      else '' end ||
    '. Berlaku sampai ' || to_char(p_expires_on, 'DD Mon YYYY') || '.' ||
    v_syarat || ' ' ||
    'Tebus di menu Voucher Saya — satu akun cuma bisa sekali, jadi jangan sampai keduluan.',
    'general',
    'customers',
    nullif(p_banner, ''),
    auth.jwt() ->> 'email'
  );

  return v_id;
end;
$$;

-- ─────────────────────────────────────────────────────────────────────
-- Memeriksanya
-- ─────────────────────────────────────────────────────────────────────
--
--   select code, new_customers_only, quantity from vouchers
--   order by created_at desc limit 5;
--
--   select _pelanggan_baru('orang@contoh.com');


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 46 dari 122 — qris_receipt_fields.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo — rincian kuitansi QRIS dari Xendit, jadi kolomnya sendiri.
--
-- Jalankan SETELAH payment_gateway.sql. Aman dijalankan berulang kali.
--
-- Seluruh data ini sebenarnya sudah tersimpan sejak awal di kolom
-- `raw`, apa adanya dari Xendit. Tapi terkubur di dalam JSON ia tidak
-- bisa dicari, tidak bisa diurutkan, dan tidak bisa dicocokkan
-- baris-per-baris dengan mutasi di dashboard penyedia — dan itu persis
-- yang dibutuhkan saat ada satu pembayaran yang angkanya tidak cocok.
--
-- `raw` tetap disimpan dan tetap jadi sumber kebenarannya. Kolom di
-- bawah ini salinan yang dikeluarkan untuk dibaca; kalau suatu saat
-- Xendit mengganti nama medannya, yang hilang cuma salinannya.

begin;

-- ID Transaksi — pengenal pembayaran di sisi Xendit.
alter table payment_charges add column if not exists transaction_id text;

-- ID QR — pengenal QR yang dipindai.
alter table payment_charges add column if not exists qr_id text;

-- ID Product.
alter table payment_charges add column if not exists product_id text;

-- Mitra, dan nama partnernya.
alter table payment_charges add column if not exists partner_code text;
alter table payment_charges add column if not exists partner_name text;

-- ID Kuitansi Mitra — nomor struk di sisi mitra pembayaran.
alter table payment_charges add column if not exists partner_receipt_id text;

-- Sumber dana.
alter table payment_charges add column if not exists payment_source text;

-- ID Pengakuisisi.
alter table payment_charges add column if not exists acquirer_id text;

-- Customer PAN, dan merchant PAN pasangannya.
--
-- PAN pelanggan disimpan sebagaimana dikirim Xendit — sudah tersamar
-- di sisi mereka, dan yang sampai ke sini bukan nomor kartu utuh.
-- Kolomnya ikut aturan baca yang sama dengan seluruh baris ini:
-- pegawai resto yang bersangkutan dan Super Admin, bukan pelanggan.
alter table payment_charges add column if not exists customer_pan text;
alter table payment_charges add column if not exists merchant_pan text;

-- Status apa adanya dari penyedia, berikut kapan terakhir berubah.
--
-- Terpisah dari kolom `status` milik kita sendiri. Yang kita catat
-- hanya mengenal 'pending' dan 'paid' karena itu yang menentukan
-- pesanannya boleh jalan atau tidak; yang dikirim Xendit jauh lebih
-- banyak — ACTIVE, INACTIVE, EXPIRED, FAILED — dan menimpanya ke satu
-- kolom yang sama berarti kehilangan bedanya antara "belum dibayar"
-- dan "sudah gagal".
alter table payment_charges add column if not exists provider_status text;
alter table payment_charges
  add column if not exists provider_status_at timestamptz;

-- Sebabnya kalau gagal, apa adanya dari penyedia.
--
-- Disimpan supaya yang menanyakan besok pagi tidak perlu membuka log
-- fungsi edge — dan supaya pelanggan yang bilang "sudah saya bayar tapi
-- ditolak" bisa dijawab dengan sebab yang sebenarnya.
alter table payment_charges add column if not exists failure_reason text;

-- Dicari saat mencocokkan satu pembayaran dengan mutasi penyedia.
create index if not exists payment_charges_transaction_idx
  on payment_charges (transaction_id);
create index if not exists payment_charges_partner_receipt_idx
  on payment_charges (partner_receipt_id);

commit;

-- ─────────────────────────────────────────────────────────────────────
-- Mengisinya dari yang sudah terlanjur tersimpan
-- ─────────────────────────────────────────────────────────────────────
--
-- Pembayaran yang sudah lewat tetap punya rinciannya di `raw`. Tanggal
-- berkas ini dijalankan bukan garis pemisah antara yang bisa dicocokkan
-- dan yang tidak.
--
-- Nama medannya dicari di dua tempat: badan callback Xendit membungkus
-- isinya di `data`, tapi sebagian versi mengirimnya rata di akar.

update payment_charges c
set provider_status    = coalesce(c.provider_status, d.d ->> 'status'),
    failure_reason     = coalesce(c.failure_reason,
                                  d.d ->> 'failure_code',
                                  d.d ->> 'failure_reason'),
    transaction_id     = coalesce(c.transaction_id, d.d ->> 'id'),
    qr_id              = coalesce(c.qr_id, d.d ->> 'qr_id'),
    product_id         = coalesce(c.product_id, d.d ->> 'product_id'),
    partner_code       = coalesce(c.partner_code, d.d ->> 'channel_code'),
    partner_name       = coalesce(c.partner_name, d.d ->> 'partner'),
    partner_receipt_id = coalesce(c.partner_receipt_id,
                                  d.pd ->> 'receipt_id'),
    payment_source     = coalesce(c.payment_source, d.pd ->> 'source'),
    acquirer_id        = coalesce(c.acquirer_id, d.pd ->> 'acquirer_id'),
    customer_pan       = coalesce(c.customer_pan, d.pd ->> 'customer_pan'),
    merchant_pan       = coalesce(c.merchant_pan, d.pd ->> 'merchant_pan')
from (
  select id,
         coalesce(raw -> 'data', raw) as d,
         coalesce(raw -> 'data' -> 'payment_detail',
                  raw -> 'payment_detail',
                  '{}'::jsonb) as pd
  from payment_charges
  where raw is not null
) as d(id, d, pd)
where c.id = d.id;

-- ─────────────────────────────────────────────────────────────────────
-- Memeriksanya
-- ─────────────────────────────────────────────────────────────────────
--
--   select created_at, status, provider_status, amount, transaction_id,
--          qr_id, partner_code, partner_receipt_id, payment_source,
--          acquirer_id, customer_pan, failure_reason
--   from payment_charges
--   order by created_at desc limit 20;
--
-- Yang masih menunggu dan yang gagal ikut tersimpan — status penyedia
-- di kolomnya sendiri, dan `status` milik kita baru berubah jadi 'paid'
-- saat uangnya benar-benar diterima.
--
-- Kolom yang kosong berarti Xendit memang tidak mengirim medan itu
-- untuk pembayaran tersebut — bukan berarti datanya hilang. Yang
-- sebenarnya dikirim selalu bisa dilihat utuh:
--
--   select raw from payment_charges where reference_id = '...';


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 47 dari 122 — order_number.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo — nomor pesanan harian per resto.
--
-- Jalankan kapan saja setelah schema.sql. Aman dijalankan berulang.
--
-- Sampai sekarang pesanan hanya punya UUID. Itu cukup untuk mesin, tapi
-- tidak untuk orang: kasir tidak bisa memanggil "pesanan
-- 8f3a1c2e-..." ke ruangan, dan pelanggan tidak bisa mengingatnya
-- sampai makanannya datang.
--
-- Nomornya dimulai dari 1 tiap hari, dan berdiri sendiri di tiap resto.
-- Angka yang terus bertambah selamanya jadi empat digit dalam sebulan
-- dan berhenti bisa diteriakkan; angka yang dibagi antar resto membuat
-- resto kedua mulai dari nomor yang tidak pernah dia pakai.
--
-- Harinya memakai waktu Jakarta, sama dengan seluruh pembukuan di sini.
-- Memakai UTC berarti nomornya berganti pukul tujuh pagi — di tengah
-- persiapan buka, bukan di antara dua hari kerja.

begin;

alter table orders add column if not exists order_no integer;

-- Tanggal yang dipakai menghitungnya, disimpan supaya nomor lama tetap
-- bisa dibaca artinya tanpa menghitung ulang zona waktunya.
alter table orders add column if not exists order_date date;

-- Nomor yang sama tidak boleh terbit dua kali di resto dan hari yang
-- sama. Ini batasan basis data, bukan pemeriksaan di kode: dua pesanan
-- yang masuk di detik yang sama adalah keadaan biasa saat ramai, dan
-- justru saat ramai itulah nomor kembar paling merepotkan.
create unique index if not exists orders_no_harian_idx
  on orders (resto_id, order_date, order_no)
  where order_no is not null;

-- Pencacahnya. Satu baris per resto per hari.
create table if not exists order_counters (
  resto_id uuid not null references restaurants (id) on delete cascade,
  order_date date not null,
  last_no integer not null default 0,
  primary key (resto_id, order_date)
);

alter table order_counters enable row level security;
-- Tidak ada kebijakan untuk siapa pun. Yang menyentuhnya hanya pemicu
-- di bawah, yang berjalan SECURITY DEFINER. Tangan yang bisa mengubah
-- pencacah ini adalah tangan yang bisa membuat dua pesanan bernomor
-- sama.

commit;

-- ─────────────────────────────────────────────────────────────────────
-- Pemberian nomornya
-- ─────────────────────────────────────────────────────────────────────
--
-- Diberikan saat pesanannya dibuat, apa pun status bayarnya. Pelanggan
-- yang masih menunggu QRIS-nya sudah memegang nomor, dan itu memang
-- yang dia butuhkan: nomor itulah yang disebut kasir kalau QRIS-nya
-- gagal dan dia beralih membayar tunai.
--
-- Nomornya tidak ditarik kembali kalau pesanannya batal. Nomor yang
-- dipakai ulang berarti dua struk berbeda menyebut angka yang sama di
-- hari yang sama — dan yang menemukannya adalah orang yang mengambil
-- pesanan orang lain.

create or replace function assign_order_no()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_tanggal date := (coalesce(new.created_at, now()) at time zone 'Asia/Jakarta')::date;
  v_no integer;
begin
  if new.order_no is not null then
    return new;
  end if;

  -- Satu pernyataan, dan pertambahannya terjadi di dalam basis data.
  -- Membacanya dulu lalu menambah satu di aplikasi berarti dua pesanan
  -- yang datang bersamaan sama-sama membaca angka yang sama.
  insert into order_counters (resto_id, order_date, last_no)
  values (new.resto_id, v_tanggal, 1)
  on conflict (resto_id, order_date)
  do update set last_no = order_counters.last_no + 1
  returning last_no into v_no;

  new.order_no := v_no;
  new.order_date := v_tanggal;
  return new;
end;
$$;

drop trigger if exists trg_assign_order_no on orders;
create trigger trg_assign_order_no
  before insert on orders
  for each row execute function assign_order_no();

-- ─────────────────────────────────────────────────────────────────────
-- Pesanan yang sudah terlanjur ada
-- ─────────────────────────────────────────────────────────────────────
--
-- Diberi nomor menurut urutan waktunya, per resto per hari — supaya
-- riwayat lama tidak jadi satu-satunya bagian yang kosong nomornya.
-- Pencacahnya ikut disetel ke angka terakhir tiap hari, supaya pesanan
-- berikutnya di hari yang sama tidak menabrak nomor yang sudah dipakai.

with bernomor as (
  select id,
         resto_id,
         (created_at at time zone 'Asia/Jakarta')::date as tgl,
         row_number() over (
           partition by resto_id, (created_at at time zone 'Asia/Jakarta')::date
           order by created_at, id
         ) as no
  from orders
  where order_no is null
)
update orders o
set order_no = b.no, order_date = b.tgl
from bernomor b
where o.id = b.id;

insert into order_counters (resto_id, order_date, last_no)
select resto_id, order_date, max(order_no)
from orders
where order_no is not null and order_date is not null
group by resto_id, order_date
on conflict (resto_id, order_date)
do update set last_no = greatest(order_counters.last_no, excluded.last_no);

-- ─────────────────────────────────────────────────────────────────────
-- Memeriksanya
-- ─────────────────────────────────────────────────────────────────────
--
--   select order_date, resto_id, order_no, payment_status, total
--   from orders order by created_at desc limit 20;
--
-- Tidak boleh ada yang kembar:
--
--   select resto_id, order_date, order_no, count(*)
--   from orders where order_no is not null
--   group by 1, 2, 3 having count(*) > 1;


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 48 dari 122 — customer_display.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo — layar pelanggan di meja kasir.
--
-- Jalankan kapan saja setelah payment_gateway.sql. Aman diulang.
--
-- Perangkat kedua menghadap pelanggan, menampilkan apa yang sedang
-- ditagih kasir: jumlah yang harus dibayar dan QR-nya.
--
-- Yang ditampilkan disebut di sini, satu baris per resto — bukan
-- ditebak dari "tagihan terakhir". Tebakan semacam itu meleset persis
-- saat paling ramai: dua kasir melayani berbarengan, dan layar depan
-- menampilkan tagihan orang yang mengantre di belakang.
--
-- Barisnya membawa isi tampilannya, bukan penunjuk ke pesanan.
--
-- Rancangan pertamanya menunjuk ke `orders.id` supaya tidak ada angka
-- yang tersalin dua kali. Itu tidak bisa: di alur kasir, pesanannya
-- baru dibuat sesudah pembayaran dikonfirmasi — saat QR-nya tampil,
-- belum ada baris pesanan untuk ditunjuk sama sekali.
--
-- Salinan angkanya aman di sini karena baris ini bukan catatan uang.
-- Ia tampilan sesaat yang ditimpa tiap transaksi dan dikosongkan sesudah
-- selesai; yang dipakai membukukan tetap pesanan dan payment_charges.

begin;

create table if not exists customer_displays (
  resto_id uuid primary key references restaurants (id) on delete cascade,

  -- 'idle'     — tidak ada yang ditagih
  -- 'awaiting' — menunggu pelanggan membayar
  -- 'paid'     — lunas, tampil sebentar sebagai konfirmasi
  status text not null default 'idle'
    check (status in ('idle', 'awaiting', 'paid')),

  amount bigint,
  qr_string text,

  -- Keterangan singkat: nomor meja, nama pelanggan, atau nomor pesanan
  -- kalau sudah ada.
  label text,

  updated_by text,
  updated_at timestamptz not null default now()
);

alter table customer_displays enable row level security;

-- Dibaca dan ditulis pegawai resto yang bersangkutan.
--
-- Perangkat layar depan masuk dengan akun pegawai resto itu juga.
-- Membiarkannya terbuka untuk umum berarti siapa pun bisa memantau
-- tagihan yang sedang berjalan di resto mana pun — termasuk isi QR-nya,
-- yang bisa dipindai orang lain sebelum pelanggannya sempat.
drop policy if exists "customer_displays: staff read" on customer_displays;
create policy "customer_displays: staff read" on customer_displays
  for select using (
    is_super_admin()
    or is_resto_employee(resto_id, array['owner', 'admin', 'kasir', 'finance'])
  );

drop policy if exists "customer_displays: staff write" on customer_displays;
create policy "customer_displays: staff write" on customer_displays
  for all using (
    is_super_admin()
    or is_resto_employee(resto_id, array['owner', 'admin', 'kasir'])
  ) with check (
    is_super_admin()
    or is_resto_employee(resto_id, array['owner', 'admin', 'kasir'])
  );

commit;

-- ─────────────────────────────────────────────────────────────────────
-- Menyalakan dan memadamkannya
-- ─────────────────────────────────────────────────────────────────────
--
-- Satu pernyataan, supaya dua kasir yang menekan Bayar hampir bersamaan
-- tidak meninggalkan baris ganda — yang menekan belakangan yang tampil,
-- dan itu memang yang sedang berdiri di depan mesinnya.

create or replace function set_customer_display(
  p_resto_id uuid,
  p_status text,
  p_amount bigint default null,
  p_qr_string text default null,
  p_label text default null
)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  if not (is_super_admin()
          or is_resto_employee(p_resto_id, array['owner', 'admin', 'kasir'])) then
    raise exception 'Tidak berwenang atas layar merchant ini';
  end if;

  insert into customer_displays (
    resto_id, status, amount, qr_string, label, updated_by, updated_at
  ) values (
    p_resto_id, coalesce(p_status, 'idle'), p_amount, p_qr_string, p_label,
    auth.jwt() ->> 'email', now()
  )
  on conflict (resto_id) do update
    set status = excluded.status,
        amount = excluded.amount,
        qr_string = excluded.qr_string,
        label = excluded.label,
        updated_by = excluded.updated_by,
        updated_at = now();
end;
$$;

revoke all on function set_customer_display(text, text, bigint, text, text)
  from public, anon;

-- ─────────────────────────────────────────────────────────────────────
-- Supaya perubahannya sampai seketika
-- ─────────────────────────────────────────────────────────────────────
--
-- Tanpa ini layarnya baru berubah saat dimuat ulang — dan tidak ada
-- yang memuat ulang layar yang menghadap pelanggan.
--
-- Dibungkus penangkap galat, bukan sekadar diberi catatan "abaikan
-- kalau gagal". Menjalankan ulang berkas ini adalah hal biasa, dan
-- galat di sini menghentikan sisa bagiannya — jadi catatan yang
-- menyuruh mengabaikannya justru menyuruh mengabaikan sesuatu yang
-- sudah terlanjur merusak jalannya.
do $$
begin
  alter publication supabase_realtime add table customer_displays;
exception when duplicate_object then null;
end $$;

-- ─────────────────────────────────────────────────────────────────────
-- Memeriksanya
-- ─────────────────────────────────────────────────────────────────────
--
--   select d.resto_id, r.name, d.status, d.amount, d.label,
--          d.updated_by, d.updated_at
--   from customer_displays d left join restaurants r on r.id = d.resto_id;


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 49 dari 122 — resto_facilities.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo — fasilitas merchant.
--
-- Jalankan kapan saja setelah schema.sql. Aman diulang.
--
-- Yang membuat orang memilih satu tempat dibanding tempat lain sering
-- bukan menunya: ada AC atau tidak, boleh merokok atau tidak, aman untuk
-- anak atau tidak. Selama ini tidak ada tempat menuliskannya, jadi
-- pelanggan baru tahu setelah sampai — dan yang salah pilih tidak
-- kembali.

begin;

-- Daftar bebas, bukan pilihan tetap.
--
-- Sempat terpikir membuat tabel acuan berisi nama fasilitas yang boleh
-- dipakai. Itu berarti tiap kali ada merchant yang punya sesuatu yang
-- belum terdaftar — mushola, colokan di tiap meja, parkir luas — dia
-- harus menunggu daftarnya ditambah orang lain. Daftar yang menghambat
-- pemiliknya menggambarkan tempatnya sendiri lebih buruk daripada
-- daftar yang sesekali salah ketik.
alter table restaurants
  add column if not exists facilities jsonb not null default '[]'::jsonb;

commit;

-- ─────────────────────────────────────────────────────────────────────
-- Catatan
-- ─────────────────────────────────────────────────────────────────────
--
-- Yang boleh mengubahnya sudah diatur kebijakan `restaurants` yang ada:
-- Super Admin, dan Admin/Owner merchant itu sendiri. Tidak ada kebijakan
-- baru di sini — menambahnya justru berisiko melonggarkan yang sudah
-- ketat, karena kebijakan permisif saling di-OR.
--
-- Memeriksanya:
--
--   select name, facilities from restaurants where jsonb_array_length(facilities) > 0;


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 50 dari 122 — merchant_reviews.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo — penilaian merchant oleh pelanggan, dan jam bukanya.
--
-- Jalankan kapan saja setelah schema.sql. Aman diulang.
--
-- Dua hal yang paling sering menentukan orang jadi datang atau tidak,
-- dan keduanya belum punya tempat: apa kata orang yang sudah ke sana,
-- dan apakah tempatnya sedang buka.

begin;

-- ─────────────────────────────────────────────────────────────────────
-- Jam buka
-- ─────────────────────────────────────────────────────────────────────
--
-- Disimpan sebagai satu objek per merchant, bukan tujuh baris tabel
-- terpisah. Yang dibaca dan ditulis selalu tujuh-tujuhnya sekaligus —
-- tidak ada satu pun layar yang menanyakan "jam buka hari Rabu saja".
--
-- Bentuknya: {"1": {"buka":"08:00","tutup":"22:00"}, ...} dengan 1 =
-- Senin sampai 7 = Minggu, mengikuti penomoran ISO. Hari yang tidak ada
-- kuncinya berarti tutup — itu lebih jujur daripada menyimpan
-- "00:00-00:00" yang bisa terbaca sebagai buka 24 jam.
alter table restaurants
  add column if not exists opening_hours jsonb not null default '{}'::jsonb;

-- ─────────────────────────────────────────────────────────────────────
-- Penilaian
-- ─────────────────────────────────────────────────────────────────────

create table if not exists merchant_reviews (
  id uuid primary key default gen_random_uuid(),
  resto_id uuid not null references restaurants (id) on delete cascade,

  -- Email pelanggan. Penilaian menempel pada orang, bukan pada
  -- perangkat: yang menilai di HP lama harus tetap menemukannya di HP
  -- baru, dan yang membacanya berhak tahu itu orang yang berbeda-beda.
  customer_email text not null,

  -- Namanya disalin saat menilai, tidak dibaca ulang dari profilnya.
  -- Profil bisa berganti nama besok; ulasan yang tiba-tiba berganti
  -- penulis adalah ulasan yang tidak bisa dipercaya.
  customer_name text not null,

  rating smallint not null check (rating between 1 and 5),
  comment text,

  -- Foto, base64, paling banyak tiga. Disimpan di kolom seperti banner
  -- dan foto menu — satu ulasan tetap satu baris.
  photos jsonb not null default '[]'::jsonb,

  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),

  -- Satu orang satu penilaian per merchant. Yang berubah pikiran
  -- mengubah penilaiannya, bukan menambah yang kedua — tanpa ini, satu
  -- orang yang kecewa bisa menenggelamkan rata-ratanya sendirian.
  unique (resto_id, customer_email)
);

create index if not exists merchant_reviews_resto_idx
  on merchant_reviews (resto_id, created_at desc);

alter table merchant_reviews enable row level security;

-- Dibaca siapa saja, termasuk tamu.
--
-- Ulasan memang untuk dibaca sebelum memutuskan, dan yang paling
-- membutuhkannya justru orang yang belum punya akun.
drop policy if exists "merchant_reviews: public read" on merchant_reviews;
create policy "merchant_reviews: public read" on merchant_reviews
  for select using (true);

-- Ditulis hanya oleh pemiliknya sendiri, dan hanya kalau sudah masuk.
drop policy if exists "merchant_reviews: own write" on merchant_reviews;
create policy "merchant_reviews: own write" on merchant_reviews
  for all using (customer_email = auth.jwt() ->> 'email')
  with check (customer_email = auth.jwt() ->> 'email');

commit;

-- ─────────────────────────────────────────────────────────────────────
-- Rata-rata dan jumlahnya
-- ─────────────────────────────────────────────────────────────────────
--
-- Dihitung server, bukan diunduh seluruh ulasannya lalu dijumlahkan di
-- HP. Daftar merchant menampilkan puluhan baris sekaligus; mengunduh
-- seluruh ulasan tiap merchant untuk satu angka bintang berarti layar
-- pilih merchant menarik ribuan baris tiap kali dibuka.

create or replace function merchant_rating_summary()
returns table (resto_id uuid, rata numeric, jumlah bigint)
language sql
stable
as $$
  select r.resto_id,
         round(avg(r.rating)::numeric, 1),
         count(*)
  from merchant_reviews r
  group by r.resto_id;
$$;

-- ─────────────────────────────────────────────────────────────────────
-- Memeriksanya
-- ─────────────────────────────────────────────────────────────────────
--
--   select * from merchant_rating_summary();
--
--   select m.name, r.customer_name, r.rating, r.comment, r.created_at
--   from merchant_reviews r join restaurants m on m.id = r.resto_id
--   order by r.created_at desc limit 20;


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 51 dari 122 — review_prompt.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo — mengajak pelanggan menilai, sejam sesudah membayar.
--
-- Jalankan SETELAH merchant_reviews.sql. Aman diulang.
--
-- Sejam, bukan seketika. Yang baru saja membayar biasanya sedang makan
-- atau sedang berjalan keluar — ajakan menilai di detik itu ditutup
-- tanpa dibaca. Sejam kemudian, makanannya sudah dicoba dan
-- pendapatnya sudah terbentuk.
--
-- Dan tidak lebih dari tiga jam: ajakan yang datang esok hari menanyakan
-- sesuatu yang sudah kabur, dan jawabannya jadi asal.

begin;

-- Yang sudah pernah diajak, supaya tidak diajak dua kali.
--
-- Barisnya per pesanan, bukan per merchant: orang yang makan di tempat
-- yang sama minggu depan boleh diajak lagi, karena kunjungannya memang
-- berbeda. Yang tidak boleh adalah satu kunjungan diajak berulang kali
-- tiap penjadwal berjalan.
create table if not exists review_prompts (
  order_id uuid primary key references orders (id) on delete cascade,
  sent_at timestamptz not null default now()
);

alter table review_prompts enable row level security;
-- Tidak ada kebijakan untuk siapa pun: yang menulisnya hanya penjadwal
-- di bawah, yang berjalan SECURITY DEFINER.

commit;

-- ─────────────────────────────────────────────────────────────────────
-- Penjadwalnya
-- ─────────────────────────────────────────────────────────────────────

create or replace function queue_review_prompts()
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
  v_count integer := 0;
  o record;
begin
  for o in
    select distinct on (ord.customer_label, ord.resto_id)
           ord.id, ord.customer_label, ord.resto_id, r.name as merchant
    from orders ord
    join restaurants r on r.id = ord.resto_id
    where ord.payment_status = 'paid'
      -- Hanya pesanan yang dibuat pelanggan sendiri. Pesanan kasir
      -- menyimpan email kasirnya di customer_label, dan mengajak kasir
      -- menilai restonya sendiri tiap kali dia menutup penjualan bukan
      -- ajakan — itu notifikasi sepanjang shift.
      and ord.source = 'customer'
      and ord.created_at < now() - interval '1 hour'
      and ord.created_at > now() - interval '3 hours'
      -- Hanya akun terdaftar. Pesanan tamu memakai nama yang diketik
      -- di tempat; tidak ada perangkat yang bisa dituju.
      and exists (select 1 from customers c where c.email = ord.customer_label)
      -- Yang sudah menilai tempat ini tidak diajak lagi.
      and not exists (
        select 1 from merchant_reviews mr
        where mr.resto_id = ord.resto_id
          and mr.customer_email = ord.customer_label
      )
      and not exists (
        select 1 from review_prompts p where p.order_id = ord.id
      )
    order by ord.customer_label, ord.resto_id, ord.created_at desc
  loop
    insert into push_outbox (resto_id, event, payload) values (
      o.resto_id, 'review_prompt',
      jsonb_build_object(
        'audience', 'email',
        'email', o.customer_label,
        'resto_id', o.resto_id,
        'title', 'Gimana pesanan kamu di ' || o.merchant || '?',
        'body', 'Bikin nagih ga nih? Jangan lupa kasih ulasan untuk ' ||
                o.merchant || ' di KaataGo.'
      )
    );

    insert into review_prompts (order_id) values (o.id)
    on conflict (order_id) do nothing;

    v_count := v_count + 1;
  end loop;

  return v_count;
end;
$$;

revoke all on function queue_review_prompts() from public, anon, authenticated;

-- Tiap 20 menit. Ketepatan menitnya tidak penting di sini — yang
-- penting ajakannya datang saat makanannya masih diingat, dan rentang
-- satu sampai tiga jam sudah menjamin itu.
select cron.unschedule('review-prompts')
where exists (select 1 from cron.job where jobname = 'review-prompts');

select cron.schedule('review-prompts', '*/20 * * * *',
  $cron$select queue_review_prompts();$cron$);

-- ─────────────────────────────────────────────────────────────────────
-- Memeriksanya
-- ─────────────────────────────────────────────────────────────────────
--
--   select * from review_prompts order by sent_at desc limit 10;
--
--   select event, payload ->> 'email', payload ->> 'title', created_at
--   from push_outbox where event = 'review_prompt'
--   order by created_at desc limit 10;


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 52 dari 122 — order_cancel_kitchen.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo — pesanan yang batal berhenti punya status dapur.
--
-- Jalankan kapan saja setelah schema.sql. Aman diulang.
--
-- Sampai sekarang `kitchen_status` berhenti di nilai terakhirnya saat
-- pesanannya dibatalkan. Datanya jadi berbunyi "sedang dimasak" untuk
-- pesanan yang sudah tidak akan pernah dimasak — dan tiap layar yang
-- membacanya harus ingat sendiri untuk mengabaikannya. Yang lupa
-- mengingat itu menampilkan "Sedang Dimasak" ke pelanggan yang
-- pesanannya sudah batal.
--
-- Lebih baik keadaannya ditulis apa adanya di datanya, sekali, daripada
-- diperbaiki berulang kali di tiap layar yang menampilkannya.

begin;

alter table orders drop constraint if exists orders_kitchen_status_check;
alter table orders add constraint orders_kitchen_status_check
  check (kitchen_status in ('waiting', 'onProgress', 'done', 'cancelled'));

commit;

-- ─────────────────────────────────────────────────────────────────────
-- Pemicunya
-- ─────────────────────────────────────────────────────────────────────
--
-- Berjalan saat status bayarnya berubah jadi batal atau hangus.
-- Keduanya berarti sama bagi dapur: makanannya tidak jadi dibuat.
--
-- Yang sudah 'done' tidak diubah. Pesanan yang sudah matang lalu
-- dibatalkan tetap pernah dimasak, dan menghapus jejak itu membuat
-- dapur kehilangan satu-satunya catatan bahwa bahannya sudah terpakai.

create or replace function sync_kitchen_on_cancel()
returns trigger
language plpgsql
as $$
begin
  if new.payment_status in ('cancelled', 'expired')
     and old.payment_status is distinct from new.payment_status
     and new.kitchen_status <> 'done' then
    new.kitchen_status := 'cancelled';
  end if;
  return new;
end;
$$;

drop trigger if exists trg_sync_kitchen_on_cancel on orders;
create trigger trg_sync_kitchen_on_cancel
  before update on orders
  for each row execute function sync_kitchen_on_cancel();

-- ─────────────────────────────────────────────────────────────────────
-- Yang sudah terlanjur tersimpan
-- ─────────────────────────────────────────────────────────────────────
--
-- Pesanan lama yang batal masih membawa status dapur yang tidak berlaku.
-- Tanggal berkas ini dijalankan bukan garis pemisah antara data yang
-- benar dan yang menyesatkan.

update orders
set kitchen_status = 'cancelled'
where payment_status in ('cancelled', 'expired')
  and kitchen_status in ('waiting', 'onProgress');

-- ─────────────────────────────────────────────────────────────────────
-- Memeriksanya
-- ─────────────────────────────────────────────────────────────────────
--
-- Tidak boleh ada yang tersisa:
--
--   select id, payment_status, kitchen_status from orders
--   where payment_status in ('cancelled', 'expired')
--     and kitchen_status in ('waiting', 'onProgress');
--
--   select kitchen_status, count(*) from orders group by 1;


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 53 dari 122 — product_badges_reviews.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo — label menu, penilaian menu, dan angka terjualnya.
--
-- Jalankan kapan saja setelah schema.sql. Aman diulang.
--
-- Tiga hal yang selama ini hanya diketahui merchant sendiri: menu mana
-- yang baru, menu mana yang paling laku, dan apa kata orang yang sudah
-- memesannya. Ketiganya adalah yang paling menentukan orang jadi
-- memesan atau tidak, dan tidak satu pun sampai ke layar pelanggan.

begin;

-- ─────────────────────────────────────────────────────────────────────
-- Label menu
-- ─────────────────────────────────────────────────────────────────────
--
-- Daftar teks bebas, bukan kolom boolean satu per label. Labelnya akan
-- bertambah — "halal", "pedas", "menu anak" — dan tiap penambahan tidak
-- boleh berarti migrasi kolom baru di tabel yang dibaca setiap layar.
--
-- Yang tersimpan di sini hanya label yang DINYATAKAN merchant: 'new',
-- 'best_seller', 'recommended'. Label diskon tidak ikut disimpan; itu
-- fakta yang sudah dimiliki tabel `discounts`, dan menyalinnya ke sini
-- berarti label yang tetap terpasang seminggu setelah promonya habis.
alter table products
  add column if not exists badges jsonb not null default '[]'::jsonb;

-- ─────────────────────────────────────────────────────────────────────
-- Penilaian menu
-- ─────────────────────────────────────────────────────────────────────

create table if not exists product_reviews (
  id uuid primary key default gen_random_uuid(),
  resto_id uuid not null references restaurants (id) on delete cascade,
  product_id text not null references products (id) on delete cascade,

  -- Menempel pada orang, bukan pada perangkat — sama seperti penilaian
  -- merchant.
  customer_email text not null,
  customer_name text not null,

  rating smallint not null check (rating between 1 and 5),
  comment text,

  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),

  -- Satu orang satu penilaian per menu. Yang memesan nasi goreng
  -- sepuluh kali tetap punya satu suara.
  unique (product_id, customer_email)
);

create index if not exists product_reviews_product_idx
  on product_reviews (product_id, created_at desc);
create index if not exists product_reviews_resto_idx
  on product_reviews (resto_id);

alter table product_reviews enable row level security;

-- Dibaca siapa saja, termasuk tamu yang belum punya akun — itu justru
-- yang paling membutuhkannya sebelum memutuskan.
drop policy if exists "product_reviews: public read" on product_reviews;
create policy "product_reviews: public read" on product_reviews
  for select using (true);

-- Ditulis hanya oleh orang yang benar-benar pernah memesan menu itu,
-- dan pesanannya lunas.
--
-- Syaratnya ditegakkan di sini, bukan di aplikasi. Aplikasi memang
-- hanya menawarkan tombol nilai pada menu di riwayat pesanannya
-- sendiri, tapi aturan yang hanya ada di aplikasi bukan aturan — ia
-- cuma tampilan. Tanpa baris ini, satu permintaan HTTP polos sudah
-- cukup untuk memberi bintang lima pada menu yang tidak pernah dibeli.
drop policy if exists "product_reviews: own write" on product_reviews;
create policy "product_reviews: own write" on product_reviews
  for all
  using (customer_email = auth.jwt() ->> 'email')
  with check (
    customer_email = auth.jwt() ->> 'email'
    and exists (
      select 1
      from orders o
      where o.customer_label = auth.jwt() ->> 'email'
        and o.payment_status = 'paid'
        -- Pesanan kasir tidak memberi hak menilai: labelnya milik
        -- kasirnya, isinya pesanan tamu yang dia layani.
        and o.source = 'customer'
        and o.items @> jsonb_build_array(
              jsonb_build_object('productId', product_reviews.product_id))
    )
  );

commit;

-- ─────────────────────────────────────────────────────────────────────
-- Bintang dan angka terjual, sekaligus
-- ─────────────────────────────────────────────────────────────────────
--
-- Satu panggilan untuk seluruh menu satu merchant. Layar menu
-- menampilkan puluhan kartu sekaligus; satu panggilan per kartu berarti
-- puluhan permintaan tiap kali kategori dibuka.
--
-- `security definer` karena angkanya harus terbaca tamu yang belum
-- masuk juga, sedangkan `orders` tertutup bagi mereka — dan memang
-- seharusnya tertutup. Yang keluar dari fungsi ini hanya angka
-- ringkasan: tidak ada nama pemesan, nilai transaksi, maupun isi
-- pesanan siapa pun.
create or replace function product_stats(p_resto_id uuid)
returns table (product_id text, rata numeric, jumlah bigint, terjual bigint)
language sql
stable
security definer
set search_path = public
as $$
  with terjual as (
    select item ->> 'productId' as pid,
           sum((item ->> 'quantity')::bigint) as qty
    from orders o,
         lateral jsonb_array_elements(o.items) item
    where o.resto_id = p_resto_id
      -- Hanya yang lunas. Pesanan yang batal atau hangus bukan
      -- penjualan, dan menghitungnya berarti angka "terjual" yang
      -- dipajang ke pelanggan bisa dinaikkan dengan memesan lalu tidak
      -- membayar.
      and o.payment_status = 'paid'
    group by 1
  ),
  nilai as (
    select r.product_id as pid,
           round(avg(r.rating)::numeric, 1) as rata,
           count(*) as jumlah
    from product_reviews r
    where r.resto_id = p_resto_id
    group by 1
  )
  select coalesce(t.pid, n.pid),
         coalesce(n.rata, 0),
         coalesce(n.jumlah, 0),
         coalesce(t.qty, 0)
  from terjual t
  full outer join nilai n on n.pid = t.pid
  where coalesce(t.pid, n.pid) is not null;
$$;

grant execute on function product_stats(text) to anon, authenticated;

-- ─────────────────────────────────────────────────────────────────────
-- Memeriksanya
-- ─────────────────────────────────────────────────────────────────────
--
--   select p.name, s.rata, s.jumlah, s.terjual
--   from product_stats('<resto_id>') s
--   join products p on p.id = s.product_id
--   order by s.terjual desc;
--
--   select p.name, p.badges from products p where p.badges <> '[]'::jsonb;


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 54 dari 122 — cashier_shift.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo — buka dan tutup shift kasir.
--
-- Jalankan setelah cash_deposit.sql dan petty_cash.sql. Aman diulang.
--
-- Selama ini tidak pernah ada satu momen pun yang berbunyi "uang di laci
-- dihitung sekarang, dan segini isinya". Saldo Cash dihitung dari
-- penjualan dikurangi setoran dan petty cash — angka yang benar secara
-- pembukuan, tapi tidak seorang pun pernah membandingkannya dengan uang
-- yang benar-benar ada di laci. Selisih baru ketahuan saat rekonsiliasi
-- bulanan, dan pada saat itu sudah tidak ada yang ingat hari mana, apalagi
-- siapa yang sedang memegang lacinya.

begin;

create table if not exists cashier_shifts (
  id uuid primary key default gen_random_uuid(),
  resto_id uuid not null references restaurants (id) on delete cascade,

  -- Siapa yang memegang laci. Emailnya kunci, namanya disalin saat
  -- membuka — pegawai yang berhenti dan barisnya dihapus tidak boleh
  -- membuat shift lamanya kehilangan penanggung jawab.
  employee_email text not null,
  employee_name text,

  opened_at timestamptz not null default now(),

  -- Uang yang sudah ada di laci sebelum jualan dimulai. Biasanya uang
  -- kembalian yang ditinggal dari shift sebelumnya.
  opening_cash bigint not null default 0 check (opening_cash >= 0),

  closed_at timestamptz,

  -- Yang benar-benar dihitung tangan saat tutup.
  counted_cash bigint check (counted_cash >= 0),

  -- Yang seharusnya ada menurut pembukuan. Dihitung server saat tutup,
  -- bukan dikirim aplikasi — angka yang menilai seseorang tidak boleh
  -- berasal dari perangkat orang itu.
  expected_cash bigint,

  -- counted - expected. Negatif berarti kurang.
  --
  -- Disimpan, bukan dihitung ulang tiap dibaca: `expected_cash` adalah
  -- keadaan pada saat penutupan, dan setoran yang dicatat menyusul
  -- setelahnya tidak boleh mengubah angka yang sudah ditandatangani.
  difference bigint,

  note text,

  closed_by text,

  created_at timestamptz not null default now()
);

create index if not exists cashier_shifts_resto_idx
  on cashier_shifts (resto_id, opened_at desc);

-- Satu laci, satu shift terbuka.
--
-- Bukan satu shift per kasir: yang dihitung isi laci, dan lacinya cuma
-- ada satu. Dua shift terbuka bersamaan akan menghitung penjualan tunai
-- yang sama dua kali, lalu keduanya sama-sama terlihat kelebihan uang.
create unique index if not exists cashier_shifts_satu_terbuka
  on cashier_shifts (resto_id)
  where closed_at is null;

alter table cashier_shifts enable row level security;

-- Dibaca seluruh pegawai merchant. Kasir berhak tahu shiftnya sendiri
-- ditutup dengan angka berapa — selisih yang hanya bisa dilihat atasannya
-- adalah tuduhan yang tidak bisa dijawab.
drop policy if exists "cashier_shifts: read" on cashier_shifts;
create policy "cashier_shifts: read" on cashier_shifts
  for select using (
    is_super_admin()
    or is_resto_employee(resto_id, array['owner', 'finance', 'admin', 'kasir'])
  );

-- Tidak ada policy insert/update/delete sama sekali. Membuka dan menutup
-- shift hanya lewat fungsi di bawah — kalau barisnya bisa disunting
-- langsung, `expected_cash` bisa ditulis sendiri oleh yang sedang diukur,
-- dan seluruh gunanya hilang.

commit;

-- ─────────────────────────────────────────────────────────────────────
-- Membuka shift
-- ─────────────────────────────────────────────────────────────────────

create or replace function open_shift(p_resto_id uuid, p_opening_cash bigint)
returns cashier_shifts
language plpgsql
security definer
set search_path = public
as $$
declare
  v_email text := auth.jwt() ->> 'email';
  v_nama text;
  v_row cashier_shifts;
begin
  if v_email is null then
    raise exception 'Harus masuk dulu.';
  end if;

  if not is_resto_employee(p_resto_id,
        array['owner', 'finance', 'admin', 'kasir']) then
    raise exception 'Tidak berhak membuka shift di merchant ini.';
  end if;

  if p_opening_cash is null or p_opening_cash < 0 then
    raise exception 'Modal awal tidak boleh minus.';
  end if;

  -- Diperiksa lebih dulu supaya pesannya bisa dibaca orang. Tanpa ini
  -- yang muncul adalah galat unique index — benar, tapi tidak memberi
  -- tahu apa pun kepada kasir yang sedang berdiri di depan antrean.
  if exists (
    select 1 from cashier_shifts s
    where s.resto_id = p_resto_id and s.closed_at is null
  ) then
    raise exception 'Masih ada shift yang belum ditutup di merchant ini.';
  end if;

  select e.name into v_nama
  from employees e
  where e.email = v_email and e.resto_id = p_resto_id
  limit 1;

  insert into cashier_shifts (
    resto_id, employee_email, employee_name, opening_cash)
  values (p_resto_id, v_email, v_nama, p_opening_cash)
  returning * into v_row;

  return v_row;
end;
$$;

-- ─────────────────────────────────────────────────────────────────────
-- Berapa yang seharusnya ada di laci
-- ─────────────────────────────────────────────────────────────────────
--
-- Aturannya sama persis dengan Saldo Cash di layar Saldo & Pengeluaran —
-- penjualan tunai, dikurangi yang sudah keluar laci lewat setoran dan
-- penarikan petty cash — hanya saja dibatasi rentang waktu shiftnya dan
-- dimulai dari modal awal.
--
-- Setoran dan petty cash yang DITOLAK tidak dikurangkan: uangnya
-- dikembalikan ke laci, jadi ia kembali jadi tanggung jawab shift ini.
-- Yang masih menunggu persetujuan tetap dikurangkan, karena fisik
-- uangnya memang sudah tidak ada di laci.
--
-- Waktu yang dipakai `created_at` pesanan, bukan waktu lunasnya. Untuk
-- tunai keduanya memang satu momen: kasir memasukkan pesanannya justru
-- pada saat menerima uangnya.
create or replace function shift_expected_cash(
  p_shift_id uuid,
  p_until timestamptz default now())
returns bigint
language sql
stable
security definer
set search_path = public
as $$
  select s.opening_cash
       + coalesce((
           select sum(o.total)
           from orders o
           where o.resto_id = s.resto_id
             and o.payment_status = 'paid'
             and o.payment_method = 'cash'
             and o.created_at >= s.opened_at
             and o.created_at < p_until
         ), 0)
       - coalesce((
           select sum(d.amount)
           from cash_deposits d
           where d.resto_id = s.resto_id
             and d.status <> 'rejected'
             and d.created_at >= s.opened_at
             and d.created_at < p_until
         ), 0)
       - coalesce((
           select sum(p.amount)
           from petty_cash_entries p
           where p.resto_id = s.resto_id
             and p.source = 'cash_withdrawal'
             and p.status <> 'rejected'
             and p.created_at >= s.opened_at
             and p.created_at < p_until
         ), 0)
  from cashier_shifts s
  where s.id = p_shift_id;
$$;

-- ─────────────────────────────────────────────────────────────────────
-- Menutup shift
-- ─────────────────────────────────────────────────────────────────────

create or replace function close_shift(
  p_shift_id uuid,
  p_counted_cash bigint,
  p_note text default null)
returns cashier_shifts
language plpgsql
security definer
set search_path = public
as $$
declare
  v_email text := auth.jwt() ->> 'email';
  v_shift cashier_shifts;
  v_expected bigint;
  v_saat timestamptz := now();
  v_row cashier_shifts;
begin
  if v_email is null then
    raise exception 'Harus masuk dulu.';
  end if;

  select * into v_shift from cashier_shifts where id = p_shift_id;
  if v_shift is null then
    raise exception 'Shiftnya tidak ditemukan.';
  end if;

  if v_shift.closed_at is not null then
    raise exception 'Shift ini sudah ditutup.';
  end if;

  -- Yang membuka boleh menutup shiftnya sendiri. Selain itu harus
  -- atasan — kasir yang kebetulan sedang login tidak boleh menutup
  -- shift orang lain lalu meninggalkan selisihnya atas nama orang itu.
  if v_email <> v_shift.employee_email
     and not is_resto_employee(v_shift.resto_id,
           array['owner', 'finance', 'admin']) then
    raise exception 'Hanya yang membuka shift ini, atau atasannya, yang '
                    'boleh menutupnya.';
  end if;

  if p_counted_cash is null or p_counted_cash < 0 then
    raise exception 'Uang yang dihitung tidak boleh minus.';
  end if;

  v_expected := shift_expected_cash(p_shift_id, v_saat);

  update cashier_shifts
     set closed_at = v_saat,
         counted_cash = p_counted_cash,
         expected_cash = v_expected,
         difference = p_counted_cash - v_expected,
         note = nullif(btrim(coalesce(p_note, '')), ''),
         closed_by = v_email
   where id = p_shift_id
  returning * into v_row;

  return v_row;
end;
$$;

grant execute on function open_shift(text, bigint) to authenticated;
grant execute on function close_shift(uuid, bigint, text) to authenticated;
grant execute on function shift_expected_cash(uuid, timestamptz) to authenticated;

-- ─────────────────────────────────────────────────────────────────────
-- Memeriksanya
-- ─────────────────────────────────────────────────────────────────────
--
--   select employee_name, opened_at, closed_at, opening_cash,
--          expected_cash, counted_cash, difference, note
--   from cashier_shifts
--   where resto_id = '<resto_id>'
--   order by opened_at desc;
--
--   -- Shift yang masih terbuka di semua merchant:
--   select resto_id, employee_email, opened_at
--   from cashier_shifts where closed_at is null;


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 55 dari 122 — product_review_per_order.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo — penilaian menu menempel pada pesanannya, bukan pada menunya.
--
-- Jalankan SETELAH product_badges_reviews.sql. Aman diulang.
--
-- Semula satu orang hanya boleh menilai sebuah menu satu kali. Terdengar
-- benar — sampai orang yang sama memesan nasi goreng untuk kedua
-- kalinya, membuka formulirnya, dan menemukan bintang lima dari bulan
-- lalu sudah terisi di sana. Yang mau bilang "kali ini keasinan" tidak
-- punya tempat untuk mengatakannya, dan yang membaca ulasannya tidak
-- pernah tahu menunya sudah berubah.
--
-- Satu pesanan satu penilaian. Yang memesan sepuluh kali punya sepuluh
-- kesempatan bicara, dan tiap-tiapnya menilai masakan hari itu saja.

begin;

alter table product_reviews
  add column if not exists order_id uuid references orders (id) on delete cascade;

-- Kunci lamanya dilepas. Selama ia masih ada, pesanan kedua atas menu
-- yang sama akan ditolak basis data — persis keluhan yang mau
-- diperbaiki.
alter table product_reviews
  drop constraint if exists product_reviews_product_id_customer_email_key;

-- Penggantinya dua indeks, dan itu bukan kelebihan.
--
-- Yang pertama harus berupa indeks atas KOLOMNYA LANGSUNG, bukan atas
-- ekspresi. `on conflict (order_id, product_id, customer_email)` —
-- yang dipakai aplikasi untuk menimpa penilaiannya sendiri — hanya mau
-- memakai indeks yang kolomnya persis sama. Indeks atas
-- `coalesce(order_id::text,'')` ditolak dengan galat 42P10 "there is no
-- unique or exclusion constraint matching the ON CONFLICT
-- specification", dan galatnya baru muncul saat orangnya menekan
-- Simpan.
drop index if exists product_reviews_per_order;

create unique index if not exists product_reviews_order_menu_orang
  on product_reviews (order_id, product_id, customer_email);

-- Yang kedua menjaga baris lama. Di dalam indeks unik, dua NULL dianggap
-- berbeda — tanpa ini, baris yang ditulis sebelum penilaian menempel
-- pada pesanan bisa berlipat ganda tanpa ketahuan. Aturan lamanya
-- ditegakkan apa adanya: satu per menu per orang, seperti yang memang
-- berlaku saat baris itu ditulis.
create unique index if not exists product_reviews_lama_satu_per_menu
  on product_reviews (product_id, customer_email)
  where order_id is null;

create index if not exists product_reviews_order_idx
  on product_reviews (order_id);

-- Aturan menulisnya ikut menyempit: bukan lagi "pernah memesan menu ini
-- di suatu tempat", melainkan "menu ini ada di pesanan ITU, dan pesanan
-- itu miliknya, dan sudah lunas".
--
-- Tanpa penyempitan ini, satu pesanan lunas berisi nasi goreng sudah
-- cukup untuk menulis penilaian sebanyak-banyaknya atas nama pesanan
-- lain mana pun.
drop policy if exists "product_reviews: own write" on product_reviews;
create policy "product_reviews: own write" on product_reviews
  for all
  using (customer_email = auth.jwt() ->> 'email')
  with check (
    customer_email = auth.jwt() ->> 'email'
    and exists (
      select 1
      from orders o
      where o.customer_label = auth.jwt() ->> 'email'
        and o.payment_status = 'paid'
        -- Pesanan kasir tidak memberi hak menilai: labelnya milik
        -- kasirnya, isinya pesanan tamu yang dia layani.
        and o.source = 'customer'
        and o.items @> jsonb_build_array(
              jsonb_build_object('productId', product_reviews.product_id))
        -- Baris lama tanpa order_id tetap boleh disunting pemiliknya.
        and (product_reviews.order_id is null
             or o.id = product_reviews.order_id)
    )
  );

commit;

-- ─────────────────────────────────────────────────────────────────────
-- Memeriksanya
-- ─────────────────────────────────────────────────────────────────────
--
--   -- Penilaian yang sudah masuk, berikut pesanannya:
--   select r.created_at, r.customer_email, p.name, r.rating, r.comment,
--          r.order_id
--   from product_reviews r
--   join products p on p.id = r.product_id
--   order by r.created_at desc limit 20;
--
--   -- Ringkasan yang dibaca kartu menu:
--   select * from product_stats('<resto_id>');


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 56 dari 122 — cash_variance.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo — GL Selisih Kasir, dan pelunasannya.
--
-- Jalankan SETELAH cashier_shift.sql dan default_gl_accounts.sql.
-- Aman diulang.
--
-- Sampai sekarang selisih shift cuma tercatat di barisnya sendiri. Ia
-- terlihat di riwayat, lalu berhenti di situ — tidak memotong GL mana
-- pun, tidak ditagih kepada siapa pun, dan Saldo Cash tetap menyebut
-- angka yang lebih besar daripada uang yang benar-benar ada di laci.
-- Fitur yang memperlihatkan selisih tapi tidak menindaklanjutinya lebih
-- berbahaya daripada tidak ada sama sekali: orang jadi mengira sudah
-- tertangani.
--
-- Selisih kurang sekarang jadi **outstanding** atas nama kasir yang
-- memegang lacinya, dan tetap terbuka sampai dilunasi dengan uang tunai.

begin;

-- ─────────────────────────────────────────────────────────────────────
-- Akunnya
-- ─────────────────────────────────────────────────────────────────────
--
-- Nomornya di rentang 21xxxxx bersama Suspense, bukan 195xxxx bersama
-- pemasukan. Selisih kurang bukan penjualan dan bukan biaya — ia uang
-- yang sedang ditagihkan, dan tempatnya di sisi titipan sampai jelas
-- jadi apa.
alter table gl_accounts drop constraint if exists gl_accounts_payment_method_check;
alter table gl_accounts add constraint gl_accounts_payment_method_check
  check (
    payment_method in
    ('cash', 'qris', 'qris_static', 'transfer', 'petty_cash',
     'income_aggregate', 'total_balance',
     'ppn', 'service', 'app_fee', 'suspense', 'suspense_petty', 'gateway_fee', 'discount',
     'subscription', 'subscription_discount', 'voucher', 'voucher_redeem',
     'capital', 'cash_variance', 'other_income',
     'cash_pickup', 'company_cash', 'company_bank', 'opening_balance'));

alter table gl_journal_entries drop constraint if exists gl_journal_entries_reference_type_check;
alter table gl_journal_entries add constraint gl_journal_entries_reference_type_check
  check (
    reference_type in
    ('order', 'order_discount', 'expense', 'petty_cash', 'cash_deposit',
     'billing', 'billing_discount', 'voucher', 'capital', 'cash_variance',
     'other_income', 'company_deposit', 'opening_balance'));

-- Untuk resto yang sudah ada.
insert into gl_accounts (resto_id, payment_method, gl_code, gl_name)
select r.id, 'cash_variance', '2100003', 'GL Selisih Kasir'
from restaurants r
where coalesce(r.is_platform, false) = false
on conflict (resto_id, payment_method) do nothing;

-- Dan untuk resto yang dibuat sesudah ini.
create or replace function _default_gl_accounts()
returns table (payment_method text, gl_code text, gl_name text)
language sql
immutable
as $$
  values
    -- Pemasukan
    ('cash',             '1950001', 'GL Kas Tunai'),
    ('qris',             '1950002', 'GL Penerimaan QRIS'),
    ('transfer',         '1950003', 'GL Penerimaan Transfer'),
    ('income_aggregate', '1950000', 'GL Pemasukan'),
    -- Pajak & service
    ('ppn',              '1960001', 'GL PPN Keluaran'),
    ('service',          '1960002', 'GL Biaya Service'),
    -- Petty cash
    ('petty_cash',       '1980001', 'GL Petty Cash'),
    -- Total saldo
    ('total_balance',    '1990001', 'GL Total Saldo'),
    -- Uang yang benar-benar sudah dipegang perusahaan
    ('company_cash',     '1990002', 'GL Saldo Cash Perusahaan'),
    -- Lawan akun saat saldo disamakan dengan mutasi bank
    ('opening_balance',  '1990004', 'GL Saldo Awal'),
    -- Suspense — titipan yang belum diakui masuk ke mana pun
    ('suspense',         '2100001', 'GL Suspense Setoran'),
    ('suspense_petty',   '2100002', 'GL Suspense Petty Cash'),
    ('cash_variance',    '2100003', 'GL Selisih Kasir'),
    -- Uang yang sudah dijemput petugas dan belum diserahkan
    ('cash_pickup',      '2100004', 'GL Cash Pickup'),
    -- Payment gateway & diskon
    ('gateway_fee',      '2200001', 'GL Biaya Payment Gateway'),
    ('discount',         '2200002', 'GL Diskon Penjualan');
$$;

-- ─────────────────────────────────────────────────────────────────────
-- Outstanding-nya
-- ─────────────────────────────────────────────────────────────────────

create table if not exists cash_variances (
  id uuid primary key default gen_random_uuid(),
  resto_id uuid not null references restaurants (id) on delete cascade,

  -- Satu shift paling banyak melahirkan satu tagihan.
  shift_id uuid not null unique
    references cashier_shifts (id) on delete cascade,

  -- Siapa yang memegang laci saat selisihnya terjadi. Disalin, bukan
  -- dibaca ulang dari shiftnya — tagihan yang berganti nama penanggung
  -- jawab adalah tagihan yang tidak bisa ditagihkan.
  employee_email text not null,
  employee_name text,

  -- Selalu positif: sebesar itulah uang yang kurang.
  amount bigint not null check (amount > 0),

  status text not null default 'open' check (status in ('open', 'settled')),

  note text,

  created_at timestamptz not null default now(),
  settled_at timestamptz,
  settled_by text,
  settle_note text
);

create index if not exists cash_variances_resto_idx
  on cash_variances (resto_id, status, created_at desc);

alter table cash_variances enable row level security;

-- Dibaca seluruh pegawai merchant, termasuk kasir.
--
-- Kasir berhak melihat tagihan atas namanya sendiri. Tagihan yang hanya
-- bisa dilihat atasannya adalah tuduhan yang tidak bisa dijawab.
drop policy if exists "cash_variances: read" on cash_variances;
create policy "cash_variances: read" on cash_variances
  for select using (
    is_super_admin()
    or is_resto_employee(resto_id, array['owner', 'finance', 'admin', 'kasir'])
  );

-- Tidak ada policy tulis sama sekali. Tagihannya lahir dari pemicu saat
-- shift ditutup, dan lunasnya lewat fungsi di bawah — kasir tidak boleh
-- punya jalan menutup tagihan atas namanya sendiri.

commit;

-- ─────────────────────────────────────────────────────────────────────
-- Lahirnya tagihan, dan jurnalnya
-- ─────────────────────────────────────────────────────────────────────
--
-- Ditulis pemicu, bukan oleh `close_shift`. Seluruh jurnal di KaataGo
-- lahir dari pemicu supaya tidak pernah ada jalan menutup shift tanpa
-- jurnalnya ikut tertulis — lihat catatan di gl_journal.sql.
--
-- Arah jurnalnya mengikuti kesepakatan yang sama dengan seluruh buku
-- ini: credit = uang masuk, debit = uang keluar.
--
--   Kurang  → debit GL Selisih Kasir. Uangnya memang tidak ada di laci.
--   Lebih   → credit GL Selisih Kasir, dan berhenti di situ.
--
-- Yang lebih tidak jadi tagihan. Tidak ada yang bisa ditagih dari uang
-- yang justru berlebih — yang perlu dilakukan menelusuri penjualan yang
-- belum diinput, dan itu pekerjaan Finance, bukan utang kasir.
create or replace function journal_cash_variance()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_gl record;
  v_selisih bigint := coalesce(new.difference, 0);
  v_saat timestamptz := coalesce(new.closed_at, now());
  v_nama text := coalesce(nullif(btrim(coalesce(new.employee_name, '')), ''),
                          split_part(new.employee_email, '@', 1));
begin
  -- Hanya saat shiftnya baru ditutup, dan hanya kalau ada selisihnya.
  if new.closed_at is null or old.closed_at is not null then
    return new;
  end if;
  if v_selisih = 0 then
    return new;
  end if;

  select * into v_gl from _gl_account_for(new.resto_id, 'cash_variance');
  if v_gl.gl_code is null or v_gl.gl_code = '' then
    -- GL-nya belum dipetakan. Shiftnya tetap ditutup — menahan
    -- penutupan shift karena pemetaan GL berarti kasir tidak bisa
    -- pulang gara-gara urusan pembukuan.
    return new;
  end if;

  insert into gl_journal_entries (
    resto_id, entry_date, entry_time, gl_code, gl_name,
    reference_type, reference_id, amount, entry_type, description
  ) values (
    new.resto_id,
    (v_saat at time zone 'Asia/Jakarta')::date,
    (v_saat at time zone 'Asia/Jakarta')::time,
    v_gl.gl_code, v_gl.gl_name, 'cash_variance', new.id::text,
    abs(v_selisih),
    case when v_selisih < 0 then 'debit' else 'credit' end,
    case when v_selisih < 0
      then 'Selisih kurang shift ' || v_nama
      else 'Selisih lebih shift ' || v_nama
    end
  );

  if v_selisih < 0 then
    insert into cash_variances (
      resto_id, shift_id, employee_email, employee_name, amount, note)
    values (
      new.resto_id, new.id, new.employee_email, new.employee_name,
      abs(v_selisih), new.note)
    on conflict (shift_id) do nothing;
  end if;

  return new;
end;
$$;

drop trigger if exists trg_journal_cash_variance on cashier_shifts;
create trigger trg_journal_cash_variance
  after update of closed_at on cashier_shifts
  for each row execute function journal_cash_variance();

-- ─────────────────────────────────────────────────────────────────────
-- Bayar Selisih
-- ─────────────────────────────────────────────────────────────────────
--
-- Kasir menyerahkan uang tunai sebesar kekurangannya, dan uang itu masuk
-- kembali ke laci. Karena itu jurnalnya credit: uang masuk, dan GL
-- Selisih Kasir kembali nol untuk tagihan itu.
--
-- Yang boleh menekan tombolnya hanya Owner, Finance, dan Admin. Kasir
-- melihat tagihannya, tapi tidak menutup tagihan atas namanya sendiri —
-- kalau boleh, angka yang menilai seseorang bisa dihapus oleh orang itu
-- juga.
create or replace function settle_cash_variance(
  p_id uuid,
  p_note text default null)
returns cash_variances
language plpgsql
security definer
set search_path = public
as $$
declare
  v_email text := auth.jwt() ->> 'email';
  v_row cash_variances;
  v_gl record;
  v_saat timestamptz := now();
  v_hasil cash_variances;
begin
  if v_email is null then
    raise exception 'Harus masuk dulu.';
  end if;

  select * into v_row from cash_variances where id = p_id;
  if v_row is null then
    raise exception 'Tagihan selisihnya tidak ditemukan.';
  end if;

  if not is_resto_employee(v_row.resto_id, array['owner', 'finance', 'admin']) then
    raise exception 'Hanya Owner, Finance, dan Admin yang boleh mencatat '
                    'pembayaran selisih.';
  end if;

  if v_row.status = 'settled' then
    raise exception 'Selisih ini sudah dilunasi.';
  end if;

  update cash_variances
     set status = 'settled',
         settled_at = v_saat,
         settled_by = v_email,
         settle_note = nullif(btrim(coalesce(p_note, '')), '')
   where id = p_id
  returning * into v_hasil;

  select * into v_gl from _gl_account_for(v_row.resto_id, 'cash_variance');
  if v_gl.gl_code is not null and v_gl.gl_code <> '' then
    insert into gl_journal_entries (
      resto_id, entry_date, entry_time, gl_code, gl_name,
      reference_type, reference_id, amount, entry_type, description
    ) values (
      v_row.resto_id,
      (v_saat at time zone 'Asia/Jakarta')::date,
      (v_saat at time zone 'Asia/Jakarta')::time,
      v_gl.gl_code, v_gl.gl_name, 'cash_variance', v_row.id::text,
      v_row.amount, 'credit',
      'Pelunasan selisih kasir ' ||
        coalesce(nullif(btrim(coalesce(v_row.employee_name, '')), ''),
                 split_part(v_row.employee_email, '@', 1))
    );
  end if;

  return v_hasil;
end;
$$;

grant execute on function settle_cash_variance(uuid, text) to authenticated;

-- ─────────────────────────────────────────────────────────────────────
-- Memeriksanya
-- ─────────────────────────────────────────────────────────────────────
--
--   -- Tagihan yang masih terbuka:
--   select employee_name, amount, created_at
--   from cash_variances where resto_id = '<resto_id>' and status = 'open';
--
--   -- Jurnalnya:
--   select entry_date, gl_name, entry_type, amount, description
--   from gl_journal_entries
--   where reference_type = 'cash_variance' order by entry_date desc;


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 57 dari 122 — cash_variance_lebih.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo — selisih lebih shift kasir jadi titipan yang ditelusuri.
--
-- Jalankan SETELAH cash_variance.sql. Aman diulang.
--
-- Sampai sekarang selisih lebih hanya dijurnal — kredit ke GL Selisih
-- Kasir — lalu berhenti di situ. Tidak ada baris kerjanya, tidak ada
-- yang menutupnya, dan kreditnya menumpuk di 2100003 selamanya.
--
-- Yang lebih berbahaya: Saldo Cash tidak menghitungnya sama sekali.
-- Uangnya ADA di laci, tapi angkanya tidak mengakui — jadi saat kasir
-- menyetorkan seluruh isi laci, setorannya melebihi saldo yang
-- tercatat dan lacinya jadi minus. Itu persis penyakit yang dulu
-- diperbaiki untuk sisi kurang.
--
-- Kenapa tidak langsung diakui pendapatan: selisih lebih paling sering
-- berarti penjualan yang belum diinput. Mengakuinya sebagai pendapatan
-- saat itu juga membuat angkanya terhitung dua kali begitu pesanannya
-- dimasukkan belakangan. Jadi ia dititipkan dulu di 2100003 — memang
-- range titipan, bukan pendapatan — sampai ada yang menelusurinya.

begin;

-- ─────────────────────────────────────────────────────────────────────
-- 1. Barisnya bisa berjenis kurang atau lebih
-- ─────────────────────────────────────────────────────────────────────
--
-- Baris yang sudah ada semuanya kurang: sampai commit ini, itu satu-
-- satunya jenis yang pernah dibuat.
alter table cash_variances
  add column if not exists kind text not null default 'kurang';

alter table cash_variances drop constraint if exists cash_variances_kind_check;
alter table cash_variances add constraint cash_variances_kind_check
  check (kind in ('kurang', 'lebih'));

-- Bagaimana barisnya ditutup. Null selama masih terbuka.
--
--   dibayar         — kasir menyerahkan uang sebesar kekurangannya
--   input_penjualan — penjualan yang terlewat sudah dimasukkan, jadi
--                     uangnya sekarang ada penjelasannya
--   pendapatan      — ditelusuri dan tidak ketemu; diakui pendapatan
alter table cash_variances
  add column if not exists resolution text;

alter table cash_variances drop constraint if exists cash_variances_resolution_check;
alter table cash_variances add constraint cash_variances_resolution_check
  check (resolution is null
         or resolution in ('dibayar', 'input_penjualan', 'pendapatan'));

-- ─────────────────────────────────────────────────────────────────────
-- 2. GL Pendapatan Lain-lain
-- ─────────────────────────────────────────────────────────────────────
--
-- Dipakai hanya saat selisih lebih benar-benar tidak ketemu asalnya.
-- Nomornya di rangkaian 195xxxx bersama akun pemasukan lain, bukan
-- 21xxxxx — begitu diakui, ia memang pendapatan.
alter table gl_accounts drop constraint if exists gl_accounts_payment_method_check;
alter table gl_accounts add constraint gl_accounts_payment_method_check
  check (
    payment_method in
    ('cash', 'qris', 'qris_static', 'transfer', 'petty_cash',
     'income_aggregate', 'total_balance',
     'ppn', 'service', 'app_fee', 'suspense', 'suspense_petty', 'gateway_fee', 'discount',
     'subscription', 'subscription_discount', 'voucher', 'voucher_redeem',
     'capital', 'cash_variance', 'other_income',
     'cash_pickup', 'company_cash', 'company_bank', 'opening_balance'));

insert into gl_accounts (resto_id, payment_method, gl_code, gl_name)
select r.id, 'other_income', '1950009', 'GL Pendapatan Lain-lain'
from restaurants r
where not exists (
  select 1 from gl_accounts g
  where g.resto_id = r.id and g.payment_method = 'other_income'
);

-- ─────────────────────────────────────────────────────────────────────
-- 3. Selisih lebih ikut melahirkan barisnya
-- ─────────────────────────────────────────────────────────────────────
create or replace function journal_cash_variance()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_gl record;
  v_selisih bigint := coalesce(new.difference, 0);
  v_saat timestamptz := coalesce(new.closed_at, now());
  v_nama text := coalesce(nullif(btrim(coalesce(new.employee_name, '')), ''),
                          split_part(new.employee_email, '@', 1));
begin
  if new.closed_at is null or old.closed_at is not null then
    return new;
  end if;
  if v_selisih = 0 then
    return new;
  end if;

  select * into v_gl from _gl_account_for(new.resto_id, 'cash_variance');
  if v_gl.gl_code is null or v_gl.gl_code = '' then
    -- GL-nya belum dipetakan. Shiftnya tetap ditutup — menahan
    -- penutupan shift karena pemetaan GL berarti kasir tidak bisa
    -- pulang gara-gara urusan pembukuan.
    return new;
  end if;

  insert into gl_journal_entries (
    resto_id, entry_date, entry_time, gl_code, gl_name,
    reference_type, reference_id, amount, entry_type, description
  ) values (
    new.resto_id,
    (v_saat at time zone 'Asia/Jakarta')::date,
    (v_saat at time zone 'Asia/Jakarta')::time,
    v_gl.gl_code, v_gl.gl_name, 'cash_variance', new.id::text,
    abs(v_selisih),
    case when v_selisih < 0 then 'debit' else 'credit' end,
    case when v_selisih < 0
      then 'Selisih kurang shift ' || v_nama
      else 'Selisih lebih shift ' || v_nama
    end
  );

  -- Keduanya melahirkan baris kerja sekarang. Yang kurang jadi tagihan
  -- atas nama kasirnya; yang lebih jadi titipan yang harus ditelusuri
  -- Finance. Yang membedakan hanya siapa yang menutup dan bagaimana.
  insert into cash_variances (
    resto_id, shift_id, employee_email, employee_name, amount, note, kind)
  values (
    new.resto_id, new.id, new.employee_email, new.employee_name,
    abs(v_selisih), new.note,
    case when v_selisih < 0 then 'kurang' else 'lebih' end)
  on conflict (shift_id) do nothing;

  return new;
end;
$$;

-- ─────────────────────────────────────────────────────────────────────
-- 4. Menelusuri selisih lebih
-- ─────────────────────────────────────────────────────────────────────
--
-- Dua jalan keluar, dan keduanya sama-sama mendebit GL Selisih Kasir
-- sebesar titipannya — titipannya memang dilepas.
--
--   input_penjualan  Penjualan yang terlewat sudah dimasukkan. Pesanan
--                    itu membawa jurnal pendapatannya sendiri, jadi di
--                    sini cukup melepas titipannya. Tidak ada kredit
--                    tandingan; kalau ada, pendapatannya terhitung dua
--                    kali — persis yang ingin dihindari.
--
--   pendapatan       Sudah ditelusuri dan tidak ketemu. Baru di sini
--                    uangnya diakui sebagai pendapatan lain-lain.
create or replace function resolve_cash_overage(
  p_id uuid,
  p_cara text,
  p_note text default null)
returns cash_variances
language plpgsql
security definer
set search_path = public
as $$
declare
  v_email text := auth.jwt() ->> 'email';
  v_row cash_variances;
  v_gl record;
  v_gl_income record;
  v_saat timestamptz := now();
  v_hasil cash_variances;
  v_nama text;
begin
  if v_email is null then
    raise exception 'Harus masuk dulu.';
  end if;

  if p_cara not in ('input_penjualan', 'pendapatan') then
    raise exception 'Cara penyelesaiannya tidak dikenali.';
  end if;

  select * into v_row from cash_variances where id = p_id;
  if v_row is null then
    raise exception 'Selisihnya tidak ditemukan.';
  end if;

  if v_row.kind <> 'lebih' then
    raise exception 'Ini selisih kurang; tutup lewat Bayar Selisih.';
  end if;

  -- Sengaja tanpa 'admin'. Yang memutuskan uang tak dikenal menjadi
  -- pendapatan adalah yang menanggung pembukuannya, dan admin merchant
  -- bukan pemegang buku.
  if not is_resto_employee(v_row.resto_id, array['owner', 'finance']) then
    raise exception 'Hanya Owner dan Finance yang boleh menyelesaikan '
                    'selisih lebih.';
  end if;

  if v_row.status = 'settled' then
    raise exception 'Selisih ini sudah diselesaikan.';
  end if;

  update cash_variances
     set status = 'settled',
         resolution = p_cara,
         settled_at = v_saat,
         settled_by = v_email,
         settle_note = nullif(btrim(coalesce(p_note, '')), '')
   where id = p_id
  returning * into v_hasil;

  v_nama := coalesce(nullif(btrim(coalesce(v_row.employee_name, '')), ''),
                     split_part(v_row.employee_email, '@', 1));

  select * into v_gl from _gl_account_for(v_row.resto_id, 'cash_variance');
  if v_gl.gl_code is not null and v_gl.gl_code <> '' then
    insert into gl_journal_entries (
      resto_id, entry_date, entry_time, gl_code, gl_name,
      reference_type, reference_id, amount, entry_type, description
    ) values (
      v_row.resto_id,
      (v_saat at time zone 'Asia/Jakarta')::date,
      (v_saat at time zone 'Asia/Jakarta')::time,
      v_gl.gl_code, v_gl.gl_name, 'cash_variance', v_row.id::text,
      v_row.amount, 'debit',
      case when p_cara = 'input_penjualan'
        then 'Selisih lebih shift ' || v_nama || ' - penjualannya sudah diinput'
        else 'Selisih lebih shift ' || v_nama || ' - diakui pendapatan'
      end
    );
  end if;

  if p_cara = 'pendapatan' then
    select * into v_gl_income from _gl_account_for(v_row.resto_id, 'other_income');
    if v_gl_income.gl_code is not null and v_gl_income.gl_code <> '' then
      insert into gl_journal_entries (
        resto_id, entry_date, entry_time, gl_code, gl_name,
        reference_type, reference_id, amount, entry_type, description
      ) values (
        v_row.resto_id,
        (v_saat at time zone 'Asia/Jakarta')::date,
        (v_saat at time zone 'Asia/Jakarta')::time,
        v_gl_income.gl_code, v_gl_income.gl_name,
        'cash_variance', v_row.id::text,
        v_row.amount, 'credit',
        'Selisih lebih shift ' || v_nama || ' yang tidak ditemukan asalnya'
      );
    end if;
  end if;

  return v_hasil;
end;
$$;



-- ─────────────────────────────────────────────────────────────────────
-- 5. Selisih kurang bisa dibayar tunai atau transfer
-- ─────────────────────────────────────────────────────────────────────
--
-- Bedanya bukan soal pencatatan saja: uangnya mendarat di tempat yang
-- berbeda.
--
-- Dibayar tunai, lembarannya kembali ke laci dan Saldo Cash pulih.
-- Ditransfer, lacinya TETAP kurang selamanya — uang yang hilang dari
-- laci tidak pernah kembali ke sana — dan yang bertambah rekening
-- merchant. Menyamakan keduanya membuat Saldo Cash mengaku punya uang
-- yang tidak ada di laci mana pun.
-- Tanda tangan lamanya dilepas, bukan dibiarkan berdampingan.
--
-- `create or replace` dengan daftar parameter berbeda tidak mengganti
-- apa pun — ia membuat fungsi kedua. Panggilan dua argumen akan tetap
-- mendarat di yang lama, yang tidak mengisi settle_method sama sekali,
-- dan selisih yang dibayar transfer akan tercatat seolah tunai.
drop function if exists settle_cash_variance(uuid, text);

alter table cash_variances
  add column if not exists settle_method text;

alter table cash_variances drop constraint if exists cash_variances_settle_method_check;
alter table cash_variances add constraint cash_variances_settle_method_check
  check (settle_method is null or settle_method in ('cash', 'transfer'));

create or replace function settle_cash_variance(
  p_id uuid,
  p_note text default null,
  p_method text default 'cash')
returns cash_variances
language plpgsql
security definer
set search_path = public
as $$
declare
  v_email text := auth.jwt() ->> 'email';
  v_row cash_variances;
  v_gl record;
  v_saat timestamptz := now();
  v_hasil cash_variances;
  v_cara text := coalesce(nullif(btrim(coalesce(p_method, '')), ''), 'cash');
begin
  if v_email is null then
    raise exception 'Harus masuk dulu.';
  end if;

  if v_cara not in ('cash', 'transfer') then
    raise exception 'Cara pembayarannya tidak dikenali.';
  end if;

  select * into v_row from cash_variances where id = p_id;
  if v_row is null then
    raise exception 'Tagihan selisihnya tidak ditemukan.';
  end if;

  if v_row.kind <> 'kurang' then
    raise exception 'Selisih lebih tidak dibayar; telusuri lewat '
                    'resolve_cash_overage.';
  end if;

  if not is_resto_employee(v_row.resto_id, array['owner', 'finance', 'admin']) then
    raise exception 'Hanya Owner, Finance, dan Admin yang boleh mencatat '
                    'pembayaran selisih.';
  end if;

  if v_row.status = 'settled' then
    raise exception 'Selisih ini sudah dilunasi.';
  end if;

  update cash_variances
     set status = 'settled',
         resolution = 'dibayar',
         settle_method = v_cara,
         settled_at = v_saat,
         settled_by = v_email,
         settle_note = nullif(btrim(coalesce(p_note, '')), '')
   where id = p_id
  returning * into v_hasil;

  select * into v_gl from _gl_account_for(v_row.resto_id, 'cash_variance');
  if v_gl.gl_code is not null and v_gl.gl_code <> '' then
    insert into gl_journal_entries (
      resto_id, entry_date, entry_time, gl_code, gl_name,
      reference_type, reference_id, amount, entry_type, description
    ) values (
      v_row.resto_id,
      (v_saat at time zone 'Asia/Jakarta')::date,
      (v_saat at time zone 'Asia/Jakarta')::time,
      v_gl.gl_code, v_gl.gl_name, 'cash_variance', v_row.id::text,
      v_row.amount, 'credit',
      'Pelunasan selisih kasir ' ||
        coalesce(nullif(btrim(coalesce(v_row.employee_name, '')), ''),
                 split_part(v_row.employee_email, '@', 1)) ||
        case when v_cara = 'transfer' then ' (transfer)' else ' (tunai)' end
    );
  end if;

  return v_hasil;
end;
$$;

commit;


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 58 dari 122 — backfill_selisih_lebih.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo — melahirkan baris kerja untuk selisih lebih yang terlanjur
-- ditutup sebelum cash_variance_lebih.sql dipasang.
--
-- Jalankan SETELAH cash_variance_lebih.sql. Aman diulang.
--
-- Sampai commit itu, trigger penutup shift hanya membuat baris
-- `cash_variances` untuk selisih KURANG. Shift yang lacinya lebih tetap
-- dijurnal — kreditnya ada di 2100003 — tapi tidak punya baris yang
-- bisa ditelusuri, jadi layar Shift Kasir tidak menampilkannya dan
-- Finance tidak punya tombol untuk menutupnya.
--
-- Yang diperbaiki di sini HANYA baris kerjanya. Jurnalnya sengaja tidak
-- disentuh: ia sudah benar dan sudah ada. Menulis ulang jurnal yang
-- sudah tercatat berarti menghitung uang yang sama dua kali.

begin;

insert into cash_variances (
  resto_id, shift_id, employee_email, employee_name,
  amount, note, kind, created_at)
select
  s.resto_id,
  s.id,
  s.employee_email,
  s.employee_name,
  s.difference,
  s.note,
  'lebih',
  coalesce(s.closed_at, now())
from cashier_shifts s
where s.closed_at is not null
  and coalesce(s.difference, 0) > 0
on conflict (shift_id) do nothing;

commit;

-- Sesudahnya, untuk melihat apa saja yang baru lahir:
--
--   select v.created_at, v.employee_name, v.amount, v.status
--   from cash_variances v
--   where v.kind = 'lebih' and v.status = 'open'
--   order by v.created_at desc;


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 59 dari 122 — buka_shift_terkunci.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo — siapa yang boleh membuka shift, dan kapan dia belum boleh.
--
-- Jalankan SETELAH cashier_shift.sql dan cash_variance_lebih.sql.
-- Aman diulang.
--
-- Dua perubahan, keduanya di `open_shift`:
--
-- 1. Finance tidak lagi boleh membuka shift. Finance memeriksa uang;
--    yang memegang laci adalah Kasir. Orang yang memegang laci sekaligus
--    memeriksa selisihnya sendiri membuat pemeriksaannya tidak berarti.
--    Membaca riwayat dan menutup selisih tetap boleh — yang dicabut
--    hanya membuka lacinya.
--
-- 2. Yang masih punya selisih kurang belum boleh membuka shift lagi.
--    Selisih kurang adalah uang merchant yang ada pada orangnya. Selama
--    belum dilunasi, menyerahkan laci berikutnya berarti menumpuk
--    tanggungan di atas tanggungan.
--
--    Selisih LEBIH tidak menahan siapa pun. Uangnya ada di laci, bukan
--    di tangan kasirnya, dan yang menelusurinya Finance — menahan kasir
--    karena pekerjaan orang lain belum selesai adalah menghukum orang
--    yang tidak melakukan apa-apa.

begin;

create or replace function open_shift(p_resto_id uuid, p_opening_cash bigint)
returns cashier_shifts
language plpgsql
security definer
set search_path = public
as $$
declare
  v_email text := auth.jwt() ->> 'email';
  v_nama text;
  v_row cashier_shifts;
  v_utang bigint;
begin
  if v_email is null then
    raise exception 'Harus masuk dulu.';
  end if;

  if not is_resto_employee(p_resto_id,
        array['owner', 'admin', 'kasir']) then
    raise exception 'Tidak berhak membuka shift di merchant ini.';
  end if;

  if p_opening_cash is null or p_opening_cash < 0 then
    raise exception 'Modal awal tidak boleh minus.';
  end if;

  -- Tanggungannya sendiri, bukan tanggungan merchant. Kasir lain yang
  -- belum melunasi selisihnya bukan urusan orang ini.
  select coalesce(sum(v.amount), 0) into v_utang
  from cash_variances v
  where v.resto_id = p_resto_id
    and v.employee_email = v_email
    and v.kind = 'kurang'
    and v.status = 'open';

  if v_utang > 0 then
    raise exception
      'Masih ada selisih kurang Rp % yang belum dilunasi. '
      'Lunasi dulu sebelum membuka shift baru.',
      to_char(v_utang, 'FM999G999G999G999');
  end if;

  -- Diperiksa lebih dulu supaya pesannya bisa dibaca orang. Tanpa ini
  -- yang muncul adalah galat unique index — benar, tapi tidak memberi
  -- tahu apa pun kepada kasir yang sedang berdiri di depan antrean.
  if exists (
    select 1 from cashier_shifts s
    where s.resto_id = p_resto_id and s.closed_at is null
  ) then
    raise exception 'Masih ada shift yang belum ditutup di merchant ini.';
  end if;

  select e.name into v_nama
  from employees e
  where e.email = v_email and e.resto_id = p_resto_id
  limit 1;

  insert into cashier_shifts (
    resto_id, employee_email, employee_name, opening_cash)
  values (p_resto_id, v_email, v_nama, p_opening_cash)
  returning * into v_row;

  return v_row;
end;
$$;

commit;


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 60 dari 122 — perbaiki_deskripsi_jurnal.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo - membetulkan deskripsi jurnal yang huruf pisahnya rusak.
--
-- Jalankan SETELAH cash_variance_lebih.sql. Aman diulang.
--
-- Sebabnya bukan di database dan bukan di aplikasi: berkas SQL-nya
-- disalin ke papan klip lewat `pbcopy` di terminal yang LC_CTYPE-nya
-- "C". Dalam keadaan itu pbcopy membaca masukannya sebagai MacRoman,
-- bukan UTF-8, jadi tiga byte tanda pisah panjang (E2 80 94) berubah
-- jadi tiga huruf terpisah sebelum sempat ditempel ke SQL Editor.
-- Yang tersimpan di fungsinya, dan ikut tertulis ke tiap baris jurnal
-- yang dilahirkannya, adalah tiga huruf itu.
--
-- Dua hal diperbaiki: fungsinya ditulis ulang, dan baris jurnal yang
-- terlanjur lahir dibetulkan teksnya.
--
-- Deskripsi yang tersimpan sekarang memakai tanda hubung biasa. Bukan
-- karena tanda pisah panjang itu salah, tapi karena teks yang harus
-- melewati papan klip, editor, dan penyalinan orang tidak sepantasnya
-- bergantung pada satu huruf yang tidak selamat di semua jalur itu.

begin;

create or replace function resolve_cash_overage(
  p_id uuid,
  p_cara text,
  p_note text default null)
returns cash_variances
language plpgsql
security definer
set search_path = public
as $$
declare
  v_email text := auth.jwt() ->> 'email';
  v_row cash_variances;
  v_gl record;
  v_gl_income record;
  v_saat timestamptz := now();
  v_hasil cash_variances;
  v_nama text;
begin
  if v_email is null then
    raise exception 'Harus masuk dulu.';
  end if;

  if p_cara not in ('input_penjualan', 'pendapatan') then
    raise exception 'Cara penyelesaiannya tidak dikenali.';
  end if;

  select * into v_row from cash_variances where id = p_id;
  if v_row is null then
    raise exception 'Selisihnya tidak ditemukan.';
  end if;

  if v_row.kind <> 'lebih' then
    raise exception 'Ini selisih kurang; tutup lewat Bayar Selisih.';
  end if;

  -- Sengaja tanpa 'admin'. Yang memutuskan uang tak dikenal menjadi
  -- pendapatan adalah yang menanggung pembukuannya, dan admin merchant
  -- bukan pemegang buku.
  if not is_resto_employee(v_row.resto_id, array['owner', 'finance']) then
    raise exception 'Hanya Owner dan Finance yang boleh menyelesaikan '
                    'selisih lebih.';
  end if;

  if v_row.status = 'settled' then
    raise exception 'Selisih ini sudah diselesaikan.';
  end if;

  update cash_variances
     set status = 'settled',
         resolution = p_cara,
         settled_at = v_saat,
         settled_by = v_email,
         settle_note = nullif(btrim(coalesce(p_note, '')), '')
   where id = p_id
  returning * into v_hasil;

  v_nama := coalesce(nullif(btrim(coalesce(v_row.employee_name, '')), ''),
                     split_part(v_row.employee_email, '@', 1));

  select * into v_gl from _gl_account_for(v_row.resto_id, 'cash_variance');
  if v_gl.gl_code is not null and v_gl.gl_code <> '' then
    insert into gl_journal_entries (
      resto_id, entry_date, entry_time, gl_code, gl_name,
      reference_type, reference_id, amount, entry_type, description
    ) values (
      v_row.resto_id,
      (v_saat at time zone 'Asia/Jakarta')::date,
      (v_saat at time zone 'Asia/Jakarta')::time,
      v_gl.gl_code, v_gl.gl_name, 'cash_variance', v_row.id::text,
      v_row.amount, 'debit',
      case when p_cara = 'input_penjualan'
        then 'Selisih lebih shift ' || v_nama || ' - penjualannya sudah diinput'
        else 'Selisih lebih shift ' || v_nama || ' - diakui pendapatan'
      end
    );
  end if;

  if p_cara = 'pendapatan' then
    select * into v_gl_income from _gl_account_for(v_row.resto_id, 'other_income');
    if v_gl_income.gl_code is not null and v_gl_income.gl_code <> '' then
      insert into gl_journal_entries (
        resto_id, entry_date, entry_time, gl_code, gl_name,
        reference_type, reference_id, amount, entry_type, description
      ) values (
        v_row.resto_id,
        (v_saat at time zone 'Asia/Jakarta')::date,
        (v_saat at time zone 'Asia/Jakarta')::time,
        v_gl_income.gl_code, v_gl_income.gl_name,
        'cash_variance', v_row.id::text,
        v_row.amount, 'credit',
        'Selisih lebih shift ' || v_nama || ' yang tidak ditemukan asalnya'
      );
    end if;
  end if;

  return v_hasil;
end;
$$;

-- Baris jurnal yang terlanjur lahir dengan huruf rusaknya.
--
-- Diperbaiki, bukan dihapus: nominal dan jurnalnya sendiri sudah benar,
-- dan menghapus baris jurnal demi kesalahan pengetikan berarti menukar
-- cacat tampilan dengan cacat pembukuan.
-- Huruf rusaknya ditulis sebagai titik kode, bukan diketik apa adanya.
--
-- Berkas ini sendiri harus melewati papan klip dan editor yang sama
-- yang merusak aslinya. Sebuah pola pencarian yang ikut rusak di jalan
-- tidak akan cocok dengan apa pun, dan perbaikannya diam-diam tidak
-- mengerjakan apa-apa sambil melapor berhasil.
--
-- U+201A U+00C4 U+00EE - bentuk MacRoman dari tanda pisah panjang UTF-8.
update gl_journal_entries
   set description = replace(description, U&'\201A\00C4\00EE', '-')
 where description like '%' || U&'\201A\00C4\00EE' || '%';

commit;


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 61 dari 122 — stok_terkunci.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo - stok yang benar-benar menahan pesanan.
--
-- Jalankan SETELAH product_out_of_stock.sql. Aman diulang.
--
-- Sampai sekarang angka stok tidak menahan apa pun. Tiga orang yang
-- memesan barang terakhir secara bersamaan ketiganya berhasil, dan
-- `greatest(stock - qty, 0)` di decrement_stock justru menyembunyikan
-- kelebihannya: angkanya berhenti di 0, bukan turun ke -2, jadi tidak
-- ada satu pun jejak bahwa kelebihan pesanan pernah terjadi. Dapur baru
-- mengetahuinya saat menyiapkan pesanan kedua.
--
-- Dua hal yang diperbaiki di sini, dan keduanya harus ada bersamaan:
--
--   1. Stok diambil SEBELUM pesanannya dibuat, dan pengambilannya bisa
--      GAGAL. Yang tercepat menang; sisanya ditolak dengan menyebut
--      nama barangnya.
--
--   2. Produk yang stoknya menyentuh nol otomatis ditandai habis, jadi
--      ia langsung hilang dari menu tanpa menunggu resto menandainya.
--
-- Yang sengaja TIDAK berubah: produk yang stoknya `null` tidak dihitung
-- sama sekali dan tidak pernah ditolak. Itu seluruh alasan angka stok
-- dilepas dulu — nasi goreng tidak punya "sisa 7 porsi", dan resto yang
-- tidak menghitung tidak boleh kehilangan penjualan karenanya.

begin;

-- ─────────────────────────────────────────────────────────────────────
-- 1. Mengambil stok, dan boleh menolak
-- ─────────────────────────────────────────────────────────────────────
--
-- p_items: jsonb array berisi {"productId": "...", "quantity": n}.
-- Bentuknya sengaja sama persis dengan `orders.items`, supaya
-- pengembaliannya nanti bisa membaca baris pesanannya apa adanya.
--
-- Semua atau tidak sama sekali. Pesanan berisi lima barang yang satu di
-- antaranya habis tidak boleh masuk separuh: yang lain sudah dipotong
-- stoknya untuk pesanan yang tidak pernah ada.
create or replace function ambil_stok(p_resto_id uuid, p_items jsonb)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_item record;
  v_kena int;
  v_nama text;
begin
  -- Diurutkan menurut id, dan itu bukan kerapian.
  --
  -- Dua pesanan yang memuat barang yang sama dalam urutan berbeda saling
  -- mengunci baris yang sedang ditunggu lawannya, dan Postgres memutus
  -- salah satunya sebagai deadlock. Urutan yang sama untuk semua orang
  -- membuat keadaan itu tidak bisa terbentuk.
  for v_item in
    select (e ->> 'productId') as id,
           sum((e ->> 'quantity')::int) as qty
    from jsonb_array_elements(p_items) e
    group by 1
    order by 1
  loop
    -- Dijumlahkan lebih dulu lewat group by: satu produk kini boleh
    -- menempati beberapa baris pesanan (pedas dan tidak pedas), dan
    -- memeriksanya baris per baris meloloskan dua kali satu porsi
    -- terakhir.
    update products
       set stock = case when stock is null then null else stock - v_item.qty end,
           -- Menyentuh nol berarti habis, tanpa menunggu resto
           -- menandainya. Yang stoknya null tidak tersentuh.
           out_of_stock = case
             when stock is not null and stock - v_item.qty <= 0 then true
             else out_of_stock
           end
     where id = v_item.id
       and resto_id = p_resto_id
       and out_of_stock = false
       and (stock is null or stock >= v_item.qty);

    get diagnostics v_kena = row_count;

    if v_kena = 0 then
      -- Namanya dicari terpisah supaya pesannya bisa dibaca orang yang
      -- sedang memegang HP-nya, bukan berisi id yang tidak berarti
      -- apa-apa baginya.
      select name into v_nama from products where id = v_item.id;
      raise exception '% sudah habis. Hapus dari keranjang lalu pesan lagi.',
        coalesce(v_nama, 'Salah satu barang');
    end if;
  end loop;
end;
$$;

grant execute on function ambil_stok(text, jsonb) to anon, authenticated;

-- ─────────────────────────────────────────────────────────────────────
-- 2. Mengembalikan stok
-- ─────────────────────────────────────────────────────────────────────
--
-- Tanpa ini fiturnya justru merugikan: pesanan yang dibatalkan atau
-- hangus membawa stoknya ikut hilang, dan setelah beberapa hari resto
-- tidak bisa menjual barang yang sebenarnya ada di rak. Menahan
-- pesanan hanya benar kalau yang ditahan bisa dilepas lagi.
--
-- Penandaan habis ikut dicabut kalau stoknya kembali di atas nol —
-- karena penandaan itu tadi dipasang mesin, bukan orang.
create or replace function kembalikan_stok(p_resto_id uuid, p_items jsonb)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_item record;
begin
  for v_item in
    select (e ->> 'productId') as id,
           sum((e ->> 'quantity')::int) as qty
    from jsonb_array_elements(p_items) e
    group by 1
    order by 1
  loop
    update products
       set stock = case when stock is null then null else stock + v_item.qty end,
           out_of_stock = case
             when stock is not null and stock + v_item.qty > 0 then false
             else out_of_stock
           end
     where id = v_item.id
       and resto_id = p_resto_id;
  end loop;
end;
$$;

grant execute on function kembalikan_stok(text, jsonb) to anon, authenticated;

commit;

-- ─────────────────────────────────────────────────────────────────────
-- 3. Yang batal dan yang hangus mengembalikan stoknya
-- ─────────────────────────────────────────────────────────────────────
--
-- Badan kedua fungsi ini disalin apa adanya dari berkas aslinya, dan
-- yang ditambahkan cuma satu baris pengembalian stok. Ditulis ulang dari
-- ingatan, pemeriksaan kepemilikan di cancel_my_order nyaris ikut hilang
-- — dan tanpa pemeriksaan itu, nomor pesanan yang terbaca dari struk
-- orang lain sudah cukup untuk membatalkan pesanannya.
--
-- Tanda tangannya juga harus persis sama. `create or replace` dengan
-- daftar parameter yang berbeda tidak mengganti apa pun: ia membuat
-- fungsi KEDUA, dan yang dipanggil aplikasi tetap yang lama.

begin;

create or replace function cancel_my_order(
  p_order_id uuid,
  p_session_id text default null,
  p_email text default null
)
returns text
language plpgsql
security definer
set search_path = public
as $$
declare
  v_order orders%rowtype;
begin
  select * into v_order from orders where id = p_order_id;
  if not found then
    return 'Pesanan tidak ditemukan.';
  end if;

  -- Miliknya sendiri. Pelanggan yang login dikenali dari emailnya, tamu
  -- dari session id yang tersimpan di HP-nya. Tanpa pemeriksaan ini,
  -- nomor pesanan yang terbaca dari struk orang lain sudah cukup untuk
  -- membatalkan pesanannya.
  if not (
    (p_email is not null and v_order.customer_label = p_email)
    or (p_session_id is not null and v_order.session_id = p_session_id)
  ) then
    return 'Pesanan ini bukan milikmu.';
  end if;

  if v_order.source <> 'customer' then
    return 'Pesanan yang diinput kasir dibatalkan lewat kasir.';
  end if;

  if v_order.payment_status = 'paid' then
    return 'Pesanan sudah dibayar. Hubungi kasir untuk pembatalan.';
  end if;

  if v_order.payment_status <> 'pending' then
    return 'Pesanan ini sudah tidak aktif.';
  end if;

  -- Dapur sudah mulai memasak berarti bahannya sudah terpakai.
  -- Membatalkannya sepihak dari HP memindahkan kerugiannya ke resto,
  -- dan yang menanggungnya bukan pihak yang membuat keputusannya.
  if v_order.kitchen_status <> 'waiting' then
    return 'Pesanan sudah mulai dimasak. Hubungi kasir kalau mau batal.';
  end if;

  update orders set payment_status = 'cancelled' where id = p_order_id;

  -- Stoknya kembali ke rak, di dalam transaksi yang sama dengan
  -- pembatalannya. Pesanan yang batal tapi stoknya tidak kembali adalah
  -- barang yang hilang dari penjualan tanpa pernah terjual.
  perform kembalikan_stok(v_order.resto_id, v_order.items);

  return null;
end;
$$;

grant execute on function cancel_my_order(uuid, text, text) to anon, authenticated;

-- Pesanan tunai yang lewat tenggang 30 menit. Alasannya sama persis
-- dengan pembatalan: yang tidak jadi terjual harus kembali bisa dijual.
create or replace function expire_unpaid_cash_orders()
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
  v_count integer;
  v_baris record;
begin
  v_count := 0;
  for v_baris in
    update orders
    set payment_status = 'expired'
    where payment_status = 'pending'
      and source = 'customer'
      -- Hanya yang tunai. Pesanan QRIS punya tenggangnya sendiri di sisi
      -- penyedia pembayaran, dan membatalkannya dari sini berarti
      -- membatalkan pesanan yang uangnya mungkin sedang dalam perjalanan.
      and _normalize_payment_method(source, payment_method) = 'cash'
      and created_at <= now() - interval '30 minutes'
    returning resto_id, items
  loop
    perform kembalikan_stok(v_baris.resto_id, v_baris.items);
    v_count := v_count + 1;
  end loop;
  return v_count;
end;
$$;

commit;


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 62 dari 122 — foto_menu_storage.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo - foto menu pindah dari kolom tabel ke Storage.
--
-- Aman dijalankan berulang kali.
--
-- Sekarang foto menu tersimpan sebagai `products.photo_base64`, dan itu
-- menempati dua kuota termahal sekaligus:
--
--   1. Ukuran database. Di paket Free jatahnya 500 MB - yang paling
--      sempit dari semua kuota yang ada - sementara file storage
--      jatahnya 1 GB. Foto adalah hal yang paling tidak pantas
--      menempati ruang termahal yang dimiliki proyek ini.
--
--   2. Egress, berulang-ulang. Dan ini yang menentukan: aliran realtime
--      Supabase tidak bisa memilih kolom - `.stream()` selalu mengambil
--      seluruh baris, dan payload perubahannya juga baris utuh. Jadi
--      selama base64 masih ada di sana, tiap foto terkirim ulang tiap
--      kali seorang pelanggan membuka menu, DAN tiap kali satu produk
--      berubah. Menandai satu barang habis mengirim ulang seluruh album
--      ke setiap orang yang sedang membuka menu.
--
-- Foto di Storage disajikan lewat CDN dan masuk hitungan "cached
-- egress" - jatah terpisah, dan tarif kelebihannya sepertiga dari
-- egress biasa.
--
-- Yang TIDAK dikerjakan berkas ini: memindahkan fotonya. Isi berkas
-- tidak bisa diunggah lewat SQL. Pemindahannya dijalankan dari aplikasi,
-- lewat tombol di Kelola Produk, supaya kemajuannya terlihat dan
-- kegagalannya bisa diulang per produk.

begin;

-- Tautan foto di Storage. Null berarti produk ini belum dipindahkan -
-- dan selama itu, `photo_base64`-nya yang dipakai.
alter table products
  add column if not exists photo_url text;

commit;

-- ─────────────────────────────────────────────────────────────────────
-- Ember penyimpanannya
-- ─────────────────────────────────────────────────────────────────────
--
-- Publik dibaca siapa saja, dan itu memang yang diinginkan: menu dibuka
-- pelanggan yang belum tentu punya akun, termasuk lewat pemindaian QR
-- meja tanpa memasang aplikasi. Yang publik hanya membacanya - menulis
-- tetap dijaga policy di bawah.

insert into storage.buckets (id, name, public)
values ('menu-foto', 'menu-foto', true)
on conflict (id) do update set public = true;

-- Nama berkasnya berbentuk `<resto_id>/<product_id>.jpg`, dan segmen
-- pertama itu yang dipakai policy untuk menentukan siapa boleh menulis.
-- Tanpa itu, karyawan resto mana pun bisa menimpa foto menu resto lain.

-- Policy SELECT yang terbuka untuk semua sengaja TIDAK dipasang.
--
-- Ember ini publik, dan gambarnya dibaca lewat URL publiknya — jalur itu
-- tidak melewati RLS sama sekali, jadi pelanggan tetap melihat menunya
-- tanpa policy apa pun di sini.
--
-- Yang diberikan policy SELECT justru hal lain: kemampuan MENDAFTAR isi
-- ember. Dengan itu siapa pun bisa meminta daftar seluruh berkas, dan
-- karena namanya `<resto_id>/<product_id>.jpg`, daftar itu membocorkan
-- seluruh id resto dan id produk yang pernah punya foto. Tidak ada yang
-- membutuhkannya: aplikasi ini hanya mengunggah, menyusun URL, dan
-- menghapus — tidak pernah mendaftar.
--
-- Yang tersisa dibatasi ke karyawan restonya sendiri. Layanan Storage
-- membaca baris objeknya saat menimpa berkas yang sudah ada, jadi
-- mencabut SELECT sepenuhnya bisa mematahkan penggantian foto.
drop policy if exists "menu-foto: baca publik" on storage.objects;

drop policy if exists "menu-foto: baca karyawan" on storage.objects;
create policy "menu-foto: baca karyawan" on storage.objects
  for select using (
    bucket_id = 'menu-foto'
    and public.is_resto_employee((storage.foldername(name))[1],
                                 array['owner', 'admin'])
  );

drop policy if exists "menu-foto: tulis karyawan" on storage.objects;
create policy "menu-foto: tulis karyawan" on storage.objects
  for insert with check (
    bucket_id = 'menu-foto'
    -- Disebut lengkap dengan skemanya. Policy pada storage.objects
    -- tidak dijalankan PostgREST melainkan layanan Storage, yang
    -- menyambung dengan search_path-nya sendiri — dan nama tanpa skema
    -- di sana bisa tidak ditemukan. Galatnya baru muncul saat seseorang
    -- benar-benar mengunggah, bukan saat policy-nya dibuat.
    and public.is_resto_employee((storage.foldername(name))[1],
                                 array['owner', 'admin'])
  );

drop policy if exists "menu-foto: ubah karyawan" on storage.objects;
create policy "menu-foto: ubah karyawan" on storage.objects
  for update using (
    bucket_id = 'menu-foto'
    -- Disebut lengkap dengan skemanya. Policy pada storage.objects
    -- tidak dijalankan PostgREST melainkan layanan Storage, yang
    -- menyambung dengan search_path-nya sendiri — dan nama tanpa skema
    -- di sana bisa tidak ditemukan. Galatnya baru muncul saat seseorang
    -- benar-benar mengunggah, bukan saat policy-nya dibuat.
    and public.is_resto_employee((storage.foldername(name))[1],
                                 array['owner', 'admin'])
  );

drop policy if exists "menu-foto: hapus karyawan" on storage.objects;
create policy "menu-foto: hapus karyawan" on storage.objects
  for delete using (
    bucket_id = 'menu-foto'
    -- Disebut lengkap dengan skemanya. Policy pada storage.objects
    -- tidak dijalankan PostgREST melainkan layanan Storage, yang
    -- menyambung dengan search_path-nya sendiri — dan nama tanpa skema
    -- di sana bisa tidak ditemukan. Galatnya baru muncul saat seseorang
    -- benar-benar mengunggah, bukan saat policy-nya dibuat.
    and public.is_resto_employee((storage.foldername(name))[1],
                                 array['owner', 'admin'])
  );

-- ─────────────────────────────────────────────────────────────────────
-- Sesudah semua foto pindah
-- ─────────────────────────────────────────────────────────────────────
--
-- Kolom base64-nya sengaja TIDAK dikosongkan di sini.
--
-- Aplikasi versi lama yang masih terpasang di HP orang membaca
-- `photo_base64`, dan tidak tahu apa-apa tentang `photo_url`. Mengosongkan
-- kolomnya hari ini membuat menu mereka kehilangan seluruh gambarnya
-- sampai mereka memperbarui aplikasinya - dan sebagian tidak akan
-- memperbarui selama berminggu-minggu.
--
-- Jalankan perintah di bawah HANYA setelah pemindahannya selesai dan
-- versi barunya sudah tersebar. Sebelum itu dijalankan, ukuran database
-- dan beban egress-nya belum berkurang: yang mengurangi bukan adanya
-- photo_url, melainkan hilangnya base64 dari barisnya.
--
--   update products set photo_base64 = null
--    where photo_url is not null and photo_base64 is not null;
--
-- Periksa dulu berapa yang belum pindah, dan jangan kosongkan kalau
-- angkanya belum nol:
--
--   select count(*) filter (where photo_url is null and photo_base64 is not null)
--            as belum_pindah,
--          count(*) filter (where photo_url is not null) as sudah_pindah
--     from products;


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 63 dari 122 — saldo_cash_pembanding.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo - buka dan tutup shift dibandingkan dengan Saldo Cash.
--
-- Jalankan SETELAH cash_variance_lebih.sql. Aman diulang.
--
-- Sampai sekarang ada dua angka berbeda yang sama-sama mengaku menyebut
-- "yang seharusnya ada di laci":
--
--   Saldo Cash       - dihitung dari seluruh pemasukan tunai merchant,
--                      dikurangi setoran, petty cash, dan selisih kurang
--                      yang belum dibayar, ditambah selisih lebih yang
--                      uangnya masih di laci. Ini yang dipercaya
--                      pembukuan.
--
--   shift_expected   - dimulai dari `opening_cash` yang DIKETIK kasir,
--                      lalu ditambah penjualan sepanjang shift itu saja.
--
-- Keduanya berpisah sejak kasir pertama mengetik modal awal yang berbeda
-- dari isi laci menurut pembukuan, dan setelah itu tidak pernah bertemu
-- lagi: tiap shift berikutnya membangun perkiraannya di atas angka
-- ketikan sebelumnya, bukan di atas pembukuan. Selisih yang sudah
-- tercatat pun tidak pernah ikut diperhitungkan.
--
-- Sekarang keduanya memakai angka yang sama.
--
-- Rumus di bawah harus sama persis dengan cashOnHand() di
-- lib/utils/cash_balance.dart. Dua tempat yang menghitung hal yang sama
-- dengan kode masing-masing akan berpisah pada perubahan berikutnya -
-- itu sudah terjadi dua kali di aplikasi ini, dan keduanya baru
-- ketahuan setelah angkanya dipakai orang.

begin;

create or replace function saldo_cash_laci(p_resto_id uuid)
returns bigint
language sql
stable
security definer
set search_path = public
as $$
  select
    -- Seluruh pemasukan tunai merchant, sejak awal. Bukan sepanjang
    -- shift: yang ditanyakan adalah berapa lembar yang seharusnya ada di
    -- laci sekarang, dan laci tidak dikosongkan tiap ganti shift.
    coalesce((
      select sum(o.total)
      from orders o
      where o.resto_id = p_resto_id
        and o.payment_status = 'paid'
        and o.payment_method = 'cash'
    ), 0)

    -- Sudah keluar laci lewat setoran. Yang menunggu persetujuan ikut
    -- dihitung - fisiknya memang sudah tidak ada sejak diserahkan.
    - coalesce((
        select sum(d.amount)
        from cash_deposits d
        where d.resto_id = p_resto_id
          and d.status <> 'rejected'
      ), 0)

    -- Pindah ke petty cash.
    - coalesce((
        select sum(p.amount)
        from petty_cash_entries p
        where p.resto_id = p_resto_id
          and p.source = 'cash_withdrawal'
          and p.status <> 'rejected'
      ), 0)

    -- Selisih kurang yang uangnya tidak ada di laci.
    --
    -- Yang dibayar tunai berhenti dikurangkan - uangnya kembali ke laci.
    -- Yang dibayar TRANSFER tetap dikurangkan selamanya: uang yang
    -- hilang dari laci tidak pernah kembali ke laci, yang bertambah
    -- rekening merchant.
    - coalesce((
        select sum(v.amount)
        from cash_variances v
        where v.resto_id = p_resto_id
          and v.kind = 'kurang'
          and (v.status <> 'settled' or v.settle_method = 'transfer')
      ), 0)

    -- Selisih lebih yang uangnya masih di laci.
    --
    -- Ditambahkan karena uangnya memang ADA - itulah artinya berlebih.
    -- Yang berhenti dihitung cuma yang diselesaikan dengan
    -- 'input_penjualan': pesanan yang baru dimasukkan sudah membawa
    -- uangnya lewat pemasukan tunai di atas, dan menghitungnya lagi di
    -- sini berarti uang yang sama dua kali.
    --
    -- Yang diakui sebagai pendapatan TETAP dihitung: yang berubah cuma
    -- pengakuannya di pembukuan, lembarannya tidak ke mana-mana.
    + coalesce((
        select sum(v.amount)
        from cash_variances v
        where v.resto_id = p_resto_id
          and v.kind = 'lebih'
          and v.resolution is distinct from 'input_penjualan'
      ), 0);
$$;

grant execute on function saldo_cash_laci(text) to authenticated;

commit;

-- ─────────────────────────────────────────────────────────────────────
-- Tutup shift memakai Saldo Cash sebagai pembandingnya
-- ─────────────────────────────────────────────────────────────────────
--
-- Badannya disalin apa adanya dari cashier_shift.sql; yang berubah cuma
-- satu baris, dari shift_expected_cash ke saldo_cash_laci.
--
-- Akibat yang perlu disadari: `opening_cash` tidak lagi ikut menentukan
-- apa pun. Itu memang tujuannya - selama ia ikut, angka ketikan seorang
-- kasir jadi dasar perhitungan seluruh shift sesudahnya, dan pembukuan
-- tidak pernah bisa mengoreksinya.
--
-- shift_expected_cash sengaja tidak dihapus: ia masih dipakai layar
-- untuk menunjukkan perkiraan berjalan, dan membuang fungsi yang masih
-- dipanggil berarti menukar satu masalah dengan satu galat.

begin;

create or replace function close_shift(
  p_shift_id uuid,
  p_counted_cash bigint,
  p_note text default null)
returns cashier_shifts
language plpgsql
security definer
set search_path = public
as $$
declare
  v_email text := auth.jwt() ->> 'email';
  v_shift cashier_shifts;
  v_expected bigint;
  v_saat timestamptz := now();
  v_row cashier_shifts;
begin
  if v_email is null then
    raise exception 'Harus masuk dulu.';
  end if;

  select * into v_shift from cashier_shifts where id = p_shift_id;
  if v_shift is null then
    raise exception 'Shiftnya tidak ditemukan.';
  end if;

  if v_shift.closed_at is not null then
    raise exception 'Shift ini sudah ditutup.';
  end if;

  -- Yang membuka boleh menutup shiftnya sendiri. Selain itu harus
  -- atasan — kasir yang kebetulan sedang login tidak boleh menutup
  -- shift orang lain lalu meninggalkan selisihnya atas nama orang itu.
  if v_email <> v_shift.employee_email
     and not is_resto_employee(v_shift.resto_id,
           array['owner', 'finance', 'admin']) then
    raise exception 'Hanya yang membuka shift ini, atau atasannya, yang '
                    'boleh menutupnya.';
  end if;

  if p_counted_cash is null or p_counted_cash < 0 then
    raise exception 'Uang yang dihitung tidak boleh minus.';
  end if;

  -- Satu-satunya baris yang berubah.
  v_expected := saldo_cash_laci(v_shift.resto_id);

  update cashier_shifts
     set closed_at = v_saat,
         counted_cash = p_counted_cash,
         expected_cash = v_expected,
         difference = p_counted_cash - v_expected,
         note = nullif(btrim(coalesce(p_note, '')), ''),
         closed_by = v_email
   where id = p_shift_id
  returning * into v_row;

  return v_row;
end;
$$;

commit;


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 64 dari 122 — merchant_email.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo - alamat surel merchant.
--
-- Aman dijalankan berulang kali.
--
-- Nomor telepon sudah ada sejak lama; surelnya belum. Keduanya dipakai
-- untuk hal yang sama dan saling menggantikan: mengirimkan tagihan
-- langganan yang belum dibayar, dan menghubungi merchant dari List
-- Merchant. Merchant yang cuma punya salah satunya tetap bisa dihubungi
-- lewat yang dia punya.
--
-- Sengaja tidak wajib. Memaksanya diisi berarti merchant lama tidak bisa
-- disimpan lagi sampai seseorang menelepon mereka satu per satu.

begin;

alter table restaurants add column if not exists email text;

commit;


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 65 dari 122 — tagihan_ikut_tanggal.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo - tagihan yang belum waktunya ikut hilang saat tanggalnya diubah.
--
-- Jalankan SETELAH billing.sql dan billing_due_day.sql. Aman diulang.
--
-- Tagihan diterbitkan begitu jatuh temponya tinggal tujuh hari lagi.
-- Kalau sesudah itu tanggal tagihnya diubah, tagihan yang terlanjur
-- terbit tetap menempel di tab Tagihan — mengacu pada jadwal yang sudah
-- tidak ada lagi. Merchant melihat tagihan bertanggal lama, KaataGo
-- Admin melihatnya juga, dan tidak ada satu pun yang menghapusnya
-- karena tidak ada yang bertugas melakukannya.
--
-- Sekarang perubahan setelan langganan membatalkannya sendiri.
--
-- DIBATALKAN, bukan dihapus. Nomor tagihannya sudah terlanjur ada di
-- luar sana — di layar merchant, dan di penyedia pembayaran. Baris yang
-- lenyap meninggalkan nomor yang statusnya menggantung terbuka di sana
-- selamanya, tanpa satu pun catatan di sisi kita yang menjelaskan ke
-- mana perginya. Status 'cancelled' menjawab pertanyaan itu.
--
-- ── Yang TIDAK ikut dibatalkan, dan kenapa ──────────────────────────────
--
-- 1. Yang sudah dibayar, sedang diperiksa, atau dibebaskan. Tagihan yang
--    uangnya sudah berpindah adalah catatan, bukan jadwal — membatalkannya
--    berarti membatalkan bukti pembayaran orang.
--
-- 2. Yang jatuh temponya SUDAH LEWAT. Itu utang yang benar-benar ada,
--    dan mengubah tanggal tagih tidak membatalkan bulan yang sudah
--    terpakai. Kalau ikut terhapus, mengubah satu angka di setelan jadi
--    cara membatalkan tunggakan — dan itu bukan fitur, itu lubang.
--
-- Jadi yang dibatalkan hanya tagihan yang belum dibayar DAN belum jatuh
-- tempo DAN tidak lagi cocok dengan jadwal yang berlaku sekarang.

begin;

alter table billing_invoices drop constraint if exists billing_invoices_status_check;
alter table billing_invoices add constraint billing_invoices_status_check
  check (status in ('unpaid', 'review', 'paid', 'waived', 'cancelled'));

create or replace function _bersihkan_tagihan_tak_berlaku(
  p_resto_id uuid,
  p_billing_day smallint,
  p_active boolean,
  p_monthly_price bigint)
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
  v_due date;
  v_count integer;
begin
  -- Jadwal yang berlaku sekarang, menurut setelan yang baru.
  v_due := _billing_due_on(coalesce(p_billing_day, 1::smallint), current_date);

  update billing_invoices
     set status = 'cancelled'
   where resto_id = p_resto_id
     and status = 'unpaid'
     -- Belum jatuh tempo. Yang sudah lewat adalah tunggakan.
     and due_date > current_date
     and (
       -- Langganannya dimatikan atau harganya dinolkan: tidak ada lagi
       -- dasar untuk menagih periode yang belum berjalan.
       coalesce(p_active, false) = false
       or coalesce(p_monthly_price, 0) <= 0
       -- Jatuh temponya bergeser karena tanggal tagihnya diubah.
       or due_date <> v_due
       -- Jadwal barunya masih lebih dari tujuh hari lagi, jadi belum
       -- waktunya ada tagihan sama sekali. Tujuh, bukan tiga: angka itu
       -- yang dipakai generate_billing_invoices, dan pengingat H-3
       -- membutuhkan tagihan yang sudah ada untuk ditunjuk. Dua tempat
       -- yang memakai angka berbeda akan saling menghapus dan
       -- menerbitkan tagihan yang sama tiap hari.
       or v_due - current_date > 7
     );

  get diagnostics v_count = row_count;
  return v_count;
end;
$$;

-- Dijalankan pemicu, bukan diserahkan ke layar yang menyimpan setelannya.
--
-- Setelan langganan bisa diubah dari layar KaataGo Admin, dari SQL
-- Editor, atau dari mana pun nanti. Pembersihan yang dititipkan pada
-- salah satu pemanggil akan terlewat di pemanggil berikutnya, dan yang
-- terlihat adalah tagihan hantu yang muncul lagi tanpa sebab.
create or replace function _trigger_bersihkan_tagihan()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  perform _bersihkan_tagihan_tak_berlaku(
    new.resto_id, new.billing_day, new.active, new.monthly_price);
  return new;
end;
$$;

drop trigger if exists bersihkan_tagihan_saat_setelan_berubah on resto_billing;
create trigger bersihkan_tagihan_saat_setelan_berubah
  after update of billing_day, active, monthly_price on resto_billing
  for each row
  execute function _trigger_bersihkan_tagihan();

commit;

-- Membersihkan yang terlanjur menggantung dari sebelum pemicunya ada.
--
-- Dipisah dari transaksi di atas: kalau ada satu baris yang menolak
-- diubah, pemicunya tetap terpasang. Yang tertinggal bisa dibereskan
-- lagi hanya dengan menyimpan ulang setelan langganannya.
do $$
declare
  b record;
begin
  for b in select * from resto_billing loop
    perform _bersihkan_tagihan_tak_berlaku(
      b.resto_id, b.billing_day, b.active, b.monthly_price);
  end loop;
end;
$$;


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 66 dari 122 — qris_hangus.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo - pesanan QRIS yang tidak dibayar ikut hangus.
--
-- Jalankan SETELAH cash_payment_expiry.sql dan stok_terkunci.sql.
-- Aman diulang.
--
-- Sampai sekarang hanya pesanan tunai yang hangus setelah 30 menit.
-- QRIS sengaja dikecualikan, dengan alasan yang waktu itu masuk akal:
-- pesanan QRIS punya tenggangnya sendiri di sisi penyedia pembayaran,
-- dan membatalkannya dari sini berarti membatalkan pesanan yang uangnya
-- mungkin sedang dalam perjalanan.
--
-- Yang tidak diperhitungkan: sebagian besar merchant belum memasang
-- payment gateway sama sekali. Bagi mereka QR-nya tidak punya tenggang
-- apa pun, jadi pesanan QRIS yang ditinggalkan menetap SELAMANYA di
-- layar Pending Payment dan di dapur — persis penyakit yang dulu
-- diperbaiki untuk sisi tunai, cuma di kolom sebelahnya.
--
-- Sekarang keduanya hangus pada tenggang yang sama.
--
-- ── Soal uang yang sedang di jalan ────────────────────────────────────
--
-- Risikonya nyata dan tidak dihilangkan berkas ini: pembayaran yang
-- diterima penyedia di menit ke-31 tiba pada pesanan yang sudah hangus.
-- Yang dilakukan di sini cuma memastikan kejadian itu tidak berakhir
-- sebagai uang yang hilang tanpa jejak — `bangkitkan_pesanan_terbayar`
-- di bawah mengembalikan pesanan yang hangus menjadi lunas kalau
-- pembayarannya benar-benar datang.
--
-- Tenggangnya juga sengaja dibuat lebih panjang daripada masa berlaku
-- QR mana pun yang wajar: QR yang sudah kedaluwarsa tidak bisa dibayar,
-- jadi selisih waktunya bekerja sebagai bantalan, bukan sebagai jebakan.

begin;

create or replace function expire_unpaid_cash_orders()
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
  v_count integer;
  v_baris record;
begin
  v_count := 0;
  for v_baris in
    update orders
    set payment_status = 'expired'
    where payment_status = 'pending'
      and source = 'customer'
      -- Tunai DAN QRIS. Yang menentukan bukan cara bayarnya melainkan
      -- kenyataan yang sama pada keduanya: pesanan yang tidak pernah
      -- dilunasi tetap menempati layar kasir dan dapur.
      -- QRIS Statis ikut: alurnya sama dengan tunai — pesanannya
      -- menunggu dibayar di kasir, dan yang ditinggalkan menempati
      -- layar Pending Payment persis seperti yang lain.
      and _normalize_payment_method(source, payment_method)
            in ('cash', 'qris', 'qris_static')
      and created_at <= now() - interval '30 minutes'
    returning resto_id, items
  loop
    -- Stoknya kembali ke rak. Yang tidak jadi terjual harus kembali bisa
    -- dijual — tanpa ini, tiap pesanan yang ditinggalkan menelan stoknya
    -- diam-diam.
    perform kembalikan_stok(v_baris.resto_id, v_baris.items);
    v_count := v_count + 1;
  end loop;
  return v_count;
end;
$$;

commit;

-- ─────────────────────────────────────────────────────────────────────
-- Kalau uangnya ternyata datang juga
-- ─────────────────────────────────────────────────────────────────────
--
-- Dipanggil jalur yang menyatakan sebuah pesanan lunas — webhook
-- penyedia pembayaran, atau kasir yang menerima uangnya. Pesanan yang
-- sudah hangus dikembalikan jadi lunas, dan stoknya diambil lagi.
--
-- Tanpa ini, pembayaran yang tiba terlambat menghasilkan keadaan yang
-- paling buruk dari semuanya: uangnya masuk, pesanannya tidak ada, dan
-- tidak ada satu pun baris yang menghubungkan keduanya. Yang menanggung
-- kebingungannya pelanggan yang sudah membayar.
--
-- Mengembalikan true kalau ada yang dibangkitkan.
create or replace function bangkitkan_pesanan_terbayar(p_order_id uuid)
returns boolean
language plpgsql
security definer
set search_path = public
as $$
declare
  v_order orders%rowtype;
begin
  select * into v_order from orders where id = p_order_id;
  if not found or v_order.payment_status <> 'expired' then
    return false;
  end if;

  update orders set payment_status = 'paid' where id = p_order_id;

  -- Stoknya diambil lagi, karena kehangusannya tadi mengembalikannya.
  -- Kalau barangnya keburu habis, pengambilannya gagal dan seluruh
  -- pembangkitan ini dibatalkan — pesanan yang tidak bisa dipenuhi lebih
  -- baik tetap hangus dan uangnya dikembalikan, daripada diterima lalu
  -- tidak ada barangnya.
  perform ambil_stok(v_order.resto_id, v_order.items);
  return true;
end;
$$;

grant execute on function bangkitkan_pesanan_terbayar(uuid) to authenticated;


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 67 dari 122 — qris_statis.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo - QRIS Statis, dan metode bayar yang bisa dipilih merchant.
--
-- Jalankan SETELAH default_gl_accounts.sql, gateway_settlement.sql, dan
-- cash_variance_lebih.sql. Aman diulang.
--
-- Tiga hal sekaligus, dan ketiganya saling bergantung:
--
--   1. Merchant memilih metode bayar mana yang ditawarkan. Sampai
--      sekarang tunai, QRIS, dan transfer selalu ketiganya tampil, di
--      kasir maupun di HP pelanggan. Resto yang tidak punya QRIS tetap
--      menawarkannya, dan yang memilihnya berhenti di layar yang tidak
--      bisa dibayar.
--
--   2. QRIS Statis: QR cetak milik merchant sendiri, difoto sekali lalu
--      ditampilkan ke pelanggan. Uangnya masuk langsung ke rekening
--      merchant tanpa melewati penyedia pembayaran.
--
--   3. Karena itu jurnalnya harus terpisah. QRIS lewat Xendit punya
--      pencairan yang menyusul dan potongan biayanya; QRIS Statis tidak
--      punya keduanya — uangnya sudah di sana sejak detik pelanggan
--      membayar. Menyatukan keduanya di satu akun membuat angka
--      pencairan gateway menagih uang yang tidak pernah dititipkan ke
--      siapa pun.
--
-- Yang lama TIDAK diganti nilainya, hanya namanya. Nilai 'qris' di
-- kolom payment_method tersebar di ribuan baris pesanan, jurnal, dan
-- pencairan; menggantinya berarti menulis ulang sejarah dan berharap
-- tidak ada satu pun tempat yang terlewat. Yang berubah cuma label yang
-- dibaca orang.

begin;

-- ─────────────────────────────────────────────────────────────────────
-- 1. Metode bayar yang ditawarkan merchant
-- ─────────────────────────────────────────────────────────────────────
--
-- Kolom terpisah, bukan satu daftar. Daftar menuntut yang membacanya
-- tahu isi lengkapnya lebih dulu; kolom menjawab satu pertanyaan yang
-- jelas dan bisa dibaca RLS maupun layar tanpa menguraikan apa pun.
--
-- Tunai menyala bawaan dan tidak boleh dimatikan sendirian — merchant
-- yang mematikan semuanya berhenti bisa menerima uang sama sekali, dan
-- itu bukan keadaan yang pantas dicapai lewat satu saklar. Batasannya
-- di bawah.
alter table settings add column if not exists allow_cash boolean not null default true;
alter table settings add column if not exists allow_qris boolean not null default true;
alter table settings add column if not exists allow_qris_static boolean not null default false;
alter table settings add column if not exists allow_transfer boolean not null default true;

-- Tautan gambar QR statisnya di Storage.
--
-- Di Storage, bukan base64 di baris ini. Tabel `settings` disiarkan
-- realtime ke layar pembayaran tiap pelanggan — gambar di dalamnya
-- terkirim ulang tiap kali ada satu kolom yang berubah, ke semua orang
-- yang sedang membuka layarnya. Itu persis penyakit yang baru saja
-- diperbaiki pada foto menu.
alter table settings add column if not exists qris_static_url text;

-- Isi payload QR-nya, hasil pemindaian saat diunggah.
--
-- Disimpan supaya pemeriksaan "ini benar QRIS, bukan foto kucing" bisa
-- ditegakkan server juga, bukan cuma di aplikasi yang mengunggah.
alter table settings add column if not exists qris_static_payload text;

alter table settings drop constraint if exists settings_metode_aktif_check;
alter table settings add constraint settings_metode_aktif_check
  check (allow_cash or allow_qris or allow_qris_static or allow_transfer);

-- QRIS Statis tidak bisa dinyalakan sebelum QR-nya ada.
--
-- Tanpa ini, merchant bisa menawarkan metode yang layarnya kosong — dan
-- pelanggan yang memilihnya berdiri di depan kasir memandangi tempat
-- yang seharusnya berisi QR.
alter table settings drop constraint if exists settings_qris_static_check;
-- Base64 ikut diterima. Gambarnya pindah dari Supabase Storage ke
-- base64, dan sejak itu `qris_static_url` SELALU null — aturan yang
-- cuma menerima url membuat saklarnya tidak pernah bisa menyala, dan QR
-- yang baru diunggah terlihat lenyap. Lihat qris_statis_tanpa_url.sql.
alter table settings add constraint settings_qris_static_check
  check (
    (not allow_qris_static)
    or qris_static_url is not null
    or qris_static_base64 is not null
  );

commit;

-- ─────────────────────────────────────────────────────────────────────
-- 2. Metode bayar baru dikenali seluruh jalur
-- ─────────────────────────────────────────────────────────────────────

begin;

create or replace function _normalize_payment_method(p_source text, p_payment_method text)
returns text
language sql
immutable
as $$
  select case
    when p_payment_method in ('cash', 'qris', 'qris_static', 'transfer')
      then p_payment_method
    when p_payment_method = 'QRIS' then 'qris'
    when p_payment_method = 'Transfer' then 'transfer'
    when p_payment_method = 'Tunai' then 'cash'
    when p_source = 'customer' then 'qris'
    else 'cash'
  end;
$$;

alter table gl_accounts drop constraint if exists gl_accounts_payment_method_check;
alter table gl_accounts add constraint gl_accounts_payment_method_check
  check (
    payment_method in
    ('cash', 'qris', 'qris_static', 'transfer', 'petty_cash',
     'income_aggregate', 'total_balance',
     'ppn', 'service', 'app_fee', 'suspense', 'suspense_petty', 'gateway_fee', 'discount',
     'subscription', 'subscription_discount', 'voucher', 'voucher_redeem',
     'capital', 'cash_variance', 'other_income',
     'cash_pickup', 'company_cash', 'company_bank', 'opening_balance'));

commit;

-- ─────────────────────────────────────────────────────────────────────
-- 3. Akun GL-nya
-- ─────────────────────────────────────────────────────────────────────

begin;

create or replace function _default_gl_accounts()
returns table (payment_method text, gl_code text, gl_name text)
language sql
immutable
as $$
  values
    -- Pemasukan
    ('cash',             '1950001', 'GL Kas Tunai'),
    ('qris',             '1950002', 'GL Penerimaan QRIS Dinamis'),
    ('transfer',         '1950003', 'GL Penerimaan Transfer'),
    -- Uangnya mendarat langsung di rekening merchant, tanpa penyedia
    -- pembayaran di tengahnya. Karena itu ia tidak pernah muncul di
    -- pencairan gateway, dan akunnya harus terpisah supaya angka yang
    -- menunggu dicairkan tidak menghitung uang yang sudah sampai.
    ('qris_static',      '1950004', 'GL Penerimaan QRIS Statis'),
    ('income_aggregate', '1950000', 'GL Pemasukan'),
    -- Pajak & service
    ('ppn',              '1960001', 'GL PPN Keluaran'),
    ('service',          '1960002', 'GL Biaya Service'),
    -- Petty cash
    ('petty_cash',       '1980001', 'GL Petty Cash'),
    -- Total saldo
    ('total_balance',    '1990001', 'GL Total Saldo'),
    -- Suspense — titipan yang belum diakui masuk ke mana pun
    ('suspense',         '2100001', 'GL Suspense Setoran'),
    ('suspense_petty',   '2100002', 'GL Suspense Petty Cash'),
    -- Payment gateway & diskon
    ('gateway_fee',      '2200001', 'GL Biaya Payment Gateway'),
    ('discount',         '2200002', 'GL Diskon Penjualan');
$$;

-- Yang sudah ada ikut dapat akun barunya, tanpa menyentuh pemetaan yang
-- sudah disesuaikan sendiri oleh merchant.
insert into gl_accounts (resto_id, payment_method, gl_code, gl_name)
select r.id, 'qris_static', '1950004', 'GL Penerimaan QRIS Statis'
from restaurants r
where not exists (
  select 1 from gl_accounts g
  where g.resto_id = r.id and g.payment_method = 'qris_static'
);

-- Namanya saja yang berubah, dan hanya yang masih memakai nama bawaan
-- lamanya. Merchant yang sudah menamainya sendiri tidak ditimpa —
-- pemetaan GL adalah keputusan pembukuan mereka, bukan milik kita.
update gl_accounts
   set gl_name = 'GL Penerimaan QRIS Dinamis'
 where payment_method = 'qris'
   and gl_name = 'GL Penerimaan QRIS';

commit;

-- ─────────────────────────────────────────────────────────────────────
-- 4. Ember penyimpanan QR statisnya
-- ─────────────────────────────────────────────────────────────────────
--
-- Publik dibaca: QR-nya ditampilkan ke pelanggan yang belum tentu punya
-- akun, termasuk yang memesan lewat web setelah memindai QR meja. Yang
-- publik hanya membacanya.

insert into storage.buckets (id, name, public)
values ('qris-statis', 'qris-statis', true)
on conflict (id) do update set public = true;

-- Berkasnya bernama `<resto_id>.png`, jadi segmen pertamanya adalah
-- nama berkas itu sendiri — bukan folder. Yang dibandingkan karena itu
-- nama tanpa ekstensinya.
drop policy if exists "qris-statis: baca karyawan" on storage.objects;
create policy "qris-statis: baca karyawan" on storage.objects
  for select using (
    bucket_id = 'qris-statis'
    and (public.is_super_admin()
      or public.is_resto_employee(split_part(name, '.', 1),
                                    array['owner', 'finance', 'admin']))
  );

drop policy if exists "qris-statis: tulis karyawan" on storage.objects;
create policy "qris-statis: tulis karyawan" on storage.objects
  for insert with check (
    bucket_id = 'qris-statis'
    and (public.is_super_admin()
      or public.is_resto_employee(split_part(name, '.', 1),
                                    array['owner', 'finance']))
  );

drop policy if exists "qris-statis: ubah karyawan" on storage.objects;
create policy "qris-statis: ubah karyawan" on storage.objects
  for update using (
    bucket_id = 'qris-statis'
    and (public.is_super_admin()
      or public.is_resto_employee(split_part(name, '.', 1),
                                    array['owner', 'finance']))
  );

drop policy if exists "qris-statis: hapus karyawan" on storage.objects;
create policy "qris-statis: hapus karyawan" on storage.objects
  for delete using (
    bucket_id = 'qris-statis'
    and (public.is_super_admin()
      or public.is_resto_employee(split_part(name, '.', 1),
                                    array['owner', 'finance']))
  );


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 68 dari 122 — tutup_buku_harian.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo - tutup buku harian merchant.
--
-- Jalankan SETELAH cashier_shift.sql, gateway_settlement.sql, dan
-- qris_statis.sql. Aman diulang.
--
-- Sampai sekarang tidak ada satu momen pun yang berbunyi "hari ini
-- selesai, angkanya segini". Yang ada cuma aliran: pesanan masuk, jurnal
-- tertulis, saldo bergerak. Akibatnya tidak pernah jelas sampai mana
-- sebuah hari sudah diperiksa — dan pertanyaan "kemarin sudah cocok
-- belum?" hanya bisa dijawab dengan menghitung ulang semuanya.
--
-- Berkas ini menambahkan momen itu: satu baris per resto per hari, berisi
-- angka tiap metode bayar yang DIBEKUKAN saat ditutup.
--
-- ── Kenapa dibekukan, bukan dihitung ulang tiap dibaca ───────────────
--
-- Alasan yang sama dengan `cashier_shifts.expected_cash`: angka yang
-- sudah ditandatangani seseorang tidak boleh berubah karena ada pesanan
-- yang dikoreksi tiga hari kemudian. Yang dibekukan adalah keadaan pada
-- saat penutupan; koreksi sesudahnya terlihat sebagai selisih, bukan
-- diam-diam menimpa angka lamanya.
--
-- ── Yang TIDAK dikerjakan di sini: sisi tunai ────────────────────────
--
-- Tunai sudah direkonsiliasi tutup shift kasir, lengkap dengan
-- selisihnya dan penelusurannya. Menghitungnya lagi di sini berarti dua
-- angka yang sama-sama mengaku menyebut isi laci, dan yang membaca
-- layarnya tidak punya cara tahu mana yang benar.
--
-- Jadi baris tunai di sini MENGAMBIL hasil shift hari itu, bukan
-- menyusunnya sendiri.

begin;

create table if not exists daily_settlements (
  id uuid primary key default gen_random_uuid(),
  resto_id uuid not null references restaurants (id) on delete cascade,

  -- Tanggal WIB, bukan UTC. Resto tutup jam sebelas malam waktu sini,
  -- dan hari yang berganti jam tujuh pagi membuat penjualan satu malam
  -- terbelah dua.
  settled_on date not null,

  -- Yang seharusnya, menurut pesanan yang lunas hari itu.
  cash_expected bigint not null default 0,
  qris_expected bigint not null default 0,
  qris_static_expected bigint not null default 0,
  transfer_expected bigint not null default 0,

  -- Yang benar-benar terbukti sampai:
  --
  --   tunai       - dihitung tangan saat tutup shift
  --   qris        - dicairkan penyedia pembayaran (bersih, setelah MDR)
  --   qris statis - terlihat di mutasi rekening
  --   transfer    - terlihat di mutasi rekening
  --
  -- Ketiganya yang terakhir diisi tahap berikutnya; hari ini nol berarti
  -- "belum dicocokkan", bukan "tidak ada".
  cash_counted bigint not null default 0,
  qris_settled bigint not null default 0,
  qris_static_settled bigint not null default 0,
  transfer_settled bigint not null default 0,

  -- Potongan penyedia pembayaran hari itu. Dipisah supaya selisih QRIS
  -- tidak terbaca sebagai uang hilang padahal cuma biaya yang wajar.
  gateway_fee bigint not null default 0,

  status text not null default 'open'
    check (status in ('open', 'settled')),

  note text,
  settled_by text,
  settled_at timestamptz,
  created_at timestamptz not null default now(),

  -- Satu hari satu baris. Tanpa ini, menutup dua kali menghasilkan dua
  -- kebenaran untuk tanggal yang sama.
  unique (resto_id, settled_on)
);

create index if not exists daily_settlements_resto_idx
  on daily_settlements (resto_id, settled_on desc);

alter table daily_settlements enable row level security;

-- Dibaca seluruh yang memegang angka; ditutup hanya Owner dan Finance.
--
-- Menutup buku adalah pernyataan bahwa sebuah hari sudah diperiksa, dan
-- yang menyatakannya harus orang yang menanggung pembukuannya. Admin
-- merchant menjalankan operasional, bukan menutup buku.
drop policy if exists "daily_settlements: staff read" on daily_settlements;
create policy "daily_settlements: staff read" on daily_settlements
  for select using (
    is_super_admin()
    or is_resto_employee(resto_id, array['owner', 'finance', 'admin'])
  );

drop policy if exists "daily_settlements: finance write" on daily_settlements;
create policy "daily_settlements: finance write" on daily_settlements
  for all using (
    is_super_admin()
    or is_resto_employee(resto_id, array['owner', 'finance', 'admin'])
  ) with check (
    is_super_admin()
    or is_resto_employee(resto_id, array['owner', 'finance', 'admin'])
  );

commit;

-- ─────────────────────────────────────────────────────────────────────
-- Angka sebuah hari, dihitung dari sumbernya
-- ─────────────────────────────────────────────────────────────────────
--
-- Dipakai dua kali dengan arti berbeda, dan bedanya penting:
--
--   hari yang BELUM ditutup - inilah angkanya, dihitung ulang tiap
--                             dibuka, berubah kalau ada koreksi
--   hari yang SUDAH ditutup - ini pembanding; yang berlaku angka beku
--                             di barisnya, dan selisihnya justru yang
--                             ingin dilihat orang

begin;

create or replace function hitung_hari(p_resto_id uuid, p_tanggal date)
returns table (
  cash_expected bigint,
  qris_expected bigint,
  qris_static_expected bigint,
  transfer_expected bigint,
  cash_counted bigint,
  qris_settled bigint,
  gateway_fee bigint
)
language sql
stable
security definer
set search_path = public
as $$
  with pesanan as (
    select _normalize_payment_method(o.source, o.payment_method) as metode,
           o.total
    from orders o
    where o.resto_id = p_resto_id
      and o.payment_status = 'paid'
      -- Tanggal WIB-nya, bukan tanggal UTC baris itu.
      and (o.created_at at time zone 'Asia/Jakarta')::date = p_tanggal
  ),
  shift as (
    -- Sisi tunai diambil dari tutup shift, bukan disusun ulang. Yang
    -- dihitung tangan di laci adalah satu-satunya kebenaran soal tunai.
    select coalesce(sum(s.counted_cash), 0) as dihitung
    from cashier_shifts s
    where s.resto_id = p_resto_id
      and s.closed_at is not null
      and (s.closed_at at time zone 'Asia/Jakarta')::date = p_tanggal
  ),
  cair as (
    select coalesce(sum(g.net_amount), 0) as bersih,
           coalesce(sum(g.fee_amount), 0) as biaya
    from gateway_settlements g
    where g.resto_id = p_resto_id
      and g.settled_on = p_tanggal
  )
  select
    coalesce((select sum(total) from pesanan where metode = 'cash'), 0)::bigint,
    coalesce((select sum(total) from pesanan where metode = 'qris'), 0)::bigint,
    coalesce((select sum(total) from pesanan where metode = 'qris_static'), 0)::bigint,
    coalesce((select sum(total) from pesanan where metode = 'transfer'), 0)::bigint,
    (select dihitung from shift)::bigint,
    (select bersih from cair)::bigint,
    (select biaya from cair)::bigint;
$$;

grant execute on function hitung_hari(text, date) to authenticated;

-- ─────────────────────────────────────────────────────────────────────
-- Menutup sebuah hari
-- ─────────────────────────────────────────────────────────────────────
--
-- Angkanya dihitung SERVER saat ditutup, bukan dikirim aplikasi. Angka
-- yang membekukan sebuah hari tidak boleh berasal dari perangkat yang
-- kebetulan menekan tombolnya — itu aturan yang sama dengan tutup shift.
create or replace function tutup_hari(
  p_resto_id uuid,
  p_tanggal date,
  p_note text default null)
returns daily_settlements
language plpgsql
security definer
set search_path = public
as $$
declare
  v_email text := auth.jwt() ->> 'email';
  v_angka record;
  v_row daily_settlements;
begin
  if v_email is null then
    raise exception 'Harus masuk dulu.';
  end if;

  if not (is_super_admin()
          or is_resto_employee(p_resto_id,
               array['owner', 'finance', 'admin'])) then
    raise exception
      'Hanya Owner, Finance, dan Admin yang boleh menutup buku.';
  end if;

  -- Hari yang belum selesai tidak bisa ditutup. Menutup hari ini pada
  -- pukul dua siang membekukan angka yang masih akan bertambah sampai
  -- malam, dan selisihnya muncul besok sebagai uang yang seolah hilang.
  if p_tanggal >= (now() at time zone 'Asia/Jakarta')::date then
    raise exception 'Hari ini belum selesai. Tutup buku paling cepat besok.';
  end if;

  -- Shift yang masih terbuka berarti uang laci belum dihitung. Menutup
  -- buku sebelum itu membekukan sisi tunai yang belum ada angkanya.
  if exists (
    select 1 from cashier_shifts s
    where s.resto_id = p_resto_id
      and s.closed_at is null
      and (s.opened_at at time zone 'Asia/Jakarta')::date <= p_tanggal
  ) then
    raise exception 'Masih ada shift kasir yang belum ditutup.';
  end if;

  select * into v_angka from hitung_hari(p_resto_id, p_tanggal);

  insert into daily_settlements (
    resto_id, settled_on,
    cash_expected, qris_expected, qris_static_expected, transfer_expected,
    cash_counted, qris_settled, gateway_fee,
    status, note, settled_by, settled_at
  ) values (
    p_resto_id, p_tanggal,
    v_angka.cash_expected, v_angka.qris_expected,
    v_angka.qris_static_expected, v_angka.transfer_expected,
    v_angka.cash_counted, v_angka.qris_settled, v_angka.gateway_fee,
    'settled', nullif(btrim(coalesce(p_note, '')), ''), v_email, now()
  )
  on conflict (resto_id, settled_on) do update
    set cash_expected = excluded.cash_expected,
        qris_expected = excluded.qris_expected,
        qris_static_expected = excluded.qris_static_expected,
        transfer_expected = excluded.transfer_expected,
        cash_counted = excluded.cash_counted,
        qris_settled = excluded.qris_settled,
        gateway_fee = excluded.gateway_fee,
        status = 'settled',
        note = excluded.note,
        settled_by = excluded.settled_by,
        settled_at = excluded.settled_at
  returning * into v_row;

  return v_row;
end;
$$;

grant execute on function tutup_hari(text, date, text) to authenticated;

-- Membuka kembali hari yang sudah ditutup.
--
-- Ada, dan sengaja tidak disembunyikan: hari yang ditutup terlalu cepat
-- — sebelum pencairan gateway-nya masuk, misalnya — harus bisa
-- diperbaiki. Yang tidak boleh adalah membukanya tanpa jejak, jadi
-- statusnya kembali 'open' sementara angka bekunya TETAP tersimpan.
create or replace function buka_hari(p_resto_id uuid, p_tanggal date)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  if not (is_super_admin()
          or is_resto_employee(p_resto_id,
               array['owner', 'finance', 'admin'])) then
    raise exception
      'Hanya Owner, Finance, dan Admin yang boleh membuka buku.';
  end if;

  update daily_settlements
     set status = 'open'
   where resto_id = p_resto_id and settled_on = p_tanggal;
end;
$$;

grant execute on function buka_hari(text, date) to authenticated;

commit;


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 69 dari 122 — rekening_perusahaan.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo - rekening perusahaan berdiri sendiri, tidak menempel di resto.
--
-- Jalankan SETELAH resto_payment_accounts.sql dan tutup_buku_harian.sql.
-- Aman diulang.
--
-- Sampai sekarang rekening disimpan sebagai tiga kolom di `settings`:
-- nama bank, nomor, dan atas nama. Satu resto satu rekening, dan
-- rekeningnya tidak punya keberadaan sendiri — ia cuma keterangan yang
-- menempel.
--
-- Itu cukup selama satu merchant berarti satu resto. Begitu sebuah
-- perusahaan punya beberapa cabang yang menyetor ke rekening yang sama,
-- bentuk itu mulai berbohong dengan tiga cara sekaligus:
--
--   1. Nomor yang sama diketik ulang di tiap cabang, dan satu digit yang
--      keliru di salah satunya menghasilkan setoran yang tidak pernah
--      bisa dicocokkan dengan mutasi mana pun.
--
--   2. Mengganti rekening perusahaan berarti menyunting tiap cabang satu
--      per satu, dan yang terlewat tetap menyetor ke rekening lama.
--
--   3. Rekonsiliasi mutasi bank tidak bisa dikerjakan sama sekali. Satu
--      mutasi masuk ke REKENING, bukan ke resto — dan kalau rekeningnya
--      cuma keterangan di tiga baris berbeda, tidak ada satu pun tempat
--      untuk menautkan mutasi itu.
--
-- Yang ketiga itu alasan sebenarnya. Dua yang pertama merepotkan; yang
-- ketiga membuat tahap berikutnya mustahil.

begin;

-- ─────────────────────────────────────────────────────────────────────
-- 1. Rekeningnya
-- ─────────────────────────────────────────────────────────────────────

create table if not exists bank_accounts (
  id uuid primary key default gen_random_uuid(),

  bank_name text not null,
  account_number text not null,
  account_holder text not null,

  -- Sebutan pendek untuk dibaca orang: "BCA Operasional", "Mandiri
  -- Cabang Dua". Nomor rekening tidak pernah dihafal siapa pun, dan
  -- daftar berisi empat nomor tanpa nama menuntut yang memilihnya
  -- membaca digit satu per satu.
  label text,

  active boolean not null default true,

  created_by text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- Satu rekening tercatat sekali. Nomor yang sama di bank yang sama
-- adalah rekening yang sama, dan dua barisnya berarti dua tempat
-- menautkan mutasi yang sebenarnya satu.
create unique index if not exists bank_accounts_unik
  on bank_accounts (lower(bank_name), account_number);

-- ─────────────────────────────────────────────────────────────────────
-- 2. Resto mana memakai rekening mana
-- ─────────────────────────────────────────────────────────────────────
--
-- Banyak-ke-banyak, dan itu intinya: satu rekening dipakai beberapa
-- cabang, dan satu cabang boleh punya lebih dari satu rekening —
-- misalnya satu untuk setoran tunai, satu lagi untuk transfer pelanggan.
create table if not exists resto_bank_accounts (
  resto_id uuid not null references restaurants (id) on delete cascade,
  bank_account_id uuid not null references bank_accounts (id) on delete cascade,

  -- Rekening yang dipakai kalau tidak disebut yang mana: tujuan setoran
  -- tunai, dan yang ditampilkan di layar Transfer pelanggan.
  --
  -- Tepat satu per resto. Tanpa batas ini, "rekening utama" jadi
  -- pertanyaan yang jawabannya bergantung urutan baris.
  is_primary boolean not null default false,

  created_at timestamptz not null default now(),
  primary key (resto_id, bank_account_id)
);

create unique index if not exists resto_bank_accounts_satu_utama
  on resto_bank_accounts (resto_id)
  where is_primary;

create index if not exists resto_bank_accounts_rekening_idx
  on resto_bank_accounts (bank_account_id);

commit;

-- ─────────────────────────────────────────────────────────────────────
-- 3. Siapa boleh melihat dan mengubah
-- ─────────────────────────────────────────────────────────────────────
--
-- Sebuah rekening terlihat oleh karyawan resto mana pun yang memakainya.
-- Itu konsekuensi berbagi, dan perlu disadari: Owner cabang A bisa
-- menyunting rekening yang juga dipakai cabang B. Selama keduanya milik
-- perusahaan yang sama — dan memang itu alasan rekeningnya dibagi — itu
-- yang diinginkan. Kalau suatu saat dua perusahaan berbeda berbagi satu
-- rekening, batas ini tidak lagi cukup.

begin;

alter table bank_accounts enable row level security;
alter table resto_bank_accounts enable row level security;

create or replace function _rekening_milik_saya(p_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1 from resto_bank_accounts rb
    where rb.bank_account_id = p_id
      and is_resto_employee(rb.resto_id,
            array['owner', 'finance', 'admin', 'kasir'])
  );
$$;

drop policy if exists "bank_accounts: staff read" on bank_accounts;
create policy "bank_accounts: staff read" on bank_accounts
  for select using (is_super_admin() or _rekening_milik_saya(id));

-- Ditulis Owner dan Finance saja. Kasir memakai rekeningnya sebagai
-- tujuan setoran; mengubah nomornya berarti mengubah ke mana uang laci
-- pergi, dan itu bukan keputusan yang dibuat sambil melayani antrean.
drop policy if exists "bank_accounts: finance write" on bank_accounts;
create policy "bank_accounts: finance write" on bank_accounts
  for all using (
    is_super_admin()
    or exists (
      select 1 from resto_bank_accounts rb
      where rb.bank_account_id = bank_accounts.id
        and is_resto_employee(rb.resto_id, array['owner', 'finance'])
    )
  ) with check (
    is_super_admin()
    or exists (
      select 1 from resto_bank_accounts rb
      where rb.bank_account_id = bank_accounts.id
        and is_resto_employee(rb.resto_id, array['owner', 'finance'])
    )
  );

drop policy if exists "resto_bank_accounts: staff read" on resto_bank_accounts;
create policy "resto_bank_accounts: staff read" on resto_bank_accounts
  for select using (
    is_super_admin()
    or is_resto_employee(resto_id,
         array['owner', 'finance', 'admin', 'kasir'])
  );

drop policy if exists "resto_bank_accounts: finance write" on resto_bank_accounts;
create policy "resto_bank_accounts: finance write" on resto_bank_accounts
  for all using (
    is_super_admin() or is_resto_employee(resto_id, array['owner', 'finance'])
  ) with check (
    is_super_admin() or is_resto_employee(resto_id, array['owner', 'finance'])
  );

commit;

-- ─────────────────────────────────────────────────────────────────────
-- 4. Memindahkan rekening yang sudah ada
-- ─────────────────────────────────────────────────────────────────────
--
-- Tiap resto yang sudah mengisi rekeningnya di `settings` mendapat baris
-- di `bank_accounts`, dan ditandai sebagai rekening utamanya.
--
-- Resto berbeda yang kebetulan mengisi nomor yang sama akan berbagi satu
-- baris — dan itu justru yang diinginkan, karena memang satu rekening.
--
-- Kolom lama di `settings` TIDAK dihapus. Aplikasi versi lama membacanya
-- dan tidak tahu apa-apa tentang tabel ini; mengosongkannya hari ini
-- membuat layar Transfer mereka berhenti menyebutkan rekening mana pun.
-- Perintah pengosongannya ditulis di bawah, untuk dijalankan nanti.

begin;

with sumber as (
  select s.resto_id,
         btrim(s.bank_name) as bank_name,
         btrim(s.account_number) as account_number,
         btrim(coalesce(nullif(btrim(s.account_holder), ''), 'a.n. -'))
           as account_holder
  from settings s
  where btrim(coalesce(s.bank_name, '')) <> ''
    and btrim(coalesce(s.account_number, '')) <> ''
),
dibuat as (
  insert into bank_accounts (bank_name, account_number, account_holder, label)
  select distinct on (lower(bank_name), account_number)
         bank_name, account_number, account_holder, bank_name
  from sumber
  on conflict (lower(bank_name), account_number) do nothing
  returning id, bank_name, account_number
)
insert into resto_bank_accounts (resto_id, bank_account_id, is_primary)
select s.resto_id, b.id, true
from sumber s
join bank_accounts b
  on lower(b.bank_name) = lower(s.bank_name)
 and b.account_number = s.account_number
on conflict (resto_id, bank_account_id) do nothing;

commit;

-- ─────────────────────────────────────────────────────────────────────
-- Sesudah versi barunya tersebar
-- ─────────────────────────────────────────────────────────────────────
--
-- Jalankan HANYA setelah aplikasi versi baru terpasang di semua
-- perangkat. Sebelum itu, kolom lamanya masih jadi satu-satunya yang
-- dibaca versi lama.
--
-- Periksa dulu bahwa tiap resto yang punya rekening sudah punya
-- tautannya; angkanya harus nol:
--
--   select count(*) from settings s
--    where btrim(coalesce(s.bank_name, '')) <> ''
--      and not exists (select 1 from resto_bank_accounts rb
--                       where rb.resto_id = s.resto_id);
--
-- Baru sesudah itu:
--
--   update settings set bank_name = '', account_number = '',
--          account_holder = '';


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 70 dari 122 — setor_dan_pickup.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo - setoran menyebut rekeningnya, dan cash pickup.
--
-- Jalankan SETELAH cash_deposit.sql dan rekening_perusahaan.sql.
-- Aman diulang.
--
-- Tiga hal:
--
--   1. Setoran mencatat KE REKENING MANA uangnya disetor. Sampai
--      sekarang tujuannya cuma disalin sebagai tiga potong teks di
--      dialognya — nama bank, nomor, atas nama — dan tidak ada satu pun
--      tautan ke rekening yang sebenarnya. Begitu sebuah merchant punya
--      dua rekening, tidak ada cara tahu setoran ini masuk ke yang mana,
--      dan mencocokkannya dengan mutasi bank jadi tebakan.
--
--   2. Bukti transfer wajib. Setoran tanpa bukti adalah pernyataan
--      sepihak bahwa uang sudah berpindah, dan yang memeriksanya nanti
--      tidak punya apa pun untuk dibandingkan dengan mutasi rekening.
--
--   3. Cash pickup: uang laci diambil petugas penjemputan, bukan
--      disetor sendiri oleh kasir.
--
-- ── Kenapa pickup ditaruh di tabel setoran, bukan tabelnya sendiri ────
--
-- Karena yang terjadi pada uangnya sama persis: lembarannya keluar dari
-- laci. Saldo Cash sudah tahu cara menghitung itu — `cashOnHand`
-- mengurangi setiap baris `cash_deposits` yang tidak ditolak.
--
-- Tabel baru berarti Saldo Cash harus diajari sumber kedua, dan selama
-- ia belum diajari, uang yang sudah dibawa pergi masih dihitung ada di
-- laci. Itu persis kelas kekeliruan yang sudah berkali-kali diperbaiki
-- di aplikasi ini: angka yang mengaku menyebut isi laci sementara
-- lacinya sudah kosong.
--
-- Yang membedakan keduanya cuma keterangannya, dan itu cukup jadi kolom.

begin;

-- Rekening tujuannya. Null untuk baris lama yang dibuat sebelum
-- rekening punya keberadaan sendiri — sengaja tidak ditebak mundur:
-- menebak setoran lama masuk ke rekening mana berarti membuat data yang
-- terlihat pasti padahal karangan.
alter table cash_deposits
  add column if not exists bank_account_id uuid references bank_accounts (id);

-- Cara uangnya keluar laci.
alter table cash_deposits
  add column if not exists method text not null default 'setor';

alter table cash_deposits drop constraint if exists cash_deposits_method_check;
alter table cash_deposits add constraint cash_deposits_method_check
  check (method in ('setor', 'pickup'));

-- Siapa yang menjemput uangnya. Diisi hanya untuk pickup.
alter table cash_deposits add column if not exists picked_up_by text;

-- Nomor segel kantong uangnya. Opsional: sebagian jasa penjemputan
-- memakainya, sebagian tidak, dan mewajibkannya berarti menahan kasir
-- yang jasanya memang tidak memberi segel.
alter table cash_deposits add column if not exists seal_number text;

-- Pickup wajib menyebut siapa yang menjemput.
--
-- Uang yang keluar laci tanpa nama penerima adalah uang yang tidak bisa
-- ditanyakan ke siapa pun besok pagi.
alter table cash_deposits drop constraint if exists cash_deposits_pickup_check;
alter table cash_deposits add constraint cash_deposits_pickup_check
  check (method <> 'pickup'
         or coalesce(btrim(picked_up_by), '') <> '');

create index if not exists cash_deposits_rekening_idx
  on cash_deposits (bank_account_id);

commit;

-- ─────────────────────────────────────────────────────────────────────
-- Bukti wajib, tapi hanya untuk yang baru
-- ─────────────────────────────────────────────────────────────────────
--
-- Tidak bisa jadi NOT NULL: baris lama dibuat waktu buktinya memang
-- opsional, dan menolaknya sekarang berarti tabelnya tidak bisa diubah
-- sama sekali sampai seseorang mengarang bukti untuk setoran tahun lalu.
--
-- Pemicu saat insert menegakkannya ke depan saja. Yang lama tetap apa
-- adanya — tercatat tanpa bukti, dan memang begitu kenyataannya.

begin;

create or replace function _wajib_bukti_setoran()
returns trigger
language plpgsql
as $$
begin
  if coalesce(btrim(new.proof_base64), '') = '' then
    raise exception 'Bukti transfer wajib dilampirkan.';
  end if;
  return new;
end;
$$;

drop trigger if exists wajib_bukti_setoran on cash_deposits;
create trigger wajib_bukti_setoran
  before insert on cash_deposits
  for each row
  execute function _wajib_bukti_setoran();

commit;


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 71 dari 122 — mutasi_bank.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo - mutasi rekening, dan mencocokkannya dengan yang tercatat.
--
-- Jalankan SETELAH rekening_perusahaan.sql, setor_dan_pickup.sql, dan
-- tutup_buku_harian.sql. Aman diulang.
--
-- Tiga jenis uang masuk ke rekening merchant tanpa satu pun laporan yang
-- menyebutkan asalnya:
--
--   setoran & pickup - kasir menyerahkan uang laci; sampainya menyusul
--   QRIS Statis      - pelanggan memindai QR cetak merchant
--   transfer         - pelanggan mengirim langsung
--
-- Untuk ketiganya, satu-satunya bukti bahwa uangnya benar-benar sampai
-- adalah mutasi rekening — dan sampai sekarang mutasi itu tidak pernah
-- masuk ke aplikasi sama sekali. Yang dilakukan Finance selama ini
-- membandingkan layar dengan tab bank di sebelahnya, dengan mata.
--
-- ── Yang dijawab rekonsiliasi, dan kenapa dua-duanya penting ─────────
--
-- Mencocokkan menghasilkan DUA daftar sisa, dan keduanya menanyakan hal
-- yang berbeda:
--
--   mutasi yang tidak punya pasangan
--     Uang masuk rekening yang tidak ada catatannya di aplikasi.
--     Bisa jadi penjualan yang belum diinput, bisa jadi uang dari luar
--     usaha. Yang jelas: ada di bank, tidak ada di buku.
--
--   catatan yang tidak punya mutasi
--     Setoran yang dinyatakan sudah dikirim tapi tidak pernah sampai,
--     atau pembayaran yang diakui lunas tapi uangnya tidak ada.
--     Ini yang mahal, dan ini yang selama ini tidak pernah terlihat.
--
-- Yang cuma menghitung total takkan menemukan keduanya: dua kekeliruan
-- berlawanan arah bisa menghasilkan total yang kebetulan cocok.

begin;

create table if not exists bank_mutations (
  id uuid primary key default gen_random_uuid(),

  -- Mutasi milik REKENING, bukan resto. Satu rekening bisa dipakai
  -- beberapa cabang, dan mutasi yang masuk ke sana tidak membawa
  -- keterangan cabang mana pun.
  bank_account_id uuid not null references bank_accounts (id) on delete cascade,

  mutated_on date not null,

  -- Selalu positif; arahnya di kolom sendiri. Angka negatif untuk uang
  -- keluar terlihat rapi di satu kolom dan menyusahkan di semua
  -- penjumlahan berikutnya — yang lupa menyaring arahnya mendapat total
  -- yang diam-diam saling menghapus.
  amount bigint not null check (amount > 0),
  direction text not null check (direction in ('in', 'out')),

  description text,

  -- Nomor acuan dari banknya, kalau ada. Dipakai mencegah satu mutasi
  -- dimasukkan dua kali oleh dua orang yang sama-sama merasa belum
  -- mencatatnya.
  reference text,

  -- Apa yang dijelaskan mutasi ini.
  --
  --   deposit  - setoran atau pickup yang sampai       (cash_deposits)
  --   order    - pembayaran pelanggan                  (orders)
  --   gateway  - pencairan penyedia pembayaran         (gateway_settlements)
  --   other    - bukan dari penjualan; diakui apa adanya
  --
  -- Null berarti belum dicocokkan, dan itu keadaan yang paling berguna:
  -- daftar yang null-nya panjang adalah pekerjaan yang menunggu.
  matched_kind text
    check (matched_kind is null
           or matched_kind in ('deposit', 'order', 'gateway', 'other')),
  matched_id text,
  matched_by text,
  matched_at timestamptz,

  note text,
  created_by text,
  created_at timestamptz not null default now(),

  -- 'other' tidak menunjuk baris mana pun; sisanya wajib.
  constraint bank_mutations_match_check
    check (matched_kind is null
           or matched_kind = 'other'
           or coalesce(btrim(matched_id), '') <> '')
);

-- Satu mutasi dicatat sekali.
--
-- Acuan banknya yang jadi penanda. Yang tidak punya acuan tidak
-- dibatasi — sebagian bank tidak memberikannya, dan menolak yang tanpa
-- acuan berarti menolak mutasi yang sah.
create unique index if not exists bank_mutations_acuan_unik
  on bank_mutations (bank_account_id, reference)
  where reference is not null and btrim(reference) <> '';

-- Satu setoran dijelaskan satu mutasi, tidak lebih.
--
-- Tanpa ini, satu setoran bisa "dibuktikan" dua kali oleh dua mutasi
-- berbeda — dan jumlah yang terbukti sampai jadi dua kali lipat dari
-- yang benar-benar dikirim.
create unique index if not exists bank_mutations_sasaran_unik
  on bank_mutations (matched_kind, matched_id)
  where matched_kind is not null and matched_kind <> 'other';

create index if not exists bank_mutations_rekening_idx
  on bank_mutations (bank_account_id, mutated_on desc);

create index if not exists bank_mutations_belum_cocok_idx
  on bank_mutations (bank_account_id, mutated_on desc)
  where matched_kind is null;

alter table bank_mutations enable row level security;

-- Terlihat karyawan resto yang memakai rekeningnya; ditulis Owner dan
-- Finance. Mutasi rekening adalah isi buku bank perusahaan — kasir tidak
-- punya urusan membacanya, apalagi menuliskannya.
drop policy if exists "bank_mutations: finance read" on bank_mutations;
create policy "bank_mutations: finance read" on bank_mutations
  for select using (
    is_super_admin()
    or exists (
      select 1 from resto_bank_accounts rb
      where rb.bank_account_id = bank_mutations.bank_account_id
        and is_resto_employee(rb.resto_id, array['owner', 'finance'])
    )
  );

drop policy if exists "bank_mutations: finance write" on bank_mutations;
create policy "bank_mutations: finance write" on bank_mutations
  for all using (
    is_super_admin()
    or exists (
      select 1 from resto_bank_accounts rb
      where rb.bank_account_id = bank_mutations.bank_account_id
        and is_resto_employee(rb.resto_id, array['owner', 'finance'])
    )
  ) with check (
    is_super_admin()
    or exists (
      select 1 from resto_bank_accounts rb
      where rb.bank_account_id = bank_mutations.bank_account_id
        and is_resto_employee(rb.resto_id, array['owner', 'finance'])
    )
  );

commit;

-- ─────────────────────────────────────────────────────────────────────
-- Yang belum punya pasangan
-- ─────────────────────────────────────────────────────────────────────
--
-- Setoran dan pickup yang dinyatakan terkirim tapi tidak ada mutasinya.
-- Inilah sisi yang mahal: uang yang keluar laci dan tidak pernah sampai
-- ke bank.
--
-- Yang ditolak tidak ikut: uangnya memang dikembalikan ke laci, jadi
-- tidak ada yang perlu ditunggu di rekening.

begin;

create or replace function setoran_belum_cocok(p_resto_id uuid)
returns table (
  id uuid,
  amount bigint,
  method text,
  created_by text,
  created_at timestamptz,
  bank_account_id uuid
)
language sql
stable
security definer
set search_path = public
as $$
  select d.id, d.amount, d.method, d.created_by, d.created_at,
         d.bank_account_id
  from cash_deposits d
  where d.resto_id = p_resto_id
    and d.status <> 'rejected'
    and not exists (
      select 1 from bank_mutations m
      where m.matched_kind = 'deposit'
        and m.matched_id = d.id::text
    )
  order by d.created_at desc;
$$;

grant execute on function setoran_belum_cocok(text) to authenticated;

-- Pembayaran pelanggan yang uangnya mendarat langsung di rekening —
-- QRIS Statis dan transfer — dan belum ada mutasinya.
--
-- Tunai tidak pernah ikut: uangnya masuk laci, dan perjalanannya ke bank
-- sudah diwakili barisnya sendiri sebagai setoran. QRIS Dinamis juga
-- tidak: uangnya menginap di penyedia pembayaran dan datang sebagai
-- pencairan, bukan sebagai mutasi per pesanan.
create or replace function pembayaran_belum_cocok(
  p_resto_id uuid,
  p_sejak date default (now() at time zone 'Asia/Jakarta')::date - 30)
returns table (
  id uuid,
  total bigint,
  payment_method text,
  created_at timestamptz
)
language sql
stable
security definer
set search_path = public
as $$
  select o.id, o.total::bigint,
         _normalize_payment_method(o.source, o.payment_method),
         o.created_at
  from orders o
  where o.resto_id = p_resto_id
    and o.payment_status = 'paid'
    and _normalize_payment_method(o.source, o.payment_method)
          in ('qris_static', 'transfer')
    and (o.created_at at time zone 'Asia/Jakarta')::date >= p_sejak
    and not exists (
      select 1 from bank_mutations m
      where m.matched_kind = 'order'
        and m.matched_id = o.id::text
    )
  order by o.created_at desc;
$$;

grant execute on function pembayaran_belum_cocok(text, date) to authenticated;

commit;

-- ─────────────────────────────────────────────────────────────────────
-- Hasilnya mengisi tutup buku harian
-- ─────────────────────────────────────────────────────────────────────
--
-- Kolom `qris_static_settled` dan `transfer_settled` di
-- daily_settlements selama ini selalu nol, dengan catatan "belum
-- dicocokkan". Sekarang ada yang mengisinya: jumlah pembayaran hari itu
-- yang sudah punya mutasinya.

begin;

create or replace function hitung_tercocok(p_resto_id uuid, p_tanggal date)
returns table (qris_static_settled bigint, transfer_settled bigint)
language sql
stable
security definer
set search_path = public
as $$
  with cocok as (
    select _normalize_payment_method(o.source, o.payment_method) as metode,
           o.total
    from orders o
    join bank_mutations m
      on m.matched_kind = 'order' and m.matched_id = o.id::text
    where o.resto_id = p_resto_id
      and o.payment_status = 'paid'
      and (o.created_at at time zone 'Asia/Jakarta')::date = p_tanggal
  )
  select
    coalesce((select sum(total) from cocok where metode = 'qris_static'), 0)::bigint,
    coalesce((select sum(total) from cocok where metode = 'transfer'), 0)::bigint;
$$;

grant execute on function hitung_tercocok(text, date) to authenticated;

-- Tutup buku ikut mengambilnya.
--
-- Badannya disalin dari tutup_buku_harian.sql; yang ditambah cuma dua
-- kolom yang tadinya selalu nol. Ditulis ulang dari ingatan, pengaman
-- "hari ini belum selesai" dan "masih ada shift terbuka" bisa ikut
-- hilang — dan keduanya yang menjaga angka bekunya berarti sesuatu.
create or replace function tutup_hari(
  p_resto_id uuid,
  p_tanggal date,
  p_note text default null)
returns daily_settlements
language plpgsql
security definer
set search_path = public
as $$
declare
  v_email text := auth.jwt() ->> 'email';
  v_angka record;
  v_cocok record;
  v_row daily_settlements;
begin
  if v_email is null then
    raise exception 'Harus masuk dulu.';
  end if;

  if not (is_super_admin()
          or is_resto_employee(p_resto_id, array['owner', 'finance'])) then
    raise exception 'Hanya Owner dan Finance yang boleh menutup buku.';
  end if;

  if p_tanggal >= (now() at time zone 'Asia/Jakarta')::date then
    raise exception 'Hari ini belum selesai. Tutup buku paling cepat besok.';
  end if;

  if exists (
    select 1 from cashier_shifts s
    where s.resto_id = p_resto_id
      and s.closed_at is null
      and (s.opened_at at time zone 'Asia/Jakarta')::date <= p_tanggal
  ) then
    raise exception 'Masih ada shift kasir yang belum ditutup.';
  end if;

  select * into v_angka from hitung_hari(p_resto_id, p_tanggal);
  select * into v_cocok from hitung_tercocok(p_resto_id, p_tanggal);

  insert into daily_settlements (
    resto_id, settled_on,
    cash_expected, qris_expected, qris_static_expected, transfer_expected,
    cash_counted, qris_settled, qris_static_settled, transfer_settled,
    gateway_fee, status, note, settled_by, settled_at
  ) values (
    p_resto_id, p_tanggal,
    v_angka.cash_expected, v_angka.qris_expected,
    v_angka.qris_static_expected, v_angka.transfer_expected,
    v_angka.cash_counted, v_angka.qris_settled,
    v_cocok.qris_static_settled, v_cocok.transfer_settled,
    v_angka.gateway_fee,
    'settled', nullif(btrim(coalesce(p_note, '')), ''), v_email, now()
  )
  on conflict (resto_id, settled_on) do update
    set cash_expected = excluded.cash_expected,
        qris_expected = excluded.qris_expected,
        qris_static_expected = excluded.qris_static_expected,
        transfer_expected = excluded.transfer_expected,
        cash_counted = excluded.cash_counted,
        qris_settled = excluded.qris_settled,
        qris_static_settled = excluded.qris_static_settled,
        transfer_settled = excluded.transfer_settled,
        gateway_fee = excluded.gateway_fee,
        status = 'settled',
        note = excluded.note,
        settled_by = excluded.settled_by,
        settled_at = excluded.settled_at
  returning * into v_row;

  return v_row;
end;
$$;

commit;


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 72 dari 122 — cara_tagih.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo — cara penagihan biaya aplikasi: boleh lebih dari satu.
--
-- Dulu satu nilai di payment_method: 'va' ATAU 'transfer'. Masalahnya
-- bukan di KaataGo Admin, melainkan di sisi merchant — tombol minta VA
-- di sana hanya memeriksa nominalnya, sama sekali tidak melihat setelan
-- admin. Jadi merchant yang disetel 'transfer' tetap melihat kedua
-- cara, dan setelan itu praktis tidak berpengaruh.
--
-- Sekarang daftar, dan sisi merchant menampilkan persis isinya.
--
-- Jalankan sekali:
--   supabase db query --linked -f supabase/cara_tagih.sql

begin;

alter table resto_billing
  add column if not exists cara_tagih text[] not null default array['va'];

-- Diisi dari payment_method yang lama, bukan dibiarkan memakai bawaan.
--
-- Merchant yang selama ini disetel 'transfer' tidak boleh tiba-tiba
-- ditagih lewat VA hanya karena kolomnya berganti bentuk — dan
-- sebaliknya. Hanya baris yang belum pernah disentuh yang diisi.
update resto_billing
set cara_tagih = case
      when payment_method = 'transfer' then array['transfer']
      else array['va']
    end
where cara_tagih = array['va']
  and payment_method is distinct from 'va';

-- Dua penjaga, dan yang pertama yang paling penting.
--
-- Daftar KOSONG berarti merchant punya tagihan tanpa satu pun cara
-- membayarnya: jatuh temponya tetap berjalan, dendanya tetap jalan, dan
-- tidak ada satu pun tombol di layarnya. Itu keadaan yang tidak boleh
-- bisa disimpan, bukan sekadar yang dihindari layar.
do $$
begin
  if not exists (
    select 1 from pg_constraint where conname = 'resto_billing_cara_tagih_tidak_kosong'
  ) then
    alter table resto_billing add constraint resto_billing_cara_tagih_tidak_kosong
      -- cardinality, BUKAN array_length.
      --
      -- array_length(x, 1) mengembalikan NULL untuk array kosong, dan
      -- CHECK yang berbunyi NULL dianggap LOLOS. Penjaga ini sempat
      -- ditulis begitu dan tidak menolak apa pun — ketahuan hanya
      -- karena dicoba sungguhan ke database, bukan dibaca ulang.
      check (cardinality(cara_tagih) >= 1);
  end if;

  if not exists (
    select 1 from pg_constraint where conname = 'resto_billing_cara_tagih_sah'
  ) then
    alter table resto_billing add constraint resto_billing_cara_tagih_sah
      check (cara_tagih <@ array['va', 'transfer']);
  end if;
end $$;

comment on column resto_billing.cara_tagih is
  'Cara bayar biaya aplikasi yang ditampilkan ke merchant: va, transfer, '
  'atau keduanya. Minimal satu.';

-- payment_method TIDAK dibuang.
--
-- Ia masih dibaca kode lama sampai semua pemakainya berpindah, dan
-- membuang kolom yang masih dibaca berarti galat yang muncul di layar
-- merchant, bukan di sini.

commit;


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 73 dari 122 — rekening_owner.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo - Owner dan Finance benar-benar bisa menambah rekening.
--
-- Jalankan SETELAH rekening_perusahaan.sql. Aman diulang.
--
-- Menambah rekening selama ini cuma berhasil untuk Super Admin, dan
-- bukan karena perannya dibatasi di suatu tempat. Ada dua hal yang
-- saling mengunci:
--
-- 1. Policy tulis `bank_accounts` mengizinkan baris yang SUDAH tertaut
--    ke resto si penulis. Saat menambah rekening baru, tautannya belum
--    ada — ia baru dibuat sesudah barisnya jadi. Jadi with-check-nya
--    memeriksa sesuatu yang mustahil ada, dan INSERT-nya selalu
--    ditolak. Super Admin lolos hanya karena is_super_admin() berdiri
--    di depan pemeriksaan itu.
--
-- 2. Bahkan seandainya nomor rekening itu sudah pernah dicatat resto
--    lain, policy BACA menyembunyikannya. Aplikasi mencarinya dulu
--    supaya tidak membuat baris kedua, tidak menemukan apa-apa, lalu
--    memasukkannya — dan unique index menolaknya sebagai duplikat.
--    Yang terbaca orang: "gagal menyimpan", tanpa sebab.
--
-- Keduanya diselesaikan di satu tempat: sebuah fungsi yang memeriksa
-- peran penulisnya sendiri, lalu mencari-atau-membuat rekeningnya dan
-- menautkannya dalam satu transaksi. Policy-nya tidak dilonggarkan —
-- yang dilakukan justru sebaliknya: pemeriksaannya jadi eksplisit dan
-- ada di satu tempat, bukan tersebar sebagai syarat yang tak terpenuhi.

begin;

create or replace function simpan_rekening(
  p_resto_id uuid,
  p_bank_name text,
  p_account_number text,
  p_account_holder text,
  p_label text default null,
  p_utama boolean default false
)
returns bank_accounts
language plpgsql
security definer
set search_path = public
as $fn$
declare
  v_bank text := btrim(p_bank_name);
  v_nomor text := btrim(p_account_number);
  v_nama text := btrim(p_account_holder);
  v_label text := nullif(btrim(coalesce(p_label, '')), '');
  v_row bank_accounts;
begin
  -- Perannya diperiksa di sini, bukan diserahkan ke policy: fungsi ini
  -- security definer, jadi ia melewati RLS dan harus membawa
  -- pemeriksaannya sendiri.
  if not (
    public.is_super_admin()
    or public.is_resto_employee(p_resto_id, array['owner', 'finance'])
  ) then
    raise exception 'Hanya Owner dan Finance yang bisa mengatur rekening.';
  end if;

  if v_bank = '' or v_nomor = '' or v_nama = '' then
    raise exception 'Bank, nomor rekening, dan nama pemilik wajib diisi.';
  end if;

  -- Cari dulu. Nomor yang sama di bank yang sama adalah rekening yang
  -- sama — termasuk kalau yang mencatatnya lebih dulu adalah cabang
  -- lain yang tidak terlihat dari sini.
  select * into v_row
  from bank_accounts
  where lower(bank_name) = lower(v_bank)
    and account_number = v_nomor;

  if not found then
    insert into bank_accounts (bank_name, account_number, account_holder,
                               label, created_by)
    values (v_bank, v_nomor, v_nama, v_label, auth.uid()::text)
    returning * into v_row;
  else
    -- Yang sudah ada tidak ditimpa namanya begitu saja: rekening milik
    -- bersama, dan resto yang menautkannya belakangan tidak berhak
    -- mengganti nama pemilik yang dipakai resto lain. Yang diperbarui
    -- cuma label kalau sebelumnya kosong.
    if v_row.label is null and v_label is not null then
      update bank_accounts set label = v_label, updated_at = now()
      where id = v_row.id
      returning * into v_row;
    end if;
  end if;

  -- Yang lama diturunkan lebih dulu; satu resto cuma boleh punya satu
  -- rekening utama, dan menaikkan yang baru duluan akan ditolak.
  if p_utama then
    update resto_bank_accounts set is_primary = false
    where resto_id = p_resto_id;
  end if;

  insert into resto_bank_accounts (resto_id, bank_account_id, is_primary)
  values (p_resto_id, v_row.id, p_utama)
  on conflict (resto_id, bank_account_id)
  do update set is_primary = excluded.is_primary;

  return v_row;
end;
$fn$;

revoke all on function simpan_rekening(text, text, text, text, text, boolean)
  from public, anon;
grant execute on function simpan_rekening(text, text, text, text, text, boolean)
  to authenticated;

commit;

-- ─────────────────────────────────────────────────────────────────────
-- Mengubah rekening yang sudah tertaut
-- ─────────────────────────────────────────────────────────────────────
--
-- Ini sebenarnya sudah bisa lewat policy biasa — tautannya sudah ada,
-- jadi with-check-nya terpenuhi. Yang tidak bisa adalah mengubah nomor
-- rekeningnya menjadi nomor yang sudah dipakai baris lain: unique index
-- menolaknya, dan barisnya tidak terlihat jadi orang tidak tahu kenapa.
-- Pesannya dibuat menjelaskan.

begin;

create or replace function _bentrok_rekening()
returns trigger
language plpgsql
as $fn$
begin
  if exists (
    select 1 from bank_accounts b
    where b.id <> new.id
      and lower(b.bank_name) = lower(btrim(new.bank_name))
      and b.account_number = btrim(new.account_number)
  ) then
    raise exception
      'Nomor rekening ini sudah terdaftar. Pakai yang sudah ada, jangan buat baru.';
  end if;
  return new;
end;
$fn$;

drop trigger if exists bentrok_rekening on bank_accounts;
create trigger bentrok_rekening
  before insert or update of bank_name, account_number on bank_accounts
  for each row
  execute function _bentrok_rekening();

commit;


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 74 dari 122 — shift_privasi.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo - kasir melihat shiftnya sendiri, bukan shift orang lain.
--
-- Jalankan SETELAH cashier_shift.sql dan buka_shift_terkunci.sql.
-- Aman diulang.
--
-- Riwayat shift menyebut nama, jam buka, jam tutup, dan selisih setiap
-- orang yang pernah memegang laci. Untuk Owner dan Finance itu memang
-- gunanya. Untuk sesama kasir, itu catatan kinerja orang lain — siapa
-- yang lacinya pernah kurang, berapa, dan berapa kali — dan tidak ada
-- pekerjaan di meja kasir yang membutuhkannya.
--
-- Yang tetap dilihat kasir: shiftnya sendiri, seluruhnya, termasuk
-- selisihnya. Selisih yang hanya bisa dilihat atasannya adalah tuduhan
-- yang tidak bisa dijawab.
--
-- Satu hal yang harus tetap diketahui kasir tanpa melihat barisnya:
-- bahwa laci sedang dipegang orang lain. Tanpa itu, tombol Buka Shift
-- terpajang, ditekan, lalu ditolak server dengan kalimat yang terbaca
-- sebagai kesalahan aplikasi. Itu dijawab fungsi di bawah, yang
-- menjawab "ada" atau "tidak ada" — tanpa menyebut siapa.

begin;

drop policy if exists "cashier_shifts: read" on cashier_shifts;
create policy "cashier_shifts: read" on cashier_shifts
  for select using (
    is_super_admin()
    or is_resto_employee(resto_id, array['owner', 'finance', 'admin'])
    or (
      is_resto_employee(resto_id, array['kasir'])
      and lower(coalesce(employee_email, '')) = lower(coalesce(auth.jwt() ->> 'email', ''))
    )
  );

commit;

-- Selisih kasir mengikuti aturan yang sama, dan alasannya lebih tajam:
-- daftar ini adalah daftar orang yang lacinya pernah kurang, berikut
-- nominalnya. Kasir melihat tanggungannya sendiri — yang memang harus
-- dilihatnya, karena ia yang melunasi.

begin;

drop policy if exists "cash_variances: read" on cash_variances;
create policy "cash_variances: read" on cash_variances
  for select using (
    is_super_admin()
    or is_resto_employee(resto_id, array['owner', 'finance', 'admin'])
    or (
      is_resto_employee(resto_id, array['kasir'])
      and lower(coalesce(employee_email, '')) = lower(coalesce(auth.jwt() ->> 'email', ''))
    )
  );

commit;

-- ─────────────────────────────────────────────────────────────────────
-- Ada yang sedang memegang laci?
-- ─────────────────────────────────────────────────────────────────────
--
-- Dipakai layar Shift Kasir untuk memutuskan menawarkan tombol Buka
-- Shift atau tidak. Jawabannya sengaja sesempit mungkin: ada atau tidak,
-- dan apakah itu shift orang yang sedang bertanya. Nama pemegangnya
-- tidak ikut — kalau ikut, seluruh pembatasan di atas jadi percuma.

begin;

create or replace function shift_terbuka_ringkas(p_resto_id uuid)
returns table (ada boolean, milik_saya boolean)
language sql
stable
security definer
set search_path = public
as $fn$
  select
    exists (
      select 1 from cashier_shifts s
      where s.resto_id = p_resto_id and s.closed_at is null
    ),
    exists (
      select 1 from cashier_shifts s
      where s.resto_id = p_resto_id
        and s.closed_at is null
        and lower(coalesce(s.employee_email, ''))
            = lower(coalesce(auth.jwt() ->> 'email', ''))
    )
  where is_super_admin()
     or is_resto_employee(p_resto_id,
          array['owner', 'finance', 'admin', 'kasir']);
$fn$;

revoke all on function shift_terbuka_ringkas(text) from public, anon;
grant execute on function shift_terbuka_ringkas(text) to authenticated;

commit;


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 75 dari 122 — terima_cash_pickup.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo - serah terima cash pickup, dan dua akun GL untuknya.
--
-- Jalankan SETELAH setor_dan_pickup.sql dan tutup_buku_harian.sql.
-- Aman diulang.
--
-- Sampai sekarang cash pickup diperlakukan sama dengan setoran bank:
-- uang keluar laci, lalu langsung dianggap mendarat di Total Saldo. Itu
-- tidak benar, dan ketidakbenarannya persis di bagian yang paling mahal.
--
-- Uang yang dijemput petugas sedang TIDAK berada di mana pun yang bisa
-- ditunjuk: ia bukan lagi di laci, dan belum juga di tangan perusahaan.
-- Menganggapnya sudah sampai berarti tidak ada satu pun angka di
-- aplikasi ini yang bisa menjawab pertanyaan "mana uang yang dijemput
-- Selasa lalu dan tidak pernah diserahkan?". Pertanyaannya tidak bisa
-- ditanyakan, jadi jawabannya tidak pernah dicari.
--
-- Sekarang uangnya singgah di akun tersendiri:
--
--   laci  --(kasir/admin buat pickup)-->  GL Cash Pickup
--   GL Cash Pickup  --(Finance/Owner terima)-->  GL Saldo Cash Perusahaan
--
-- Saldo GL Cash Pickup yang tidak nol adalah daftar pekerjaan: uang yang
-- sudah dibawa pergi dan belum diakui diterima siapa pun.

-- ─────────────────────────────────────────────────────────────────────
-- 1. Dua jenis akun GL baru
-- ─────────────────────────────────────────────────────────────────────

begin;

alter table gl_accounts drop constraint if exists gl_accounts_payment_method_check;
alter table gl_accounts add constraint gl_accounts_payment_method_check
  check (
    payment_method in
    ('cash', 'qris', 'qris_static', 'transfer', 'petty_cash',
     'income_aggregate', 'total_balance',
     'ppn', 'service', 'app_fee', 'suspense', 'suspense_petty', 'gateway_fee', 'discount',
     'subscription', 'subscription_discount', 'voucher', 'voucher_redeem',
     'capital', 'cash_variance', 'other_income',
     'cash_pickup', 'company_cash', 'company_bank', 'opening_balance'));

-- Cash Pickup sederet dengan akun titipan lain (21xxxxx): isinya bukan
-- milik siapa pun sampai serah terimanya selesai.
insert into gl_accounts (resto_id, payment_method, gl_code, gl_name)
select r.id, 'cash_pickup', '2100004', 'GL Cash Pickup'
from restaurants r
on conflict (resto_id, payment_method) do nothing;

-- Saldo Cash Perusahaan sederet dengan GL Total Saldo (199xxxx): ini
-- uang yang benar-benar sudah dipegang perusahaan.
insert into gl_accounts (resto_id, payment_method, gl_code, gl_name)
select r.id, 'company_cash', '1990002', 'GL Saldo Cash Perusahaan'
from restaurants r
on conflict (resto_id, payment_method) do nothing;

commit;

-- ─────────────────────────────────────────────────────────────────────
-- 2. Kolom serah terimanya
-- ─────────────────────────────────────────────────────────────────────
--
-- Terpisah dari kolom review yang sudah ada, dan memang harus terpisah:
-- review menjawab "setorannya sah atau tidak", serah terima menjawab
-- "uangnya sudah ada di tangan kami". Menumpuk keduanya di satu kolom
-- membuat pickup yang disetujui tapi belum diserahkan tidak bisa
-- dibedakan dari yang sudah.

begin;

alter table cash_deposits add column if not exists received_at timestamptz;
alter table cash_deposits add column if not exists received_by text;

-- Nama karyawan yang menerima, dibekukan saat itu juga. Membacanya dari
-- `employees` setiap kali berarti tanda terima berubah isinya kalau
-- orangnya berganti nama atau keluar.
alter table cash_deposits add column if not exists received_by_name text;

-- Yang benar-benar dihitung saat diterima. Boleh berbeda dari nominal
-- yang dicatat kasir — dan kalau berbeda, itu justru temuannya. Angka
-- yang dipaksa sama dengan catatan awal tidak pernah bisa menemukan
-- apa pun.
alter table cash_deposits add column if not exists received_amount bigint;

-- Nomor segel yang dibaca penerima, dan bukti terimanya.
alter table cash_deposits add column if not exists received_seal text;
alter table cash_deposits add column if not exists receipt_proof text;

commit;

-- ─────────────────────────────────────────────────────────────────────
-- 3. Pickup singgah di GL Cash Pickup, bukan langsung ke Total Saldo
-- ─────────────────────────────────────────────────────────────────────

begin;

create or replace function log_cash_deposit_journal()
returns trigger
language plpgsql
security definer
set search_path = public
as $fn$
declare
  v_cash_gl record;
  v_lawan record;
  v_date date := (now() at time zone 'Asia/Jakarta')::date;
  v_time time := (now() at time zone 'Asia/Jakarta')::time;
  v_ref text := upper(substr(new.id::text, 1, 8));
  v_pickup boolean := coalesce(new.method, 'setor') = 'pickup';
  v_sebut text := case when v_pickup then 'Cash pickup' else 'Setor tunai' end;
begin
  -- Uang tunai meninggalkan laci → kredit GL Cash. Sama untuk keduanya:
  -- yang berbeda bukan lacinya, melainkan ke mana uangnya pergi.
  select * into v_cash_gl from _gl_account_for(new.resto_id, 'cash');
  if v_cash_gl.gl_code is not null and v_cash_gl.gl_code <> '' then
    insert into gl_journal_entries (
      resto_id, entry_date, entry_time, gl_code, gl_name,
      reference_type, reference_id, amount, entry_type, description
    ) values (
      new.resto_id, v_date, v_time,
      v_cash_gl.gl_code, v_cash_gl.gl_name, 'cash_deposit', new.id::text,
      new.amount, 'credit', v_sebut || ' #' || v_ref
    );
  end if;

  -- Setoran mendarat di rekening. Pickup belum mendarat di mana pun —
  -- ia sedang dibawa orang, dan itulah yang dicatat GL Cash Pickup.
  select * into v_lawan from _gl_account_for(
    new.resto_id, case when v_pickup then 'cash_pickup' else 'total_balance' end);
  if v_lawan.gl_code is not null and v_lawan.gl_code <> '' then
    insert into gl_journal_entries (
      resto_id, entry_date, entry_time, gl_code, gl_name,
      reference_type, reference_id, amount, entry_type, description
    ) values (
      new.resto_id, v_date, v_time,
      v_lawan.gl_code, v_lawan.gl_name, 'cash_deposit', new.id::text,
      new.amount, 'debit',
      case when v_pickup
           then 'Dijemput petugas #' || v_ref
           else 'Terima setoran tunai #' || v_ref end
    );
  end if;

  return new;
end;
$fn$;

commit;

-- ─────────────────────────────────────────────────────────────────────
-- 4. Serah terimanya
-- ─────────────────────────────────────────────────────────────────────
--
-- Hanya Finance dan Owner. Yang membuat pickup adalah kasir atau admin;
-- kalau ia juga yang menyatakan uangnya sudah diterima, tidak ada satu
-- pun tangan kedua di sepanjang jalannya uang itu.

begin;

create or replace function terima_pickup(
  p_id uuid,
  p_amount bigint,
  p_officer text,
  p_proof text,
  p_seal text default null
)
returns cash_deposits
language plpgsql
security definer
set search_path = public
as $fn$
declare
  v_email text := auth.jwt() ->> 'email';
  v_row cash_deposits;
  v_nama text;
  v_gl_pickup record;
  v_gl_kas record;
  v_date date := (now() at time zone 'Asia/Jakarta')::date;
  v_time time := (now() at time zone 'Asia/Jakarta')::time;
  v_ref text;
begin
  if v_email is null then
    raise exception 'Harus masuk dulu.';
  end if;

  select * into v_row from cash_deposits where id = p_id;
  if not found then
    raise exception 'Pickup tidak ditemukan.';
  end if;

  if not (is_super_admin()
          or is_resto_employee(v_row.resto_id, array['owner', 'finance'])) then
    raise exception 'Hanya Finance dan Owner yang bisa menerima cash pickup.';
  end if;

  if coalesce(v_row.method, 'setor') <> 'pickup' then
    raise exception 'Yang ini setoran bank, bukan cash pickup.';
  end if;

  if v_row.received_at is not null then
    raise exception 'Pickup ini sudah diterima.';
  end if;

  if p_amount is null or p_amount <= 0 then
    raise exception 'Jumlah yang diterima wajib diisi.';
  end if;

  if coalesce(btrim(p_officer), '') = '' then
    raise exception 'Nama petugas yang menyerahkan wajib diisi.';
  end if;

  if coalesce(btrim(p_proof), '') = '' then
    raise exception 'Bukti terima wajib dilampirkan.';
  end if;

  -- Namanya dibekukan di barisnya. Tanda terima yang isinya ikut
  -- berubah saat orangnya berganti nama bukan tanda terima.
  select e.name into v_nama
  from employees e
  where lower(e.email) = lower(v_email)
    and e.resto_id = v_row.resto_id
  limit 1;

  update cash_deposits set
    received_at = now(),
    received_by = v_email,
    received_by_name = coalesce(nullif(btrim(v_nama), ''), v_email),
    received_amount = p_amount,
    received_seal = nullif(btrim(coalesce(p_seal, '')), ''),
    receipt_proof = p_proof,
    picked_up_by = coalesce(nullif(btrim(picked_up_by), ''), btrim(p_officer))
  where id = p_id
  returning * into v_row;

  v_ref := upper(substr(v_row.id::text, 1, 8));

  -- Uang meninggalkan titipan → kredit GL Cash Pickup.
  select * into v_gl_pickup from _gl_account_for(v_row.resto_id, 'cash_pickup');
  if v_gl_pickup.gl_code is not null and v_gl_pickup.gl_code <> '' then
    insert into gl_journal_entries (
      resto_id, entry_date, entry_time, gl_code, gl_name,
      reference_type, reference_id, amount, entry_type, description
    ) values (
      v_row.resto_id, v_date, v_time,
      v_gl_pickup.gl_code, v_gl_pickup.gl_name, 'cash_deposit',
      v_row.id::text, p_amount, 'credit', 'Serah terima pickup #' || v_ref
    );
  end if;

  -- Dan sampai di perusahaan → debit GL Saldo Cash Perusahaan.
  select * into v_gl_kas from _gl_account_for(v_row.resto_id, 'company_cash');
  if v_gl_kas.gl_code is not null and v_gl_kas.gl_code <> '' then
    insert into gl_journal_entries (
      resto_id, entry_date, entry_time, gl_code, gl_name,
      reference_type, reference_id, amount, entry_type, description
    ) values (
      v_row.resto_id, v_date, v_time,
      v_gl_kas.gl_code, v_gl_kas.gl_name, 'cash_deposit',
      v_row.id::text, p_amount, 'debit',
      'Terima cash pickup #' || v_ref ||
      case when p_amount <> v_row.amount
           then ' (dicatat ' || to_char(v_row.amount, 'FM999G999G999G999') || ')'
           else '' end
    );
  end if;

  return v_row;
end;
$fn$;

revoke all on function terima_pickup(uuid, bigint, text, text, text)
  from public, anon;
grant execute on function terima_pickup(uuid, bigint, text, text, text)
  to authenticated;

commit;

-- ─────────────────────────────────────────────────────────────────────
-- 5. Tutup buku: Admin ikut
-- ─────────────────────────────────────────────────────────────────────
--
-- Menutup hari adalah pekerjaan operasional — memastikan shiftnya sudah
-- ditutup dan angkanya sudah berhenti bergerak. Yang tetap tidak
-- dipegang admin adalah rekonsiliasi mutasi bank: itu pemeriksaan, dan
-- pemeriksaan tidak dipegang orang yang sehari-hari memegang lacinya.

begin;

drop policy if exists "daily_settlements: finance write" on daily_settlements;
create policy "daily_settlements: finance write" on daily_settlements
  for all using (
    is_super_admin()
    or is_resto_employee(resto_id, array['owner', 'finance', 'admin'])
  ) with check (
    is_super_admin()
    or is_resto_employee(resto_id, array['owner', 'finance', 'admin'])
  );

commit;


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 76 dari 122 — uam_menu.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo - parameter akses menu per resto, per peran.
--
-- Jalankan kapan saja setelah employees ada. Aman diulang.
--
-- Sampai sekarang peran menentukan segalanya: setiap kasir di setiap
-- merchant melihat menu yang sama persis. Padahal merchantnya tidak
-- sama — ada yang kasirnya memang mencatat pengeluaran, ada yang
-- kasirnya hanya melayani dan tidak boleh menyentuh apa pun selain
-- pesanan.
--
-- Tabel ini menjawab itu: KaataGo Admin menentukan, per resto dan per
-- peran, menu mana yang muncul dan apakah isinya boleh diubah.
--
-- ── Yang TIDAK dilakukan tabel ini ────────────────────────────────────
--
-- Ia tidak memberi hak. RLS tetap lantai keamanannya, dan tidak satu
-- baris pun di sini menyentuhnya. Akibatnya satu arah dan disengaja:
-- parameter ini hanya bisa MEMPERSEMPIT apa yang sudah boleh dilakukan
-- sebuah peran, tidak pernah melebarkan. Memberi kasir menu Mapping GL
-- lewat tabel ini tidak membuat servernya mengizinkan apa pun — yang
-- terjadi cuma layar yang terbuka lalu ditolak.
--
-- Karena itu juga: baris yang TIDAK ADA berarti akses penuh. Merchant
-- yang belum pernah disentuh KaataGo Admin berjalan persis seperti
-- sebelumnya, dan tidak ada satu pun orang yang kehilangan menunya
-- karena fitur ini dipasang.

begin;

create table if not exists menu_access (
  resto_id uuid not null references restaurants (id) on delete cascade,

  -- 'owner' | 'admin' | 'finance' | 'kasir' | 'chef'
  --
  -- Super Admin sengaja tidak bisa diatur di sini. Ia yang mengatur;
  -- peran yang bisa mengunci dirinya sendiri dari layar pengaturannya
  -- adalah pintu yang kuncinya tertinggal di dalam.
  role text not null,

  -- Nama menunya, apa adanya seperti yang tertulis di aplikasi.
  menu_key text not null,

  -- 'none' | 'view' | 'edit'
  level text not null default 'edit',

  updated_by text,
  updated_at timestamptz not null default now(),

  primary key (resto_id, role, menu_key)
);

alter table menu_access drop constraint if exists menu_access_role_check;
alter table menu_access add constraint menu_access_role_check
  check (role in ('owner', 'admin', 'finance', 'kasir', 'chef'));

alter table menu_access drop constraint if exists menu_access_level_check;
alter table menu_access add constraint menu_access_level_check
  check (level in ('none', 'view', 'edit'));

commit;

begin;

alter table menu_access enable row level security;

-- Dibaca pegawai merchantnya sendiri. Harus: aplikasi di tangan kasir
-- perlu tahu menu apa yang boleh muncul untuknya, dan yang menanyakannya
-- adalah perangkat orang itu.
drop policy if exists "menu_access: staff read" on menu_access;
create policy "menu_access: staff read" on menu_access
  for select using (
    is_super_admin()
    or is_resto_employee(resto_id,
         array['owner', 'admin', 'finance', 'kasir', 'chef'])
  );

-- Ditulis KaataGo Admin saja. Kalau Owner bisa mengaturnya sendiri,
-- parameter ini berhenti jadi parameter dan jadi sekadar preferensi —
-- dan yang dibatasi bisa membatalkan pembatasannya.
drop policy if exists "menu_access: super admin write" on menu_access;
create policy "menu_access: super admin write" on menu_access
  for all using (is_super_admin()) with check (is_super_admin());

commit;


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 77 dari 122 — layar_pelanggan_rinci.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo - layar pelanggan menampilkan rincian, bukan cuma nominal.
--
-- Jalankan SETELAH customer_display.sql. Aman diulang.
--
-- Sampai sekarang layar depan cuma bisa menyebut satu angka dan satu QR.
-- Untuk QRIS dinamis itu memang cukup — yang dilihat pelanggan adalah
-- kode yang dipindainya. Untuk cara bayar yang lain, ia tidak
-- menampilkan apa pun yang berguna:
--
--   - Tunai: pelanggan menyerahkan uang tanpa pernah melihat apa saja
--     yang ditagihkan. Perbedaan antara yang dipesan dan yang ditagih
--     baru ketahuan setelah struk tercetak, kalau ketahuan.
--   - QRIS Statis: QR-nya milik merchant dan berupa gambar, bukan teks
--     EMVCo yang bisa digambar ulang — jadi tidak ada yang bisa dipindai
--     pelanggan dari layar depan sama sekali.
--   - Transfer: nomor rekeningnya cuma ada di layar kasir, dan dibacakan
--     dengan suara di tengah keramaian.
--
-- Kolom di bawah ini yang membuat ketiganya bisa ditampilkan.

begin;

-- Cara bayar yang sedang berjalan, supaya layar depan tahu harus
-- menampilkan apa. Null untuk baris lama.
alter table customer_displays add column if not exists payment_method text;

-- Rincian pesanannya: [{"nama": "...", "qty": 2, "total": 40000}, ...]
--
-- Disalin, bukan ditunjuk ke pesanannya — dengan alasan yang sama
-- seperti nominalnya: di alur kasir, pesanannya baru dibuat sesudah
-- pembayaran dikonfirmasi.
alter table customer_displays add column if not exists items jsonb;

-- Gambar QR statis milik merchant.
alter table customer_displays add column if not exists qr_image_url text;

-- Rekening tujuan transfer, disalin saat itu juga. Membacanya dari
-- `bank_accounts` di perangkat layar depan berarti perangkat itu perlu
-- hak baca atas rekening perusahaan — untuk menampilkan satu baris yang
-- memang sedang ditunjukkan ke pelanggan.
alter table customer_displays add column if not exists bank_name text;
alter table customer_displays add column if not exists account_number text;
alter table customer_displays add column if not exists account_holder text;

commit;

begin;

-- Fungsi lamanya dibuang lebih dulu, bukan ditimpa.
--
-- `create or replace` dengan daftar parameter yang berbeda TIDAK
-- menimpa apa pun — ia membuat fungsi KEDUA dengan nama yang sama. Yang
-- dipanggil aplikasi kemudian bergantung pada pencocokan tipe, dan yang
-- lama tetap ada untuk dipanggil siapa pun yang belum diperbarui.
drop function if exists set_customer_display(text, text, bigint, text, text);

create or replace function set_customer_display(
  p_resto_id uuid,
  p_status text,
  p_amount bigint default null,
  p_qr_string text default null,
  p_label text default null,
  p_payment_method text default null,
  p_items jsonb default null,
  p_qr_image_url text default null,
  p_bank_name text default null,
  p_account_number text default null,
  p_account_holder text default null
)
returns void
language plpgsql
security definer
set search_path = public
as $fn$
begin
  if not (is_super_admin()
          or is_resto_employee(p_resto_id, array['owner', 'admin', 'kasir'])) then
    raise exception 'Tidak berwenang atas layar merchant ini';
  end if;

  insert into customer_displays (
    resto_id, status, amount, qr_string, label,
    payment_method, items, qr_image_url,
    bank_name, account_number, account_holder,
    updated_by, updated_at
  ) values (
    p_resto_id, coalesce(p_status, 'idle'), p_amount, p_qr_string, p_label,
    p_payment_method, p_items, p_qr_image_url,
    p_bank_name, p_account_number, p_account_holder,
    auth.jwt() ->> 'email', now()
  )
  -- Pembaruan susulan tidak menghapus rincian yang sudah ada.
  --
  -- Layar QRIS dinamis memanggil fungsi ini untuk kedua kalinya begitu
  -- QR-nya terbit dari penyedia pembayaran, dan yang dibawanya cuma
  -- nominal dan QR — ia tidak memegang isi keranjangnya. Tanpa coalesce
  -- di bawah, panggilan kedua itu menghapus rincian pesanan yang baru
  -- saja ditampilkan.
  --
  -- Kecuali saat dipadamkan: 'idle' mengosongkan semuanya, karena
  -- tagihan orang sebelumnya tidak boleh tertinggal di depan pelanggan
  -- berikutnya.
  on conflict (resto_id) do update
    set status = excluded.status,
        amount = excluded.amount,
        qr_string = excluded.qr_string,
        label = excluded.label,
        payment_method = case when excluded.status = 'idle' then null
          else coalesce(excluded.payment_method, customer_displays.payment_method) end,
        items = case when excluded.status = 'idle' then null
          else coalesce(excluded.items, customer_displays.items) end,
        qr_image_url = case when excluded.status = 'idle' then null
          else coalesce(excluded.qr_image_url, customer_displays.qr_image_url) end,
        bank_name = case when excluded.status = 'idle' then null
          else coalesce(excluded.bank_name, customer_displays.bank_name) end,
        account_number = case when excluded.status = 'idle' then null
          else coalesce(excluded.account_number, customer_displays.account_number) end,
        account_holder = case when excluded.status = 'idle' then null
          else coalesce(excluded.account_holder, customer_displays.account_holder) end,
        updated_by = excluded.updated_by,
        updated_at = now();
end;
$fn$;

revoke all on function set_customer_display(
  text, text, bigint, text, text, text, jsonb, text, text, text, text)
  from public, anon;
grant execute on function set_customer_display(
  text, text, bigint, text, text, text, jsonb, text, text, text, text)
  to authenticated;

commit;


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 78 dari 122 — stok_lepas_10_menit.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo - stok yang dipesan dan tidak dibayar kembali ke rak
-- setelah 10 menit, bukan 30.
--
-- Jalankan SETELAH qris_hangus.sql dan stok_terkunci.sql. Aman diulang.
--
-- ── Kapan sebenarnya stoknya terkunci ────────────────────────────────
--
-- Bukan saat pelanggan sedang memilih. Selama keranjangnya belum
-- dikirim, tidak ada satu pun baris di basis data yang tahu ia ada —
-- stok baru berkurang saat pesanannya dibuat, lewat `ambil_stok`.
--
-- Jadi yang dipersingkat di sini adalah tenggang antara pesanan dibuat
-- dan pembayarannya datang. Itu memang jendela yang dimaksud: selama
-- jendela itu terbuka, porsi terakhir tercatat sudah terjual kepada
-- orang yang mungkin tidak pernah kembali, dan pelanggan berikutnya —
-- yang berdiri di depan kasir dengan uang di tangan — ditolak.
--
-- ── Kenapa pesanannya ikut hangus di menit yang sama ─────────────────
--
-- Melepas stoknya saja, dan membiarkan pesanannya menunggu sampai menit
-- ke-30, akan melahirkan keadaan yang lebih buruk daripada keduanya:
-- pesanan yang masih bisa dibayar padahal barangnya sudah dijual ke
-- orang lain. Yang membayarnya akan menunggu makanan yang tidak ada.
--
-- Karena itu tenggangnya satu: 10 menit, dan keduanya berakhir
-- bersamaan. Pembayaran yang datang terlambat tetap tidak hilang —
-- `bangkitkan_pesanan_terbayar` mengembalikan pesanan yang hangus
-- menjadi lunas dan mengambil stoknya lagi, dan kalau stoknya sudah
-- habis, penolakannya terjadi di tempat yang bisa ditangani orang.

begin;

create or replace function expire_unpaid_cash_orders()
returns integer
language plpgsql
security definer
set search_path = public
as $fn$
declare
  v_count integer;
  v_baris record;
begin
  v_count := 0;
  for v_baris in
    update orders
    set payment_status = 'expired'
    where payment_status = 'pending'
      and source = 'customer'
      -- Tunai, QRIS, dan QRIS Statis. Yang menentukan bukan cara
      -- bayarnya melainkan kenyataan yang sama pada ketiganya: pesanan
      -- yang tidak pernah dilunasi menahan stok dan menempati layar
      -- kasir maupun dapur.
      --
      -- Pelanggan yang masuk dan yang tidak masuk sama saja di sini:
      -- yang menahan stok adalah pesanannya, bukan akunnya.
      and _normalize_payment_method(source, payment_method)
            in ('cash', 'qris', 'qris_static')
      and created_at <= now() - interval '10 minutes'
    returning resto_id, items
  loop
    perform kembalikan_stok(v_baris.resto_id, v_baris.items);
    v_count := v_count + 1;
  end loop;
  return v_count;
end;
$fn$;

commit;


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 79 dari 122 — rekening_kaatago_terbaca.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo - merchant benar-benar bisa membaca rekening KaataGo.
--
-- Jalankan SETELAH cara_tagih.sql. Aman diulang.
--
-- cara_tagih.sql sudah membuka baris `bank_accounts` milik resto
-- platform untuk semua orang. Itu ternyata belum cukup, dan
-- kekurangannya baru terlihat sekarang: aplikasi tidak membaca
-- `bank_accounts` secara langsung. Ia membacanya lewat
-- `resto_bank_accounts` — tabel penaut yang menjawab "rekening mana
-- dipakai resto mana" — dan policy baca tabel itu menuntut si pembaca
-- karyawan resto yang bersangkutan.
--
-- Merchant bukan karyawan 'kaatago'. Jadi baris penautnya tidak
-- terlihat, daftarnya kembali kosong, dan yang ditagih lewat transfer
-- melihat kartu rekening yang tidak berisi apa-apa — persis keadaan yang
-- ingin dihilangkan cara_tagih.sql.
--
-- Yang dibuka di sini cuma baris penaut milik resto platform. Isinya
-- tidak menyebut apa pun selain "rekening ini milik KaataGo", dan itu
-- memang yang sedang ditunjukkan ke merchant.

begin;

drop policy if exists "resto_bank_accounts: staff read" on resto_bank_accounts;
create policy "resto_bank_accounts: staff read" on resto_bank_accounts
  for select using (
    is_super_admin()
    or resto_id = 'kaatago'
    or is_resto_employee(resto_id,
         array['owner', 'finance', 'admin', 'kasir'])
  );

commit;


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 80 dari 122 — jurnal_cash_pickup_benar.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo - jurnal cash pickup diperbaiki, dan jalur Suspense dipulihkan.
--
-- Jalankan SETELAH terima_cash_pickup.sql. Aman diulang.
--
-- Tiga kekeliruan, dan dua di antaranya saya buat sendiri di
-- terima_cash_pickup.sql.
--
-- ── 1. Arah debit-kreditnya terbalik ─────────────────────────────────
--
-- Seluruh pembukuan aplikasi ini memakai satu arah: uang MENINGGALKAN
-- sebuah akun dicatat debit, uang MASUK ke sebuah akun dicatat kredit.
-- Itu yang dipakai setoran tunai, petty cash, dan semuanya.
--
-- Jurnal pickup yang saya tulis memakai arah kebalikannya. Saya
-- menyalinnya dari cash_deposit.sql — berkas lama yang memang berarah
-- sebaliknya dan sudah lama digantikan rilis_setor_petty_inbox.sql.
-- Akibatnya panah dan warnanya terbaca terbalik di Jurnal GL, dan itu
-- persis yang terlihat.
--
-- ── 2. Jalur Suspense ikut tertimpa ──────────────────────────────────
--
-- terima_cash_pickup.sql menulis ulang log_cash_deposit_journal
-- seluruhnya, dan yang ditulis ulang itu versi LAMA. Jadi sejak
-- dijalankan, setoran bank biasa berhenti singgah di GL Suspense
-- Setoran dan langsung masuk Total Saldo — persetujuan Finance jadi
-- tidak punya bekas apa pun di pembukuan.
--
-- ── 3. Pickup yang ditolak dilepas dari akun yang salah ──────────────
--
-- Pickup masuk lewat GL Cash Pickup, tapi penolakannya melepas titipan
-- dari GL Suspense Setoran — akun yang tidak pernah menerima uang itu.
-- Hasilnya persis seperti yang dibilang: tidak balance. GL Suspense
-- jadi minus sebesar pickup yang ditolak, dan GL Cash Pickup menyimpan
-- uang yang sudah kembali ke laci.
--
-- Sesudah berkas ini, alurnya:
--
--   setor  : Cash (debit) → Suspense (kredit)
--            disetujui  : Suspense (debit) → Total Saldo (kredit)
--            ditolak    : Suspense (debit) → Cash (kredit)
--
--   pickup : Cash (debit) → GL Cash Pickup (kredit)
--            diterima   : GL Cash Pickup (debit) → Saldo Cash Perusahaan (kredit)
--            ditolak    : GL Cash Pickup (debit) → Cash (kredit)

begin;

create or replace function log_cash_deposit_journal()
returns trigger
language plpgsql
security definer
set search_path = public
as $fn$
declare
  v_cash_gl record;
  v_lawan record;
  v_date date := (now() at time zone 'Asia/Jakarta')::date;
  v_time time := (now() at time zone 'Asia/Jakarta')::time;
  v_ref text := upper(substr(new.id::text, 1, 8));
  v_pickup boolean := coalesce(new.method, 'setor') = 'pickup';
begin
  -- Uang meninggalkan laci → debit GL Cash. Sama untuk keduanya.
  select * into v_cash_gl from _gl_account_for(new.resto_id, 'cash');
  if v_cash_gl.gl_code is not null and v_cash_gl.gl_code <> '' then
    insert into gl_journal_entries (
      resto_id, entry_date, entry_time, gl_code, gl_name,
      reference_type, reference_id, amount, entry_type, description
    ) values (
      new.resto_id, v_date, v_time,
      v_cash_gl.gl_code, v_cash_gl.gl_name, 'cash_deposit', new.id::text,
      new.amount, 'debit',
      case when v_pickup
           then 'Cash pickup #' || v_ref || ' (menunggu serah terima)'
           else 'Setor tunai #' || v_ref || ' (menunggu approval)' end
    );
  end if;

  -- Dan singgah: setoran di GL Suspense, pickup di GL Cash Pickup.
  -- Keduanya titipan, bedanya siapa yang harus menyelesaikannya.
  select * into v_lawan from _gl_account_for(
    new.resto_id, case when v_pickup then 'cash_pickup' else 'suspense' end);
  if v_lawan.gl_code is not null and v_lawan.gl_code <> '' then
    insert into gl_journal_entries (
      resto_id, entry_date, entry_time, gl_code, gl_name,
      reference_type, reference_id, amount, entry_type, description
    ) values (
      new.resto_id, v_date, v_time,
      v_lawan.gl_code, v_lawan.gl_name, 'cash_deposit', new.id::text,
      new.amount, 'credit',
      case when v_pickup
           then 'Dijemput petugas #' || v_ref
           else 'Titipan setoran #' || v_ref end
    );
  end if;

  return new;
end;
$fn$;

commit;

-- ─────────────────────────────────────────────────────────────────────
-- Disetujui atau ditolak: dilepas dari akun yang memang menerimanya
-- ─────────────────────────────────────────────────────────────────────

begin;

create or replace function log_cash_deposit_review()
returns trigger
language plpgsql
security definer
set search_path = public
as $fn$
declare
  v_titipan_gl record;
  v_target_gl record;
  v_date date := (now() at time zone 'Asia/Jakarta')::date;
  v_time time := (now() at time zone 'Asia/Jakarta')::time;
  v_ref text := upper(substr(new.id::text, 1, 8));
  v_pickup boolean := coalesce(new.method, 'setor') = 'pickup';
  v_sebut text := case when v_pickup then 'Cash pickup' else 'Setoran' end;
  v_target text;
  v_note text;
begin
  if new.status = old.status or old.status <> 'pending' then
    return new;
  end if;

  -- Pickup yang baru saja diterima menulis jurnalnya sendiri di
  -- `terima_pickup`, berikut jumlah yang benar-benar dihitung penerima —
  -- yang boleh berbeda dari yang dicatat kasir. Kalau trigger ini ikut
  -- bekerja, uang yang sama tercatat dua kali, dan yang kedua memakai
  -- angka yang salah.
  --
  -- Diperiksa lewat `received_at`, bukan dengan mematikan triggernya:
  -- mematikan trigger menuntut kunci tabel yang menahan seluruh kasir
  -- yang sedang mencatat setoran.
  if coalesce(new.method, 'setor') = 'pickup' and new.received_at is not null then
    return new;
  end if;

  -- Dilepas dari akun tempat uangnya singgah — dan itu bergantung pada
  -- caranya keluar laci, bukan pada satu akun yang dipakai semuanya.
  select * into v_titipan_gl from _gl_account_for(
    new.resto_id, case when v_pickup then 'cash_pickup' else 'suspense' end);
  if v_titipan_gl.gl_code is not null and v_titipan_gl.gl_code <> '' then
    insert into gl_journal_entries (
      resto_id, entry_date, entry_time, gl_code, gl_name,
      reference_type, reference_id, amount, entry_type, description
    ) values (
      new.resto_id, v_date, v_time,
      v_titipan_gl.gl_code, v_titipan_gl.gl_name, 'cash_deposit',
      new.id::text, new.amount, 'debit',
      'Titipan ' || lower(v_sebut) || ' #' || v_ref || ' dilepas'
    );
  end if;

  if new.status = 'approved' then
    -- Pickup yang disetujui lewat jalur ini jarang terjadi — serah
    -- terimanya punya fungsinya sendiri. Tetap diarahkan ke akun yang
    -- benar supaya tidak ada jalan yang meninggalkan jurnal timpang.
    v_target := case when v_pickup then 'company_cash' else 'total_balance' end;
    v_note := v_sebut || ' #' || v_ref || ' disetujui';
  else
    -- Ditolak: uangnya kembali menjadi tanggung jawab laci kasir.
    v_target := 'cash';
    v_note := v_sebut || ' #' || v_ref || ' ditolak, kembali ke kas';
  end if;

  select * into v_target_gl from _gl_account_for(new.resto_id, v_target);
  if v_target_gl.gl_code is not null and v_target_gl.gl_code <> '' then
    insert into gl_journal_entries (
      resto_id, entry_date, entry_time, gl_code, gl_name,
      reference_type, reference_id, amount, entry_type, description
    ) values (
      new.resto_id, v_date, v_time,
      v_target_gl.gl_code, v_target_gl.gl_name, 'cash_deposit',
      new.id::text, new.amount, 'credit', v_note
    );
  end if;

  return new;
end;
$fn$;

commit;

-- ─────────────────────────────────────────────────────────────────────
-- Serah terimanya, dengan arah yang benar
-- ─────────────────────────────────────────────────────────────────────

begin;

create or replace function terima_pickup(
  p_id uuid,
  p_amount bigint,
  p_officer text,
  p_proof text,
  p_seal text default null
)
returns cash_deposits
language plpgsql
security definer
set search_path = public
as $fn$
declare
  v_email text := auth.jwt() ->> 'email';
  v_row cash_deposits;
  v_nama text;
  v_gl_pickup record;
  v_gl_kas record;
  v_date date := (now() at time zone 'Asia/Jakarta')::date;
  v_time time := (now() at time zone 'Asia/Jakarta')::time;
  v_ref text;
begin
  if v_email is null then
    raise exception 'Harus masuk dulu.';
  end if;

  select * into v_row from cash_deposits where id = p_id;
  if not found then
    raise exception 'Pickup tidak ditemukan.';
  end if;

  if not (is_super_admin()
          or is_resto_employee(v_row.resto_id, array['owner', 'finance'])) then
    raise exception 'Hanya Finance dan Owner yang bisa menerima cash pickup.';
  end if;

  if coalesce(v_row.method, 'setor') <> 'pickup' then
    raise exception 'Yang ini setoran bank, bukan cash pickup.';
  end if;

  if v_row.received_at is not null then
    raise exception 'Pickup ini sudah diterima.';
  end if;

  if p_amount is null or p_amount <= 0 then
    raise exception 'Jumlah yang diterima wajib diisi.';
  end if;

  if coalesce(btrim(p_officer), '') = '' then
    raise exception 'Nama petugas yang menyerahkan wajib diisi.';
  end if;

  if coalesce(btrim(p_proof), '') = '' then
    raise exception 'Bukti terima wajib dilampirkan.';
  end if;

  select e.name into v_nama
  from employees e
  where lower(e.email) = lower(v_email)
    and e.resto_id = v_row.resto_id
  limit 1;

  -- Statusnya ikut jadi 'approved' supaya pickup yang sudah diserahkan
  -- berhenti terhitung sebagai pengajuan yang menunggu keputusan.
  -- Jurnalnya ditulis di bawah, bukan oleh trigger review — trigger itu
  -- sudah tahu harus mundur begitu `received_at` terisi.
  update cash_deposits set
    received_at = now(),
    received_by = v_email,
    received_by_name = coalesce(nullif(btrim(v_nama), ''), v_email),
    received_amount = p_amount,
    received_seal = nullif(btrim(coalesce(p_seal, '')), ''),
    receipt_proof = p_proof,
    status = 'approved',
    reviewed_by = v_email,
    reviewed_at = now(),
    picked_up_by = coalesce(nullif(btrim(picked_up_by), ''), btrim(p_officer))
  where id = p_id
  returning * into v_row;

  v_ref := upper(substr(v_row.id::text, 1, 8));

  -- Uang meninggalkan titipan → debit GL Cash Pickup.
  select * into v_gl_pickup from _gl_account_for(v_row.resto_id, 'cash_pickup');
  if v_gl_pickup.gl_code is not null and v_gl_pickup.gl_code <> '' then
    insert into gl_journal_entries (
      resto_id, entry_date, entry_time, gl_code, gl_name,
      reference_type, reference_id, amount, entry_type, description
    ) values (
      v_row.resto_id, v_date, v_time,
      v_gl_pickup.gl_code, v_gl_pickup.gl_name, 'cash_deposit',
      v_row.id::text, p_amount, 'debit', 'Serah terima pickup #' || v_ref
    );
  end if;

  -- Dan sampai di perusahaan → kredit GL Saldo Cash Perusahaan.
  select * into v_gl_kas from _gl_account_for(v_row.resto_id, 'company_cash');
  if v_gl_kas.gl_code is not null and v_gl_kas.gl_code <> '' then
    insert into gl_journal_entries (
      resto_id, entry_date, entry_time, gl_code, gl_name,
      reference_type, reference_id, amount, entry_type, description
    ) values (
      v_row.resto_id, v_date, v_time,
      v_gl_kas.gl_code, v_gl_kas.gl_name, 'cash_deposit',
      v_row.id::text, p_amount, 'credit',
      'Terima cash pickup #' || v_ref ||
      case when p_amount <> v_row.amount
           then ' (dicatat ' || to_char(v_row.amount, 'FM999G999G999G999') || ')'
           else '' end
    );
  end if;

  return v_row;
end;
$fn$;

revoke all on function terima_pickup(uuid, bigint, text, text, text)
  from public, anon;
grant execute on function terima_pickup(uuid, bigint, text, text, text)
  to authenticated;

commit;


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 81 dari 122 — saldo_perusahaan.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo - Saldo Perusahaan: kas dan bank sebagai dua kantong nyata.
--
-- Jalankan SETELAH jurnal_cash_pickup_benar.sql. Aman diulang.
--
-- Sampai sekarang aplikasi ini bisa menjawab "berapa yang masuk hari
-- ini" dan "berapa isi laci kasir", tapi tidak bisa menjawab pertanyaan
-- yang sebenarnya ditanyakan pemilik usaha: berapa uang perusahaan
-- sekarang, dan di mana — di tangan, atau di rekening.
--
-- Dua akun menjawab itu:
--
--   GL Saldo Cash Perusahaan (1990002)
--     Uang tunai yang sudah lepas dari laci kasir dan benar-benar
--     dipegang perusahaan. Masuk lewat serah terima cash pickup.
--
--   GL Saldo Bank Perusahaan (1990003)
--     Uang di rekening. Masuk dari penjualan non-tunai (QRIS Dinamis,
--     QRIS Statis, Transfer) dan dari setoran tunai kasir yang sudah
--     disetujui Finance.
--
-- Keduanya berkurang oleh pengeluaran, sesuai sumber dana yang dipilih
-- yang mencatatnya — dan itu yang membuat pertanyaan "uang ini diambil
-- dari mana" punya jawaban.
--
-- ── Satu angka, satu sumber ──────────────────────────────────────────
--
-- Saldonya TIDAK dihitung ulang di layar dari tabel pesanan dan
-- setoran. Ia dibaca dari pergerakan kedua akun GL itu, lewat satu
-- fungsi di bawah. Perhitungan kedua yang berdiri sendiri di layar akan
-- berpisah dari jurnalnya pada perubahan berikutnya — dan dua angka
-- yang mengaku menyebut uang yang sama adalah kekeliruan yang paling
-- sering harus diperbaiki di aplikasi ini.
--
-- Aturan saldonya sama dengan yang dipakai seluruh aplikasi: kredit
-- menaikkan, debit menurunkan.

-- ─────────────────────────────────────────────────────────────────────
-- 1. Akun GL-nya
-- ─────────────────────────────────────────────────────────────────────

begin;

alter table gl_accounts drop constraint if exists gl_accounts_payment_method_check;
alter table gl_accounts add constraint gl_accounts_payment_method_check
  check (
    payment_method in
    ('cash', 'qris', 'qris_static', 'transfer', 'petty_cash',
     'income_aggregate', 'total_balance',
     'ppn', 'service', 'app_fee', 'suspense', 'suspense_petty', 'gateway_fee', 'discount',
     'subscription', 'subscription_discount', 'voucher', 'voucher_redeem',
     'capital', 'cash_variance', 'other_income',
     'cash_pickup', 'company_cash', 'company_bank', 'opening_balance'));

insert into gl_accounts (resto_id, payment_method, gl_code, gl_name)
select r.id, 'company_bank', '1990003', 'GL Saldo Bank Perusahaan'
from restaurants r
on conflict (resto_id, payment_method) do nothing;

-- Untuk resto yang dibuat sebelum cash pickup ada.
insert into gl_accounts (resto_id, payment_method, gl_code, gl_name)
select r.id, 'company_cash', '1990002', 'GL Saldo Cash Perusahaan'
from restaurants r
on conflict (resto_id, payment_method) do nothing;

commit;

-- ─────────────────────────────────────────────────────────────────────
-- 2. Pengeluaran menyebut sumber dananya
-- ─────────────────────────────────────────────────────────────────────
--
-- 'petty' — kas kecil kasir, seperti selama ini
-- 'cash'  — uang tunai perusahaan
-- 'bank'  — rekening perusahaan
--
-- Bawaannya 'petty': itu yang berlaku untuk setiap baris yang sudah ada,
-- dan menafsirkan ulang pengeluaran lama sebagai potongan rekening
-- membuat saldo bank berbunyi minus untuk uang yang tidak pernah keluar
-- dari sana.

begin;

alter table expenses
  add column if not exists fund_source text not null default 'petty';

alter table expenses drop constraint if exists expenses_fund_source_check;
alter table expenses add constraint expenses_fund_source_check
  check (fund_source in ('petty', 'cash', 'bank'));

commit;

-- ─────────────────────────────────────────────────────────────────────
-- 3. Setor ke bank dari uang perusahaan
-- ─────────────────────────────────────────────────────────────────────
--
-- Tabel tersendiri, BUKAN baris baru di `cash_deposits`. Alasannya
-- bukan kerapian: `cashOnHand` mengurangi isi laci kasir sebesar setiap
-- baris cash_deposits yang tidak ditolak. Uang yang disetor di sini
-- sudah lama meninggalkan laci — ia sedang dipegang perusahaan — jadi
-- menaruhnya di tabel itu akan menguranginya untuk kedua kalinya, dan
-- laci kasir berbunyi kurang sebesar setoran yang tidak pernah
-- menyentuhnya.

begin;

create table if not exists company_deposits (
  id uuid primary key default gen_random_uuid(),
  resto_id uuid not null references restaurants (id) on delete cascade,
  amount bigint not null check (amount > 0),

  -- Rekening tujuannya, kalau disebut. Merchant yang punya beberapa
  -- rekening perlu tahu uangnya mendarat di mana saat mencocokkan
  -- mutasi.
  bank_account_id uuid references bank_accounts (id),

  note text,
  proof_base64 text,

  created_by text,
  created_at timestamptz not null default now()
);

create index if not exists company_deposits_resto_idx
  on company_deposits (resto_id, created_at desc);

alter table company_deposits enable row level security;

-- Dibaca dan ditulis Owner dan Finance saja. Yang dipindahkan di sini
-- bukan uang laci melainkan uang perusahaan, dan yang memegang laci
-- tidak memutuskan itu.
drop policy if exists "company_deposits: finance" on company_deposits;
create policy "company_deposits: finance" on company_deposits
  for all using (
    is_super_admin() or is_resto_employee(resto_id, array['owner', 'finance'])
  ) with check (
    is_super_admin() or is_resto_employee(resto_id, array['owner', 'finance'])
  );

commit;

begin;

create or replace function log_company_deposit_journal()
returns trigger
language plpgsql
security definer
set search_path = public
as $fn$
declare
  v_cash record;
  v_bank record;
  v_date date := (now() at time zone 'Asia/Jakarta')::date;
  v_time time := (now() at time zone 'Asia/Jakarta')::time;
  v_ref text := upper(substr(new.id::text, 1, 8));
begin
  -- Meninggalkan kas perusahaan → debit.
  select * into v_cash from _gl_account_for(new.resto_id, 'company_cash');
  if v_cash.gl_code is not null and v_cash.gl_code <> '' then
    insert into gl_journal_entries (
      resto_id, entry_date, entry_time, gl_code, gl_name,
      reference_type, reference_id, amount, entry_type, description
    ) values (
      new.resto_id, v_date, v_time, v_cash.gl_code, v_cash.gl_name,
      'company_deposit', new.id::text, new.amount, 'debit',
      'Setor ke bank #' || v_ref
    );
  end if;

  -- Mendarat di rekening → kredit.
  select * into v_bank from _gl_account_for(new.resto_id, 'company_bank');
  if v_bank.gl_code is not null and v_bank.gl_code <> '' then
    insert into gl_journal_entries (
      resto_id, entry_date, entry_time, gl_code, gl_name,
      reference_type, reference_id, amount, entry_type, description
    ) values (
      new.resto_id, v_date, v_time, v_bank.gl_code, v_bank.gl_name,
      'company_deposit', new.id::text, new.amount, 'credit',
      'Setoran dari kas perusahaan #' || v_ref
    );
  end if;

  return new;
end;
$fn$;

drop trigger if exists trg_log_company_deposit_journal on company_deposits;
create trigger trg_log_company_deposit_journal
  after insert on company_deposits
  for each row execute function log_company_deposit_journal();

alter table gl_journal_entries drop constraint if exists gl_journal_entries_reference_type_check;
alter table gl_journal_entries add constraint gl_journal_entries_reference_type_check
  check (
    reference_type in
    ('order', 'order_discount', 'expense', 'petty_cash', 'cash_deposit',
     'billing', 'billing_discount', 'voucher', 'capital', 'cash_variance',
     'other_income', 'company_deposit', 'opening_balance'));

commit;

-- ─────────────────────────────────────────────────────────────────────
-- 4. Uang yang masuk rekening
-- ─────────────────────────────────────────────────────────────────────
--
-- Penjualan non-tunai mendarat di rekening merchant, bukan di laci. Itu
-- sudah benar sejak dulu di dunia nyata — yang belum ada adalah
-- catatannya, jadi tidak ada satu angka pun yang bisa ditanya "berapa
-- yang ada di rekening sekarang".
--
-- Barisnya ditambahkan di samping baris pemasukan yang sudah ada, bukan
-- menggantikannya: GL Penerimaan QRIS dan kawan-kawannya menjawab
-- "berapa yang terjual lewat cara ini", sedangkan akun ini menjawab "di
-- mana uangnya sekarang". Dua pertanyaan berbeda, dan yang pertama
-- sudah lama dipakai laporan.

begin;

create or replace function log_order_paid_journal()
returns trigger
language plpgsql
security definer
set search_path = public
as $fn$
declare
  v_gl_code text;
  v_bank record;
  v_now timestamptz := now();
  v_method text;
  v_ref text := upper(substr(new.id::text, 1, 8));
begin
  if new.payment_status = 'paid' then
    v_method := _normalize_payment_method(new.source, new.payment_method);

    select gl_code into v_gl_code
    from gl_accounts
    where resto_id = new.resto_id and payment_method = v_method
    limit 1;

    if v_gl_code is not null and v_gl_code <> '' then
      insert into gl_journal_entries (
        resto_id, entry_date, entry_time, gl_code,
        reference_type, reference_id, amount, entry_type, description
      ) values (
        new.resto_id,
        (v_now at time zone 'Asia/Jakarta')::date,
        (v_now at time zone 'Asia/Jakarta')::time,
        v_gl_code, 'order', new.id::text, new.total, 'credit',
        'Pemasukan pesanan #' || v_ref
      );
    end if;

    -- Yang non-tunai mendarat di rekening. Tunai tidak: ia masuk laci,
    -- dan perjalanannya ke perusahaan lewat setoran atau cash pickup —
    -- keduanya sudah punya jurnalnya sendiri.
    if v_method in ('qris', 'qris_static', 'transfer') then
      select * into v_bank from _gl_account_for(new.resto_id, 'company_bank');
      if v_bank.gl_code is not null and v_bank.gl_code <> '' then
        insert into gl_journal_entries (
          resto_id, entry_date, entry_time, gl_code, gl_name,
          reference_type, reference_id, amount, entry_type, description
        ) values (
          new.resto_id,
          (v_now at time zone 'Asia/Jakarta')::date,
          (v_now at time zone 'Asia/Jakarta')::time,
          v_bank.gl_code, v_bank.gl_name, 'order', new.id::text,
          new.total, 'credit', 'Masuk rekening #' || v_ref
        );
      end if;
    end if;
  end if;
  return new;
end;
$fn$;

commit;

-- Setoran tunai kasir yang disetujui ikut mendarat di rekening.

begin;

create or replace function log_cash_deposit_review()
returns trigger
language plpgsql
security definer
set search_path = public
as $fn$
declare
  v_titipan_gl record;
  v_target_gl record;
  v_bank_gl record;
  v_date date := (now() at time zone 'Asia/Jakarta')::date;
  v_time time := (now() at time zone 'Asia/Jakarta')::time;
  v_ref text := upper(substr(new.id::text, 1, 8));
  v_pickup boolean := coalesce(new.method, 'setor') = 'pickup';
  v_sebut text := case when v_pickup then 'Cash pickup' else 'Setoran' end;
  v_target text;
  v_note text;
begin
  if new.status = old.status or old.status <> 'pending' then
    return new;
  end if;

  -- Pickup yang baru saja diterima menulis jurnalnya sendiri di
  -- `terima_pickup`, berikut jumlah yang benar-benar dihitung penerima.
  if coalesce(new.method, 'setor') = 'pickup' and new.received_at is not null then
    return new;
  end if;

  select * into v_titipan_gl from _gl_account_for(
    new.resto_id, case when v_pickup then 'cash_pickup' else 'suspense' end);
  if v_titipan_gl.gl_code is not null and v_titipan_gl.gl_code <> '' then
    insert into gl_journal_entries (
      resto_id, entry_date, entry_time, gl_code, gl_name,
      reference_type, reference_id, amount, entry_type, description
    ) values (
      new.resto_id, v_date, v_time,
      v_titipan_gl.gl_code, v_titipan_gl.gl_name, 'cash_deposit',
      new.id::text, new.amount, 'debit',
      'Titipan ' || lower(v_sebut) || ' #' || v_ref || ' dilepas'
    );
  end if;

  if new.status = 'approved' then
    v_target := case when v_pickup then 'company_cash' else 'total_balance' end;
    v_note := v_sebut || ' #' || v_ref || ' disetujui';
  else
    v_target := 'cash';
    v_note := v_sebut || ' #' || v_ref || ' ditolak, kembali ke kas';
  end if;

  select * into v_target_gl from _gl_account_for(new.resto_id, v_target);
  if v_target_gl.gl_code is not null and v_target_gl.gl_code <> '' then
    insert into gl_journal_entries (
      resto_id, entry_date, entry_time, gl_code, gl_name,
      reference_type, reference_id, amount, entry_type, description
    ) values (
      new.resto_id, v_date, v_time,
      v_target_gl.gl_code, v_target_gl.gl_name, 'cash_deposit',
      new.id::text, new.amount, 'credit', v_note
    );
  end if;

  -- Setoran bank yang disetujui: uangnya sekarang ada di rekening.
  -- Pickup tidak ikut — tujuannya kas perusahaan, sudah dicatat di atas.
  if new.status = 'approved' and not v_pickup then
    select * into v_bank_gl from _gl_account_for(new.resto_id, 'company_bank');
    if v_bank_gl.gl_code is not null and v_bank_gl.gl_code <> '' then
      insert into gl_journal_entries (
        resto_id, entry_date, entry_time, gl_code, gl_name,
        reference_type, reference_id, amount, entry_type, description
      ) values (
        new.resto_id, v_date, v_time,
        v_bank_gl.gl_code, v_bank_gl.gl_name, 'cash_deposit',
        new.id::text, new.amount, 'credit',
        'Setoran kasir masuk rekening #' || v_ref
      );
    end if;
  end if;

  return new;
end;
$fn$;

commit;

-- ─────────────────────────────────────────────────────────────────────
-- 5. Pengeluaran memotong kantong yang disebutkan
-- ─────────────────────────────────────────────────────────────────────
--
-- Sisi sumbernya juga diperbaiki arahnya. Sebelumnya petty cash
-- DIKREDIT saat uangnya dipakai — dan kredit menaikkan saldo menurut
-- aturan yang dipakai seluruh aplikasi, jadi tiap pengeluaran justru
-- menambah saldo petty cash di jurnal. Layar Saldo & Pengeluaran tidak
-- pernah menampakkannya karena ia menghitung petty cash dari tabelnya
-- sendiri, bukan dari jurnal.

begin;

create or replace function log_expense_journal()
returns trigger
language plpgsql
security definer
set search_path = public
as $fn$
declare
  v_expense_gl record;
  v_sumber_gl record;
  v_jenis text;
  v_sebut text;
  v_date date := (now() at time zone 'Asia/Jakarta')::date;
  v_time time := (now() at time zone 'Asia/Jakarta')::time;
begin
  -- Sisi biaya: akun pengeluarannya bertambah.
  if new.gl_code is not null and new.gl_code <> '' then
    select * into v_expense_gl from _expense_gl_account_for(new.resto_id, new.gl_code);
    insert into gl_journal_entries (
      resto_id, entry_date, entry_time, gl_code, gl_name,
      reference_type, reference_id, amount, entry_type, description
    ) values (
      new.resto_id, v_date, v_time,
      new.gl_code, v_expense_gl.gl_name, 'expense', new.id::text,
      new.amount, 'debit', new.description
    );
  end if;

  v_jenis := case coalesce(new.fund_source, 'petty')
               when 'cash' then 'company_cash'
               when 'bank' then 'company_bank'
               else 'petty_cash' end;
  v_sebut := case coalesce(new.fund_source, 'petty')
               when 'cash' then 'Dana dari Saldo Cash Perusahaan'
               when 'bank' then 'Dana dari Saldo Bank Perusahaan'
               else 'Dana dari Petty Cash' end;

  -- Sisi sumber: kantongnya berkurang → debit.
  select * into v_sumber_gl from _gl_account_for(new.resto_id, v_jenis);
  if v_sumber_gl.gl_code is not null and v_sumber_gl.gl_code <> '' then
    insert into gl_journal_entries (
      resto_id, entry_date, entry_time, gl_code, gl_name,
      reference_type, reference_id, amount, entry_type, description
    ) values (
      new.resto_id, v_date, v_time,
      v_sumber_gl.gl_code, v_sumber_gl.gl_name, 'expense', new.id::text,
      new.amount, 'debit', v_sebut
    );
  end if;

  return new;
end;
$fn$;

commit;

-- ─────────────────────────────────────────────────────────────────────
-- 6. Saldonya, dibaca dari satu tempat
-- ─────────────────────────────────────────────────────────────────────
--
-- Baris pembatalan dan baris yang dibatalkannya sama-sama tidak
-- dihitung — aturan yang sama dengan layar Jurnal GL.

begin;

create or replace function saldo_perusahaan(p_resto_id uuid)
returns table (cash bigint, bank bigint)
language sql
stable
security definer
set search_path = public
as $fn$
  with berlaku as (
    select j.*
    from gl_journal_entries j
    where j.resto_id = p_resto_id
      and coalesce(j.is_reversal, false) = false
      and not exists (
        select 1 from gl_journal_entries r
        where r.resto_id = j.resto_id
          and coalesce(r.is_reversal, false) = true
          and r.reference_type = j.reference_type
          and r.reference_id = j.reference_id
          and r.gl_code = j.gl_code
      )
  ),
  akun as (
    select payment_method, gl_code
    from gl_accounts
    where resto_id = p_resto_id
      and payment_method in ('company_cash', 'company_bank')
  )
  select
    coalesce(sum(case when a.payment_method = 'company_cash'
      then case when b.entry_type = 'credit' then b.amount else -b.amount end
      else 0 end), 0)::bigint,
    coalesce(sum(case when a.payment_method = 'company_bank'
      then case when b.entry_type = 'credit' then b.amount else -b.amount end
      else 0 end), 0)::bigint
  from akun a
  join berlaku b on b.gl_code = a.gl_code
  where is_super_admin()
     or is_resto_employee(p_resto_id, array['owner', 'finance']);
$fn$;

revoke all on function saldo_perusahaan(text) from public, anon;
grant execute on function saldo_perusahaan(text) to authenticated;

commit;


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 82 dari 122 — jurnal_bank_terjadwal.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo - pendapatan non-tunai masuk Saldo Bank tiap jam 5 pagi WIB.
--
-- Jalankan SETELAH saldo_perusahaan.sql. Aman diulang.
-- Butuh pg_cron: Dashboard → Database → Extensions → cari "pg_cron" →
-- Enable.
--
-- ── Kenapa tidak seketika ────────────────────────────────────────────
--
-- Uang QRIS tidak mendarat di rekening merchant pada detik pelanggan
-- membayar. Ia ditahan penyedia pembayaran dan cair menurut jadwal
-- masing-masing — sehari, dua hari, kadang lebih. Mencatatnya sebagai
-- "sudah di rekening" saat itu juga membuat Saldo Bank menyebut uang
-- yang belum bisa dipakai, dan yang memeriksanya dengan mutasi bank
-- menemukan selisih yang tidak pernah bisa dijelaskan.
--
-- Jadi pencatatannya ditunda sampai jam 5 pagi WIB — jam ketika
-- pencairan semalam pada umumnya sudah masuk. Ini tetap perkiraan,
-- bukan kepastian: yang memastikan tetap rekonsiliasi mutasi bank.
-- Yang dihilangkan adalah selisih yang muncul setiap hari karena
-- penjualan sore ini dihitung sudah di rekening sebelum bank buka.
--
-- ── Yang berubah ────────────────────────────────────────────────────
--
--   sebelum : pesanan lunas → langsung kredit GL Saldo Bank
--   sesudah : pesanan lunas → tidak menyentuh Saldo Bank
--             jam 5 pagi WIB → seluruh pesanan non-tunai yang belum
--             punya barisnya dicatat sekaligus

-- ─────────────────────────────────────────────────────────────────────
-- 1. Pesanan lunas berhenti langsung menyentuh Saldo Bank
-- ─────────────────────────────────────────────────────────────────────

begin;

create or replace function log_order_paid_journal()
returns trigger
language plpgsql
security definer
set search_path = public
as $fn$
declare
  v_gl_code text;
  v_now timestamptz := now();
  v_method text;
begin
  if new.payment_status = 'paid' then
    v_method := _normalize_payment_method(new.source, new.payment_method);

    select gl_code into v_gl_code
    from gl_accounts
    where resto_id = new.resto_id and payment_method = v_method
    limit 1;

    if v_gl_code is not null and v_gl_code <> '' then
      insert into gl_journal_entries (
        resto_id, entry_date, entry_time, gl_code,
        reference_type, reference_id, amount, entry_type, description
      ) values (
        new.resto_id,
        (v_now at time zone 'Asia/Jakarta')::date,
        (v_now at time zone 'Asia/Jakarta')::time,
        v_gl_code, 'order', new.id::text, new.total, 'credit',
        'Pemasukan pesanan #' || upper(substr(new.id::text, 1, 8))
      );
    end if;
  end if;
  return new;
end;
$fn$;

commit;

-- ─────────────────────────────────────────────────────────────────────
-- 2. Tugas jam 5 pagi
-- ─────────────────────────────────────────────────────────────────────
--
-- Menyapu seluruh pesanan non-tunai yang lunas dan belum punya barisnya
-- di GL Saldo Bank, bukan hanya pesanan kemarin. Bedanya penting: kalau
-- tugasnya pernah gagal jalan — server sedang mati, pg_cron sempat
-- dimatikan — yang terlewat akan ikut tersapu esok harinya, bukan
-- hilang selamanya.
--
-- Tanggal jurnalnya memakai tanggal PESANANNYA, bukan hari ia dicatat.
-- Tutup buku dan laporan per periode membaca tanggal itu, dan penjualan
-- 30 September yang tercatat 1 Oktober akan membuat kedua bulan salah.

begin;

create or replace function jurnal_pendapatan_bank()
returns integer
language plpgsql
security definer
set search_path = public
as $fn$
declare
  v_jumlah integer;
begin
  insert into gl_journal_entries (
    resto_id, entry_date, entry_time, gl_code, gl_name,
    reference_type, reference_id, amount, entry_type, description
  )
  select
    o.resto_id,
    (o.created_at at time zone 'Asia/Jakarta')::date,
    (o.created_at at time zone 'Asia/Jakarta')::time,
    a.gl_code,
    a.gl_name,
    'order',
    o.id::text,
    o.total,
    'credit',
    'Masuk rekening #' || upper(substr(o.id::text, 1, 8))
  from orders o
  join gl_accounts a
    on a.resto_id = o.resto_id
   and a.payment_method = 'company_bank'
   and coalesce(a.gl_code, '') <> ''
  where o.payment_status = 'paid'
    and _normalize_payment_method(o.source, o.payment_method)
          in ('qris', 'qris_static', 'transfer')
    and o.resto_id <> 'kaatago'
    -- Yang baru saja dibayar belum ikut: uangnya memang belum cair.
    -- Batasnya jam 5 pagi hari ini, jadi penjualan kemarin sampai lewat
    -- tengah malam semuanya masuk, dan penjualan pagi ini menunggu
    -- besok.
    and o.created_at < date_trunc('day', now() at time zone 'Asia/Jakarta')
                         at time zone 'Asia/Jakarta'
    and not exists (
      select 1 from gl_journal_entries j
      where j.resto_id = o.resto_id
        and j.reference_type = 'order'
        and j.reference_id = o.id::text
        and j.gl_code = a.gl_code
    );

  get diagnostics v_jumlah = row_count;
  return v_jumlah;
end;
$fn$;

commit;

begin;

create extension if not exists pg_cron with schema extensions;

select cron.unschedule('jurnal-pendapatan-bank')
where exists (
  select 1 from cron.job where jobname = 'jurnal-pendapatan-bank'
);

-- 22:00 UTC = 05:00 WIB. pg_cron berjalan dalam UTC, dan menuliskan
-- '0 5 * * *' di sini berarti tugasnya jalan jam 12 siang WIB.
select cron.schedule(
  'jurnal-pendapatan-bank',
  '0 22 * * *',
  $$select jurnal_pendapatan_bank();$$
);

commit;

-- ─────────────────────────────────────────────────────────────────────
-- 3. Setoran modal memilih kantongnya
-- ─────────────────────────────────────────────────────────────────────
--
-- GL Setoran Modal dilepas dari merchant. Akun terpisah untuk uang yang
-- masuk dari luar penjualan terdengar rapi, tapi di layar Saldo
-- Perusahaan ia jadi kantong ketiga yang tidak pernah ditanyakan
-- siapa pun — yang ditanyakan adalah berapa uang di tangan dan berapa
-- di rekening, dan setoran modal mendarat di salah satu dari keduanya.
--
-- Yang menyetor sekarang menyebutkan mendarat di mana.
--
-- KaataGo sendiri tetap memakai GL Setoran Modal: pembukuannya tidak
-- punya laci kasir maupun rekening merchant, jadi tidak ada kantong
-- lain untuk menampungnya.

begin;

alter table balance_topups
  add column if not exists destination text not null default 'bank';

alter table balance_topups drop constraint if exists balance_topups_destination_check;
alter table balance_topups add constraint balance_topups_destination_check
  check (destination in ('cash', 'bank'));

commit;

begin;

create or replace function log_balance_topup()
returns trigger
language plpgsql
security definer
set search_path = public
as $fn$
declare
  v_akun record;
  v_jenis text;
  v_now timestamptz := now();
begin
  -- KaataGo sendiri tetap ke GL Setoran Modal; merchant ke kantong yang
  -- disebut penyetornya.
  v_jenis := case
    when new.resto_id = 'kaatago' then 'capital'
    when coalesce(new.destination, 'bank') = 'cash' then 'company_cash'
    else 'company_bank'
  end;

  select * into v_akun from _gl_account_for(new.resto_id, v_jenis);
  if v_akun.gl_code is null or v_akun.gl_code = '' then
    return new;
  end if;

  insert into gl_journal_entries (
    resto_id, entry_date, entry_time, gl_code, gl_name,
    reference_type, reference_id, amount, entry_type, description
  ) values (
    new.resto_id,
    (v_now at time zone 'Asia/Jakarta')::date,
    (v_now at time zone 'Asia/Jakarta')::time,
    v_akun.gl_code, v_akun.gl_name,
    'capital', new.id::text, new.amount, 'credit',
    'Setoran modal dari ' || new.source
  );

  return new;
end;
$fn$;

commit;

-- Pemetaan GL Setoran Modal milik merchant dilepas.
--
-- Barisnya di jurnal tidak disentuh: setoran modal yang sudah tercatat
-- tetap berdiri di akun itu, dan menghapusnya berarti menghapus uang
-- yang benar-benar pernah masuk. Yang dilepas cuma pemetaannya, supaya
-- tidak ada setoran BARU yang mendarat di sana.

begin;

delete from gl_accounts
where payment_method = 'capital'
  and resto_id <> 'kaatago';

commit;


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 83 dari 122 — backfill_saldo_bank.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo - saldo bank perusahaan diisi dari penjualan non-tunai yang
-- sudah lewat.
--
-- Jalankan SETELAH saldo_perusahaan.sql. Aman diulang.
--
-- Mulai berlakunya saldo_perusahaan.sql, tiap pesanan non-tunai yang
-- lunas menuliskan barisnya sendiri di GL Saldo Bank Perusahaan. Yang
-- sebelum itu tidak punya baris apa pun di sana — jadi saldonya mulai
-- dari nol, seolah merchant baru buka hari ini.
--
-- Berkas ini menuliskan baris yang hilang itu untuk SELURUH pesanan
-- non-tunai yang pernah lunas, sejak hari pertama.
--
-- ── Yang perlu disadari sebelum menjalankannya ───────────────────────
--
-- Yang diisi hanya PENDAPATAN non-tunai. Uang yang sudah lama keluar
-- dari rekening sejak dulu — biaya yang dibayar transfer, penarikan
-- tunai, apa pun yang tidak pernah dicatat di aplikasi ini — tidak ikut
-- dikurangkan, karena catatannya memang tidak ada.
--
-- Akibatnya jelas dan harus diketahui: angka Saldo Bank sesudah ini
-- adalah TOTAL YANG PERNAH MASUK lewat penjualan non-tunai, bukan sisa
-- yang benar-benar ada di rekening sekarang. Kalau yang diinginkan
-- adalah saldo yang cocok dengan mutasi bank hari ini, yang tepat bukan
-- berkas ini melainkan satu baris saldo awal sebesar isi rekening pada
-- tanggal tertentu — bilang saja, dan itu yang dibuat.
--
-- Setoran tunai kasir yang disetujui juga TIDAK ikut di sini. Ia jalur
-- lain, dan menambahkannya berarti ikut memutuskan bahwa uang setoran
-- lama masih utuh di rekening.
--
-- ── Aman diulang ────────────────────────────────────────────────────
--
-- Pesanan yang sudah punya baris di akun ini dilewati. Jadi menjalankan
-- berkas ini dua kali tidak menggandakan saldonya, dan pesanan yang
-- lunas sesudah saldo_perusahaan.sql — yang sudah punya barisnya dari
-- trigger — tidak ikut ditulis ulang.

begin;

insert into gl_journal_entries (
  resto_id, entry_date, entry_time, gl_code, gl_name,
  reference_type, reference_id, amount, entry_type, description
)
select
  o.resto_id,
  (o.created_at at time zone 'Asia/Jakarta')::date,
  (o.created_at at time zone 'Asia/Jakarta')::time,
  a.gl_code,
  a.gl_name,
  'order',
  o.id::text,
  o.total,
  'credit',
  'Masuk rekening #' || upper(substr(o.id::text, 1, 8)) || ' (backfill)'
from orders o
join gl_accounts a
  on a.resto_id = o.resto_id
 and a.payment_method = 'company_bank'
 and coalesce(a.gl_code, '') <> ''
where o.payment_status = 'paid'
  -- Tunai tidak ikut: ia masuk laci, dan perjalanannya ke perusahaan
  -- lewat setoran atau cash pickup — bukan lewat rekening.
  and _normalize_payment_method(o.source, o.payment_method)
        in ('qris', 'qris_static', 'transfer')
  -- Pembukuan KaataGo sendiri tidak punya penjualan resto.
  and o.resto_id <> 'kaatago'
  and not exists (
    select 1 from gl_journal_entries j
    where j.resto_id = o.resto_id
      and j.reference_type = 'order'
      and j.reference_id = o.id::text
      and j.gl_code = a.gl_code
  );

commit;

-- Berapa yang terisi, per merchant. Jalankan sesudahnya untuk melihat
-- hasilnya sebelum membuka aplikasinya.
--
-- select r.name,
--        count(*) as baris,
--        to_char(sum(j.amount), 'FM999G999G999G999') as total
-- from gl_journal_entries j
-- join gl_accounts a
--   on a.resto_id = j.resto_id
--  and a.payment_method = 'company_bank'
--  and a.gl_code = j.gl_code
-- join restaurants r on r.id = j.resto_id
-- where j.description like '%(backfill)'
-- group by r.name
-- order by r.name;


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 84 dari 122 — jurnal_selisih_ke_bank.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo - selisih kasir yang dilunasi transfer ikut masuk Saldo Bank.
--
-- Jalankan SETELAH saldo_perusahaan.sql dan cash_variance_lebih.sql.
-- Aman diulang.
--
-- Kasir yang menombok kekurangan lacinya boleh membayar dengan dua cara:
-- menyerahkan uang tunai — yang langsung masuk laci lagi — atau
-- mentransfernya. Yang kedua mendarat di rekening merchant, persis
-- seperti penjualan QRIS dan transfer pelanggan.
--
-- Sampai sekarang jurnalnya berhenti di GL Selisih Kasir: titipannya
-- dilepas, tapi tidak ada satu baris pun yang menyebut ke mana uangnya
-- pergi. Di layar Saldo & Pengeluaran ia memang ikut Saldo Non Cash,
-- jadi angkanya terlihat — tapi Saldo Bank Perusahaan, yang dihitung
-- dari jurnal, tidak pernah tahu uang itu ada.
--
-- Sesudah berkas ini, semua yang mendarat di rekening punya barisnya di
-- sana: penjualan non-tunai, setoran kasir yang disetujui, setoran dari
-- kas perusahaan, top up modal non-tunai, dan pelunasan selisih lewat
-- transfer.
--
-- ── Yang TIDAK ikut, dan kenapa ─────────────────────────────────────
--
-- Selisih LEBIH yang diakui sebagai pendapatan lain-lain tidak masuk
-- Saldo Bank. Uangnya tidak pernah ditransfer siapa pun — ia lembaran
-- yang berlebih di laci kasir, dan sampai disetor atau dijemput, ia
-- tetap di laci. Mencatatnya sebagai uang rekening berarti Saldo Bank
-- menyebut uang yang bisa dipegang tangan di tempat lain.
--
-- Perjalanannya ke rekening tetap ada, lewat jalur yang sudah berjalan:
-- setoran kasir, atau cash pickup.

begin;

create or replace function settle_cash_variance(
  p_id uuid,
  p_note text default null,
  p_method text default 'cash')
returns cash_variances
language plpgsql
security definer
set search_path = public
as $fn$
declare
  v_email text := auth.jwt() ->> 'email';
  v_row cash_variances;
  v_gl record;
  v_bank record;
  v_saat timestamptz := now();
  v_hasil cash_variances;
  v_nama text;
  v_cara text := coalesce(nullif(btrim(coalesce(p_method, '')), ''), 'cash');
begin
  if v_email is null then
    raise exception 'Harus masuk dulu.';
  end if;

  if v_cara not in ('cash', 'transfer') then
    raise exception 'Cara pembayarannya tidak dikenali.';
  end if;

  select * into v_row from cash_variances where id = p_id;
  if v_row is null then
    raise exception 'Tagihan selisihnya tidak ditemukan.';
  end if;

  if v_row.kind <> 'kurang' then
    raise exception 'Selisih lebih tidak dibayar; telusuri lewat '
                    'resolve_cash_overage.';
  end if;

  if not is_resto_employee(v_row.resto_id, array['owner', 'finance', 'admin']) then
    raise exception 'Hanya Owner, Finance, dan Admin yang boleh mencatat '
                    'pembayaran selisih.';
  end if;

  if v_row.status = 'settled' then
    raise exception 'Selisih ini sudah dilunasi.';
  end if;

  update cash_variances
     set status = 'settled',
         resolution = 'dibayar',
         settle_method = v_cara,
         settled_at = v_saat,
         settled_by = v_email,
         settle_note = nullif(btrim(coalesce(p_note, '')), '')
   where id = p_id
  returning * into v_hasil;

  v_nama := coalesce(nullif(btrim(coalesce(v_row.employee_name, '')), ''),
                     split_part(v_row.employee_email, '@', 1));

  select * into v_gl from _gl_account_for(v_row.resto_id, 'cash_variance');
  if v_gl.gl_code is not null and v_gl.gl_code <> '' then
    insert into gl_journal_entries (
      resto_id, entry_date, entry_time, gl_code, gl_name,
      reference_type, reference_id, amount, entry_type, description
    ) values (
      v_row.resto_id,
      (v_saat at time zone 'Asia/Jakarta')::date,
      (v_saat at time zone 'Asia/Jakarta')::time,
      v_gl.gl_code, v_gl.gl_name, 'cash_variance', v_row.id::text,
      v_row.amount, 'credit',
      'Pelunasan selisih kasir ' || v_nama ||
        case when v_cara = 'transfer' then ' (transfer)' else ' (tunai)' end
    );
  end if;

  -- Dibayar transfer: uangnya mendarat di rekening merchant.
  --
  -- Yang dibayar tunai tidak ikut — lembarannya kembali ke laci, dan
  -- laci sudah menghitungnya lewat jalurnya sendiri.
  if v_cara = 'transfer' then
    select * into v_bank from _gl_account_for(v_row.resto_id, 'company_bank');
    if v_bank.gl_code is not null and v_bank.gl_code <> '' then
      insert into gl_journal_entries (
        resto_id, entry_date, entry_time, gl_code, gl_name,
        reference_type, reference_id, amount, entry_type, description
      ) values (
        v_row.resto_id,
        (v_saat at time zone 'Asia/Jakarta')::date,
        (v_saat at time zone 'Asia/Jakarta')::time,
        v_bank.gl_code, v_bank.gl_name, 'cash_variance', v_row.id::text,
        v_row.amount, 'credit',
        'Pelunasan selisih ' || v_nama || ' masuk rekening'
      );
    end if;
  end if;

  return v_hasil;
end;
$fn$;

grant execute on function settle_cash_variance(uuid, text, text) to authenticated;

commit;

-- Pelunasan transfer yang sudah terlanjur tercatat sebelum berkas ini.
--
-- Barisnya di GL Selisih Kasir sudah benar dan tidak disentuh; yang
-- ditambahkan cuma sisi rekeningnya, yang memang belum pernah ada.
-- Aman diulang: yang sudah punya barisnya dilewati.

begin;

insert into gl_journal_entries (
  resto_id, entry_date, entry_time, gl_code, gl_name,
  reference_type, reference_id, amount, entry_type, description
)
select
  v.resto_id,
  (v.settled_at at time zone 'Asia/Jakarta')::date,
  (v.settled_at at time zone 'Asia/Jakarta')::time,
  a.gl_code,
  a.gl_name,
  'cash_variance',
  v.id::text,
  v.amount,
  'credit',
  'Pelunasan selisih ' ||
    coalesce(nullif(btrim(coalesce(v.employee_name, '')), ''),
             split_part(v.employee_email, '@', 1)) || ' masuk rekening'
from cash_variances v
join gl_accounts a
  on a.resto_id = v.resto_id
 and a.payment_method = 'company_bank'
 and coalesce(a.gl_code, '') <> ''
where v.kind = 'kurang'
  and v.status = 'settled'
  and v.settle_method = 'transfer'
  and v.settled_at is not null
  and not exists (
    select 1 from gl_journal_entries j
    where j.resto_id = v.resto_id
      and j.reference_type = 'cash_variance'
      and j.reference_id = v.id::text
      and j.gl_code = a.gl_code
  );

commit;


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 85 dari 122 — setoran_ke_saldo_bank.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo - setoran tunai yang disetujui mendarat di Saldo Bank
-- Perusahaan, bukan di GL Total Saldo.
--
-- Jalankan SETELAH saldo_perusahaan.sql. Aman diulang.
--
-- Perjalanan uang laci sekarang punya satu tujuan yang jelas untuk tiap
-- caranya, dan tidak ada lagi tempat singgah yang tidak bisa ditunjuk:
--
--   setor ke rekening
--     laci → GL Suspense Setor Tunai → (disetujui) → Saldo Bank Perusahaan
--
--   cash pickup
--     laci → GL Cash Pickup → (diterima) → Saldo Cash Perusahaan
--
-- Sebelumnya setoran yang disetujui dikreditkan ke GL Total Saldo — akun
-- payung yang menampung segalanya. Selama Saldo Perusahaan belum ada,
-- itu satu-satunya tempat yang masuk akal. Sekarang ada dua kantong yang
-- benar-benar menyebut di mana uangnya berada, dan uang rekening punya
-- namanya sendiri.
--
-- GL Total Saldo tidak dihapus dan barisnya yang lama tidak disentuh. Ia
-- berhenti menerima setoran BARU; setoran lama tetap berdiri di sana,
-- karena menghapusnya berarti menghapus uang yang benar-benar pernah
-- masuk.

begin;

create or replace function log_cash_deposit_review()
returns trigger
language plpgsql
security definer
set search_path = public
as $fn$
declare
  v_titipan_gl record;
  v_target_gl record;
  v_date date := (now() at time zone 'Asia/Jakarta')::date;
  v_time time := (now() at time zone 'Asia/Jakarta')::time;
  v_ref text := upper(substr(new.id::text, 1, 8));
  v_pickup boolean := coalesce(new.method, 'setor') = 'pickup';
  v_sebut text := case when v_pickup then 'Cash pickup' else 'Setoran' end;
  v_target text;
  v_note text;
begin
  if new.status = old.status or old.status <> 'pending' then
    return new;
  end if;

  -- Pickup yang baru saja diterima menulis jurnalnya sendiri di
  -- `terima_pickup`, berikut jumlah yang benar-benar dihitung penerima.
  if v_pickup and new.received_at is not null then
    return new;
  end if;

  -- Dilepas dari akun tempat uangnya singgah — dan itu bergantung pada
  -- caranya keluar laci, bukan pada satu akun yang dipakai semuanya.
  select * into v_titipan_gl from _gl_account_for(
    new.resto_id, case when v_pickup then 'cash_pickup' else 'suspense' end);
  if v_titipan_gl.gl_code is not null and v_titipan_gl.gl_code <> '' then
    insert into gl_journal_entries (
      resto_id, entry_date, entry_time, gl_code, gl_name,
      reference_type, reference_id, amount, entry_type, description
    ) values (
      new.resto_id, v_date, v_time,
      v_titipan_gl.gl_code, v_titipan_gl.gl_name, 'cash_deposit',
      new.id::text, new.amount, 'debit',
      'Titipan ' || lower(v_sebut) || ' #' || v_ref || ' dilepas'
    );
  end if;

  if new.status = 'approved' then
    -- Setoran bank → uang rekening. Pickup → uang tunai perusahaan.
    v_target := case when v_pickup then 'company_cash' else 'company_bank' end;
    v_note := v_sebut || ' #' || v_ref || ' masuk ' ||
      case when v_pickup then 'kas perusahaan' else 'rekening' end;
  else
    -- Ditolak: uangnya kembali menjadi tanggung jawab laci kasir.
    v_target := 'cash';
    v_note := v_sebut || ' #' || v_ref || ' ditolak, kembali ke kas';
  end if;

  select * into v_target_gl from _gl_account_for(new.resto_id, v_target);
  if v_target_gl.gl_code is not null and v_target_gl.gl_code <> '' then
    insert into gl_journal_entries (
      resto_id, entry_date, entry_time, gl_code, gl_name,
      reference_type, reference_id, amount, entry_type, description
    ) values (
      new.resto_id, v_date, v_time,
      v_target_gl.gl_code, v_target_gl.gl_name, 'cash_deposit',
      new.id::text, new.amount, 'credit', v_note
    );
  end if;

  return new;
end;
$fn$;

commit;

-- Setoran yang sudah disetujui sebelum berkas ini.
--
-- saldo_perusahaan.sql sempat menuliskan sisi rekeningnya sebagai baris
-- TAMBAHAN di samping GL Total Saldo, jadi sebagian setoran mungkin
-- sudah punya barisnya. Yang belum dilengkapi di sini; yang sudah
-- dilewati.

begin;

insert into gl_journal_entries (
  resto_id, entry_date, entry_time, gl_code, gl_name,
  reference_type, reference_id, amount, entry_type, description
)
select
  d.resto_id,
  (d.reviewed_at at time zone 'Asia/Jakarta')::date,
  (d.reviewed_at at time zone 'Asia/Jakarta')::time,
  a.gl_code,
  a.gl_name,
  'cash_deposit',
  d.id::text,
  d.amount,
  'credit',
  'Setoran #' || upper(substr(d.id::text, 1, 8)) || ' masuk rekening'
from cash_deposits d
join gl_accounts a
  on a.resto_id = d.resto_id
 and a.payment_method = 'company_bank'
 and coalesce(a.gl_code, '') <> ''
where d.status = 'approved'
  and coalesce(d.method, 'setor') = 'setor'
  and d.reviewed_at is not null
  and not exists (
    select 1 from gl_journal_entries j
    where j.resto_id = d.resto_id
      and j.reference_type = 'cash_deposit'
      and j.reference_id = d.id::text
      and j.gl_code = a.gl_code
  );

commit;


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 86 dari 122 — tutup_shift_sendiri.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo - shift hanya bisa ditutup oleh yang membukanya.
--
-- Jalankan SETELAH saldo_cash_pembanding.sql. Aman diulang.
--
-- Sampai sekarang Owner, Admin, dan Finance boleh menutup shift siapa
-- pun. Niatnya menolong: kasir yang pulang tanpa menutup shift
-- meninggalkan laci yang menggantung, dan seseorang harus bisa
-- menyelesaikannya.
--
-- Tapi yang terjadi sebenarnya lebih buruk daripada laci yang
-- menggantung. Menutup shift berarti menghitung uang laci dan
-- menandatangani selisihnya — dan selisih itu tercatat ATAS NAMA
-- KASIRNYA, lalu jadi tagihan atas namanya kalau kurang. Atasan yang
-- menutup shift orang lain membuat tagihan atas nama orang yang tidak
-- ada di sana saat uangnya dihitung, dan orang itu tidak punya cara
-- membantahnya.
--
-- Jadi sekarang: yang membuka, itu yang menutup. Titik.
--
-- Owner dan Admin tetap melihat shift yang sedang berjalan dan seluruh
-- riwayatnya — yang dicabut cuma tangannya, bukan matanya.
--
-- ── Lalu bagaimana kalau kasirnya benar-benar pulang? ────────────────
--
-- Shiftnya tetap terbuka sampai ia masuk lagi dan menutupnya. Itu
-- memang merepotkan, dan kerepotan itu yang membuat orang berhenti
-- pulang tanpa menutup shift. Yang tidak boleh terjadi adalah tagihan
-- selisih lahir atas nama orang yang tidak pernah menghitung uangnya.

begin;

create or replace function close_shift(
  p_shift_id uuid,
  p_counted_cash bigint,
  p_note text default null)
returns cashier_shifts
language plpgsql
security definer
set search_path = public
as $fn$
declare
  v_email text := auth.jwt() ->> 'email';
  v_shift cashier_shifts;
  v_expected bigint;
  v_saat timestamptz := now();
  v_row cashier_shifts;
begin
  if v_email is null then
    raise exception 'Harus masuk dulu.';
  end if;

  select * into v_shift from cashier_shifts where id = p_shift_id;
  if v_shift is null then
    raise exception 'Shiftnya tidak ditemukan.';
  end if;

  if v_shift.closed_at is not null then
    raise exception 'Shift ini sudah ditutup.';
  end if;

  -- Hanya yang membukanya. Atasan pun tidak.
  if lower(v_email) <> lower(coalesce(v_shift.employee_email, '')) then
    raise exception 'Shift ini dibuka %. Hanya dia yang bisa menutupnya, '
                    'karena selisihnya tercatat atas namanya.',
      coalesce(nullif(btrim(coalesce(v_shift.employee_name, '')), ''),
               v_shift.employee_email);
  end if;

  if p_counted_cash is null or p_counted_cash < 0 then
    raise exception 'Uang yang dihitung tidak boleh minus.';
  end if;

  v_expected := saldo_cash_laci(v_shift.resto_id);

  update cashier_shifts
     set closed_at = v_saat,
         counted_cash = p_counted_cash,
         expected_cash = v_expected,
         difference = p_counted_cash - v_expected,
         note = nullif(btrim(coalesce(p_note, '')), ''),
         closed_by = v_email
   where id = p_shift_id
  returning * into v_row;

  return v_row;
end;
$fn$;

commit;


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 87 dari 122 — saldo_awal.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo - menyetel saldo awal kas dan rekening perusahaan.
--
-- Jalankan SETELAH saldo_perusahaan.sql. Aman diulang.
--
-- Saldo Bank Perusahaan sekarang menjumlahkan uang yang PERNAH MASUK,
-- bukan yang masih ada. Sebabnya bukan salah hitung: pengeluaran yang
-- dilakukan dari rekening sebelum aplikasi ini mencatatnya memang tidak
-- punya barisnya di mana pun, jadi tidak ada yang bisa dikurangkan.
--
-- Selama itu belum dibereskan, angkanya tidak bisa dipakai mengambil
-- keputusan — dan angka yang tidak bisa dipakai mengambil keputusan
-- lebih berbahaya daripada angka yang tidak ada, karena ia tetap
-- dibaca orang.
--
-- Yang dibutuhkan bukan tebakan sistem melainkan satu kenyataan dari
-- luar: berapa isi rekening pada suatu tanggal, menurut mutasi bank
-- sungguhan. Fungsi di bawah menerima angka itu, membandingkannya
-- dengan apa yang tercatat sampai tanggal itu, lalu menuliskan
-- selisihnya sebagai penyesuaian.
--
-- ── Kenapa penyesuaian, bukan menghapus lalu menulis ulang ───────────
--
-- Baris lama tidak disentuh. Penjualan yang pernah masuk memang pernah
-- masuk, dan menghapusnya demi merapikan satu angka berarti menukar
-- angka yang salah dengan riwayat yang bohong. Yang ditambahkan cuma
-- satu baris yang menyatakan: sampai tanggal ini, isinya sekian.
--
-- Pergerakan SESUDAH tanggal itu tidak ikut disetel — ia tetap berjalan
-- di atas saldo awalnya. Jadi menyetel saldo per 31 Agustus hari ini
-- tidak menghapus penjualan September.

-- ─────────────────────────────────────────────────────────────────────
-- 1. Akun penyeimbangnya
-- ─────────────────────────────────────────────────────────────────────
--
-- Penyesuaiannya butuh lawan akun, kalau tidak jurnalnya timpang dan
-- Jurnal GL berhenti bisa dibaca sebagai pasangan debit-kredit. Akun
-- ini menampung "uang yang sudah ada sebelum aplikasi ini mencatat" —
-- dan saldonya sendiri memang tidak berarti apa-apa selain itu.

begin;

alter table gl_accounts drop constraint if exists gl_accounts_payment_method_check;
alter table gl_accounts add constraint gl_accounts_payment_method_check
  check (
    payment_method in
    ('cash', 'qris', 'qris_static', 'transfer', 'petty_cash',
     'income_aggregate', 'total_balance',
     'ppn', 'service', 'app_fee', 'suspense', 'suspense_petty', 'gateway_fee', 'discount',
     'subscription', 'subscription_discount', 'voucher', 'voucher_redeem',
     'capital', 'cash_variance', 'other_income',
     'cash_pickup', 'company_cash', 'company_bank', 'opening_balance'));

insert into gl_accounts (resto_id, payment_method, gl_code, gl_name)
select r.id, 'opening_balance', '1990004', 'GL Saldo Awal'
from restaurants r
on conflict (resto_id, payment_method) do nothing;

alter table gl_journal_entries drop constraint if exists gl_journal_entries_reference_type_check;
alter table gl_journal_entries add constraint gl_journal_entries_reference_type_check
  check (
    reference_type in
    ('order', 'order_discount', 'expense', 'petty_cash', 'cash_deposit',
     'billing', 'billing_discount', 'voucher', 'capital', 'cash_variance',
     'other_income', 'company_deposit', 'opening_balance'));

commit;

-- ─────────────────────────────────────────────────────────────────────
-- 2. Menyetelnya
-- ─────────────────────────────────────────────────────────────────────

begin;

create or replace function setel_saldo_awal(
  p_resto_id uuid,
  p_kantong text,
  p_saldo bigint,
  p_tanggal date,
  p_note text default null
)
returns bigint
language plpgsql
security definer
set search_path = public
as $fn$
declare
  v_email text := auth.jwt() ->> 'email';
  v_jenis text;
  v_akun record;
  v_lawan record;
  v_tercatat bigint;
  v_selisih bigint;
  v_sebut text;
begin
  if v_email is null then
    raise exception 'Harus masuk dulu.';
  end if;

  -- Menyatakan berapa isi rekening perusahaan adalah pernyataan
  -- pembukuan, bukan pekerjaan operasional.
  if not (is_super_admin()
          or is_resto_employee(p_resto_id, array['owner', 'finance'])) then
    raise exception 'Hanya Owner dan Finance yang bisa menyetel saldo awal.';
  end if;

  if p_kantong not in ('cash', 'bank') then
    raise exception 'Kantongnya harus cash atau bank.';
  end if;

  if p_saldo is null or p_saldo < 0 then
    raise exception 'Saldo awal tidak boleh kosong atau minus.';
  end if;

  if p_tanggal is null then
    raise exception 'Tanggalnya wajib disebut.';
  end if;

  -- Tanggal yang belum terjadi tidak punya mutasi bank untuk
  -- dibandingkan — yang disetel dengannya cuma angan-angan.
  if p_tanggal > (now() at time zone 'Asia/Jakarta')::date then
    raise exception 'Tanggalnya belum terjadi.';
  end if;

  v_jenis := case p_kantong when 'cash' then 'company_cash'
                            else 'company_bank' end;
  v_sebut := case p_kantong when 'cash' then 'Saldo Cash Perusahaan'
                            else 'Saldo Bank Perusahaan' end;

  select * into v_akun from _gl_account_for(p_resto_id, v_jenis);
  if v_akun.gl_code is null or v_akun.gl_code = '' then
    raise exception 'Akun % belum dipetakan di Mapping GL Account.', v_sebut;
  end if;

  select * into v_lawan from _gl_account_for(p_resto_id, 'opening_balance');
  if v_lawan.gl_code is null or v_lawan.gl_code = '' then
    raise exception 'GL Saldo Awal belum dipetakan di Mapping GL Account.';
  end if;

  -- Yang tercatat SAMPAI tanggal itu, bukan sampai hari ini. Pergerakan
  -- sesudahnya berjalan di atas saldo awalnya dan tidak ikut disetel.
  select coalesce(sum(case when j.entry_type = 'credit'
                           then j.amount else -j.amount end), 0)
    into v_tercatat
  from gl_journal_entries j
  where j.resto_id = p_resto_id
    and j.gl_code = v_akun.gl_code
    and j.entry_date <= p_tanggal
    and coalesce(j.is_reversal, false) = false;

  v_selisih := p_saldo - v_tercatat;

  -- Sudah cocok: tidak ada yang perlu ditulis. Baris penyesuaian
  -- bernilai nol cuma menambah baris yang harus dibaca orang nanti.
  if v_selisih = 0 then
    return 0;
  end if;

  insert into gl_journal_entries (
    resto_id, entry_date, entry_time, gl_code, gl_name,
    reference_type, reference_id, amount, entry_type, description
  ) values (
    p_resto_id, p_tanggal, '00:00:00',
    v_akun.gl_code, v_akun.gl_name, 'opening_balance',
    p_resto_id || ':' || p_kantong || ':' || p_tanggal::text,
    abs(v_selisih),
    case when v_selisih > 0 then 'credit' else 'debit' end,
    'Penyesuaian saldo awal ' || v_sebut ||
      coalesce(' — ' || nullif(btrim(coalesce(p_note, '')), ''), '')
  );

  -- Sisi penyeimbangnya, arah kebalikannya.
  insert into gl_journal_entries (
    resto_id, entry_date, entry_time, gl_code, gl_name,
    reference_type, reference_id, amount, entry_type, description
  ) values (
    p_resto_id, p_tanggal, '00:00:00',
    v_lawan.gl_code, v_lawan.gl_name, 'opening_balance',
    p_resto_id || ':' || p_kantong || ':' || p_tanggal::text,
    abs(v_selisih),
    case when v_selisih > 0 then 'debit' else 'credit' end,
    'Lawan penyesuaian saldo awal ' || v_sebut
  );

  return v_selisih;
end;
$fn$;

revoke all on function setel_saldo_awal(text, text, bigint, date, text)
  from public, anon;
grant execute on function setel_saldo_awal(text, text, bigint, date, text)
  to authenticated;

commit;


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 88 dari 122 — periksa_pembukuan.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo - pemeriksa konsistensi pembukuan.
--
-- Jalankan SETELAH saldo_perusahaan.sql. Aman diulang.
--
-- Dalam beberapa hari terakhir ditemukan lima kekeliruan yang bentuknya
-- sama persis: satu uang terhitung di dua tempat, atau satu angka
-- berbeda tergantung siapa yang melihatnya. Semuanya ketemu karena ada
-- orang yang kebetulan memperhatikan sebuah angka yang ganjil.
--
-- Itu cara menemukan yang tidak bisa diandalkan. Angka yang salah
-- sebesar seratus ribu memang terlihat; yang salah sebesar dua ribu
-- tidak, dan yang salah pada merchant yang jarang dibuka tidak akan
-- pernah dilihat siapa pun.
--
-- Fungsi ini memeriksa aturan-aturan yang TIDAK BOLEH dilanggar, dan
-- mengembalikan yang dilanggar saja. Tiap barisnya menyebut apa yang
-- salah, seberapa besar, dan ke mana harus melihat.
--
-- Sengaja tidak memperbaiki apa pun. Pemeriksa yang sekaligus
-- membetulkan akan menyembunyikan sebab kesalahannya — dan yang perlu
-- diperbaiki hampir selalu kodenya, bukan barisnya.

begin;

create or replace function periksa_pembukuan(p_resto_id uuid)
returns table (
  aturan text,
  keterangan text,
  selisih bigint,
  petunjuk text
)
language plpgsql
stable
security definer
set search_path = public
as $fn$
declare
  v_nilai bigint;
begin
  if not (is_super_admin()
          or is_resto_employee(p_resto_id, array['owner', 'finance'])) then
    raise exception 'Hanya Owner dan Finance yang bisa memeriksa pembukuan.';
  end if;

  -- ── 1. Titipan setoran harus habis ────────────────────────────────
  --
  -- Tiap setoran masuk GL Suspense saat diajukan dan keluar saat
  -- diputuskan. Yang tersisa berarti ada setoran yang tidak pernah
  -- diputuskan — atau, lebih buruk, sepasang jurnal yang tidak
  -- berpasangan.
  select coalesce(sum(case when j.entry_type = 'credit'
                           then j.amount else -j.amount end), 0)
    into v_nilai
  from gl_journal_entries j
  join gl_accounts a
    on a.resto_id = j.resto_id
   and a.gl_code = j.gl_code
   and a.payment_method = 'suspense'
  where j.resto_id = p_resto_id
    and coalesce(j.is_reversal, false) = false;

  if v_nilai <> 0 then
    -- Sisa positif wajar kalau memang ada setoran yang menunggu
    -- diperiksa; yang tidak wajar adalah sisa NEGATIF, yang berarti
    -- titipan dilepas tanpa pernah dititipkan.
    aturan := 'GL Suspense Setoran tidak nol';
    keterangan := case when v_nilai > 0
      then 'Ada setoran yang belum diputuskan Finance'
      else 'Titipan dilepas tanpa pernah dicatat masuk' end;
    selisih := v_nilai;
    petunjuk := 'Setor Saldo Cash — periksa yang statusnya Pending';
    return next;
  end if;

  -- ── 2. Titipan cash pickup harus habis ────────────────────────────
  select coalesce(sum(case when j.entry_type = 'credit'
                           then j.amount else -j.amount end), 0)
    into v_nilai
  from gl_journal_entries j
  join gl_accounts a
    on a.resto_id = j.resto_id
   and a.gl_code = j.gl_code
   and a.payment_method = 'cash_pickup'
  where j.resto_id = p_resto_id
    and coalesce(j.is_reversal, false) = false;

  if v_nilai <> 0 then
    aturan := 'GL Cash Pickup tidak nol';
    keterangan := case when v_nilai > 0
      then 'Ada uang yang dijemput dan belum diserahterimakan'
      else 'Serah terima tercatat tanpa pickup yang mendahuluinya' end;
    selisih := v_nilai;
    petunjuk := 'Terima Cash Pickup — periksa yang statusnya Pending';
    return next;
  end if;

  -- ── 3. Saldo perusahaan tidak boleh minus ─────────────────────────
  --
  -- Uang yang dipegang tidak bisa kurang dari nol. Kalau minus, ada
  -- pengeluaran yang dicatat dari kantong yang tidak pernah diisi.
  for aturan, keterangan, selisih, petunjuk in
    select
      'Saldo ' || case a.payment_method when 'company_cash'
        then 'Cash' else 'Bank' end || ' Perusahaan minus',
      'Uang yang dipegang tidak bisa kurang dari nol',
      sum(case when j.entry_type = 'credit' then j.amount else -j.amount end),
      'Saldo Perusahaan — periksa pengeluaran dan setorannya'
    from gl_journal_entries j
    join gl_accounts a
      on a.resto_id = j.resto_id
     and a.gl_code = j.gl_code
     and a.payment_method in ('company_cash', 'company_bank')
    where j.resto_id = p_resto_id
      and coalesce(j.is_reversal, false) = false
    group by a.payment_method
    having sum(case when j.entry_type = 'credit'
                    then j.amount else -j.amount end) < 0
  loop
    return next;
  end loop;

  -- ── 4. Isi laci tidak boleh minus ─────────────────────────────────
  --
  -- Laci yang berbunyi minus berarti ada uang keluar yang tidak pernah
  -- masuk — setoran melebihi penjualan tunai, atau pickup dicatat dua
  -- kali.
  v_nilai := saldo_cash_laci(p_resto_id);
  if v_nilai < 0 then
    aturan := 'Saldo Cash laci minus';
    keterangan := 'Uang keluar laci melebihi yang pernah masuk';
    selisih := v_nilai;
    petunjuk := 'Setor Saldo Cash — periksa setoran dan pickup ganda';
    return next;
  end if;

  -- ── 5. Pesanan lunas non-tunai harus punya barisnya di Saldo Bank ──
  --
  -- Kecuali yang hari ini: tugas jam 5 pagi belum menjalaninya.
  select coalesce(sum(o.total), 0) into v_nilai
  from orders o
  join gl_accounts a
    on a.resto_id = o.resto_id
   and a.payment_method = 'company_bank'
   and coalesce(a.gl_code, '') <> ''
  where o.resto_id = p_resto_id
    and o.payment_status = 'paid'
    and _normalize_payment_method(o.source, o.payment_method)
          in ('qris', 'qris_static', 'transfer')
    and o.created_at < date_trunc('day', now() at time zone 'Asia/Jakarta')
                         at time zone 'Asia/Jakarta'
    and not exists (
      select 1 from gl_journal_entries j
      where j.resto_id = o.resto_id
        and j.reference_type = 'order'
        and j.reference_id = o.id::text
        and j.gl_code = a.gl_code
    );

  if v_nilai > 0 then
    aturan := 'Penjualan non-tunai belum masuk Saldo Bank';
    keterangan := 'Tugas jam 5 pagi belum menjalaninya, atau pernah gagal';
    selisih := v_nilai;
    petunjuk := 'Periksa cron.job jurnal-pendapatan-bank';
    return next;
  end if;

  -- ── 6. Pengeluaran harus punya lawan akunnya ──────────────────────
  --
  -- Tiap pengeluaran menulis dua baris: akun biayanya dan kantong
  -- sumbernya. Yang cuma punya satu berarti pemetaan GL-nya kosong, dan
  -- saldo kantongnya berhenti berkurang tanpa ada yang menyadari.
  select coalesce(sum(e.amount), 0) into v_nilai
  from expenses e
  where e.resto_id = p_resto_id
    and (select count(*) from gl_journal_entries j
         where j.resto_id = e.resto_id
           and j.reference_type = 'expense'
           and j.reference_id = e.id::text
           and coalesce(j.is_reversal, false) = false) < 2;

  if v_nilai > 0 then
    aturan := 'Pengeluaran tanpa lawan akun';
    keterangan := 'Kantong sumbernya tidak ikut berkurang di jurnal';
    selisih := v_nilai;
    petunjuk := 'Mapping GL Account — pastikan akun sumbernya terisi';
    return next;
  end if;

  return;
end;
$fn$;

revoke all on function periksa_pembukuan(text) from public, anon;
grant execute on function periksa_pembukuan(text) to authenticated;

commit;


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 89 dari 122 — layar_pelanggan_rincian_biaya.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo - layar pelanggan menyebut dari mana totalnya berasal.
--
-- Jalankan SETELAH layar_pelanggan_rinci.sql. Aman diulang.
--
-- Layar depan sudah menampilkan apa yang dipesan dan berapa totalnya.
-- Yang belum: jarak di antara keduanya. Pelanggan yang menjumlahkan
-- sendiri baris-baris pesanannya mendapat angka yang lebih kecil
-- daripada yang tertulis besar-besar di bawahnya, dan selisihnya —
-- service sepuluh persen, PPN sebelas — tidak disebut di mana pun.
--
-- Yang terjadi berikutnya selalu sama: pelanggan bertanya ke kasir, dan
-- kasir menjelaskan dengan mulut hal yang seharusnya sudah tertulis.
-- Pada jam ramai, pertanyaan itu tidak ditanyakan — dibayar saja dengan
-- perasaan ditagih lebih.
--
-- Satu kolom, bukan empat.
--
-- Rinciannya selalu ditulis dan dibaca sekaligus; memecahnya jadi empat
-- kolom cuma menambah empat parameter yang harus diteruskan utuh di
-- setiap pemanggilan, dan baris ini memang bukan catatan uang yang
-- dipakai membukukan apa pun.

begin;

-- {"subtotal": 111000, "service": 10000, "ppn": 12100,
--  "discount": 5000, "discount_name": "Promo Jumat",
--  "ppn_percent": 11, "service_percent": 10}
--
-- Null untuk baris lama dan untuk tagihan tanpa biaya tambahan sama
-- sekali — layar depannya menampilkan totalnya saja, tanpa daftar berisi
-- satu baris yang mengulang angka yang sama.
alter table customer_displays add column if not exists breakdown jsonb;

commit;

begin;

-- Fungsi lamanya dibuang lebih dulu, bukan ditimpa.
--
-- `create or replace` dengan daftar parameter yang berbeda TIDAK
-- menimpa apa pun — ia membuat fungsi KEDUA dengan nama yang sama.
drop function if exists set_customer_display(
  text, text, bigint, text, text, text, jsonb, text, text, text, text);

create or replace function set_customer_display(
  p_resto_id uuid,
  p_status text,
  p_amount bigint default null,
  p_qr_string text default null,
  p_label text default null,
  p_payment_method text default null,
  p_items jsonb default null,
  p_qr_image_url text default null,
  p_bank_name text default null,
  p_account_number text default null,
  p_account_holder text default null,
  p_breakdown jsonb default null
)
returns void
language plpgsql
security definer
set search_path = public
as $fn$
begin
  if not (is_super_admin()
          or is_resto_employee(p_resto_id, array['owner', 'admin', 'kasir'])) then
    raise exception 'Tidak berwenang atas layar merchant ini';
  end if;

  insert into customer_displays (
    resto_id, status, amount, qr_string, label,
    payment_method, items, qr_image_url,
    bank_name, account_number, account_holder, breakdown,
    updated_by, updated_at
  ) values (
    p_resto_id, coalesce(p_status, 'idle'), p_amount, p_qr_string, p_label,
    p_payment_method, p_items, p_qr_image_url,
    p_bank_name, p_account_number, p_account_holder, p_breakdown,
    auth.jwt() ->> 'email', now()
  )
  -- Pembaruan susulan tidak menghapus rincian yang sudah ada.
  --
  -- Layar QRIS dinamis memanggil fungsi ini untuk kedua kalinya begitu
  -- QR-nya terbit dari penyedia pembayaran, dan yang dibawanya cuma
  -- nominal dan QR — ia tidak memegang isi keranjangnya.
  --
  -- Kecuali saat dipadamkan: 'idle' mengosongkan semuanya, karena
  -- tagihan orang sebelumnya tidak boleh tertinggal di depan pelanggan
  -- berikutnya.
  on conflict (resto_id) do update
    set status = excluded.status,
        amount = excluded.amount,
        qr_string = excluded.qr_string,
        label = excluded.label,
        payment_method = case when excluded.status = 'idle' then null
          else coalesce(excluded.payment_method, customer_displays.payment_method) end,
        items = case when excluded.status = 'idle' then null
          else coalesce(excluded.items, customer_displays.items) end,
        qr_image_url = case when excluded.status = 'idle' then null
          else coalesce(excluded.qr_image_url, customer_displays.qr_image_url) end,
        bank_name = case when excluded.status = 'idle' then null
          else coalesce(excluded.bank_name, customer_displays.bank_name) end,
        account_number = case when excluded.status = 'idle' then null
          else coalesce(excluded.account_number, customer_displays.account_number) end,
        account_holder = case when excluded.status = 'idle' then null
          else coalesce(excluded.account_holder, customer_displays.account_holder) end,
        breakdown = case when excluded.status = 'idle' then null
          else coalesce(excluded.breakdown, customer_displays.breakdown) end,
        updated_by = excluded.updated_by,
        updated_at = now();
end;
$fn$;

revoke all on function set_customer_display(
  text, text, bigint, text, text, text, jsonb, text, text, text, text, jsonb)
  from public, anon;
grant execute on function set_customer_display(
  text, text, bigint, text, text, text, jsonb, text, text, text, text, jsonb)
  to authenticated;

commit;

-- ─────────────────────────────────────────────────────────────────────
-- Memeriksanya
-- ─────────────────────────────────────────────────────────────────────
--
--   select resto_id, status, amount, breakdown, updated_at
--   from customer_displays;


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 90 dari 122 — merchant_report.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo — laporan penjualan untuk merchant sendiri.
--
-- Jalankan kapan saja setelah schema.sql. Aman diulang.
--
-- Angka penjualan selama ini hanya bisa dibaca sebagai daftar transaksi
-- satu per satu. Itu cukup untuk mencocokkan uang, tapi tidak menjawab
-- pertanyaan yang benar-benar menentukan: menu mana yang sebaiknya
-- ditambah porsinya, menu mana yang sebaiknya dibuang dari daftar, dan
-- jam berapa orang harus disiapkan lebih banyak.
--
-- ── Kenapa dihitung di server ────────────────────────────────────────
--
-- Menghitungnya di aplikasi berarti mengunduh seluruh pesanan satu
-- merchant ke sebuah HP, lalu menguraikan `items` satu per satu. Batas
-- 1.000 baris PostgREST memotongnya diam-diam pada merchant yang ramai
-- — dan yang tampil di layar adalah peringkat yang salah tanpa satu pun
-- tanda ada yang hilang. Merchant yang paling butuh laporan ini justru
-- yang paling cepat melewati batas itu.
--
-- ── Siapa yang boleh membacanya ──────────────────────────────────────
--
-- Owner dan Admin saja. Syaratnya ditulis sebagai bagian WHERE, bukan
-- `raise`: yang tidak berhak menerima daftar kosong, karena pesan galat
-- justru mengonfirmasi bahwa datanya ada.
--
-- Kasir dan Chef sengaja tidak. Yang mereka butuhkan pesanan yang
-- sedang berjalan, bukan peringkat menu — dan omzet merchant bukan
-- angka yang perlu beredar di antara semua orang yang memegang HP.
--
-- ── Apa yang dihitung ────────────────────────────────────────────────
--
-- Hanya pesanan **lunas**. Pesanan batal pernah ada di layar kasir tapi
-- tidak pernah jadi uang; menghitungnya membuat menu yang sering
-- dibatalkan terlihat laris.

-- ─────────────────────────────────────────────────────────────────────
-- Menu terlaris
-- ─────────────────────────────────────────────────────────────────────
--
-- Nama menunya diambil dari baris pesanannya, bukan dari katalog. Menu
-- yang sudah dihapus tetap punya sejarah penjualan, dan laporan yang
-- menghilangkannya akan menyebut omzet yang lebih kecil daripada yang
-- benar-benar diterima.
create or replace function report_menu_sales(
  p_resto_id uuid,
  p_from date,
  p_to date,
  p_limit integer default 10)
returns table (
  product_id text,
  product_name text,
  qty bigint,
  omzet bigint
)
language sql
stable
security definer
set search_path = public
as $$
  select item ->> 'productId',
         max(item ->> 'productName'),
         sum((item ->> 'quantity')::bigint),
         sum((item ->> 'price')::bigint * (item ->> 'quantity')::bigint)
  from orders o,
       lateral jsonb_array_elements(o.items) item
  where o.resto_id = p_resto_id
    and o.payment_status = 'paid'
    and is_resto_employee(p_resto_id, array['owner', 'admin'])
    and (o.created_at at time zone 'Asia/Jakarta')::date
        between p_from and p_to
  group by 1
  order by sum((item ->> 'quantity')::bigint) desc
  limit greatest(1, least(coalesce(p_limit, 10), 100));
$$;

-- ─────────────────────────────────────────────────────────────────────
-- Menu yang tidak laku
-- ─────────────────────────────────────────────────────────────────────
--
-- Yang diam justru yang paling menyuruh melakukan sesuatu. Peringkat
-- teratas menyenangkan dilihat tapi tidak mengubah apa pun; menu yang
-- nol selama sebulan adalah bahan yang dibeli, tempat yang dipakai di
-- daftar, dan waktu pelanggan yang terpakai untuk melewatinya.
--
-- Dibaca dari katalog, bukan dari pesanan: menu yang tidak pernah
-- terjual memang tidak punya baris di `orders` sama sekali.
create or replace function report_idle_menus(
  p_resto_id uuid,
  p_from date,
  p_to date)
returns table (
  product_id text,
  product_name text,
  category text,
  price integer,
  qty bigint
)
language sql
stable
security definer
set search_path = public
as $$
  with terjual as (
    select item ->> 'productId' as pid,
           sum((item ->> 'quantity')::bigint) as qty
    from orders o,
         lateral jsonb_array_elements(o.items) item
    where o.resto_id = p_resto_id
      and o.payment_status = 'paid'
      and (o.created_at at time zone 'Asia/Jakarta')::date
          between p_from and p_to
    group by 1
  )
  select p.id, p.name, p.category, p.price, coalesce(t.qty, 0)
  from products p
  left join terjual t on t.pid = p.id
  where p.resto_id = p_resto_id
    and is_resto_employee(p_resto_id, array['owner', 'admin'])
    and coalesce(t.qty, 0) = 0
  order by p.category, p.name;
$$;

-- ─────────────────────────────────────────────────────────────────────
-- Jam ramai
-- ─────────────────────────────────────────────────────────────────────
--
-- Jam WIB, bukan UTC. Jam ramai yang bergeser tujuh jam adalah jadwal
-- shift yang salah, dan yang menanggungnya kasir yang datang di jam
-- sepi lalu pulang saat antreannya mulai.
create or replace function report_busy_hours(
  p_resto_id uuid,
  p_from date,
  p_to date)
returns table (
  jam integer,
  orders_count bigint,
  omzet bigint
)
language sql
stable
security definer
set search_path = public
as $$
  select extract(hour from (o.created_at at time zone 'Asia/Jakarta'))::integer,
         count(*),
         coalesce(sum(o.total), 0)::bigint
  from orders o
  where o.resto_id = p_resto_id
    and o.payment_status = 'paid'
    and is_resto_employee(p_resto_id, array['owner', 'admin'])
    and (o.created_at at time zone 'Asia/Jakarta')::date
        between p_from and p_to
  group by 1
  order by 1;
$$;

-- ─────────────────────────────────────────────────────────────────────
-- Ringkasan
-- ─────────────────────────────────────────────────────────────────────
--
-- Empat angka yang menjadi pembanding seluruh isi laporan. Tanpa
-- pembanding, "Nasi Goreng terjual 43" adalah angka yang tidak bisa
-- dinilai bagus atau buruk oleh siapa pun.
create or replace function report_sales_summary(
  p_resto_id uuid,
  p_from date,
  p_to date)
returns table (
  orders_count bigint,
  omzet bigint,
  rata_transaksi bigint,
  menu_terjual bigint
)
language sql
stable
security definer
set search_path = public
as $$
  with pesanan as (
    select o.total, o.items
    from orders o
    where o.resto_id = p_resto_id
      and o.payment_status = 'paid'
      and is_resto_employee(p_resto_id, array['owner', 'admin'])
      and (o.created_at at time zone 'Asia/Jakarta')::date
          between p_from and p_to
  )
  select count(*),
         coalesce(sum(total), 0)::bigint,
         -- Dibulatkan ke bawah supaya sejalan dengan seluruh angka
         -- rupiah di aplikasi ini, yang tidak pernah mengenal sen.
         coalesce(floor(avg(total)), 0)::bigint,
         coalesce((
           select sum((item ->> 'quantity')::bigint)
           from pesanan p2, lateral jsonb_array_elements(p2.items) item
         ), 0)
  from pesanan;
$$;

grant execute on function report_menu_sales(text, date, date, integer) to authenticated;
grant execute on function report_idle_menus(text, date, date) to authenticated;
grant execute on function report_busy_hours(text, date, date) to authenticated;
grant execute on function report_sales_summary(text, date, date) to authenticated;

-- ─────────────────────────────────────────────────────────────────────
-- Memeriksanya
-- ─────────────────────────────────────────────────────────────────────
--
--   select * from report_sales_summary('<resto_id>', '2026-08-01', '2026-08-31');
--   select * from report_menu_sales('<resto_id>', '2026-08-01', '2026-08-31', 10);
--   select * from report_idle_menus('<resto_id>', '2026-08-01', '2026-08-31');
--   select * from report_busy_hours('<resto_id>', '2026-08-01', '2026-08-31');
--
--   -- Sebagai Kasir, keempatnya harus mengembalikan daftar kosong —
--   -- bukan pesan galat.


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 91 dari 122 — laporan_grafik.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo - deret waktu dan pembagian untuk grafik Laporan Penjualan.
--
-- Jalankan SETELAH merchant_report.sql. Aman diulang.
--
-- Laporan Penjualan sudah menjawab "menu mana yang laku" dan "jam berapa
-- ramai". Yang belum dijawabnya justru pertanyaan pertama yang diajukan
-- orang saat membuka laporan: naik atau turun.
--
-- Angka satu rentang tidak bisa menjawab itu. Omzet tiga puluh juta
-- sebulan terbaca bagus atau buruk hanya kalau terlihat bentuknya dari
-- hari ke hari — dan bentuk itu tidak bisa dibayangkan dari satu angka
-- betapa pun besarnya.
--
-- ── Kenapa lubangnya diisi nol ──────────────────────────────────────
--
-- Hari tanpa penjualan tidak punya baris di `orders`. Grafik yang cuma
-- menggambar hari-hari yang ada barisnya menyambung Senin langsung ke
-- Rabu dengan garis yang naik mulus — dan hari Selasa yang tutup total
-- terbaca sebagai hari biasa. Deret di bawah membuat setiap hari dalam
-- rentangnya punya barisnya sendiri, termasuk yang nol.
--
-- ── Siapa yang boleh membacanya ─────────────────────────────────────
--
-- Owner dan Admin, sama seperti sisa laporannya. Syaratnya ditulis
-- sebagai bagian WHERE, bukan `raise`: yang tidak berhak menerima
-- daftar kosong, karena pesan galat justru mengonfirmasi datanya ada.
--
-- Merchantnya sendiri yang dibaca, bukan yang diminta pemanggilnya
-- begitu saja: `is_resto_employee` memeriksa bahwa yang bertanya memang
-- bekerja di resto itu, jadi id merchant yang ditukar di aplikasi tetap
-- tidak membuka angka merchant lain.

-- ─────────────────────────────────────────────────────────────────────
-- Deret waktu
-- ─────────────────────────────────────────────────────────────────────
--
-- Harian, mingguan, atau bulanan. Rentang setahun yang digambar harian
-- menjadi 365 batang selebar rambut di layar HP; yang sama digambar
-- bulanan menjadi dua belas batang yang bisa dibaca sekilas.
--
-- Mingguannya mulai Senin — minggu kerja, bukan minggu kalender yang
-- memotong akhir pekan jadi dua bagian di dua batang berbeda.
create or replace function report_sales_series(
  p_resto_id uuid,
  p_from date,
  p_to date,
  p_bucket text default 'day')
returns table (
  periode date,
  orders_count bigint,
  omzet bigint,
  qty bigint
)
language sql
stable
security definer
set search_path = public
as $$
  with satuan as (
    select case lower(coalesce(p_bucket, 'day'))
             when 'week' then 'week'
             when 'month' then 'month'
             else 'day'
           end as b
  ),
  kerangka as (
    select date_trunc((select b from satuan), d)::date as periode
    from generate_series(p_from::timestamp, p_to::timestamp, interval '1 day') d
    group by 1
  ),
  isi as (
    select date_trunc((select b from satuan),
             (o.created_at at time zone 'Asia/Jakarta'))::date as periode,
           count(*) as orders_count,
           coalesce(sum(o.total), 0)::bigint as omzet,
           coalesce(sum((
             select sum((item ->> 'quantity')::bigint)
             from jsonb_array_elements(o.items) item
           )), 0)::bigint as qty
    from orders o
    where o.resto_id = p_resto_id
      and o.payment_status = 'paid'
      and is_resto_employee(p_resto_id, array['owner', 'admin'])
      and (o.created_at at time zone 'Asia/Jakarta')::date
          between p_from and p_to
    group by 1
  )
  select k.periode,
         coalesce(i.orders_count, 0),
         coalesce(i.omzet, 0),
         coalesce(i.qty, 0)
  from kerangka k
  left join isi i on i.periode = k.periode
  order by k.periode;
$$;

-- ─────────────────────────────────────────────────────────────────────
-- Pembagian
-- ─────────────────────────────────────────────────────────────────────
--
-- Satu fungsi untuk empat sudut pandang, bukan empat fungsi.
--
-- Keempatnya menjawab pertanyaan berbentuk sama — "dari mana omzet ini
-- datang" — dan cuma berbeda pada kolom yang dikelompokkan. Memecahnya
-- jadi empat fungsi berarti empat tempat yang harus ikut berubah setiap
-- kali aturan "pesanan mana yang dihitung" berubah, dan yang terjadi
-- berikutnya selalu sama: satu di antaranya ketinggalan.
--
-- Nilai p_dimensi yang tidak dikenal jatuh ke cara bayar, bukan galat.
create or replace function report_sales_breakdown(
  p_resto_id uuid,
  p_from date,
  p_to date,
  p_dimensi text default 'payment_method')
returns table (
  kunci text,
  orders_count bigint,
  omzet bigint
)
language sql
stable
security definer
set search_path = public
as $$
  select coalesce(nullif(btrim(
           case lower(coalesce(p_dimensi, 'payment_method'))
             when 'order_type' then o.order_type
             when 'source' then o.source
             when 'cashier' then coalesce(o.cashier_name, o.customer_label)
             else o.payment_method
           end), ''), 'lainnya'),
         count(*),
         coalesce(sum(o.total), 0)::bigint
  from orders o
  where o.resto_id = p_resto_id
    and o.payment_status = 'paid'
    and is_resto_employee(p_resto_id, array['owner', 'admin'])
    and (o.created_at at time zone 'Asia/Jakarta')::date
        between p_from and p_to
  group by 1
  order by 3 desc;
$$;

-- ─────────────────────────────────────────────────────────────────────
-- Pembagian per kategori menu
-- ─────────────────────────────────────────────────────────────────────
--
-- Terpisah dari yang di atas karena bentuk datanya memang lain: yang
-- dikelompokkan baris menu di dalam pesanan, bukan pesanannya. Satu
-- pesanan berisi minuman dan makanan masuk ke dua kategori sekaligus,
-- dan menjumlahkan `orders.total` ke keduanya akan menghitung uang yang
-- sama dua kali.
--
-- Jadi yang dijumlahkan harga barisnya, dan jumlahnya memang tidak
-- persis sama dengan omzet — service per tagihan dan potongan tidak
-- menempel di baris mana pun. Itu disebut di layarnya.
--
-- Kategorinya dibaca dari katalog lewat productId. Menu yang sudah
-- dihapus dari katalog tetap punya sejarah penjualan: ia jatuh ke
-- "Tanpa kategori", bukan hilang dari jumlahnya.
create or replace function report_sales_by_category(
  p_resto_id uuid,
  p_from date,
  p_to date)
returns table (
  kunci text,
  qty bigint,
  omzet bigint
)
language sql
stable
security definer
set search_path = public
as $$
  select coalesce(nullif(btrim(p.category), ''), 'Tanpa kategori'),
         sum((item ->> 'quantity')::bigint),
         sum((item ->> 'price')::bigint * (item ->> 'quantity')::bigint)
  from orders o
       cross join lateral jsonb_array_elements(o.items) item
       left join products p
              on p.id = item ->> 'productId' and p.resto_id = o.resto_id
  where o.resto_id = p_resto_id
    and o.payment_status = 'paid'
    and is_resto_employee(p_resto_id, array['owner', 'admin'])
    and (o.created_at at time zone 'Asia/Jakarta')::date
        between p_from and p_to
  group by 1
  order by 3 desc;
$$;

grant execute on function report_sales_series(text, date, date, text)
  to authenticated;
grant execute on function report_sales_breakdown(text, date, date, text)
  to authenticated;
grant execute on function report_sales_by_category(text, date, date)
  to authenticated;

-- ─────────────────────────────────────────────────────────────────────
-- Memeriksanya
-- ─────────────────────────────────────────────────────────────────────
--
--   select * from report_sales_series('<resto_id>', '2026-08-01', '2026-08-31', 'day');
--   select * from report_sales_breakdown('<resto_id>', '2026-08-01', '2026-08-31', 'payment_method');
--   select * from report_sales_by_category('<resto_id>', '2026-08-01', '2026-08-31');


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 92 dari 122 — absensi_payroll.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo - absensi wajah berlokasi, dan payroll yang menghitung darinya.
--
-- Jalankan kapan saja setelah schema.sql dan resto_location. Aman diulang.
--
-- ── Kenapa pencocokan wajahnya di server ─────────────────────────────
--
-- Yang mudah dibuat adalah aplikasi yang mencocokkan wajah di HP lalu
-- mengirim "cocok" ke server. Itu tidak menahan apa pun: yang bisa
-- mengirim "cocok" bisa mengirimnya tanpa membuka kamera sama sekali,
-- dan seluruh absensi jadi kata-kata aplikasi tentang dirinya sendiri.
--
-- Jadi yang dikirim HP adalah sidik wajahnya — deret angka hasil model
-- di perangkat — dan server yang membandingkannya dengan sidik yang
-- terdaftar. Sidik terdaftarnya sendiri tidak pernah boleh dibaca siapa
-- pun dari aplikasi (lihat RLS di bawah), jadi tidak ada yang bisa
-- mengirim balik sidik orang lain yang dia salin dari layarnya.
--
-- Ini tetap bukan jaminan mutlak — orang yang membongkar aplikasinya
-- masih bisa menyuapkan foto ke modelnya. Yang dijamin cuma satu hal,
-- dan itu yang diminta: absen tidak bisa dititipkan ke teman yang
-- membuka aplikasi dengan akunnya sendiri.
--
-- ── Kenapa jaraknya juga dihitung server ─────────────────────────────
--
-- Alasan yang sama. Titik GPS yang diperiksa di HP adalah titik yang
-- ditentukan HP. Yang diperiksa di sini bukan kejujuran perangkatnya,
-- melainkan bahwa angka yang dikirimnya memang jatuh di sekitar
-- merchant — dan itu tetap menutup cara paling umum orang mengakalinya:
-- absen dari rumah.

-- ─────────────────────────────────────────────────────────────────────
-- 1. Sidik wajah
-- ─────────────────────────────────────────────────────────────────────

begin;

create table if not exists employee_faces (
  resto_id uuid not null references restaurants (id) on delete cascade,
  employee_email text not null,

  -- Keluaran model pengenal wajah di perangkat. Panjangnya ikut
  -- modelnya (MobileFaceNet: 192), disimpan apa adanya supaya mengganti
  -- model nanti tidak menuntut mengubah bentuk tabelnya.
  embedding double precision[] not null,

  -- Nama model yang menghasilkannya. Sidik dari dua model berbeda tidak
  -- bisa dibandingkan sama sekali — angkanya tetap keluar, dan yang
  -- keluar adalah penolakan yang tidak bisa dijelaskan ke orangnya.
  model text not null default 'mobilefacenet-192',

  -- Foto saat mendaftar, untuk diperiksa manusia kalau ada sengketa.
  foto_url text,

  registered_at timestamptz not null default now(),

  -- Berapa kali wajahnya direset Owner/Admin. Reset yang sering pada
  -- satu orang adalah pola yang pantas dilihat, bukan angka iseng.
  reset_count integer not null default 0,

  primary key (resto_id, employee_email)
);

alter table employee_faces enable row level security;

-- Tidak ada satu pun kebijakan SELECT. Itu disengaja.
--
-- Sidik wajah yang bisa dibaca aplikasi adalah sidik yang bisa dikirim
-- balik sebagai "hasil pemindaian" — dan seluruh gunanya hilang.
-- Satu-satunya yang menyentuhnya adalah fungsi SECURITY DEFINER di
-- bawah, yang membandingkannya tanpa pernah mengembalikan isinya.
--
-- Yang boleh diketahui aplikasi cuma "sudah terdaftar atau belum", dan
-- itu dijawab fungsi tersendiri.
drop policy if exists "employee_faces: none" on employee_faces;

commit;

-- ─────────────────────────────────────────────────────────────────────
-- 2. Absensi
-- ─────────────────────────────────────────────────────────────────────

begin;

create table if not exists attendance (
  id uuid primary key default gen_random_uuid(),
  resto_id uuid not null references restaurants (id) on delete cascade,
  employee_email text not null,

  -- Tanggal WIB, bukan UTC. Absen jam tujuh pagi WIB adalah hari itu;
  -- disimpan UTC ia jatuh ke tanggal kemarin, dan rekap bulanannya
  -- meleset satu hari untuk setiap orang yang masuk pagi.
  tanggal date not null,

  -- 'hadir' | 'izin' | 'sakit' | 'cuti' | 'alpa'
  status text not null default 'hadir'
    check (status in ('hadir', 'izin', 'sakit', 'cuti', 'alpa')),

  masuk_at timestamptz,
  masuk_lat double precision,
  masuk_lng double precision,
  masuk_jarak_m integer,
  masuk_skor double precision,
  masuk_foto_url text,

  pulang_at timestamptz,
  pulang_lat double precision,
  pulang_lng double precision,
  pulang_jarak_m integer,
  pulang_skor double precision,
  pulang_foto_url text,

  -- Diisi saat tidak masuk.
  alasan text,
  bukti_url text,

  -- Hari ini memotong gaji atau tidak.
  --
  -- Disimpan di barisnya, bukan disimpulkan dari statusnya saat
  -- menghitung gaji. Aturannya berubah — sakit berhari-hari yang
  -- awalnya dipotong bisa dimaafkan kemudian — dan gaji bulan lalu yang
  -- ikut berubah sendiri karena aturannya diganti adalah angka yang
  -- tidak bisa dipertanggungjawabkan ke siapa pun.
  potong_gaji boolean not null default false,

  diputuskan_oleh text,
  created_at timestamptz not null default now(),

  -- Satu baris per orang per hari. Tanpa ini, tombol yang ditekan dua
  -- kali karena jaringannya lambat menjadi dua kali hadir — dan orang
  -- itu dibayar untuk hari yang sama dua kali.
  unique (resto_id, employee_email, tanggal)
);

create index if not exists idx_attendance_resto_tgl
  on attendance (resto_id, tanggal);

alter table attendance enable row level security;

-- Karyawan membaca absensinya sendiri. Atasan membaca semuanya.
--
-- Kasir tidak boleh melihat absensi kasir lain: jam datang dan jam
-- pulang orang lain bukan urusan yang perlu beredar di antara semua
-- orang yang memegang HP, dan yang menumpuk dari situ adalah
-- perbandingan yang tidak ada gunanya bagi pekerjaannya.
drop policy if exists "attendance: read" on attendance;
create policy "attendance: read" on attendance
  for select using (
    is_super_admin()
    or lower(employee_email) = lower(coalesce(auth.jwt() ->> 'email', ''))
    or is_resto_employee(resto_id, array['owner', 'admin', 'finance'])
  );

-- Ditulis lewat fungsi, bukan langsung.
--
-- Baris absensi yang bisa disisipkan aplikasi adalah baris yang bisa
-- disisipkan tanpa wajah, tanpa GPS, dan bertanggal kapan saja.
drop policy if exists "attendance: insert" on attendance;

-- Atasan boleh membetulkan keputusan potong gaji dan statusnya.
drop policy if exists "attendance: atasan ubah" on attendance;
create policy "attendance: atasan ubah" on attendance
  for update using (
    is_super_admin()
    or is_resto_employee(resto_id, array['owner', 'admin', 'finance'])
  ) with check (
    is_super_admin()
    or is_resto_employee(resto_id, array['owner', 'admin', 'finance'])
  );

commit;

-- ─────────────────────────────────────────────────────────────────────
-- 3. Aturan gaji
-- ─────────────────────────────────────────────────────────────────────

begin;

create table if not exists payroll_settings (
  resto_id uuid primary key references restaurants (id) on delete cascade,

  -- Tanggal gajian. Periodenya berakhir sehari sebelum tanggal ini di
  -- bulan berikutnya: gajian tanggal 25 berarti periode 26 Mei - 25 Juni.
  tanggal_gajian integer not null default 25
    check (tanggal_gajian between 1 and 28),

  -- Hari kerja dalam satu periode. Inilah pembagi gaji sebulan, bukan
  -- jumlah hari kalender — yang libur memang tidak dibayar per hari,
  -- dan membaginya dengan 30 membuat potongan sehari jadi lebih kecil
  -- daripada yang disepakati.
  hari_kerja_periode integer not null default 25
    check (hari_kerja_periode between 1 and 31),

  -- Persen dari gaji pokok. Nol berarti merchant ini memang tidak
  -- memotongnya.
  bpjs_kesehatan_persen numeric(5, 2) not null default 0
    check (bpjs_kesehatan_persen >= 0 and bpjs_kesehatan_persen <= 100),
  bpjs_tk_persen numeric(5, 2) not null default 0
    check (bpjs_tk_persen >= 0 and bpjs_tk_persen <= 100),

  -- Sejauh mana dari titik merchant absen masih diterima.
  --
  -- Bawaannya 150 meter, bukan 20. GPS ponsel di dalam ruko berdinding
  -- beton meleset puluhan meter dengan sendirinya, dan radius yang
  -- terlalu rapat menolak orang yang benar-benar berdiri di dapur.
  radius_absen_m integer not null default 150
    check (radius_absen_m between 20 and 5000),

  updated_at timestamptz not null default now(),
  updated_by text
);

alter table payroll_settings enable row level security;

drop policy if exists "payroll_settings: baca" on payroll_settings;
create policy "payroll_settings: baca" on payroll_settings
  for select using (
    is_super_admin()
    or is_resto_employee(resto_id,
         array['owner', 'admin', 'finance', 'kasir', 'chef'])
  );

-- Yang menetapkan gaji hanya Owner dan Finance.
--
-- Admin sengaja tidak. Ia mengurus operasional merchant, dan besaran
-- gaji bukan angka yang perlu bisa diubah oleh setiap orang yang bisa
-- menambah menu.
drop policy if exists "payroll_settings: ubah" on payroll_settings;
create policy "payroll_settings: ubah" on payroll_settings
  for all using (
    is_super_admin() or is_resto_employee(resto_id, array['owner', 'finance'])
  ) with check (
    is_super_admin() or is_resto_employee(resto_id, array['owner', 'finance'])
  );

create table if not exists employee_payroll (
  resto_id uuid not null references restaurants (id) on delete cascade,
  employee_email text not null,

  gaji_pokok bigint not null default 0 check (gaji_pokok >= 0),

  -- Tunjangan tetap yang tidak ikut dipotong kehadiran.
  tunjangan bigint not null default 0 check (tunjangan >= 0),

  bank_name text,
  account_number text,
  account_holder text,

  updated_at timestamptz not null default now(),
  updated_by text,

  primary key (resto_id, employee_email)
);

alter table employee_payroll enable row level security;

-- Karyawan boleh melihat barisnya sendiri — itu slip gajinya. Gaji
-- orang lain tidak.
drop policy if exists "employee_payroll: baca" on employee_payroll;
create policy "employee_payroll: baca" on employee_payroll
  for select using (
    is_super_admin()
    or lower(employee_email) = lower(coalesce(auth.jwt() ->> 'email', ''))
    or is_resto_employee(resto_id, array['owner', 'finance'])
  );

drop policy if exists "employee_payroll: ubah" on employee_payroll;
create policy "employee_payroll: ubah" on employee_payroll
  for all using (
    is_super_admin() or is_resto_employee(resto_id, array['owner', 'finance'])
  ) with check (
    is_super_admin() or is_resto_employee(resto_id, array['owner', 'finance'])
  );

commit;

-- ─────────────────────────────────────────────────────────────────────
-- 4. Jarak dan kemiripan
-- ─────────────────────────────────────────────────────────────────────

begin;

-- Jarak dua titik bumi dalam meter.
--
-- Haversine, bukan PostGIS. Yang dibutuhkan cuma "masih di sekitar
-- merchant atau tidak" pada jarak ratusan meter; menambah satu ekstensi
-- ke basis data demi ketelitian sentimeter yang tidak dipakai siapa pun
-- adalah ongkos yang dibayar tiap kali basis datanya dipindah.
create or replace function _jarak_meter(
  lat1 double precision, lng1 double precision,
  lat2 double precision, lng2 double precision)
returns double precision
language sql
immutable
as $$
  select 2 * 6371000 * asin(sqrt(
    power(sin(radians(lat2 - lat1) / 2), 2) +
    cos(radians(lat1)) * cos(radians(lat2)) *
    power(sin(radians(lng2 - lng1) / 2), 2)
  ));
$$;

-- Kemiripan kosinus dua sidik wajah, -1 sampai 1.
--
-- Nol panjang dijaga: sidik yang seluruhnya nol — yang keluar dari
-- model saat gambarnya gagal dibaca — akan membagi dengan nol, dan
-- galat pembagian di tengah absen pagi hari terbaca sebagai aplikasi
-- yang rusak.
create or replace function _mirip_wajah(
  a double precision[], b double precision[])
returns double precision
language sql
immutable
as $$
  select case
    when a is null or b is null or array_length(a, 1) is distinct from array_length(b, 1)
      then -1
    when sqrt(coalesce((select sum(x * x) from unnest(a) x), 0)) = 0
      or sqrt(coalesce((select sum(y * y) from unnest(b) y), 0)) = 0
      then -1
    else (
      select sum(x * y)
      from unnest(a, b) as t(x, y)
    ) / (
      sqrt((select sum(x * x) from unnest(a) x)) *
      sqrt((select sum(y * y) from unnest(b) y))
    )
  end;
$$;

commit;

-- ─────────────────────────────────────────────────────────────────────
-- 5. Mendaftarkan wajah
-- ─────────────────────────────────────────────────────────────────────

begin;

-- Sudah terdaftar atau belum. Ini satu-satunya hal tentang sidiknya yang
-- boleh diketahui aplikasi.
create or replace function wajah_terdaftar(p_resto_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1 from employee_faces
    where resto_id = p_resto_id
      and lower(employee_email) = lower(coalesce(auth.jwt() ->> 'email', ''))
  );
$$;

-- Didaftarkan sendiri, sekali.
--
-- Pendaftaran ulang ditolak, dan itu inti seluruh fiturnya: kalau
-- siapa pun bisa mendaftar ulang kapan saja, titip absen cuma butuh
-- mendaftar ulang dengan wajah temannya pagi itu lalu mengembalikannya
-- sore hari. Yang bisa membuka kuncinya cuma Owner dan Admin.
create or replace function daftar_wajah(
  p_resto_id uuid,
  p_embedding double precision[],
  p_model text default 'mobilefacenet-192',
  p_foto_url text default null)
returns void
language plpgsql
security definer
set search_path = public
as $fn$
declare
  v_email text := auth.jwt() ->> 'email';
begin
  if v_email is null then
    raise exception 'Harus masuk dulu.';
  end if;

  if not is_resto_employee(p_resto_id,
       array['owner', 'admin', 'finance', 'kasir', 'chef']) then
    raise exception 'Kamu bukan karyawan merchant ini.';
  end if;

  if p_embedding is null or array_length(p_embedding, 1) is null then
    raise exception 'Sidik wajahnya kosong. Ulangi pemindaian.';
  end if;

  if exists (select 1 from employee_faces
             where resto_id = p_resto_id
               and lower(employee_email) = lower(v_email)) then
    raise exception 'Wajahmu sudah terdaftar. Minta Owner atau Admin '
                    'mereset dulu kalau memang perlu didaftar ulang.';
  end if;

  insert into employee_faces (
    resto_id, employee_email, embedding, model, foto_url)
  values (p_resto_id, lower(v_email), p_embedding,
          coalesce(p_model, 'mobilefacenet-192'), p_foto_url);
end;
$fn$;

-- Jejak siapa yang pernah membuka kuncinya.
create table if not exists employee_face_resets (
  id uuid primary key default gen_random_uuid(),
  resto_id uuid not null,
  employee_email text not null,
  oleh text,
  created_at timestamptz not null default now()
);

alter table employee_face_resets enable row level security;

drop policy if exists "face_resets: atasan" on employee_face_resets;
create policy "face_resets: atasan" on employee_face_resets
  for select using (
    is_super_admin()
    or is_resto_employee(resto_id, array['owner', 'admin', 'finance'])
  );

-- Membuka kuncinya. Owner dan Admin saja.
create or replace function reset_wajah(p_resto_id uuid, p_email text)
returns void
language plpgsql
security definer
set search_path = public
as $fn$
begin
  if not (is_super_admin()
          or is_resto_employee(p_resto_id, array['owner', 'admin'])) then
    raise exception 'Hanya Owner dan Admin yang bisa mereset wajah.';
  end if;

  -- Hitungannya dibawa ke baris berikutnya lewat tabel terpisah supaya
  -- tidak hilang saat barisnya dihapus. Reset yang sering pada satu
  -- orang adalah pola yang pantas dilihat.
  insert into employee_face_resets (resto_id, employee_email, oleh)
  values (p_resto_id, lower(p_email), auth.jwt() ->> 'email');

  delete from employee_faces
  where resto_id = p_resto_id and lower(employee_email) = lower(p_email);
end;
$fn$;

commit;

-- ─────────────────────────────────────────────────────────────────────
-- 6. Absen
-- ─────────────────────────────────────────────────────────────────────

begin;

-- Ambang kemiripan.
--
-- 0,75 pada kosinus MobileFaceNet: cukup longgar untuk orang yang sama
-- dengan rambut basah dan masker dilepas buru-buru, cukup rapat untuk
-- menolak orang lain. Ditulis sebagai konstanta di satu tempat supaya
-- menyetelnya nanti tidak menuntut mencarinya di dua fungsi.
create or replace function _ambang_wajah()
returns double precision language sql immutable as $$ select 0.75::double precision $$;

create or replace function _absen(
  p_resto_id uuid,
  p_embedding double precision[],
  p_lat double precision,
  p_lng double precision,
  p_foto_url text,
  p_pulang boolean)
returns table (jarak_m integer, skor double precision, waktu timestamptz)
language plpgsql
security definer
set search_path = public
as $fn$
declare
  v_email text := lower(coalesce(auth.jwt() ->> 'email', ''));
  v_resto record;
  v_setelan record;
  v_wajah record;
  v_skor double precision;
  v_jarak double precision;
  v_tanggal date := (now() at time zone 'Asia/Jakarta')::date;
  v_sekarang timestamptz := now();
begin
  if v_email = '' then
    raise exception 'Harus masuk dulu.';
  end if;

  if not is_resto_employee(p_resto_id,
       array['owner', 'admin', 'finance', 'kasir', 'chef']) then
    raise exception 'Kamu bukan karyawan merchant ini.';
  end if;

  select latitude, longitude, name into v_resto
  from restaurants where id = p_resto_id;

  if v_resto.latitude is null or v_resto.longitude is null then
    raise exception 'Titik lokasi merchant belum disetel. Minta Admin '
                    'menyetelnya di menu Profil Merchant dulu.';
  end if;

  if p_lat is null or p_lng is null then
    raise exception 'Lokasimu tidak terbaca. Nyalakan GPS lalu coba lagi.';
  end if;

  select * into v_setelan from payroll_settings where resto_id = p_resto_id;

  v_jarak := _jarak_meter(v_resto.latitude, v_resto.longitude, p_lat, p_lng);

  -- Jaraknya disebut angka, bukan cuma "terlalu jauh". Yang berdiri 30
  -- meter di luar radius dan yang absen dari rumah menerima penolakan
  -- yang sama, dan cuma yang pertama yang bisa memperbaikinya sendiri.
  if v_jarak > coalesce(v_setelan.radius_absen_m, 150) then
    raise exception 'Kamu % meter dari %. Absen hanya bisa dalam radius % meter.',
      round(v_jarak), coalesce(v_resto.name, 'merchant'),
      coalesce(v_setelan.radius_absen_m, 150);
  end if;

  select * into v_wajah from employee_faces
  where resto_id = p_resto_id and lower(employee_email) = v_email;

  if v_wajah is null then
    raise exception 'Wajahmu belum terdaftar. Daftarkan dulu di menu Absensi.';
  end if;

  v_skor := _mirip_wajah(v_wajah.embedding, p_embedding);

  if v_skor < _ambang_wajah() then
    raise exception 'Wajahnya tidak cocok dengan yang terdaftar. '
                    'Pastikan wajahmu terlihat jelas dan cahayanya cukup.';
  end if;

  if p_pulang then
    update attendance
    set pulang_at = v_sekarang,
        pulang_lat = p_lat,
        pulang_lng = p_lng,
        pulang_jarak_m = round(v_jarak),
        pulang_skor = v_skor,
        pulang_foto_url = coalesce(p_foto_url, pulang_foto_url)
    where resto_id = p_resto_id
      and lower(employee_email) = v_email
      and tanggal = v_tanggal
      and masuk_at is not null;

    if not found then
      raise exception 'Belum ada absen masuk hari ini.';
    end if;
  else
    insert into attendance (
      resto_id, employee_email, tanggal, status,
      masuk_at, masuk_lat, masuk_lng, masuk_jarak_m, masuk_skor,
      masuk_foto_url)
    values (
      p_resto_id, v_email, v_tanggal, 'hadir',
      v_sekarang, p_lat, p_lng, round(v_jarak), v_skor, p_foto_url)
    -- Hari yang sudah diajukan sebagai izin lalu ternyata masuk juga
    -- berubah jadi hadir. Yang tidak berubah: absen masuk yang sudah
    -- ada, supaya jam datang yang tercatat tetap jam datang pertama.
    on conflict (resto_id, employee_email, tanggal) do update
      set status = 'hadir',
          masuk_at = coalesce(attendance.masuk_at, excluded.masuk_at),
          masuk_lat = coalesce(attendance.masuk_lat, excluded.masuk_lat),
          masuk_lng = coalesce(attendance.masuk_lng, excluded.masuk_lng),
          masuk_jarak_m =
            coalesce(attendance.masuk_jarak_m, excluded.masuk_jarak_m),
          masuk_skor = coalesce(attendance.masuk_skor, excluded.masuk_skor),
          masuk_foto_url =
            coalesce(attendance.masuk_foto_url, excluded.masuk_foto_url),
          potong_gaji = false,
          alasan = null;
  end if;

  return query select round(v_jarak)::integer, v_skor, v_sekarang;
end;
$fn$;

create or replace function absen_masuk(
  p_resto_id uuid,
  p_embedding double precision[],
  p_lat double precision,
  p_lng double precision,
  p_foto_url text default null)
returns table (jarak_m integer, skor double precision, waktu timestamptz)
language sql
security definer
set search_path = public
as $$
  select * from _absen(p_resto_id, p_embedding, p_lat, p_lng, p_foto_url, false);
$$;

create or replace function absen_pulang(
  p_resto_id uuid,
  p_embedding double precision[],
  p_lat double precision,
  p_lng double precision,
  p_foto_url text default null)
returns table (jarak_m integer, skor double precision, waktu timestamptz)
language sql
security definer
set search_path = public
as $$
  select * from _absen(p_resto_id, p_embedding, p_lat, p_lng, p_foto_url, true);
$$;

-- Tidak masuk, berikut alasannya.
--
-- Tidak butuh wajah maupun GPS: yang sedang sakit di rumah memang tidak
-- bisa berdiri di depan merchant, dan menuntutnya begitu berarti
-- menuntut orang sakit datang hanya untuk menyatakan dirinya tidak
-- datang.
create or replace function ajukan_tidak_masuk(
  p_resto_id uuid,
  p_tanggal date,
  p_status text,
  p_alasan text,
  p_bukti_url text default null)
returns void
language plpgsql
security definer
set search_path = public
as $fn$
declare
  v_email text := lower(coalesce(auth.jwt() ->> 'email', ''));
begin
  if v_email = '' then
    raise exception 'Harus masuk dulu.';
  end if;

  if not is_resto_employee(p_resto_id,
       array['owner', 'admin', 'finance', 'kasir', 'chef']) then
    raise exception 'Kamu bukan karyawan merchant ini.';
  end if;

  if p_status not in ('izin', 'sakit', 'cuti') then
    raise exception 'Statusnya harus izin, sakit, atau cuti.';
  end if;

  if p_tanggal > (now() at time zone 'Asia/Jakarta')::date then
    raise exception 'Belum bisa mengajukan untuk tanggal yang belum tiba.';
  end if;

  -- Hari yang sudah terlanjur absen masuk tidak bisa diubah jadi izin
  -- oleh yang bersangkutan sendiri. Kalau memang keliru, atasannya yang
  -- membetulkan — dan itu meninggalkan jejak siapa yang mengubahnya.
  if exists (select 1 from attendance
             where resto_id = p_resto_id
               and lower(employee_email) = v_email
               and tanggal = p_tanggal
               and masuk_at is not null) then
    raise exception 'Hari itu sudah tercatat masuk. Minta Admin yang '
                    'membetulkannya.';
  end if;

  insert into attendance (
    resto_id, employee_email, tanggal, status, alasan, bukti_url)
  values (p_resto_id, v_email, p_tanggal, p_status, p_alasan, p_bukti_url)
  on conflict (resto_id, employee_email, tanggal) do update
    set status = excluded.status,
        alasan = excluded.alasan,
        bukti_url = coalesce(excluded.bukti_url, attendance.bukti_url);
end;
$fn$;

revoke all on function absen_masuk(text, double precision[], double precision,
  double precision, text) from public, anon;
revoke all on function absen_pulang(text, double precision[], double precision,
  double precision, text) from public, anon;
grant execute on function absen_masuk(text, double precision[], double precision,
  double precision, text) to authenticated;
grant execute on function absen_pulang(text, double precision[], double precision,
  double precision, text) to authenticated;
grant execute on function ajukan_tidak_masuk(text, date, text, text, text)
  to authenticated;
grant execute on function daftar_wajah(text, double precision[], text, text)
  to authenticated;
grant execute on function reset_wajah(text, text) to authenticated;
grant execute on function wajah_terdaftar(text) to authenticated;

-- Pembantu absen. Ia sudah memeriksa wajah, jarak, dan keanggotaan
-- sendiri, jadi tidak ada yang jebol lewat sini — tapi permukaan yang
-- tidak dibutuhkan sebaiknya tidak ada. absen_masuk dan absen_pulang
-- tetap bisa memanggilnya: SECURITY DEFINER berjalan sebagai pemiliknya.
revoke all on function _absen(text, double precision[], double precision,
  double precision, text, boolean) from public, anon, authenticated;
revoke all on function _ambang_wajah() from public, anon;

commit;

-- ─────────────────────────────────────────────────────────────────────
-- 7. Rekap gaji satu periode
-- ─────────────────────────────────────────────────────────────────────
--
-- Dihitung di server, sekali jalan, untuk seluruh karyawan.
--
-- Menghitungnya di aplikasi berarti menarik seluruh baris absensi satu
-- bulan ke sebuah HP lalu menjumlahkannya di sana — dan dua perangkat
-- yang menjumlahkan sendiri akan suatu hari menyebut dua angka gaji
-- yang berbeda untuk orang yang sama. Angka gaji bukan tempat yang
-- pantas untuk perbedaan semacam itu.

begin;

create or replace function rekap_payroll(
  p_resto_id uuid,
  p_mulai date,
  p_akhir date)
returns table (
  employee_email text,
  nama text,
  peran text,
  gaji_pokok bigint,
  tunjangan bigint,
  hari_kerja integer,
  hadir integer,
  izin integer,
  sakit integer,
  cuti integer,
  alpa integer,
  hari_potong integer,
  potongan_absen bigint,
  potongan_bpjs_kesehatan bigint,
  potongan_bpjs_tk bigint,
  gaji_bersih bigint,
  bank_name text,
  account_number text,
  account_holder text
)
language plpgsql
stable
security definer
set search_path = public
as $fn$
declare
  v_setelan record;
begin
  if not (is_super_admin()
          or is_resto_employee(p_resto_id, array['owner', 'finance'])) then
    raise exception 'Hanya Owner dan Finance yang bisa membuka payroll.';
  end if;

  select * into v_setelan from payroll_settings where resto_id = p_resto_id;

  return query
  with orang as (
    select e.email, e.name, e.role
    from employees e
    where e.resto_id = p_resto_id
      and coalesce(e.active, true)
      and e.role <> 'super_admin'
  ),
  hitung as (
    select a.employee_email as em,
           count(*) filter (where a.status = 'hadir')::integer as h,
           count(*) filter (where a.status = 'izin')::integer as i,
           count(*) filter (where a.status = 'sakit')::integer as s,
           count(*) filter (where a.status = 'cuti')::integer as c,
           count(*) filter (where a.status = 'alpa')::integer as al,
           count(*) filter (where a.potong_gaji)::integer as p
    from attendance a
    where a.resto_id = p_resto_id
      and a.tanggal between p_mulai and p_akhir
    group by 1
  )
  select o.email,
         coalesce(o.name, o.email),
         o.role,
         coalesce(ep.gaji_pokok, 0),
         coalesce(ep.tunjangan, 0),
         coalesce(v_setelan.hari_kerja_periode, 25),
         coalesce(g.h, 0),
         coalesce(g.i, 0),
         coalesce(g.s, 0),
         coalesce(g.c, 0),
         coalesce(g.al, 0),
         coalesce(g.p, 0),
         -- Potongan dibulatkan ke bawah, sejalan dengan seluruh angka
         -- rupiah di aplikasi ini. Dibulatkan ke atas, yang menanggung
         -- selisihnya karyawan.
         floor(coalesce(ep.gaji_pokok, 0)::numeric
               / greatest(coalesce(v_setelan.hari_kerja_periode, 25), 1)
               * least(coalesce(g.p, 0),
                       coalesce(v_setelan.hari_kerja_periode, 25))
              )::bigint,
         floor(coalesce(ep.gaji_pokok, 0)::numeric
               * coalesce(v_setelan.bpjs_kesehatan_persen, 0) / 100)::bigint,
         floor(coalesce(ep.gaji_pokok, 0)::numeric
               * coalesce(v_setelan.bpjs_tk_persen, 0) / 100)::bigint,
         -- Tidak pernah minus. Potongan yang melebihi gajinya sendiri —
         -- tidak masuk sebulan penuh berikut BPJS — akan menghasilkan
         -- angka merah yang dibaca sebagai utang karyawan ke merchant,
         -- dan itu bukan yang dimaksud siapa pun.
         greatest(
           coalesce(ep.gaji_pokok, 0) + coalesce(ep.tunjangan, 0)
           - floor(coalesce(ep.gaji_pokok, 0)::numeric
                   / greatest(coalesce(v_setelan.hari_kerja_periode, 25), 1)
                   * least(coalesce(g.p, 0),
                           coalesce(v_setelan.hari_kerja_periode, 25))
                  )::bigint
           - floor(coalesce(ep.gaji_pokok, 0)::numeric
                   * coalesce(v_setelan.bpjs_kesehatan_persen, 0) / 100)::bigint
           - floor(coalesce(ep.gaji_pokok, 0)::numeric
                   * coalesce(v_setelan.bpjs_tk_persen, 0) / 100)::bigint,
           0)::bigint,
         ep.bank_name,
         ep.account_number,
         ep.account_holder
  from orang o
  left join employee_payroll ep
         on ep.resto_id = p_resto_id
        and lower(ep.employee_email) = lower(o.email)
  left join hitung g on lower(g.em) = lower(o.email)
  order by o.name nulls last, o.email;
end;
$fn$;

-- Slip gaji karyawan sendiri.
--
-- Fungsi terpisah, bukan rekap yang disaring: rekapnya menolak siapa
-- pun selain Owner dan Finance, dan melonggarkan syarat itu supaya
-- karyawan bisa masuk berarti melonggarkannya untuk seluruh baris
-- sekaligus.
create or replace function slip_gaji_saya(
  p_resto_id uuid,
  p_mulai date,
  p_akhir date)
returns table (
  gaji_pokok bigint,
  tunjangan bigint,
  hari_kerja integer,
  hadir integer,
  izin integer,
  sakit integer,
  cuti integer,
  alpa integer,
  hari_potong integer,
  potongan_absen bigint,
  potongan_bpjs_kesehatan bigint,
  potongan_bpjs_tk bigint,
  gaji_bersih bigint,
  bank_name text,
  account_number text,
  account_holder text
)
language plpgsql
stable
security definer
set search_path = public
as $fn$
declare
  v_email text := lower(coalesce(auth.jwt() ->> 'email', ''));
  v_setelan record;
  v_gaji record;
  v_h record;
  v_potong_absen bigint;
  v_bpjs_kes bigint;
  v_bpjs_tk bigint;
begin
  if v_email = '' then
    raise exception 'Harus masuk dulu.';
  end if;

  if not is_resto_employee(p_resto_id,
       array['owner', 'admin', 'finance', 'kasir', 'chef']) then
    raise exception 'Kamu bukan karyawan merchant ini.';
  end if;

  select * into v_setelan from payroll_settings where resto_id = p_resto_id;
  select * into v_gaji from employee_payroll
  where resto_id = p_resto_id and lower(employee_email) = v_email;

  select count(*) filter (where status = 'hadir')::integer as h,
         count(*) filter (where status = 'izin')::integer as i,
         count(*) filter (where status = 'sakit')::integer as s,
         count(*) filter (where status = 'cuti')::integer as c,
         count(*) filter (where status = 'alpa')::integer as al,
         count(*) filter (where potong_gaji)::integer as p
    into v_h
  from attendance
  where resto_id = p_resto_id
    and lower(employee_email) = v_email
    and tanggal between p_mulai and p_akhir;

  v_potong_absen := floor(coalesce(v_gaji.gaji_pokok, 0)::numeric
    / greatest(coalesce(v_setelan.hari_kerja_periode, 25), 1)
    * least(coalesce(v_h.p, 0), coalesce(v_setelan.hari_kerja_periode, 25))
  )::bigint;
  v_bpjs_kes := floor(coalesce(v_gaji.gaji_pokok, 0)::numeric
    * coalesce(v_setelan.bpjs_kesehatan_persen, 0) / 100)::bigint;
  v_bpjs_tk := floor(coalesce(v_gaji.gaji_pokok, 0)::numeric
    * coalesce(v_setelan.bpjs_tk_persen, 0) / 100)::bigint;

  return query select
    coalesce(v_gaji.gaji_pokok, 0)::bigint,
    coalesce(v_gaji.tunjangan, 0)::bigint,
    coalesce(v_setelan.hari_kerja_periode, 25),
    coalesce(v_h.h, 0), coalesce(v_h.i, 0), coalesce(v_h.s, 0),
    coalesce(v_h.c, 0), coalesce(v_h.al, 0), coalesce(v_h.p, 0),
    v_potong_absen, v_bpjs_kes, v_bpjs_tk,
    greatest(coalesce(v_gaji.gaji_pokok, 0) + coalesce(v_gaji.tunjangan, 0)
             - v_potong_absen - v_bpjs_kes - v_bpjs_tk, 0)::bigint,
    v_gaji.bank_name, v_gaji.account_number, v_gaji.account_holder;
end;
$fn$;

grant execute on function rekap_payroll(text, date, date) to authenticated;
grant execute on function slip_gaji_saya(text, date, date) to authenticated;

commit;

-- ─────────────────────────────────────────────────────────────────────
-- Memeriksanya
-- ─────────────────────────────────────────────────────────────────────
--
--   select * from rekap_payroll('<resto_id>', '2026-08-26', '2026-09-25');
--   select employee_email, tanggal, status, masuk_at, masuk_jarak_m
--   from attendance where resto_id = '<resto_id>' order by tanggal desc;

-- ─────────────────────────────────────────────────────────────────────
-- 8. Ember penyimpanan foto absen dan surat sakit
-- ─────────────────────────────────────────────────────────────────────
--
-- TIDAK publik, berbeda dari ember foto menu.
--
-- Isinya foto wajah karyawan dan surat keterangan sakit — dua hal yang
-- tidak boleh bisa dibuka siapa pun yang kebetulan menebak URL-nya.
-- Foto menu memang dipasang di etalase; ini tidak.
--
-- Nama berkasnya `<resto_id>/<jenis>/<email>_<waktu>.jpg`, dan segmen
-- pertama itu yang dipakai policy menentukan siapa boleh menulis.
-- Tanpa itu, karyawan merchant mana pun bisa menimpa berkas merchant
-- lain.

insert into storage.buckets (id, name, public)
values ('absensi', 'absensi', false)
on conflict (id) do update set public = false;

-- Menulis: karyawan merchant itu sendiri, peran apa pun. Semua orang
-- absen, termasuk Owner.
drop policy if exists "absensi: tulis karyawan" on storage.objects;
create policy "absensi: tulis karyawan" on storage.objects
  for insert with check (
    bucket_id = 'absensi'
    -- Disebut lengkap dengan skemanya. Policy pada storage.objects
    -- tidak dijalankan PostgREST melainkan layanan Storage, yang
    -- menyambung dengan search_path-nya sendiri — dan nama tanpa skema
    -- di sana bisa tidak ditemukan. Galatnya baru muncul saat seseorang
    -- benar-benar mengunggah, bukan saat policy-nya dibuat.
    and public.is_resto_employee((storage.foldername(name))[1],
          array['owner', 'admin', 'finance', 'kasir', 'chef'])
  );

-- Membaca: yang memeriksa absensi, bukan semua karyawan.
--
-- Kasir tidak perlu bisa membuka foto wajah dan surat sakit rekannya.
-- Yang membutuhkannya saat memutuskan potong gaji adalah Owner, Admin,
-- dan Finance — dan itu memang pekerjaan mereka.
drop policy if exists "absensi: baca atasan" on storage.objects;
create policy "absensi: baca atasan" on storage.objects
  for select using (
    bucket_id = 'absensi'
    and (
      -- KaataGo Admin ikut, dan itu bukan kelonggaran melainkan syarat:
      -- bukti transfer langganan diunggah ke ember ini, dan yang wajib
      -- memeriksanya sebelum menyetujui pembayaran justru dia — yang
      -- bukan karyawan resto mana pun.
      --
      -- Sebatas map bukti transfernya. Ember ini juga menyimpan foto
      -- wajah karyawan dan surat keterangan sakit, dan tidak ada yang
      -- membutuhkan itu untuk menyetujui pembayaran.
      (public.is_super_admin()
        and (storage.foldername(name))[2] = 'langganan')
      or public.is_resto_employee((storage.foldername(name))[1],
           array['owner', 'admin', 'finance'])
    )
  );

-- Menimpa berkas yang sudah ada.
--
-- PERHATIAN untuk yang menyentuh kode pengunggahnya nanti: JANGAN
-- memakai `upsert: true` di ember ini. Layanan Storage MEMBACA baris
-- objeknya lebih dulu untuk memutuskan sisip-atau-timpa, dan Kasir
-- maupun Chef sengaja tidak punya hak baca di sini — isinya foto wajah
-- dan surat sakit rekan-rekannya. Yang mereka terima 403 sebelum sempat
-- menulis apa pun, dan galatnya tidak menyebut izin sama sekali.
--
-- Nama berkasnya sudah memuat milidetik, jadi tidak ada yang perlu
-- ditimpa. Kebijakan ini tetap ada untuk berkas lama.
drop policy if exists "absensi: ubah karyawan" on storage.objects;
create policy "absensi: ubah karyawan" on storage.objects
  for update using (
    bucket_id = 'absensi'
    and public.is_resto_employee((storage.foldername(name))[1],
          array['owner', 'admin', 'finance', 'kasir', 'chef'])
  );

-- Menghapus sengaja tidak diberikan ke siapa pun.
--
-- Foto absen adalah bukti. Yang bisa menghapusnya adalah yang bisa
-- menghapus bukti bahwa dirinya tidak berada di tempat kerja — dan
-- seluruh guna menyimpannya hilang di situ.


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 93 dari 122 — paket_langganan.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo - paket langganan Basic dan Premium, berikut masa percobaan.
--
-- Jalankan SETELAH billing.sql, uam_menu.sql, dan cara_tagih.sql.
-- Aman diulang.
--
-- ── Yang sudah ada dan tidak diulang di sini ─────────────────────────
--
-- Penagihan bulanan, tagihan berikut unggah bukti, pemeriksaan oleh
-- KaataGo, dan penguncian saat lewat tenggang — semuanya sudah berdiri
-- di billing.sql. Berkas ini tidak membangun ulang satu pun di antaranya.
-- Yang ditambahkan cuma tiga hal: paketnya, masa percobaannya, dan
-- pengajuan berlangganan yang menjembatani keduanya.
--
-- ── Kenapa merchant lama tidak ikut terkunci ─────────────────────────
--
-- Semua merchant yang sudah berjalan hari ini tidak punya paket. Kalau
-- "tidak punya paket" langsung berarti terkunci, memasang berkas ini
-- mengunci seluruh merchant sekaligus — pada hari yang tidak mereka
-- ketahui, karena harga apa pun.
--
-- Jadi penguncian paket hanya berlaku bagi merchant yang memang sudah
-- dimasukkan ke jalurnya, yaitu yang pernah diberi masa percobaan oleh
-- KaataGo Admin (`trial_until` terisi). Yang belum pernah disentuh
-- berjalan persis seperti kemarin. Prinsipnya sama dengan menu_access:
-- baris yang tidak ada berarti tidak ada pembatasan.

-- ─────────────────────────────────────────────────────────────────────
-- 1. Paket dan harganya
-- ─────────────────────────────────────────────────────────────────────

begin;

create table if not exists paket_langganan (
  kode text primary key check (kode in ('basic', 'premium')),
  nama text not null,
  harga_bulanan bigint not null check (harga_bulanan >= 0),
  keterangan text,
  urutan smallint not null default 0,
  updated_at timestamptz not null default now(),
  updated_by text
);

-- Harganya disimpan di basis data, bukan ditulis di aplikasi.
--
-- Harga yang tertanam di kode berarti menaikkannya menuntut merilis
-- APK baru — dan selama sebagian merchant belum memperbarui
-- aplikasinya, dua merchant akan melihat dua harga berbeda untuk paket
-- yang sama.
insert into paket_langganan (kode, nama, harga_bulanan, keterangan, urutan)
values
  ('basic', 'Basic', 99000,
   'Penjualan, shift kasir, dan keuangan harian. Cukup untuk warung yang '
   'ingin kasirnya rapi tanpa pembukuan penuh.', 1),
  ('premium', 'Premium', 249000,
   'Seluruh fitur KaataGo: pembukuan lengkap, laporan bergrafik, absensi '
   'wajah, payroll, dan semua yang menyusul.', 2)
on conflict (kode) do nothing;

alter table paket_langganan enable row level security;

-- Dibaca siapa pun yang sudah masuk. Merchant yang sedang memilih paket
-- perlu melihat harganya, dan harga langganan bukan rahasia.
drop policy if exists "paket: baca" on paket_langganan;
create policy "paket: baca" on paket_langganan
  for select using (auth.uid() is not null);

drop policy if exists "paket: super admin ubah" on paket_langganan;
create policy "paket: super admin ubah" on paket_langganan
  for all using (is_super_admin()) with check (is_super_admin());

commit;

-- ─────────────────────────────────────────────────────────────────────
-- 2. Paket dan masa percobaan menempel di setelan langganannya
-- ─────────────────────────────────────────────────────────────────────

begin;

-- Null berarti belum berlangganan paket mana pun.
alter table resto_billing add column if not exists paket text;

alter table resto_billing drop constraint if exists resto_billing_paket_check;
alter table resto_billing add constraint resto_billing_paket_check
  check (paket is null or paket in ('basic', 'premium'));

-- Hari terakhir masa percobaan, sudah termasuk. Null berarti merchant
-- ini memang tidak pernah dimasukkan ke jalur paket.
alter table resto_billing add column if not exists trial_until date;

-- Berapa hari yang diberikan waktu itu. Disimpan supaya layar KaataGo
-- Admin bisa menyebut "14 hari" alih-alih menghitung mundur sendiri
-- dari tanggal yang sudah lewat.
alter table resto_billing add column if not exists trial_days integer;

-- Siapa yang menulis baris menu_access-nya.
--
-- Dibutuhkan supaya menaikkan paket ke Premium bisa membersihkan
-- pembatasan yang dipasang paket, tanpa ikut menghapus pengaturan yang
-- disetel tangan KaataGo Admin untuk merchant itu.
alter table menu_access add column if not exists sumber text not null
  default 'manual';

alter table menu_access drop constraint if exists menu_access_sumber_check;
alter table menu_access add constraint menu_access_sumber_check
  check (sumber in ('manual', 'paket', 'bawaan'));

commit;

-- ─────────────────────────────────────────────────────────────────────
-- 3. Pengajuan berlangganan
-- ─────────────────────────────────────────────────────────────────────

begin;

create table if not exists subscription_requests (
  id uuid primary key default gen_random_uuid(),
  resto_id uuid not null references restaurants (id) on delete cascade,

  paket text not null check (paket in ('basic', 'premium')),

  -- Harga saat diajukan, disalin.
  --
  -- Bukan dibaca ulang dari paket_langganan saat disetujui: harga bisa
  -- naik di antara merchant menekan tombol dan KaataGo memeriksanya,
  -- dan yang sudah mentransfer sesuai angka di layarnya tidak pantas
  -- ditagih selisihnya.
  harga bigint not null check (harga >= 0),

  -- 'verifikasi' → bukti sudah diunggah, menunggu diperiksa KaataGo
  -- 'selesai'    → diterima, paketnya berjalan
  -- 'ditolak'    → buktinya tidak cocok, merchant bisa mengajukan lagi
  status text not null default 'verifikasi'
    check (status in ('verifikasi', 'selesai', 'ditolak')),

  -- Wajib. Pengajuan tanpa bukti transfer adalah pengajuan yang tidak
  -- bisa diperiksa siapa pun, dan yang menumpuk dari situ adalah
  -- antrean berisi permintaan yang harus ditanyakan satu per satu.
  bukti_url text not null,

  catatan text,

  diajukan_oleh text,
  diajukan_at timestamptz not null default now(),

  diputuskan_oleh text,
  diputuskan_at timestamptz,
  alasan_tolak text
);

create index if not exists idx_subscription_requests_status
  on subscription_requests (status, diajukan_at desc);
create index if not exists idx_subscription_requests_resto
  on subscription_requests (resto_id, diajukan_at desc);

-- Satu pengajuan menunggu per merchant.
--
-- Tanpa ini, tombol yang ditekan dua kali karena jaringannya lambat
-- menjadi dua antrean untuk uang yang sama — dan yang memeriksanya
-- menyetujui keduanya.
create unique index if not exists idx_subscription_requests_satu_aktif
  on subscription_requests (resto_id) where status = 'verifikasi';

alter table subscription_requests enable row level security;

-- Merchant membaca pengajuannya sendiri; KaataGo Admin membaca semua.
drop policy if exists "subscription_requests: baca" on subscription_requests;
create policy "subscription_requests: baca" on subscription_requests
  for select using (
    is_super_admin()
    or is_resto_employee(resto_id, array['owner', 'admin', 'finance'])
  );

-- Ditulis lewat fungsi, bukan langsung: barisnya menentukan uang dan
-- akses, dan yang bisa menyisipkannya sendiri bisa menyisipkan yang
-- statusnya sudah 'selesai'.
drop policy if exists "subscription_requests: tulis" on subscription_requests;

commit;

-- ─────────────────────────────────────────────────────────────────────
-- 4. Menu apa saja yang dibuka paket Basic
-- ─────────────────────────────────────────────────────────────────────
--
-- Ditulis sebagai daftar putih, bukan daftar hitam. Fitur baru muncul
-- terus di aplikasi ini; daftar hitam berarti tiap fitur baru otomatis
-- ikut terbuka untuk Basic sampai ada yang ingat menambahkannya ke
-- daftar — dan yang menemukannya adalah merchant Basic yang memakai
-- fitur Premium tanpa membayarnya.
--
-- Kotak Masuk, Tampilan, Penilaian Pelanggan, KaataGo Support, dan
-- Keluar tidak ada di sini karena memang tidak pernah ada di
-- menu_access: kelimanya selalu tersedia untuk semua orang.

begin;

create or replace function _menu_paket_basic()
returns text[]
language sql
immutable
as $$
  select array[
    -- Penjualan
    'Kasir / Input Pesanan',
    'Layar Pelanggan',
    'Pending Payment',
    -- Riwayat Kasir dan Pesanan Masuk sudah dilebur jadi satu layar.
    'Riwayat Pesanan',
    -- Shift kasir
    'Shift Kasir',
    -- Keuangan harian
    'Saldo & Pengeluaran',
    'Setor Saldo Cash',
    -- Penerus ketiganya, sejak saldo merchant berdiri sendiri.
    -- Ditinggalkan di luar, Basic kehilangan kemampuan yang sudah
    -- dipakainya selama ini hanya karena menunya berganti nama.
    'Total Saldo',
    'Transfer Saldo Cash',
    'Pengeluaran',
    -- Setelan dasar: tanpa ini tidak ada cara mengganti tema atau
    -- membaca versi aplikasinya.
    'Pengaturan',
    -- Info merchant dan info pembayaran
    'Info Merchant',
    'Pengaturan Pembayaran',
    -- Printer ikut dibuka, dan itu bukan kelonggaran.
    --
    -- Basic sudah bisa mencetak struk lewat dialog bawaan Android.
    -- Menutup layar ini tidak mengambil kemampuan mencetaknya — hanya
    -- memaksa kasirnya menempuh dialog itu tiap kali, pada printer yang
    -- sudah ada di mejanya. Yang dikunci paket seharusnya kemampuan,
    -- bukan kenyamanan menyambungkan alat yang sudah dibelinya.
    'Printer',
    -- Absensi dirinya sendiri tetap dibuka: ia bukan fitur pembukuan,
    -- dan mengunci orang dari menyatakan dirinya sudah datang bekerja
    -- adalah pembatasan yang menyakiti orang yang salah.
    'Absensi'
  ];
$$;

-- Menuliskan pembatasan paket ke menu_access.
--
-- Premium tidak menulis apa pun — ia justru menghapus pembatasan yang
-- pernah dipasang paket, dan membiarkan pengaturan tangan KaataGo Admin
-- berdiri seperti semula.
create or replace function terapkan_paket(
  p_resto_id uuid,
  p_paket text,
  p_oleh text default null)
returns void
language plpgsql
security definer
set search_path = public
as $fn$
declare
  v_oleh text := coalesce(p_oleh, auth.jwt() ->> 'email', 'sistem');
begin
  -- Yang dipasang paket dibuang dulu, apa pun paketnya. Menumpuknya
  -- berarti merchant yang turun dari Premium ke Basic tetap membawa
  -- pembukaan yang diberikan Premium.
  delete from menu_access
  where resto_id = p_resto_id and sumber = 'paket';

  if p_paket <> 'basic' then
    return;
  end if;

  -- Semua menu yang dikenal, per peran, yang TIDAK ada di daftar putih
  -- ditutup. Daftar menunya diambil dari baris yang sudah pernah ada
  -- ditambah katalog tetap di bawah — karena basis data tidak tahu
  -- katalog menu aplikasi, daftarnya disebut di sini.
  insert into menu_access (resto_id, role, menu_key, level, sumber,
                           updated_by, updated_at)
  select p_resto_id, peran, menu, 'none', 'paket', v_oleh, now()
  from unnest(array['owner', 'admin', 'finance', 'kasir', 'chef']) peran
  cross join unnest(_menu_semua()) menu
  where not (menu = any (_menu_paket_basic()))
  on conflict (resto_id, role, menu_key) do update
    set level = 'none', sumber = 'paket',
        updated_by = excluded.updated_by, updated_at = now();
end;
$fn$;

-- Seluruh menu yang dikenal aplikasi.
--
-- Disebut di sini, bukan dibaca dari mana-mana: basis data tidak bisa
-- melihat katalog menu di dalam APK. Yang menjaga keduanya tetap sama
-- adalah pengujian di sisi aplikasi (`test/paket_langganan_test.dart`),
-- yang gagal begitu ada menu di katalog yang belum disebut di sini.
create or replace function _menu_semua()
returns text[]
language sql
immutable
as $$
  select array[
    'Shift Kasir', 'Kasir / Input Pesanan', 'Layar Pelanggan',
    'Pending Payment', 'Riwayat Pesanan', 'Status Pesanan',
    'Laporan Penjualan', 'Pemasukan', 'Saldo & Pengeluaran',
    'Total Saldo', 'Transfer Saldo Cash', 'Pengeluaran', 'Pengaturan',
    'Setor Saldo Cash', 'Terima Cash Pickup', 'Saldo Perusahaan',
    'Pembayaran dari KaataGo', 'Periksa Pembukuan', 'Tutup Buku',
    'Rekonsiliasi Bank', 'Mapping GL Account', 'Jurnal GL',
    'Laporan Transaksi', 'Pencairan Gateway', 'Tagihan Langganan',
    'Kelola Produk', 'Impor Menu', 'Kelola Karyawan', 'Diskon',
    'Kirim Pengumuman',
    'Kategori', 'Level', 'Info Merchant', 'QR Meja',
    'Pengaturan Pembayaran', 'Rekening Perusahaan',
    'Absensi', 'Absensi Karyawan', 'Payroll', 'Printer'
  ];
$$;

commit;

-- ─────────────────────────────────────────────────────────────────────
-- 5. KaataGo Admin menyetel paket dan masa percobaan
-- ─────────────────────────────────────────────────────────────────────

begin;

create or replace function set_paket_resto(
  p_resto_id uuid,
  p_paket text,
  p_harga bigint default null)
returns void
language plpgsql
security definer
set search_path = public
as $fn$
declare
  v_harga bigint;
begin
  if not is_super_admin() then
    raise exception 'Hanya KaataGo Admin yang bisa menyetel paket.';
  end if;

  if p_paket is not null and p_paket not in ('basic', 'premium') then
    raise exception 'Paketnya harus basic atau premium.';
  end if;

  v_harga := coalesce(
    p_harga,
    (select harga_bulanan from paket_langganan where kode = p_paket),
    0);

  insert into resto_billing (resto_id, paket, monthly_price, active)
  values (p_resto_id, p_paket, v_harga, p_paket is not null)
  on conflict (resto_id) do update
    set paket = excluded.paket,
        monthly_price = excluded.monthly_price,
        -- Melepas paket tidak mematikan penagihannya diam-diam: yang
        -- dimatikan cuma kalau memang tidak ada paket sama sekali.
        active = case when excluded.paket is null then resto_billing.active
                      else true end,
        updated_at = now();

  perform terapkan_paket(p_resto_id, coalesce(p_paket, 'premium'));
end;
$fn$;

-- Memberi masa percobaan, dihitung dari hari ini.
create or replace function set_trial_resto(
  p_resto_id uuid,
  p_hari integer)
returns date
language plpgsql
security definer
set search_path = public
as $fn$
declare
  v_sampai date;
begin
  if not is_super_admin() then
    raise exception 'Hanya KaataGo Admin yang bisa memberi masa percobaan.';
  end if;

  if p_hari is null or p_hari < 1 or p_hari > 365 then
    raise exception 'Lama percobaannya antara 1 dan 365 hari.';
  end if;

  v_sampai := (now() at time zone 'Asia/Jakarta')::date + p_hari;

  insert into resto_billing (resto_id, trial_until, trial_days, monthly_price)
  values (p_resto_id, v_sampai, p_hari, 0)
  on conflict (resto_id) do update
    set trial_until = excluded.trial_until,
        trial_days = excluded.trial_days,
        updated_at = now();

  -- Selama percobaan, semuanya terbuka. Percobaan yang separuh terkunci
  -- tidak memperlihatkan apa yang sedang ditawarkan.
  perform terapkan_paket(p_resto_id, 'premium');

  return v_sampai;
end;
$fn$;

grant execute on function set_paket_resto(text, text, bigint) to authenticated;
grant execute on function set_trial_resto(text, integer) to authenticated;

-- Pembantu, bukan pintu.
--
-- Postgres memberi EXECUTE ke PUBLIC secara bawaan, dan terapkan_paket
-- adalah SECURITY DEFINER tanpa pemeriksaan izin di dalamnya — ia memang
-- mengandalkan ketiga pemanggilnya yang sudah memeriksa KaataGo Admin
-- lebih dulu. Tanpa pencabutan ini, siapa pun yang sudah masuk bisa
-- memanggilnya sendiri dan menghapus seluruh pembatasan paket sebuah
-- merchant.
--
-- Mencabutnya tidak mematahkan pemanggilnya: fungsi SECURITY DEFINER
-- berjalan sebagai pemiliknya, bukan sebagai pemanggilnya.
revoke all on function terapkan_paket(text, text, text)
  from public, anon, authenticated;
revoke all on function _menu_semua() from public, anon;
revoke all on function _menu_paket_basic() from public, anon;

commit;

-- ─────────────────────────────────────────────────────────────────────
-- 6. Merchant mengajukan, KaataGo memutuskan
-- ─────────────────────────────────────────────────────────────────────

begin;

create or replace function ajukan_langganan(
  p_resto_id uuid,
  p_paket text,
  p_bukti_url text,
  p_catatan text default null)
returns uuid
language plpgsql
security definer
set search_path = public
as $fn$
declare
  v_email text := auth.jwt() ->> 'email';
  v_harga bigint;
  v_id uuid;
begin
  if v_email is null then
    raise exception 'Harus masuk dulu.';
  end if;

  -- Owner saja. Berlangganan adalah keputusan yang mengikat merchantnya
  -- pada pembayaran bulanan, dan itu bukan keputusan yang pantas bisa
  -- diambil setiap orang yang bisa menambah menu.
  if not (is_super_admin() or is_resto_employee(p_resto_id, array['owner'])) then
    raise exception 'Hanya Owner yang bisa berlangganan.';
  end if;

  if p_paket not in ('basic', 'premium') then
    raise exception 'Paketnya harus Basic atau Premium.';
  end if;

  if p_bukti_url is null or btrim(p_bukti_url) = '' then
    raise exception 'Bukti transfernya wajib diunggah.';
  end if;

  if exists (select 1 from subscription_requests
             where resto_id = p_resto_id and status = 'verifikasi') then
    raise exception 'Pengajuanmu yang sebelumnya masih diperiksa.';
  end if;

  select harga_bulanan into v_harga from paket_langganan where kode = p_paket;
  if v_harga is null then
    raise exception 'Paket % tidak dikenal.', p_paket;
  end if;

  insert into subscription_requests (
    resto_id, paket, harga, bukti_url, catatan, diajukan_oleh)
  values (p_resto_id, p_paket, v_harga, btrim(p_bukti_url), p_catatan, v_email)
  returning id into v_id;

  return v_id;
end;
$fn$;

create or replace function putuskan_langganan(
  p_request_id uuid,
  p_setuju boolean,
  p_alasan text default null)
returns void
language plpgsql
security definer
set search_path = public
as $fn$
declare
  v_email text := auth.jwt() ->> 'email';
  v_req record;
  v_hari smallint;
  v_mulai date;
  v_gl record;
  v_now timestamptz := now();
  v_resto text;
begin
  if not is_super_admin() then
    raise exception 'Hanya KaataGo Admin yang bisa memutuskan pengajuan.';
  end if;

  select * into v_req from subscription_requests where id = p_request_id;
  if v_req is null then
    raise exception 'Pengajuannya tidak ditemukan.';
  end if;
  if v_req.status <> 'verifikasi' then
    raise exception 'Pengajuan ini sudah diputuskan.';
  end if;

  if not p_setuju then
    if p_alasan is null or btrim(p_alasan) = '' then
      raise exception 'Sebutkan alasannya — merchant perlu tahu apa yang '
                      'harus diperbaiki.';
    end if;
    update subscription_requests
    set status = 'ditolak',
        diputuskan_oleh = v_email,
        diputuskan_at = now(),
        alasan_tolak = btrim(p_alasan)
    where id = p_request_id;
    return;
  end if;

  -- Disetujui: paketnya berjalan mulai hari ini.
  v_mulai := (now() at time zone 'Asia/Jakarta')::date;
  v_hari := least(greatest(extract(day from v_mulai)::smallint, 1), 28);

  insert into resto_billing (
    resto_id, paket, monthly_price, billing_day, active, started_on,
    trial_until)
  values (v_req.resto_id, v_req.paket, v_req.harga, v_hari, true, v_mulai, null)
  on conflict (resto_id) do update
    set paket = excluded.paket,
        monthly_price = excluded.monthly_price,
        billing_day = excluded.billing_day,
        active = true,
        started_on = excluded.started_on,
        -- Masa percobaannya dilepas: ia sudah berlangganan, dan
        -- membiarkannya membuat layar merchant tetap menghitung mundur
        -- sesuatu yang sudah tidak berlaku.
        trial_until = null,
        updated_at = now();

  perform terapkan_paket(v_req.resto_id, v_req.paket, v_email);

  -- Uang paketnya dijurnal, TANPA menerbitkan tagihan.
  --
  -- Penagihan sekarang per transaksi, dan satu-satunya tagihan yang
  -- boleh terbit adalah Biaya Layanan Aplikasi. Paketnya sudah
  -- dibayar — itulah yang barusan diperiksa — jadi yang dibutuhkan
  -- cuma catatan pendapatannya. Tagihan adalah cara yang salah untuk
  -- mencatat uang yang sudah masuk, dan merchant yang melihatnya di
  -- daftar Tagihan tidak punya cara tahu ia tidak perlu dibayar.
  --
  -- Satu baris kredit, bukan berpasangan dengan debit: saldo KaataGo
  -- adalah total kredit dikurangi total debit atas seluruh buku, jadi
  -- pasangan debit membuat pendapatan ini tidak menaikkan saldo.
  if coalesce(v_req.harga, 0) > 0
     and not exists (
       select 1 from gl_journal_entries
       where reference_type = 'paket'
         and reference_id = p_request_id::text
     )
  then
    select name into v_resto from restaurants where id = v_req.resto_id;
    select * into v_gl from _gl_account_for(_kaatago_id(), 'subscription');

    if v_gl.gl_code is not null and v_gl.gl_code <> '' then
      insert into gl_journal_entries (
        resto_id, entry_date, entry_time, gl_code, gl_name,
        reference_type, reference_id, amount, entry_type, description
      ) values (
        _kaatago_id(),
        (v_now at time zone 'Asia/Jakarta')::date,
        (v_now at time zone 'Asia/Jakarta')::time,
        v_gl.gl_code, v_gl.gl_name,
        'paket', p_request_id::text, v_req.harga, 'credit',
        'Paket ' || v_req.paket || ' — '
          || coalesce(v_resto, v_req.resto_id::text)
      );
    end if;
  end if;

  update subscription_requests
  set status = 'selesai',
      diputuskan_oleh = v_email,
      diputuskan_at = now()
  where id = p_request_id;
end;
$fn$;

grant execute on function ajukan_langganan(text, text, text, text)
  to authenticated;
grant execute on function putuskan_langganan(uuid, boolean, text)
  to authenticated;

commit;

-- ─────────────────────────────────────────────────────────────────────
-- 7. Keadaan langganan satu merchant
-- ─────────────────────────────────────────────────────────────────────
--
-- Fungsi tersendiri, bukan menambah kolom ke `resto_billing_state`.
--
-- Mengubah tipe kembalian fungsi yang sudah ada menuntut membuangnya
-- dulu, dan berkas yang harus dijalankan dalam urutan tertentu supaya
-- tidak gagal berhenti jadi berkas yang aman diulang — persis jebakan
-- yang sudah dicatat billing.sql tentang dirinya sendiri.

begin;

create or replace function keadaan_langganan(p_resto_id uuid)
returns table (
  paket text,
  nama_paket text,
  harga bigint,
  trial_until date,
  trial_days integer,
  sisa_hari integer,
  dalam_percobaan boolean,
  percobaan_habis boolean,
  status_pengajuan text,
  alasan_tolak text,
  terkunci_paket boolean
)
language sql
stable
security definer
set search_path = public
as $$
  -- Hanya untuk merchant sendiri.
  --
  -- Tanpa ini, id resto yang ditebak orang menjawab paket, harga, dan
  -- masa percobaan merchant lain. Yang tidak berhak menerima baris
  -- kosong, bukan galat: pesan galat justru mengonfirmasi restonya ada.
  with boleh as (
    select is_super_admin()
        or is_resto_employee(p_resto_id,
             array['owner', 'admin', 'finance', 'kasir', 'chef']) as ya
  ),
  s as (
    select * from resto_billing where resto_id = p_resto_id
  ),
  r as (
    select status, alasan_tolak
    from subscription_requests
    where resto_id = p_resto_id
    order by diajukan_at desc
    limit 1
  ),
  hari as (
    select (now() at time zone 'Asia/Jakarta')::date as ini
  )
  select
    s.paket,
    p.nama,
    coalesce(p.harga_bulanan, s.monthly_price, 0),
    s.trial_until,
    s.trial_days,
    (s.trial_until - h.ini)::integer,
    coalesce(s.paket is null and s.trial_until is not null
             and h.ini <= s.trial_until, false),
    coalesce(s.paket is null and s.trial_until is not null
             and h.ini > s.trial_until, false),
    r.status,
    case when r.status = 'ditolak' then r.alasan_tolak end,
    -- Terkunci karena paket: percobaannya habis dan belum berlangganan.
    --
    -- Pengajuan yang sedang diperiksa TIDAK membuka kuncinya, dan itu
    -- memang yang diminta — tapi ia juga tidak menguncinya sendiri.
    -- Merchant yang masih dalam masa percobaan lalu mengajukan lebih
    -- awal tetap bisa bekerja sampai percobaannya benar-benar habis.
    coalesce(s.paket is null and s.trial_until is not null
             and h.ini > s.trial_until, false)
  from hari h
  cross join boleh b
  left join s on true
  left join paket_langganan p on p.kode = s.paket
  left join r on true
  where b.ya;
$$;

-- Penguncian paket ikut ditegakkan RLS, bukan cuma oleh layar.
--
-- Layar yang terkunci hanyalah layar. Tanpa baris ini, merchant yang
-- masa percobaannya habis tetap bisa menyimpan pesanan lewat versi
-- aplikasi lama — dan yang menemukannya bukan kita.
create or replace function is_resto_billing_locked(p_resto_id uuid)
returns boolean
language sql
security definer
set search_path = public
stable
as $$
  select case
    when is_super_admin() then false
    else coalesce((select locked from resto_billing_state(p_resto_id)), false)
      or coalesce((select terkunci_paket from keadaan_langganan(p_resto_id)),
                  false)
  end;
$$;

grant execute on function keadaan_langganan(text) to authenticated;

commit;

-- ─────────────────────────────────────────────────────────────────────
-- 8. Pemberitahuan H-2
-- ─────────────────────────────────────────────────────────────────────
--
-- Pengumuman yang ditujukan ke satu merchant, bukan ke semua.
--
-- `app_announcements` selama ini selalu untuk semua orang. Kolom di
-- bawah membuatnya bisa disempitkan — null tetap berarti semua, jadi
-- seluruh pengumuman yang sudah ada tidak berubah artinya.

begin;

alter table app_announcements add column if not exists resto_id uuid;

drop policy if exists "announcements: public read" on app_announcements;
create policy "announcements: public read" on app_announcements
  for select using (
    resto_id is null
    or is_super_admin()
    or is_resto_employee(resto_id,
         array['owner', 'admin', 'finance', 'kasir', 'chef'])
  );

commit;

begin;

-- Dijalankan sekali sehari. Menyapa merchant yang masa percobaannya
-- tinggal dua hari lagi dan belum berlangganan.
create or replace function ingatkan_percobaan_habis()
returns integer
language plpgsql
security definer
set search_path = public
as $fn$
declare
  v_jumlah integer := 0;
  v_resto record;
  v_ini date := (now() at time zone 'Asia/Jakarta')::date;
begin
  for v_resto in
    select b.resto_id, b.trial_until, r.name
    from resto_billing b
    join restaurants r on r.id = b.resto_id
    where b.paket is null
      and b.trial_until is not null
      and b.trial_until - v_ini = 2
  loop
    -- Sekali per merchant per masa percobaan. Pengumuman yang sama
    -- dikirim ulang tiap kali cron-nya jalan akan memenuhi kotak masuk
    -- dengan kalimat yang sama persis.
    if exists (
      select 1 from app_announcements
      where resto_id = v_resto.resto_id
        and title = 'Masa percobaan tinggal 2 hari'
        and created_at > now() - interval '7 days'
    ) then
      continue;
    end if;

    insert into app_announcements (title, body, audience, resto_id, created_by)
    values (
      'Masa percobaan tinggal 2 hari',
      'Masa percobaan ' || coalesce(v_resto.name, 'merchant Anda') ||
      ' berakhir ' || to_char(v_resto.trial_until, 'DD Mon YYYY') || '. ' ||
      'Pilih paket langganan sekarang supaya aplikasinya tidak berhenti ' ||
      'bisa dipakai — buka menu Langganan di aplikasi.',
      'employees', v_resto.resto_id, 'sistem');

    v_jumlah := v_jumlah + 1;
  end loop;

  return v_jumlah;
end;
$fn$;

-- Dipanggil pg_cron sebagai pemilik jadwalnya, bukan oleh aplikasi.
revoke all on function ingatkan_percobaan_habis()
  from public, anon, authenticated;

commit;

-- Dijadwalkan jam 9 pagi WIB (02:00 UTC): jam kerja, bukan tengah malam
-- saat tidak ada yang membuka aplikasinya.
select cron.unschedule('kaatago-ingat-percobaan')
where exists (
  select 1 from cron.job where jobname = 'kaatago-ingat-percobaan');

select cron.schedule('kaatago-ingat-percobaan', '0 2 * * *',
  $cron$ select ingatkan_percobaan_habis(); $cron$);

-- ─────────────────────────────────────────────────────────────────────
-- Memeriksanya
-- ─────────────────────────────────────────────────────────────────────
--
--   select * from keadaan_langganan('<resto_id>');
--   select resto_id, paket, trial_until, monthly_price from resto_billing;
--   select * from subscription_requests where status = 'verifikasi';


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 94 dari 122 — perbaikan_hak_fungsi.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo - menutup fungsi bantu yang tidak seharusnya bisa dipanggil
-- aplikasi.
--
-- Jalankan SETELAH absensi_payroll.sql dan paket_langganan.sql.
-- Aman diulang.
--
-- ── Apa yang keliru ──────────────────────────────────────────────────
--
-- Postgres memberikan EXECUTE kepada PUBLIC secara bawaan untuk setiap
-- fungsi baru. Selama ini itu tidak menimbulkan apa-apa karena hampir
-- semua fungsi SECURITY DEFINER di aplikasi ini memeriksa sendiri siapa
-- pemanggilnya di baris pertama.
--
-- Dua fungsi tidak melakukannya, karena keduanya memang tidak dirancang
-- untuk dipanggil dari luar:
--
--   terapkan_paket()           dipanggil set_paket_resto, set_trial_resto,
--                              dan putuskan_langganan — ketiganya sudah
--                              memeriksa KaataGo Admin lebih dulu
--   ingatkan_percobaan_habis() dipanggil pg_cron
--
-- Akibatnya nyata, dan yang paling serius adalah yang pertama: siapa pun
-- yang sudah masuk bisa memanggil
--
--   select terapkan_paket('<resto_id>', 'premium');
--
-- dan seluruh pembatasan paket untuk resto itu terhapus. Merchant Basic
-- membuka sendiri setiap menu Premium, tanpa membayar dan tanpa satu pun
-- galat yang memberitahukannya.
--
-- Perlu disebut apa adanya: itu tidak membuka DATA yang tidak boleh dia
-- buka. RLS tetap lantai keamanannya, dan menu yang terbuka lewat cara
-- itu akan ditolak servernya begitu dipakai. Yang jebol adalah batas
-- paketnya — dan batas paket itulah seluruh isi fiturnya.
--
-- ── Kenapa mencabutnya tidak mematahkan pemanggilnya ─────────────────
--
-- Fungsi SECURITY DEFINER berjalan sebagai pemiliknya, bukan sebagai
-- pemanggilnya. Jadi set_paket_resto tetap bisa memanggil terapkan_paket
-- meskipun `authenticated` sudah tidak boleh menyentuhnya langsung, dan
-- pg_cron tetap bisa menjalankan pengingatnya.

begin;

-- ─────────────────────────────────────────────────────────────────────
-- 1. Fungsi bantu ditutup dari aplikasi
-- ─────────────────────────────────────────────────────────────────────

revoke all on function terapkan_paket(text, text, text)
  from public, anon, authenticated;

revoke all on function ingatkan_percobaan_habis()
  from public, anon, authenticated;

-- Pembantu absen. Ia sudah memeriksa wajah, jarak, dan keanggotaan
-- sendiri, jadi tidak ada yang jebol lewat sini — tapi tidak ada juga
-- yang membutuhkannya, dan permukaan yang tidak dibutuhkan sebaiknya
-- tidak ada.
revoke all on function _absen(text, double precision[], double precision,
  double precision, text, boolean) from public, anon, authenticated;

-- Fungsi murni tanpa data. Dicabut demi kerapian, bukan keamanan.
revoke all on function _menu_semua() from public, anon;
revoke all on function _menu_paket_basic() from public, anon;
revoke all on function _ambang_wajah() from public, anon;

commit;

-- ─────────────────────────────────────────────────────────────────────
-- 2. Keadaan langganan hanya untuk merchant sendiri
-- ─────────────────────────────────────────────────────────────────────
--
-- Sebelumnya fungsi ini menjawab pertanyaan tentang resto mana pun yang
-- id-nya ditebak orang: paketnya apa, harganya berapa, masa
-- percobaannya sampai kapan. Bukan uang, tapi tetap keterangan tentang
-- merchant lain yang tidak ada urusannya dengan penanyanya.
--
-- Yang tidak berhak menerima baris kosong, bukan galat: pesan galat
-- justru mengonfirmasi bahwa restonya ada.

begin;

create or replace function keadaan_langganan(p_resto_id uuid)
returns table (
  paket text,
  nama_paket text,
  harga bigint,
  trial_until date,
  trial_days integer,
  sisa_hari integer,
  dalam_percobaan boolean,
  percobaan_habis boolean,
  status_pengajuan text,
  alasan_tolak text,
  terkunci_paket boolean
)
language sql
stable
security definer
set search_path = public
as $$
  with boleh as (
    select is_super_admin()
        or is_resto_employee(p_resto_id,
             array['owner', 'admin', 'finance', 'kasir', 'chef']) as ya
  ),
  s as (
    select * from resto_billing where resto_id = p_resto_id
  ),
  r as (
    select status, alasan_tolak
    from subscription_requests
    where resto_id = p_resto_id
    order by diajukan_at desc
    limit 1
  ),
  hari as (
    select (now() at time zone 'Asia/Jakarta')::date as ini
  )
  select
    s.paket,
    p.nama,
    coalesce(p.harga_bulanan, s.monthly_price, 0),
    s.trial_until,
    s.trial_days,
    (s.trial_until - h.ini)::integer,
    coalesce(s.paket is null and s.trial_until is not null
             and h.ini <= s.trial_until, false),
    coalesce(s.paket is null and s.trial_until is not null
             and h.ini > s.trial_until, false),
    r.status,
    case when r.status = 'ditolak' then r.alasan_tolak end,
    coalesce(s.paket is null and s.trial_until is not null
             and h.ini > s.trial_until, false)
  from hari h
  cross join boleh b
  left join s on true
  left join paket_langganan p on p.kode = s.paket
  left join r on true
  where b.ya;
$$;

grant execute on function keadaan_langganan(text) to authenticated;

commit;

-- ─────────────────────────────────────────────────────────────────────
-- Memeriksanya
-- ─────────────────────────────────────────────────────────────────────
--
--   select p.proname,
--          has_function_privilege('authenticated', p.oid, 'EXECUTE') as boleh
--   from pg_proc p join pg_namespace n on n.oid = p.pronamespace
--   where n.nspname = 'public'
--     and p.proname in ('terapkan_paket', 'ingatkan_percobaan_habis',
--                       '_absen', 'keadaan_langganan');
--
-- Yang benar: keadaan_langganan boleh, tiga sisanya tidak.


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 95 dari 122 — paket_trial_rapi.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo - masa percobaan punya paketnya sendiri.
--
-- Jalankan SETELAH paket_langganan.sql dan perbaikan_hak_fungsi.sql.
-- Aman diulang.
--
-- ── Apa yang keliru ──────────────────────────────────────────────────
--
-- Masa percobaan selalu membuka semua fitur, apa pun yang sebenarnya
-- mau ditawarkan. Akibatnya merchant yang dicoba-cobakan paket Basic
-- justru mencicipi Premium selama dua minggu, lalu kehilangan separuh
-- menunya persis di hari dia mulai membayar. Itu bukan masa percobaan,
-- itu jebakan.
--
-- Dan karena percobaannya tidak menyimpan paket apa pun, layar KaataGo
-- Admin tidak punya yang bisa ditampilkan selain "sedang percobaan" —
-- tanpa menyebut percobaan yang mana.
--
-- Kolom di bawah yang memperbaikinya: percobaan menyebut paketnya, dan
-- akses menunya mengikuti paket itu sejak hari pertama.

begin;

-- Paket yang sedang dicoba. Null berarti baris lama, atau percobaan
-- yang diberikan sebelum berkas ini dipasang — keduanya diperlakukan
-- sebagai Premium, sama seperti perilaku sebelumnya, supaya merchant
-- yang sedang mencoba hari ini tidak tiba-tiba kehilangan menu.
alter table resto_billing add column if not exists trial_paket text;

alter table resto_billing drop constraint if exists resto_billing_trial_paket_check;
alter table resto_billing add constraint resto_billing_trial_paket_check
  check (trial_paket is null or trial_paket in ('basic', 'premium'));

commit;

-- ─────────────────────────────────────────────────────────────────────
-- Memberi percobaan, berikut paketnya
-- ─────────────────────────────────────────────────────────────────────

begin;

-- Daftar parameternya berubah, jadi yang lama dibuang lebih dulu.
--
-- `create or replace` dengan daftar parameter yang berbeda TIDAK
-- menimpa apa pun — ia membuat fungsi KEDUA dengan nama yang sama, dan
-- yang dipanggil aplikasi kemudian bergantung pada pencocokan tipe.
drop function if exists set_trial_resto(text, integer);

create or replace function set_trial_resto(
  p_resto_id uuid,
  p_hari integer,
  p_paket text default 'premium')
returns date
language plpgsql
security definer
set search_path = public
as $fn$
declare
  v_sampai date;
  v_paket text := coalesce(p_paket, 'premium');
begin
  if not is_super_admin() then
    raise exception 'Hanya KaataGo Admin yang bisa memberi masa percobaan.';
  end if;

  if p_hari is null or p_hari < 1 or p_hari > 365 then
    raise exception 'Lama percobaannya antara 1 dan 365 hari.';
  end if;

  if v_paket not in ('basic', 'premium') then
    raise exception 'Paket percobaannya harus Basic atau Premium.';
  end if;

  -- Yang sudah berlangganan tidak boleh diberi percobaan.
  --
  -- Fungsi ini menyetel paket jadi null dan harganya jadi nol. Dipanggil
  -- untuk merchant yang sudah membayar, ia diam-diam membatalkan
  -- langganannya dan menghentikan penagihannya — tanpa galat, tanpa
  -- catatan, dan yang menemukannya bukan kita melainkan tagihan yang
  -- berhenti datang.
  --
  -- Layarnya memang sudah menyembunyikan tombolnya, tapi layar yang
  -- menyembunyikan tombol tidak menahan apa pun: fungsinya tetap bisa
  -- dipanggil langsung.
  if exists (select 1 from resto_billing
             where resto_id = p_resto_id and paket is not null) then
    raise exception 'Merchant ini sudah berlangganan. Lepas paketnya dulu '
                    'kalau memang mau dikembalikan ke masa percobaan.';
  end if;

  v_sampai := (now() at time zone 'Asia/Jakarta')::date + p_hari;

  -- Percobaan bukan langganan: `paket` sengaja dikosongkan, dan
  -- harganya nol. Yang mengisinya nanti adalah pengajuan yang disetujui.
  insert into resto_billing (
    resto_id, trial_until, trial_days, trial_paket, paket, monthly_price)
  values (p_resto_id, v_sampai, p_hari, v_paket, null, 0)
  on conflict (resto_id) do update
    set trial_until = excluded.trial_until,
        trial_days = excluded.trial_days,
        trial_paket = excluded.trial_paket,
        paket = null,
        monthly_price = 0,
        updated_at = now();

  -- Akses menunya mengikuti paket yang sedang dicoba, bukan selalu
  -- terbuka penuh. Yang mencoba Basic memang harus melihat Basic.
  perform terapkan_paket(p_resto_id, v_paket);

  return v_sampai;
end;
$fn$;

revoke all on function set_trial_resto(text, integer, text) from public, anon;
grant execute on function set_trial_resto(text, integer, text) to authenticated;

commit;

-- ─────────────────────────────────────────────────────────────────────
-- Keadaan langganan ikut menyebut paket percobaannya
-- ─────────────────────────────────────────────────────────────────────

begin;

-- Tipe kembaliannya bertambah satu kolom, jadi dibuang dulu.
drop function if exists keadaan_langganan(text);

create or replace function keadaan_langganan(p_resto_id uuid)
returns table (
  paket text,
  nama_paket text,
  harga bigint,
  trial_until date,
  trial_days integer,
  trial_paket text,
  sisa_hari integer,
  dalam_percobaan boolean,
  percobaan_habis boolean,
  status_pengajuan text,
  alasan_tolak text,
  terkunci_paket boolean
)
language sql
stable
security definer
set search_path = public
as $$
  -- Hanya untuk merchant sendiri.
  --
  -- Tanpa ini, id resto yang ditebak orang menjawab paket, harga, dan
  -- masa percobaan merchant lain. Yang tidak berhak menerima baris
  -- kosong, bukan galat: pesan galat justru mengonfirmasi restonya ada.
  with boleh as (
    select is_super_admin()
        or is_resto_employee(p_resto_id,
             array['owner', 'admin', 'finance', 'kasir', 'chef']) as ya
  ),
  s as (
    select * from resto_billing where resto_id = p_resto_id
  ),
  r as (
    select status, alasan_tolak
    from subscription_requests
    where resto_id = p_resto_id
    order by diajukan_at desc
    limit 1
  ),
  hari as (
    select (now() at time zone 'Asia/Jakarta')::date as ini
  )
  select
    s.paket,
    p.nama,
    coalesce(p.harga_bulanan, s.monthly_price, 0),
    s.trial_until,
    s.trial_days,
    -- Percobaan lama tanpa paket diperlakukan Premium, seperti dulu.
    case when s.trial_until is not null
         then coalesce(s.trial_paket, 'premium') end,
    (s.trial_until - h.ini)::integer,
    coalesce(s.paket is null and s.trial_until is not null
             and h.ini <= s.trial_until, false),
    coalesce(s.paket is null and s.trial_until is not null
             and h.ini > s.trial_until, false),
    r.status,
    case when r.status = 'ditolak' then r.alasan_tolak end,
    coalesce(s.paket is null and s.trial_until is not null
             and h.ini > s.trial_until, false)
  from hari h
  cross join boleh b
  left join s on true
  left join paket_langganan p on p.kode = s.paket
  left join r on true
  where b.ya;
$$;

grant execute on function keadaan_langganan(text) to authenticated;

commit;

-- ─────────────────────────────────────────────────────────────────────
-- Keadaan seluruh merchant, untuk layar KaataGo Admin
-- ─────────────────────────────────────────────────────────────────────
--
-- Satu panggilan, bukan satu per merchant.
--
-- Layar Billing Merchant menampilkan puluhan baris sekaligus. Menanyakan
-- keadaan tiap merchant satu per satu berarti puluhan panggilan tiap
-- kali layarnya dibuka — dan yang menunggunya adalah orang yang cuma
-- ingin melihat siapa yang sedang percobaan.

begin;

create or replace function keadaan_langganan_semua()
returns table (
  resto_id uuid,
  paket text,
  trial_until date,
  trial_days integer,
  trial_paket text,
  sisa_hari integer,
  dalam_percobaan boolean,
  percobaan_habis boolean,
  status_pengajuan text
)
language sql
stable
security definer
set search_path = public
as $$
  with hari as (
    select (now() at time zone 'Asia/Jakarta')::date as ini
  )
  select
    b.resto_id,
    b.paket,
    b.trial_until,
    b.trial_days,
    case when b.trial_until is not null
         then coalesce(b.trial_paket, 'premium') end,
    (b.trial_until - h.ini)::integer,
    coalesce(b.paket is null and b.trial_until is not null
             and h.ini <= b.trial_until, false),
    coalesce(b.paket is null and b.trial_until is not null
             and h.ini > b.trial_until, false),
    (select status from subscription_requests r
      where r.resto_id = b.resto_id
      order by r.diajukan_at desc limit 1)
  from resto_billing b
  cross join hari h
  where is_super_admin();
$$;

grant execute on function keadaan_langganan_semua() to authenticated;

commit;

-- ─────────────────────────────────────────────────────────────────────
-- Memeriksanya
-- ─────────────────────────────────────────────────────────────────────
--
--   select * from keadaan_langganan_semua();
--   select resto_id, paket, trial_paket, trial_until, trial_days
--   from resto_billing where trial_until is not null;


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 96 dari 122 — paket_publik.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo - daftar paket yang boleh dibaca tanpa login.
--
-- Jalankan SETELAH paket_langganan.sql. Aman diulang.
--
-- ── Untuk apa ────────────────────────────────────────────────────────
--
-- Landing page menampilkan harga paket. Kalau harganya diketik ulang di
-- HTML, ia akan benar hari ini dan diam-diam keliru pada hari KaataGo
-- Admin menaikkannya — dan yang menemukannya adalah calon merchant yang
-- membaca satu angka di web lalu melihat angka lain di aplikasi.
--
-- Jadi halamannya membaca dari sini.
--
-- ── Kenapa fungsi, bukan melonggarkan kebijakan tabelnya ─────────────
--
-- Kebijakan `paket: baca` menuntut `auth.uid() is not null`, dan
-- pengunjung landing page memang tidak login. Menurunkan syarat itu
-- jadi `true` memang membuat halamannya jalan — sekaligus membuka
-- SELURUH baris tabelnya ke internet, termasuk `updated_by` yang berisi
-- alamat surel orang yang terakhir mengubah harga.
--
-- Fungsi ini membuka persis lima kolom yang memang untuk dipajang, dan
-- tidak satu pun yang lain.

begin;

create or replace function paket_publik()
returns table (
  kode text,
  nama text,
  keterangan text,
  harga_bulanan bigint,
  urutan integer
)
language sql
stable
security definer
set search_path = public
as $$
  select p.kode, p.nama, p.keterangan, p.harga_bulanan, p.urutan
  from paket_langganan p
  order by p.urutan, p.harga_bulanan;
$$;

-- `anon` memang disengaja: itulah peran pengunjung yang belum login,
-- dan halaman harga tanpa login adalah seluruh gunanya fungsi ini.
grant execute on function paket_publik() to anon, authenticated;

commit;

-- ─────────────────────────────────────────────────────────────────────
-- Memeriksanya
-- ─────────────────────────────────────────────────────────────────────
--
--   select * from paket_publik();
--
-- Dan dari luar, sebagai pengunjung yang belum login — ini yang
-- benar-benar dipakai landing page:
--
--   curl -s -X POST \
--     'https://rqxuwcylaackdoojjycv.supabase.co/rest/v1/rpc/paket_publik' \
--     -H 'apikey: <anon key>' -H 'Content-Type: application/json' -d '{}'
--
-- Yang keluar harus dua baris tanpa satu pun kolom `updated_by`.


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 97 dari 122 — wajah_tidak_kembar.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo - wajah yang didaftarkan tidak boleh kembar dengan rekannya.
--
-- Jalankan SETELAH absensi_payroll.sql. Aman diulang.
--
-- ── Kegagalan yang perlu ditutup ─────────────────────────────────────
--
-- Ada dua cara pengenal wajah bisa salah, dan keduanya sangat berbeda
-- akibatnya.
--
-- Yang MENOLAK semua orang langsung ketahuan: pagi pertama, tidak ada
-- satu pun yang bisa absen, dan telepon berdering sebelum jam sembilan.
--
-- Yang MENERIMA semua orang tidak pernah ketahuan. Absensinya terisi
-- rapi tiap hari, tidak ada yang mengeluh, dan gaji dihitung dari
-- catatan yang sebetulnya tidak membuktikan apa pun. Baru terlihat saat
-- ada sengketa — dan waktu itu sudah berbulan-bulan lewat.
--
-- Sebabnya bisa model yang kualitasnya buruk, model yang tertukar, atau
-- model yang menghasilkan sidik nyaris seragam untuk gambar apa pun.
-- Tidak satu pun bisa dilihat dari membaca berkasnya.
--
-- ── Penjaganya ───────────────────────────────────────────────────────
--
-- Saat mendaftarkan wajah, sidiknya dibandingkan dengan wajah karyawan
-- lain di merchant yang sama. Kalau terlalu mirip dengan salah satunya,
-- pendaftarannya ditolak.
--
-- Satu penjaga, dua gunanya:
--
--   1. Karyawan yang mendaftarkan wajah rekannya — sengaja atau karena
--      ponselnya dipegang orang lain — tertolak.
--   2. Model yang menghasilkan sidik seragam gagal di pendaftaran
--      KEDUA, bukan diam-diam meloloskan absen selamanya. Kegagalan
--      yang tidak terlihat berubah jadi kegagalan yang berbunyi.
--
-- Ambangnya lebih longgar daripada ambang absen. Menolak absen orang
-- yang wajahnya memang sedang berbeda cuma menyuruhnya mengulang;
-- menolak pendaftaran orang yang wajahnya kebetulan mirip saudaranya
-- mengunci dia dari fiturnya sampai ada yang turun tangan.

begin;

create or replace function _ambang_kembar()
returns double precision language sql immutable as
$$ select 0.90::double precision $$;

revoke all on function _ambang_kembar() from public, anon;

create or replace function daftar_wajah(
  p_resto_id uuid,
  p_embedding double precision[],
  p_model text default 'mobilefacenet-192',
  p_foto_url text default null)
returns void
language plpgsql
security definer
set search_path = public
as $fn$
declare
  v_email text := auth.jwt() ->> 'email';
  v_kembar record;
begin
  if v_email is null then
    raise exception 'Harus masuk dulu.';
  end if;

  if not is_resto_employee(p_resto_id,
       array['owner', 'admin', 'finance', 'kasir', 'chef']) then
    raise exception 'Kamu bukan karyawan merchant ini.';
  end if;

  if p_embedding is null or array_length(p_embedding, 1) is null then
    raise exception 'Sidik wajahnya kosong. Ulangi pemindaian.';
  end if;

  if exists (select 1 from employee_faces
             where resto_id = p_resto_id
               and lower(employee_email) = lower(v_email)) then
    raise exception 'Wajahmu sudah terdaftar. Minta Owner atau Admin '
                    'mereset dulu kalau memang perlu didaftar ulang.';
  end if;

  -- Dibandingkan dengan rekan satu merchant, dan yang paling mirip yang
  -- dilaporkan. Hanya sidik dari model yang sama yang dibandingkan:
  -- sidik dari dua model berbeda memang tidak sebanding, dan
  -- membandingkannya menghasilkan penolakan yang tidak bisa dijelaskan.
  select employee_email,
         _mirip_wajah(embedding, p_embedding) as skor
    into v_kembar
  from employee_faces
  where resto_id = p_resto_id
    and model = coalesce(p_model, 'mobilefacenet-192')
  order by _mirip_wajah(embedding, p_embedding) desc
  limit 1;

  if v_kembar.employee_email is not null
     and v_kembar.skor >= _ambang_kembar() then
    -- Emailnya TIDAK disebut. Yang mendaftar tidak perlu tahu wajah
    -- siapa yang mirip dengannya, dan menyebutkannya membocorkan siapa
    -- saja yang sudah terdaftar kepada siapa pun yang mau memancingnya.
    raise exception 'Wajah ini terlalu mirip dengan karyawan lain yang '
                    'sudah terdaftar. Minta Owner atau Admin memeriksanya.';
  end if;

  insert into employee_faces (
    resto_id, employee_email, embedding, model, foto_url)
  values (p_resto_id, lower(v_email), p_embedding,
          coalesce(p_model, 'mobilefacenet-192'), p_foto_url);
end;
$fn$;

revoke all on function daftar_wajah(text, double precision[], text, text)
  from public, anon;
grant execute on function daftar_wajah(text, double precision[], text, text)
  to authenticated;

commit;

-- ─────────────────────────────────────────────────────────────────────
-- Memeriksanya
-- ─────────────────────────────────────────────────────────────────────
--
-- Sesudah dua orang mendaftar, kemiripan antarwajah di satu merchant
-- seharusnya jauh di bawah ambangnya. Yang mendekati 1 untuk semua
-- pasangan berarti modelnya tidak membedakan siapa pun:
--
--   select a.employee_email, b.employee_email,
--          round(_mirip_wajah(a.embedding, b.embedding)::numeric, 3) as mirip
--   from employee_faces a join employee_faces b
--     on a.resto_id = b.resto_id and a.employee_email < b.employee_email
--   where a.resto_id = '<resto_id>';


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 98 dari 122 — wajah_geometri.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo - mencocokkan wajah dari bentuknya, tanpa model terlatih.
--
-- Jalankan SETELAH absensi_payroll.sql dan wajah_tidak_kembar.sql.
-- Aman diulang.
--
-- ── Kenapa bukan kosinus ─────────────────────────────────────────────
--
-- Sidik dari model terlatih adalah vektor abstrak, dan kemiripan
-- kosinus memang alat yang tepat untuknya.
--
-- Yang dikirim aplikasi sekarang bukan itu: ia deretan KOORDINATA titik
-- wajah yang sudah diluruskan dan diseragamkan skalanya. Kosinus atas
-- koordinat semacam itu mendekati 1 untuk siapa pun — karena semua
-- wajah memang berbentuk wajah, dan arah vektornya nyaris sama meski
-- orangnya berbeda. Yang dibandingkan berhenti berarti apa-apa, dan
-- semua orang lolos.
--
-- Yang benar jarak bentuknya: seberapa jauh tiap titik bergeser dari
-- titik pasangannya. Itu yang dihitung di bawah.
--
-- ── Ambangnya bisa disetel tanpa merilis APK ─────────────────────────
--
-- Angka di bawah ini tebakan awal yang belum diuji pada wajah
-- sungguhan. Keduanya sengaja berdiri sebagai fungsi tersendiri supaya
-- bisa disetel dari SQL Editor begitu terlihat kenyataannya — tanpa
-- membangun ulang aplikasi dan tanpa menunggu semua merchant
-- memperbaruinya.
--
-- Cara menyetelnya ada di bagian "Memeriksanya" di bawah.

begin;

-- Seberapa jauh pergeseran yang masih dianggap orang yang sama.
--
-- Satuannya jarak antarmata: 0,30 berarti pergeseran rata-rata sebesar
-- 30% jarak antarmata sudah dianggap orang lain.
create or replace function _skala_geo()
returns double precision language sql immutable as
$$ select 0.30::double precision $$;

-- Di bawah ini absennya DITOLAK.
create or replace function _ambang_geo()
returns double precision language sql immutable as
$$ select 0.60::double precision $$;

-- Di bawah ini absennya diterima tapi DITANDAI ragu, supaya atasannya
-- memeriksa fotonya.
--
-- Ada pita di antara "jelas orangnya" dan "jelas bukan" — dan menolak
-- semua yang jatuh di situ berarti mengunci orang dari pekerjaannya
-- karena cahaya pagi yang berbeda. Yang ragu dicatat, bukan ditolak.
create or replace function _ambang_geo_yakin()
returns double precision language sql immutable as
$$ select 0.72::double precision $$;

revoke all on function _skala_geo() from public, anon;
revoke all on function _ambang_geo() from public, anon;
revoke all on function _ambang_geo_yakin() from public, anon;

-- Kemiripan dua bentuk wajah, 0 sampai 1.
--
-- Akar rata-rata kuadrat pergeseran tiap titik, lalu dibalik jadi
-- kemiripan. Panjang yang berbeda berarti tidak sebanding sama sekali —
-- dijawab 0, bukan dipaksa dibandingkan sebagian.
create or replace function _mirip_geometri(
  a double precision[], b double precision[])
returns double precision
language sql
immutable
as $$
  select case
    when a is null or b is null
      or array_length(a, 1) is distinct from array_length(b, 1)
      or coalesce(array_length(a, 1), 0) = 0
      then 0
    else greatest(0, 1 - sqrt((
      select avg((x - y) * (x - y)) from unnest(a, b) as t(x, y)
    )) / _skala_geo())
  end;
$$;

-- Satu pintu untuk dua cara membandingkan.
--
-- Mana yang dipakai ditentukan nama modelnya, bukan ditebak dari isi
-- vektornya. Sidik dari dua cara berbeda tidak sebanding, dan
-- membandingkannya menghasilkan penolakan yang tidak bisa dijelaskan ke
-- orangnya.
create or replace function _mirip(
  a double precision[], b double precision[], p_model text)
returns double precision
language sql
immutable
as $$
  select case
    when coalesce(p_model, '') like 'geometri-%' then _mirip_geometri(a, b)
    else _mirip_wajah(a, b)
  end;
$$;

create or replace function _ambang(p_model text)
returns double precision
language sql
stable
as $$
  select case
    when coalesce(p_model, '') like 'geometri-%' then _ambang_geo()
    else _ambang_wajah()
  end;
$$;

revoke all on function _mirip(double precision[], double precision[], text)
  from public, anon;
revoke all on function _ambang(text) from public, anon;

commit;

-- ─────────────────────────────────────────────────────────────────────
-- Absen memakai cara yang sesuai modelnya
-- ─────────────────────────────────────────────────────────────────────

begin;

-- Ditandai saat kemiripannya jatuh di pita ragu-ragu.
--
-- Bukan penolakan, dan bukan pula dibiarkan lewat begitu saja: baris
-- yang ditandai muncul menonjol di layar Absensi Karyawan berikut foto
-- acuan dan foto absennya bersebelahan, supaya yang memutuskan gaji
-- bisa melihat sendiri dalam dua detik.
alter table attendance add column if not exists masuk_ragu boolean
  not null default false;
alter table attendance add column if not exists pulang_ragu boolean
  not null default false;

create or replace function _absen(
  p_resto_id uuid,
  p_embedding double precision[],
  p_lat double precision,
  p_lng double precision,
  p_foto_url text,
  p_pulang boolean)
returns table (jarak_m integer, skor double precision, waktu timestamptz)
language plpgsql
security definer
set search_path = public
as $fn$
declare
  v_email text := lower(coalesce(auth.jwt() ->> 'email', ''));
  v_resto record;
  v_setelan record;
  v_wajah record;
  v_skor double precision;
  v_ragu boolean;
  v_jarak double precision;
  v_peran text;
  v_wajib_dekat boolean;
  v_tanggal date := (now() at time zone 'Asia/Jakarta')::date;
  v_sekarang timestamptz := now();
begin
  if v_email = '' then
    raise exception 'Harus masuk dulu.';
  end if;

  if not is_resto_employee(p_resto_id,
       array['owner', 'admin', 'finance', 'kasir', 'chef']) then
    raise exception 'Kamu bukan karyawan merchant ini.';
  end if;

  select latitude, longitude, name into v_resto
  from restaurants where id = p_resto_id;

  if v_resto.latitude is null or v_resto.longitude is null then
    raise exception 'Titik lokasi merchant belum disetel. Minta Admin '
                    'menyetelnya di menu Profil Merchant dulu.';
  end if;

  if p_lat is null or p_lng is null then
    raise exception 'Lokasimu tidak terbaca. Nyalakan GPS lalu coba lagi.';
  end if;

  select * into v_setelan from payroll_settings where resto_id = p_resto_id;

  v_jarak := _jarak_meter(v_resto.latitude, v_resto.longitude, p_lat, p_lng);

  -- Admin dan Finance tidak diikat radius.
  --
  -- Radiusnya ada supaya kasir dan dapur benar-benar berada di merchant
  -- saat menyatakan dirinya masuk. Admin dan Finance sering tidak: satu
  -- kantor pusat bisa mengurus beberapa merchant sekaligus, dan
  -- mengikat mereka ke titik salah satu merchant berarti menyuruh
  -- mereka pergi ke sana tiap pagi untuk pekerjaan yang tidak dikerjakan
  -- di sana.
  --
  -- Titik GPS-nya TETAP dicatat. Yang dilepas cuma penolakannya, bukan
  -- pencatatannya — kalau suatu hari ada yang perlu ditelusuri, yang
  -- dibutuhkan justru titik itu.
  select e.role into v_peran
  from employees e
  where e.resto_id = p_resto_id and lower(e.email) = v_email
  limit 1;

  v_wajib_dekat := coalesce(v_peran, '') not in ('admin', 'finance');

  if v_wajib_dekat and v_jarak > coalesce(v_setelan.radius_absen_m, 150) then
    raise exception 'Kamu % meter dari %. Absen hanya bisa dalam radius % meter.',
      round(v_jarak), coalesce(v_resto.name, 'merchant'),
      coalesce(v_setelan.radius_absen_m, 150);
  end if;

  select * into v_wajah from employee_faces
  where resto_id = p_resto_id and lower(employee_email) = v_email;

  if v_wajah is null then
    raise exception 'Wajahmu belum terdaftar. Daftarkan dulu di menu Absensi.';
  end if;

  v_skor := _mirip(v_wajah.embedding, p_embedding, v_wajah.model);

  if v_skor < _ambang(v_wajah.model) then
    raise exception 'Wajahnya tidak cocok dengan yang terdaftar. '
                    'Hadapkan wajahmu lurus ke kamera dengan cahaya yang '
                    'cukup, lalu coba lagi.';
  end if;

  -- Diterima, tapi belum tentu meyakinkan.
  v_ragu := coalesce(v_wajah.model, '') like 'geometri-%'
            and v_skor < _ambang_geo_yakin();

  if p_pulang then
    update attendance
    set pulang_at = v_sekarang,
        pulang_lat = p_lat,
        pulang_lng = p_lng,
        pulang_jarak_m = round(v_jarak),
        pulang_skor = v_skor,
        pulang_ragu = v_ragu,
        pulang_foto_url = coalesce(p_foto_url, pulang_foto_url)
    where resto_id = p_resto_id
      and lower(employee_email) = v_email
      and tanggal = v_tanggal
      and masuk_at is not null;

    if not found then
      raise exception 'Belum ada absen masuk hari ini.';
    end if;
  else
    insert into attendance (
      resto_id, employee_email, tanggal, status,
      masuk_at, masuk_lat, masuk_lng, masuk_jarak_m, masuk_skor,
      masuk_ragu, masuk_foto_url)
    values (
      p_resto_id, v_email, v_tanggal, 'hadir',
      v_sekarang, p_lat, p_lng, round(v_jarak), v_skor, v_ragu, p_foto_url)
    on conflict (resto_id, employee_email, tanggal) do update
      set status = 'hadir',
          masuk_at = coalesce(attendance.masuk_at, excluded.masuk_at),
          masuk_lat = coalesce(attendance.masuk_lat, excluded.masuk_lat),
          masuk_lng = coalesce(attendance.masuk_lng, excluded.masuk_lng),
          masuk_jarak_m =
            coalesce(attendance.masuk_jarak_m, excluded.masuk_jarak_m),
          masuk_skor = coalesce(attendance.masuk_skor, excluded.masuk_skor),
          masuk_ragu = coalesce(attendance.masuk_ragu, excluded.masuk_ragu),
          masuk_foto_url =
            coalesce(attendance.masuk_foto_url, excluded.masuk_foto_url),
          potong_gaji = false,
          alasan = null;
  end if;

  return query select round(v_jarak)::integer, v_skor, v_sekarang;
end;
$fn$;

revoke all on function _absen(text, double precision[], double precision,
  double precision, text, boolean) from public, anon, authenticated;

commit;

-- ─────────────────────────────────────────────────────────────────────
-- Pendaftaran ikut memakai cara yang sesuai
-- ─────────────────────────────────────────────────────────────────────

begin;

create or replace function daftar_wajah(
  p_resto_id uuid,
  p_embedding double precision[],
  p_model text default 'geometri-mlkit-v1',
  p_foto_url text default null)
returns void
language plpgsql
security definer
set search_path = public
as $fn$
declare
  v_email text := auth.jwt() ->> 'email';
  v_model text := coalesce(p_model, 'geometri-mlkit-v1');
  v_kembar record;
begin
  if v_email is null then
    raise exception 'Harus masuk dulu.';
  end if;

  if not is_resto_employee(p_resto_id,
       array['owner', 'admin', 'finance', 'kasir', 'chef']) then
    raise exception 'Kamu bukan karyawan merchant ini.';
  end if;

  if p_embedding is null or array_length(p_embedding, 1) is null then
    raise exception 'Sidik wajahnya kosong. Ulangi pemindaian.';
  end if;

  if exists (select 1 from employee_faces
             where resto_id = p_resto_id
               and lower(employee_email) = lower(v_email)) then
    raise exception 'Wajahmu sudah terdaftar. Minta Owner atau Admin '
                    'mereset dulu kalau memang perlu didaftar ulang.';
  end if;

  -- Terlalu mirip dengan rekan satu merchant berarti salah satu dari
  -- dua hal, dan keduanya harus dihentikan di sini: wajah orang lain
  -- yang didaftarkan, atau cara pencocokan yang tidak membedakan siapa
  -- pun. Yang kedua adalah kegagalan paling berbahaya, karena ia tidak
  -- pernah membuat siapa pun mengeluh.
  select employee_email,
         _mirip(embedding, p_embedding, v_model) as skor
    into v_kembar
  from employee_faces
  where resto_id = p_resto_id and model = v_model
  order by _mirip(embedding, p_embedding, v_model) desc
  limit 1;

  if v_kembar.employee_email is not null
     and v_kembar.skor >= _ambang_kembar() then
    raise exception 'Wajah ini terlalu mirip dengan karyawan lain yang '
                    'sudah terdaftar. Minta Owner atau Admin memeriksanya.';
  end if;

  insert into employee_faces (
    resto_id, employee_email, embedding, model, foto_url)
  values (p_resto_id, lower(v_email), p_embedding, v_model, p_foto_url);
end;
$fn$;

revoke all on function daftar_wajah(text, double precision[], text, text)
  from public, anon;
grant execute on function daftar_wajah(text, double precision[], text, text)
  to authenticated;

-- Foto acuan yang terdaftar, untuk disandingkan dengan foto absennya.
--
-- Fungsi tersendiri karena `employee_faces` sengaja tidak punya satu pun
-- kebijakan SELECT: sidik yang bisa dibaca aplikasi adalah sidik yang
-- bisa dikirim balik sebagai hasil pemindaian. Yang dibuka di sini cuma
-- URL fotonya, dan cuma untuk yang memang memeriksa absensi.
drop function if exists foto_acuan_wajah(text);
create or replace function foto_acuan_wajah(p_resto_id uuid)
returns table (
  employee_email text,
  foto_url text,
  foto_base64 text,
  registered_at timestamptz)
language sql
stable
security definer
set search_path = public
as $$
  -- Keduanya dikembalikan, bukan salah satu.
  --
  -- Wajah yang didaftarkan sebelum gambar pindah ke base64 masih
  -- menunjuk ke berkas di Storage. Mengembalikan yang baru saja berarti
  -- foto acuan mereka berubah jadi kotak kosong — tepat di layar tempat
  -- seseorang memutuskan absen ini benar orangnya atau bukan.
  select f.employee_email, f.foto_url, f.foto_base64, f.registered_at
  from employee_faces f
  where f.resto_id = p_resto_id
    and (is_super_admin()
         or is_resto_employee(p_resto_id,
              array['owner', 'admin', 'finance', 'hr'])
         or lower(f.employee_email) = lower(coalesce(auth.jwt() ->> 'email', '')));
$$;

grant execute on function foto_acuan_wajah(text) to authenticated;

commit;

-- ─────────────────────────────────────────────────────────────────────
-- Memeriksanya, dan menyetel ambangnya
-- ─────────────────────────────────────────────────────────────────────
--
-- Angka ambang di atas belum diuji pada wajah sungguhan. Sesudah
-- beberapa hari absen berjalan, lihat sebarannya:
--
--   select round(masuk_skor::numeric, 2) as skor, count(*)
--   from attendance
--   where resto_id = '<resto_id>' and masuk_skor is not null
--   group by 1 order by 1;
--
-- Yang diharapkan: gumpalan tinggi di atas 0,75 (orangnya sendiri), dan
-- nyaris kosong di bawah 0,60.
--
--   - Banyak yang ditolak padahal orangnya benar → turunkan _ambang_geo()
--   - Ada yang lolos padahal bukan orangnya      → naikkan _ambang_geo()
--
-- Kemiripan antarkaryawan seharusnya jauh di bawah ambangnya. Yang
-- mendekati 1 untuk semua pasangan berarti caranya tidak membedakan
-- siapa pun, dan absensinya tidak membuktikan apa-apa:
--
--   select a.employee_email, b.employee_email,
--          round(_mirip(a.embedding, b.embedding, a.model)::numeric, 3)
--   from employee_faces a join employee_faces b
--     on a.resto_id = b.resto_id and a.employee_email < b.employee_email
--   where a.resto_id = '<resto_id>';


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 99 dari 122 — peran_karyawan.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo - daftar peran karyawan berdiri di satu tempat.
--
-- Jalankan SEBELUM wajah_facenet.sql, wajah_pratinjau.sql, peran_hr.sql,
-- dan hentikan_langganan.sql — keempatnya memanggil fungsi ini. Aman
-- diulang.
--
-- ── Kenapa berdiri sendiri ───────────────────────────────────────────
--
-- Fungsi-fungsi absensi menyebut daftar peran yang sama berulang kali:
-- _absen(), daftar_wajah(), cocokkan_wajah(), keadaan_langganan().
-- Diketik ulang di tiap tempat, menambah satu peran berarti menemukan
-- semuanya — dan yang terlewat tidak pernah berbunyi. Ia cuma berarti
-- peran baru itu tidak bisa absen, ketahuan berminggu-minggu kemudian
-- dari orangnya sendiri.
--
-- ── Kenapa berkasnya terpisah, bukan ikut peran_hr.sql ───────────────
--
-- Karena berkas yang mendefinisikannya harus berjalan LEBIH DULU
-- daripada semua yang memakainya, dan peran_hr.sql berdiri di tengah
-- urutan. Menaruhnya di sana membuat berkas sebelumnya memanggil
-- fungsi yang belum ada — galat yang saya buat sendiri, dan yang
-- menemukannya bukan tes melainkan orang yang menjalankan query-nya.

begin;

create or replace function peran_karyawan()
returns text[]
language sql
immutable
as $$
  select array['owner', 'admin', 'finance', 'kasir', 'chef', 'hr'];
$$;

revoke all on function peran_karyawan() from public, anon;
grant execute on function peran_karyawan() to authenticated;

commit;

-- ─────────────────────────────────────────────────────────────────────
-- Memeriksanya
-- ─────────────────────────────────────────────────────────────────────
--
--   select peran_karyawan();
--
-- Yang benar: enam peran, termasuk 'hr'.


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 100 dari 122 — wajah_facenet.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo - wajah dicocokkan dengan model terlatih, dan didaftarkan
-- hanya setelah orangnya menyetujuinya.
--
-- Jalankan SETELAH wajah_geometri.sql. Aman diulang.
--
-- ── Kenapa cara yang lama harus dibuang ──────────────────────────────
--
-- Cara sebelumnya membandingkan BENTUK wajah: titik kontur dari ML Kit,
-- diluruskan di garis mata dan diseragamkan skalanya. Angka ambangnya
-- saya pasang berdasarkan vektor buatan, bukan wajah sungguhan.
--
-- Begitu ada tiga wajah asli di basis data, ia terbantah seketika:
--
--   kaatatemanjajan  vs  kahfi.gamal22     0,8849
--   ethereumluther   vs  kahfi.gamal22     0,8646
--   ethereumluther   vs  kaatatemanjajan   0,8478
--
-- Tiga orang yang BERBEDA, semuanya jauh di atas ambang "yakin" 0,72 —
-- jadi mereka tidak cuma lolos, mereka lolos tanpa ditandai ragu. Dalam
-- satuan jarak antarmata, wajah mereka cuma berselisih 3-5%, kira-kira
-- sebesar goyangan kontur ML Kit antara dua foto orang yang SAMA di
-- cahaya yang berbeda.
--
-- Tidak ada celah yang bisa disetel di situ. Penyeragaman skalanya
-- membuang justru apa yang membedakan orang, dan yang tersisa cuma
-- "berbentuk wajah" — dan semua orang berbentuk wajah.
--
-- Yang menggantikannya FaceNet: model terlatih, 128 angka, dijalankan
-- di ponsel lewat TensorFlow Lite. Fotonya tidak ke mana-mana; yang
-- masuk model adalah piksel di RAM, yang keluar 128 angka.
--
-- ── Sidik lama tidak bisa dibandingkan dengan yang baru ──────────────
--
-- Dua cara yang berbeda menghasilkan angka yang tidak sebanding sama
-- sekali. Membandingkannya tetap mengeluarkan bilangan — dan bilangan
-- itulah yang paling berbahaya, karena ia terlihat seperti jawaban.
--
-- Jadi wajah yang terdaftar dengan cara lama DITOLAK di sini, berikut
-- pesan yang menyuruh mendaftar ulang. Bukan dibiarkan lewat.

begin;

-- ─────────────────────────────────────────────────────────────────────
-- Ambangnya
-- ─────────────────────────────────────────────────────────────────────
--
-- Angka 0,40 bukan tebakan: itu ambang kosinus yang dipakai aplikasi
-- asal modelnya sendiri setelah diuji. Sidik FaceNet TIDAK dinormalkan
-- panjangnya, jadi yang dipakai kosinus, bukan jarak Euclid.
--
-- Keduanya berdiri sebagai fungsi tersendiri supaya bisa disetel dari
-- SQL Editor begitu terlihat sebaran nyatanya — tanpa membangun ulang
-- aplikasi dan tanpa menunggu semua merchant memperbaruinya.

-- Di bawah ini absennya DITOLAK.
create or replace function _ambang_facenet()
returns double precision language sql immutable as
$$ select 0.40::double precision $$;

-- Di bawah ini diterima tapi DITANDAI ragu, supaya atasannya memeriksa
-- fotonya sendiri.
--
-- Ada pita di antara "jelas orangnya" dan "jelas bukan", dan menolak
-- semua yang jatuh di situ berarti mengunci orang dari pekerjaannya
-- karena cahaya pagi yang berbeda. Yang ragu dicatat, bukan ditolak.
create or replace function _ambang_facenet_yakin()
returns double precision language sql immutable as
$$ select 0.55::double precision $$;

-- Ambang "terlalu mirip dengan rekan" yang mengikuti modelnya.
--
-- Fungsi bernama BARU, bukan _ambang_kembar() dengan parameter tambahan.
-- `create or replace` dengan daftar parameter yang berbeda tidak menimpa
-- apa pun — ia membuat fungsi KEDUA dengan nama yang sama, dan mana
-- yang terpanggil kemudian bergantung pada pencocokan tipe.
create or replace function _ambang_kembar_model(p_model text)
returns double precision
language sql
stable
as $$
  select case
    when coalesce(p_model, '') like 'facenet-%' then 0.75::double precision
    else _ambang_kembar()
  end;
$$;

revoke all on function _ambang_facenet() from public, anon;
revoke all on function _ambang_facenet_yakin() from public, anon;
revoke all on function _ambang_kembar_model(text) from public, anon;

-- ─────────────────────────────────────────────────────────────────────
-- Satu pintu untuk memilih cara membandingkan
-- ─────────────────────────────────────────────────────────────────────

create or replace function _mirip(
  a double precision[], b double precision[], p_model text)
returns double precision
language sql
immutable
as $$
  select case
    when coalesce(p_model, '') like 'facenet-%' then _mirip_wajah(a, b)
    when coalesce(p_model, '') like 'geometri-%' then _mirip_geometri(a, b)
    else _mirip_wajah(a, b)
  end;
$$;

create or replace function _ambang(p_model text)
returns double precision
language sql
stable
as $$
  select case
    when coalesce(p_model, '') like 'facenet-%' then _ambang_facenet()
    when coalesce(p_model, '') like 'geometri-%' then _ambang_geo()
    else _ambang_wajah()
  end;
$$;

create or replace function _ambang_yakin(p_model text)
returns double precision
language sql
stable
as $$
  select case
    when coalesce(p_model, '') like 'facenet-%' then _ambang_facenet_yakin()
    when coalesce(p_model, '') like 'geometri-%' then _ambang_geo_yakin()
    else _ambang_wajah()
  end;
$$;

revoke all on function _mirip(double precision[], double precision[], text)
  from public, anon;
revoke all on function _ambang(text) from public, anon;
revoke all on function _ambang_yakin(text) from public, anon;

commit;

-- ─────────────────────────────────────────────────────────────────────
-- Persetujuan sebelum wajahnya didaftarkan
-- ─────────────────────────────────────────────────────────────────────
--
-- Wajah adalah data pribadi yang bersifat spesifik menurut UU 27/2022.
-- Mengambilnya tanpa persetujuan yang sah bukan cuma soal etika, dan
-- persetujuan yang sah berarti orangnya tahu untuk apa dipakai,
-- disimpan di mana, berapa lama, dan bagaimana mencabutnya.
--
-- Yang dicatat bukan cuma "sudah setuju", melainkan VERSI teks yang dia
-- setujui berikut waktunya. Kalau suatu hari syaratnya berubah, yang
-- pernah menyetujui teks lama tetap tercatat menyetujui teks lama —
-- dan tanpa versinya, catatan persetujuan tidak membuktikan apa pun
-- karena tidak ada yang tahu dia menyetujui apa.

begin;

alter table employee_faces
  add column if not exists setuju_versi text,
  add column if not exists setuju_at timestamptz;

commit;

-- ─────────────────────────────────────────────────────────────────────
-- Sidik dari cara yang lama dibuang
-- ─────────────────────────────────────────────────────────────────────
--
-- Bukan sekadar kebersihan. Sidik itu sudah tidak bisa dibandingkan
-- dengan apa pun — jadi ia data biometrik yang tersimpan tanpa satu pun
-- kegunaan, dan data semacam itu tidak boleh menganggur di basis data.
--
-- Membuangnya juga yang membuat orangnya BISA mendaftar ulang:
-- daftar_wajah() menolak siapa pun yang barisnya masih ada, dan tanpa
-- ini tiga orang terjebak di antara absen yang ditolak dan pendaftaran
-- yang ditolak.
--
-- Foto acuannya ikut hilang dari layar sampai mereka mendaftar ulang.
-- Berkasnya sendiri masih di penyimpanan, jadi tidak ada bukti sengketa
-- yang lenyap.

begin;

delete from employee_faces where model not like 'facenet-%';

commit;

-- ─────────────────────────────────────────────────────────────────────
-- Mendaftarkan wajah
-- ─────────────────────────────────────────────────────────────────────

begin;

-- Daftar parameternya bertambah satu, jadi yang lama dibuang lebih
-- dulu — lihat catatan di _ambang_kembar_model() di atas.
-- Dua-duanya dibuang, yang berparameter empat maupun yang lima.
--
-- Yang lima memang sudah bernama sama dan bertipe sama, tapi versi
-- terdahulunya punya nilai bawaan — dan `create or replace` MENOLAK
-- mencabut nilai bawaan dari fungsi yang sudah ada. Galatnya menyebut
-- DROP FUNCTION dengan jelas, tapi ia baru muncul saat berkas ini
-- dijalankan ulang, bukan saat pertama kali.
drop function if exists daftar_wajah(text, double precision[], text, text);
drop function if exists daftar_wajah(text, double precision[], text, text, text);

create or replace function daftar_wajah(
  p_resto_id uuid,
  p_embedding double precision[],
  -- Tidak satu pun berparameter bawaan, dan itu disengaja.
  --
  -- Postgres menuntutnya begitu parameter terakhir wajib: yang tanpa
  -- bawaan tidak boleh berdiri setelah yang punya bawaan.
  --
  -- Tapi bukan cuma menuruti aturan bahasanya. Bawaan di sini berarti
  -- panggilan berparameter empat punya tempat mendarat — dan tempat
  -- mendaratnya adalah versi lama yang tidak memeriksa persetujuan sama
  -- sekali. Aplikasi selalu mengirim kelimanya, jadi tidak ada yang
  -- hilang dengan mewajibkannya.
  p_model text,
  p_foto_url text,
  p_setuju_versi text)
returns void
language plpgsql
security definer
set search_path = public
as $fn$
declare
  v_email text := auth.jwt() ->> 'email';
  v_model text := coalesce(p_model, 'facenet-128-v1');
  v_kembar record;
begin
  if v_email is null then
    raise exception 'Harus masuk dulu.';
  end if;

  if not is_resto_employee(p_resto_id,
       peran_karyawan()) then
    raise exception 'Kamu bukan karyawan merchant ini.';
  end if;

  -- Persetujuannya diperiksa di SERVER, bukan cuma di layar.
  --
  -- Kotak centang di aplikasi menghalangi orang yang memakai aplikasi.
  -- Ia tidak menghalangi apa pun yang memanggil fungsi ini langsung —
  -- dan wajah yang masuk lewat jalan itu adalah wajah yang tersimpan
  -- tanpa ada yang pernah menyetujuinya.
  if coalesce(trim(p_setuju_versi), '') = '' then
    raise exception 'Pendaftaran wajah butuh persetujuanmu dulu. Baca '
                    'syarat penggunaan datanya lalu centang setuju.';
  end if;

  if p_embedding is null or array_length(p_embedding, 1) is null then
    raise exception 'Sidik wajahnya kosong. Ulangi pemindaian.';
  end if;

  if exists (select 1 from employee_faces
             where resto_id = p_resto_id
               and lower(employee_email) = lower(v_email)) then
    raise exception 'Wajahmu sudah terdaftar. Minta Owner atau Admin '
                    'mereset dulu kalau memang perlu didaftar ulang.';
  end if;

  -- Terlalu mirip dengan rekan satu merchant berarti salah satu dari
  -- dua hal, dan keduanya harus dihentikan di sini: wajah orang lain
  -- yang didaftarkan, atau cara pencocokan yang tidak membedakan siapa
  -- pun. Yang kedua adalah kegagalan paling berbahaya, karena ia tidak
  -- pernah membuat siapa pun mengeluh — persis yang terjadi pada cara
  -- lama, dan yang menemukannya bukan pemeriksaan ini melainkan seorang
  -- manusia yang menatap dua foto bersebelahan.
  --
  -- Hanya dibandingkan dengan sidik dari model yang SAMA. Sidik dari
  -- model berbeda tidak sebanding, dan membandingkannya menghasilkan
  -- penolakan yang tidak bisa dijelaskan ke orangnya.
  select employee_email,
         _mirip(embedding, p_embedding, v_model) as skor
    into v_kembar
  from employee_faces
  where resto_id = p_resto_id and model = v_model
  order by _mirip(embedding, p_embedding, v_model) desc
  limit 1;

  if v_kembar.employee_email is not null
     and v_kembar.skor >= _ambang_kembar_model(v_model) then
    raise exception 'Wajah ini terlalu mirip dengan karyawan lain yang '
                    'sudah terdaftar. Minta Owner atau Admin memeriksanya.';
  end if;

  insert into employee_faces (
    resto_id, employee_email, embedding, model, foto_base64,
    setuju_versi, setuju_at)
  values (p_resto_id, lower(v_email), p_embedding, v_model, p_foto_url,
          trim(p_setuju_versi), now());
end;
$fn$;

revoke all on function daftar_wajah(
  text, double precision[], text, text, text) from public, anon;
grant execute on function daftar_wajah(
  text, double precision[], text, text, text) to authenticated;

commit;

-- ─────────────────────────────────────────────────────────────────────
-- Absen menolak sidik yang tidak sebanding
-- ─────────────────────────────────────────────────────────────────────

begin;

-- Yang memanggil dibuang lebih dulu, baru yang dipanggil — dan
-- keduanya dibuang karena versi terdahulunya berparameter bawaan, yang
-- tidak bisa dicabut oleh `create or replace`.
drop function if exists absen_masuk(text, double precision[],
  double precision, double precision, text, text);
drop function if exists absen_pulang(text, double precision[],
  double precision, double precision, text, text);
drop function if exists _absen(text, double precision[], double precision,
  double precision, text, boolean, text);

create or replace function _absen(
  p_resto_id uuid,
  p_embedding double precision[],
  p_lat double precision,
  p_lng double precision,
  p_foto_url text,
  p_pulang boolean,
  -- TANPA nilai bawaan, dan itu disengaja.
  --
  -- Dengan `default null`, panggilan berparameter enam cocok ke DUA
  -- fungsi sekaligus — yang lama dan yang ini — dan Postgres menolaknya:
  -- "function _absen(...) is not unique". Yang kena bukan berkas ini
  -- melainkan absensi_payroll.sql yang dijalankan lebih dulu di bundel
  -- gabungan, jadi galatnya muncul jauh sebelum baris ini terbaca dan
  -- seluruh sisa bundelnya batal.
  p_model text)
returns table (jarak_m integer, skor double precision, waktu timestamptz)
language plpgsql
security definer
set search_path = public
as $fn$
declare
  v_email text := lower(coalesce(auth.jwt() ->> 'email', ''));
  v_resto record;
  v_setelan record;
  v_wajah record;
  v_skor double precision;
  v_ragu boolean;
  v_jarak double precision;
  v_peran text;
  v_wajib_dekat boolean;
  v_tanggal date := (now() at time zone 'Asia/Jakarta')::date;
  v_sekarang timestamptz := now();
begin
  if v_email = '' then
    raise exception 'Harus masuk dulu.';
  end if;

  if not is_resto_employee(p_resto_id,
       peran_karyawan()) then
    raise exception 'Kamu bukan karyawan merchant ini.';
  end if;

  select latitude, longitude, name into v_resto
  from restaurants where id = p_resto_id;

  if v_resto.latitude is null or v_resto.longitude is null then
    raise exception 'Titik lokasi merchant belum disetel. Minta Admin '
                    'menyetelnya di menu Profil Merchant dulu.';
  end if;

  if p_lat is null or p_lng is null then
    raise exception 'Lokasimu tidak terbaca. Nyalakan GPS lalu coba lagi.';
  end if;

  select * into v_setelan from payroll_settings where resto_id = p_resto_id;

  v_jarak := _jarak_meter(v_resto.latitude, v_resto.longitude, p_lat, p_lng);

  -- Admin dan Finance tidak diikat radius: satu kantor pusat bisa
  -- mengurus beberapa merchant, dan mengikat mereka ke titik salah
  -- satunya berarti menyuruh mereka pergi ke sana tiap pagi untuk
  -- pekerjaan yang tidak dikerjakan di sana. Titik GPS-nya TETAP
  -- dicatat; yang dilepas penolakannya, bukan pencatatannya.
  select e.role into v_peran
  from employees e
  where e.resto_id = p_resto_id and lower(e.email) = v_email
  limit 1;

  v_wajib_dekat := coalesce(v_peran, '') not in ('admin', 'finance');

  if v_wajib_dekat and v_jarak > coalesce(v_setelan.radius_absen_m, 150) then
    raise exception 'Kamu % meter dari %. Absen hanya bisa dalam radius % meter.',
      round(v_jarak), coalesce(v_resto.name, 'merchant'),
      coalesce(v_setelan.radius_absen_m, 150);
  end if;

  select * into v_wajah from employee_faces
  where resto_id = p_resto_id and lower(employee_email) = v_email;

  if v_wajah is null then
    raise exception 'Wajahmu belum terdaftar. Daftarkan dulu di menu Absensi.';
  end if;

  -- Sidik dari cara yang berbeda TIDAK dibandingkan.
  --
  -- Membandingkannya tetap mengeluarkan bilangan, dan bilangan itulah
  -- yang paling berbahaya: ia terlihat seperti jawaban. Yang wajahnya
  -- terdaftar dengan cara lama disuruh mendaftar ulang, bukan diadu
  -- dengan angka yang tidak berarti apa-apa.
  if p_model is not null and coalesce(v_wajah.model, '') <> p_model then
    raise exception 'Wajahmu terdaftar dengan cara pengenalan yang lama '
                    'dan tidak bisa dibandingkan dengan yang sekarang. '
                    'Minta Owner atau Admin mereset wajahmu lewat Kelola '
                    'Karyawan, lalu daftarkan ulang.';
  end if;

  v_skor := _mirip(v_wajah.embedding, p_embedding, v_wajah.model);

  if v_skor < _ambang(v_wajah.model) then
    raise exception 'Wajahnya tidak cocok dengan yang terdaftar. '
                    'Hadapkan wajahmu lurus ke kamera dengan cahaya yang '
                    'cukup, lalu coba lagi.';
  end if;

  -- Diterima, tapi belum tentu meyakinkan.
  v_ragu := v_skor < _ambang_yakin(v_wajah.model);

  if p_pulang then
    update attendance
    set pulang_at = v_sekarang,
        pulang_lat = p_lat,
        pulang_lng = p_lng,
        pulang_jarak_m = round(v_jarak),
        pulang_skor = v_skor,
        pulang_ragu = v_ragu,
        pulang_foto_base64 = coalesce(p_foto_url, pulang_foto_base64)
    where resto_id = p_resto_id
      and lower(employee_email) = v_email
      and tanggal = v_tanggal
      and masuk_at is not null;

    if not found then
      raise exception 'Belum ada absen masuk hari ini.';
    end if;
  else
    insert into attendance (
      resto_id, employee_email, tanggal, status,
      masuk_at, masuk_lat, masuk_lng, masuk_jarak_m, masuk_skor,
      masuk_ragu, masuk_foto_base64)
    values (
      p_resto_id, v_email, v_tanggal, 'hadir',
      v_sekarang, p_lat, p_lng, round(v_jarak), v_skor, v_ragu, p_foto_url)
    on conflict (resto_id, employee_email, tanggal) do update
      set status = 'hadir',
          masuk_at = coalesce(attendance.masuk_at, excluded.masuk_at),
          masuk_lat = coalesce(attendance.masuk_lat, excluded.masuk_lat),
          masuk_lng = coalesce(attendance.masuk_lng, excluded.masuk_lng),
          masuk_jarak_m =
            coalesce(attendance.masuk_jarak_m, excluded.masuk_jarak_m),
          masuk_skor = coalesce(attendance.masuk_skor, excluded.masuk_skor),
          masuk_ragu = coalesce(attendance.masuk_ragu, excluded.masuk_ragu),
          masuk_foto_base64 = coalesce(
              attendance.masuk_foto_base64, excluded.masuk_foto_base64),
          potong_gaji = false,
          alasan = null;
  end if;

  return query select round(v_jarak)::integer, v_skor, v_sekarang;
end;
$fn$;

revoke all on function _absen(text, double precision[], double precision,
  double precision, text, boolean, text) from public, anon, authenticated;

commit;

-- ─────────────────────────────────────────────────────────────────────
-- Pintu absennya meneruskan nama modelnya
-- ─────────────────────────────────────────────────────────────────────

begin;

-- Urutannya penting. Yang memanggil dibuang lebih dulu, baru yang
-- dipanggil: membuang _absen() lama selagi absen_masuk() lama masih
-- menyebutnya adalah galat ketergantungan, dan galat itu membatalkan
-- seluruh berkas ini di tengah jalan.
drop function if exists absen_masuk(text, double precision[],
  double precision, double precision, text);
drop function if exists absen_pulang(text, double precision[],
  double precision, double precision, text);

-- Yang berparameter lama dibuang: ia memanggil jalur tanpa pemeriksaan
-- model, dan jalan memutar yang tidak dipakai sebaiknya tidak tertinggal.
drop function if exists _absen(text, double precision[], double precision,
  double precision, text, boolean);

create or replace function absen_masuk(
  p_resto_id uuid,
  p_embedding double precision[],
  p_lat double precision,
  p_lng double precision,
  p_foto_url text,
  p_model text)
returns table (jarak_m integer, skor double precision, waktu timestamptz)
language sql
security definer
set search_path = public
as $$
  select * from _absen(p_resto_id, p_embedding, p_lat, p_lng,
                       p_foto_url, false, p_model);
$$;

create or replace function absen_pulang(
  p_resto_id uuid,
  p_embedding double precision[],
  p_lat double precision,
  p_lng double precision,
  p_foto_url text,
  p_model text)
returns table (jarak_m integer, skor double precision, waktu timestamptz)
language sql
security definer
set search_path = public
as $$
  select * from _absen(p_resto_id, p_embedding, p_lat, p_lng,
                       p_foto_url, true, p_model);
$$;

revoke all on function absen_masuk(text, double precision[], double precision,
  double precision, text, text) from public, anon;
revoke all on function absen_pulang(text, double precision[], double precision,
  double precision, text, text) from public, anon;
grant execute on function absen_masuk(text, double precision[], double precision,
  double precision, text, text) to authenticated;
grant execute on function absen_pulang(text, double precision[], double precision,
  double precision, text, text) to authenticated;

commit;

-- ─────────────────────────────────────────────────────────────────────
-- Memeriksanya
-- ─────────────────────────────────────────────────────────────────────
--
-- 1. Wajah yang masih memakai cara lama — semuanya harus didaftar ulang:
--
--      select resto_id, employee_email, model from employee_faces
--      where model not like 'facenet-%';
--
-- 2. Sesudah beberapa orang mendaftar ulang, kemiripan ANTARKARYAWAN
--    adalah ujian yang dulu gagal. Dengan FaceNet, angka orang yang
--    berbeda seharusnya jauh di bawah 0,40 — bukan 0,85 seperti dulu:
--
--      select a.employee_email, b.employee_email,
--             round(_mirip(a.embedding, b.embedding, a.model)::numeric, 3)
--      from employee_faces a join employee_faces b
--        on a.resto_id = b.resto_id and a.employee_email < b.employee_email
--      where a.model like 'facenet-%' and b.model like 'facenet-%';
--
--    Kalau angkanya masih tinggi, JANGAN naikkan ambangnya — berarti
--    ada yang keliru di sisi aplikasi, dan menaikkan ambang cuma
--    menyembunyikannya sampai ada yang absen atas nama orang lain.
--
-- 3. Sebaran skor absen orangnya sendiri:
--
--      select round(masuk_skor::numeric, 2) as skor, count(*)
--      from attendance where masuk_skor is not null group by 1 order by 1;
--
--    - Banyak yang ditolak padahal orangnya benar → turunkan _ambang_facenet()
--    - Ada yang lolos padahal bukan orangnya      → naikkan _ambang_facenet()
--
-- 4. Persetujuan tercatat berikut versinya:
--
--      select employee_email, setuju_versi, setuju_at from employee_faces;


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 101 dari 122 — wajah_pratinjau.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo - memeriksa wajahnya sebelum fotonya diunggah.
--
-- Jalankan SETELAH wajah_facenet.sql. Aman diulang.
--
-- ── Apa yang diperbaiki ──────────────────────────────────────────────
--
-- Urutan lamanya: pindai wajah, unggah fotonya, baru absen. Penolakan
-- datang di langkah ketiga — sesudah fotonya terlanjur naik.
--
-- Untuk yang absennya ditolak karena bukan orangnya, itu berarti foto
-- wajahnya sudah tersimpan di penyimpanan merchant padahal absennya
-- tidak pernah jadi. Untuk yang ditolak karena cahaya pagi, itu berarti
-- menunggu unggahan selesai cuma untuk dikabari harus mengulang.
--
-- Fungsi ini memindahkan penolakannya ke depan, sejajar dengan
-- pemeriksaan mata terpejam dan wajah miring yang memang sudah terjadi
-- di HP sebelum apa pun dikirim.
--
-- ── Kenapa tidak dicocokkan di HP saja ───────────────────────────────
--
-- Karena untuk mencocokkan di HP, HP harus memegang sidik wajah yang
-- terdaftar — dan sidik yang bisa diunduh aplikasi adalah sidik yang
-- bisa dikirim balik sebagai "hasil pemindaian". Absennya berhenti
-- membuktikan ada orang di depan kamera.
--
-- Itu sebabnya `employee_faces` sengaja tidak punya satu pun kebijakan
-- SELECT, dan itu tidak dilonggarkan di sini. Yang dikirim ke server
-- cuma 128 angka hasil pindaian, jauh lebih ringan daripada satu foto.
--
-- ── Kenapa jawabannya cuma ya atau tidak ─────────────────────────────
--
-- Skornya TIDAK dikembalikan, dan ini bukan kepelitan.
--
-- Fungsi yang menjawab "0,38" untuk satu tebakan dan "0,41" untuk
-- tebakan berikutnya adalah alat untuk menaiki bukit: siapa pun bisa
-- mengubah-ubah angkanya sedikit demi sedikit sambil melihat skornya
-- naik, sampai lolos tanpa pernah menghadap kamera. Yang menjawab "ya"
-- atau "tidak" tidak memberi arah untuk didaki.
--
-- ── Ini kenyamanan, bukan penjagaan ──────────────────────────────────
--
-- Yang menentukan sah tidaknya absen tetap pemeriksaan di dalam
-- _absen(). Fungsi ini boleh dilewati sepenuhnya oleh siapa pun yang
-- memanggil absen_masuk() langsung — dan tidak ada yang hilang kalau
-- dilewati, karena _absen() memeriksa hal yang sama sekali lagi.

begin;

create or replace function cocokkan_wajah(
  p_resto_id uuid,
  p_embedding double precision[],
  p_model text)
returns boolean
language plpgsql
stable
security definer
set search_path = public
as $fn$
declare
  v_email text := lower(coalesce(auth.jwt() ->> 'email', ''));
  v_wajah record;
begin
  if v_email = '' then
    raise exception 'Harus masuk dulu.';
  end if;

  if not is_resto_employee(p_resto_id,
       peran_karyawan()) then
    raise exception 'Kamu bukan karyawan merchant ini.';
  end if;

  if p_embedding is null or array_length(p_embedding, 1) is null then
    raise exception 'Sidik wajahnya kosong. Ulangi pemindaian.';
  end if;

  select * into v_wajah from employee_faces
  where resto_id = p_resto_id and lower(employee_email) = v_email;

  -- Belum terdaftar bukan urusan fungsi ini. Yang menjawabnya layar
  -- absensi, dan menjawabnya di sini cuma memindahkan pesan yang sama
  -- ke tempat yang lebih membingungkan.
  if v_wajah is null then
    return false;
  end if;

  if coalesce(v_wajah.model, '') <> coalesce(p_model, '') then
    return false;
  end if;

  return _mirip(v_wajah.embedding, p_embedding, v_wajah.model)
         >= _ambang(v_wajah.model);
end;
$fn$;

revoke all on function cocokkan_wajah(text, double precision[], text)
  from public, anon;
grant execute on function cocokkan_wajah(text, double precision[], text)
  to authenticated;

commit;

-- ─────────────────────────────────────────────────────────────────────
-- Memeriksanya
-- ─────────────────────────────────────────────────────────────────────
--
--   select proname, prorettype::regtype
--   from pg_proc where proname = 'cocokkan_wajah';
--
-- Yang benar: satu baris, dan tipe kembaliannya `boolean` — bukan
-- `double precision`. Kalau suatu hari ia berubah jadi mengembalikan
-- skor, bacalah lagi catatan "kenapa jawabannya cuma ya atau tidak" di
-- atas sebelum melanjutkan.


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 102 dari 122 — peran_hr.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo - peran HR.
--
-- Jalankan SETELAH peran_karyawan.sql. Aman diulang.
--
-- ── Apa yang ditambahkan ─────────────────────────────────────────────
--
-- Satu peran baru yang mengurus orang, bukan uang dan bukan dapur:
-- Kelola Karyawan, Absensi (miliknya sendiri), dan Absensi Karyawan.
--
-- ── Yang SENGAJA tidak diberikan ─────────────────────────────────────
--
-- HR tidak menyentuh gaji. Tidak `payroll_settings`, tidak
-- `employee_payroll`, tidak rekap payroll — itu tetap milik Owner dan
-- Finance.
--
-- Godaannya besar, karena absensi dan payroll memang berdampingan di
-- satu layar dan orang yang mengurus kehadiran terasa "seharusnya" juga
-- mengurus gaji. Tapi keduanya dipisah justru supaya yang mencatat
-- kehadiran bukan orang yang sama dengan yang menentukan bayarannya.
-- Memberi keduanya ke satu orang berarti dia bisa menandai seorang
-- rekan alpa lalu memotong gajinya, sendirian, tanpa satu pun mata
-- kedua.
--
-- Kalau suatu hari HR memang harus memegang payroll, itu keputusan
-- tersendiri yang pantas ditimbang lagi — bukan sesuatu yang ikut
-- terbawa karena berkas ini kebetulan mengubah daftar peran.
--
-- ── Kenapa daftarnya ditulis ulang, bukan ditambahi ──────────────────
--
-- Tiap kebijakan di bawah dibuang lalu dibuat ulang dengan daftar
-- lengkapnya. Menambahkan peran ke policy yang sudah ada tidak bisa
-- dilakukan sepotong di Postgres, dan menulis setengahnya menghasilkan
-- kebijakan yang kehilangan peran lama — yang berarti Admin kehilangan
-- aksesnya diam-diam pada hari berkas ini dijalankan.

begin;

-- ─────────────────────────────────────────────────────────────────────
-- 1. 'hr' jadi peran yang sah
-- ─────────────────────────────────────────────────────────────────────

alter table employees drop constraint if exists employees_role_check;
alter table employees add constraint employees_role_check
  check (role in ('admin', 'kasir', 'chef', 'super_admin', 'finance',
                 'owner', 'hr'));

commit;

-- ─────────────────────────────────────────────────────────────────────
-- 2. Kelola Karyawan
-- ─────────────────────────────────────────────────────────────────────

begin;

drop policy if exists "employees: read own, resto admin, or super_admin"
  on employees;
create policy "employees: read own, resto admin, or super_admin" on employees
  for select using (
    email = auth.jwt() ->> 'email'
    or is_super_admin()
    or (resto_id is not null
        and is_resto_employee(resto_id, array['admin', 'hr']))
  );

drop policy if exists "employees: admin or super_admin insert" on employees;
create policy "employees: admin or super_admin insert" on employees
  for insert with check (
    is_super_admin()
    or (resto_id is not null
        and is_resto_employee(resto_id, array['admin', 'hr']))
  );

drop policy if exists "employees: admin or super_admin update" on employees;
create policy "employees: admin or super_admin update" on employees
  for update using (
    is_super_admin()
    or (resto_id is not null
        and is_resto_employee(resto_id, array['admin', 'hr']))
  );

drop policy if exists "employees: admin or super_admin delete" on employees;
create policy "employees: admin or super_admin delete" on employees
  for delete using (
    is_super_admin()
    or (resto_id is not null
        and is_resto_employee(resto_id, array['admin', 'hr']))
  );

commit;

-- ─────────────────────────────────────────────────────────────────────
-- 3. Absensi karyawan
-- ─────────────────────────────────────────────────────────────────────

begin;

drop policy if exists "attendance: read" on attendance;
create policy "attendance: read" on attendance
  for select using (
    is_super_admin()
    or lower(employee_email) = lower(coalesce(auth.jwt() ->> 'email', ''))
    or is_resto_employee(resto_id, array['owner', 'admin', 'finance', 'hr'])
  );

drop policy if exists "attendance: atasan ubah" on attendance;
create policy "attendance: atasan ubah" on attendance
  for update using (
    is_super_admin()
    or is_resto_employee(resto_id, array['owner', 'admin', 'finance', 'hr'])
  );

-- Setelan absensi ikut terbaca: radiusnya dipakai layar absensi untuk
-- menjelaskan kenapa seseorang ditolak, dan tanggal gajiannya menentukan
-- periode mana yang ditampilkan di Absensi Karyawan.
drop policy if exists "payroll_settings: baca" on payroll_settings;
create policy "payroll_settings: baca" on payroll_settings
  for select using (
    is_super_admin()
    or is_resto_employee(resto_id,
         array['owner', 'admin', 'finance', 'kasir', 'chef', 'hr'])
  );

commit;

-- ─────────────────────────────────────────────────────────────────────
-- 4. Foto absensi
-- ─────────────────────────────────────────────────────────────────────

begin;

drop policy if exists "absensi: baca atasan" on storage.objects;
create policy "absensi: baca atasan" on storage.objects
  for select using (
    bucket_id = 'absensi'
    and (
      (public.is_super_admin()
        and (storage.foldername(name))[2] = 'langganan')
      or public.is_resto_employee((storage.foldername(name))[1],
           array['owner', 'admin', 'finance', 'hr'])
    )
  );

-- HR ikut menaruh berkas, karena dia juga absen seperti karyawan lain.
drop policy if exists "absensi: tulis karyawan" on storage.objects;
create policy "absensi: tulis karyawan" on storage.objects
  for insert with check (
    bucket_id = 'absensi'
    and public.is_resto_employee((storage.foldername(name))[1],
          array['owner', 'admin', 'finance', 'kasir', 'chef', 'hr'])
  );

drop policy if exists "absensi: ubah karyawan" on storage.objects;
create policy "absensi: ubah karyawan" on storage.objects
  for update using (
    bucket_id = 'absensi'
    and public.is_resto_employee((storage.foldername(name))[1],
          array['owner', 'admin', 'finance', 'kasir', 'chef', 'hr'])
  );

commit;

-- ─────────────────────────────────────────────────────────────────────
-- 5. HR ikut absen, dan ikut mereset wajah
-- ─────────────────────────────────────────────────────────────────────

begin;

-- Daftar peran di dalam fungsi-fungsi absensi ditulis ulang. Yang
-- diubah cuma daftarnya; sisanya persis seperti di wajah_facenet.sql
-- dan wajah_pratinjau.sql.
create or replace function reset_wajah(p_resto_id uuid, p_email text)
returns void
language plpgsql
security definer
set search_path = public
as $fn$
begin
  -- Yang boleh menghapus wajah orang lain: yang memang mengurus orang.
  --
  -- Wajah yang bisa direset siapa saja adalah wajah yang bisa
  -- dipindahkan diam-diam ke orang lain — dan sesudah dipindahkan,
  -- absennya tetap terlihat sah.
  if not (is_super_admin()
          or is_resto_employee(p_resto_id,
               array['owner', 'admin', 'finance', 'hr'])) then
    raise exception 'Cuma Owner, Admin, Finance, atau HR yang bisa '
                    'mereset wajah karyawan.';
  end if;

  -- Hitungannya dibawa ke baris berikutnya lewat tabel terpisah supaya
  -- tidak hilang saat barisnya dihapus. Reset yang sering pada satu
  -- orang adalah pola yang pantas dilihat.
  insert into employee_face_resets (resto_id, employee_email, oleh)
  values (p_resto_id, lower(p_email), auth.jwt() ->> 'email');

  delete from employee_faces
  where resto_id = p_resto_id and lower(employee_email) = lower(p_email);
end;
$fn$;

revoke all on function reset_wajah(text, text) from public, anon;
grant execute on function reset_wajah(text, text) to authenticated;

commit;

-- ─────────────────────────────────────────────────────────────────────
-- 6. Foto acuan ikut terbuka untuk HR
-- ─────────────────────────────────────────────────────────────────────
--
-- Definisinya SENGAJA tidak di sini lagi.
--
-- Bagian ini dulu menyatakan ulang `foto_acuan_wajah` hanya untuk
-- menambahkan 'hr' ke daftar perannya. `supabase/wajah_geometri.sql`
-- sudah memuat 'hr' DAN kolom `foto_base64` yang menyusul sesudahnya —
-- jadi salinan di sini bukan cuma berlebih, ia lebih tua.
--
-- Dan ia berjalan SESUDAH wajah_geometri.sql dalam urutan
-- `scripts/gabung_sql.sh`. Artinya pasang-baru akan berhenti di sini:
-- `create or replace` tidak bisa mengubah bentuk kembalian, dan
-- kembalian di sini kehilangan satu kolom. Yang sudah terpasang tidak
-- terpengaruh — galatnya cuma menunggu orang pertama yang memasang dari
-- nol.
--
-- Pemilik sahnya `supabase/wajah_geometri.sql`. Haknya tetap diberikan
-- di sini karena di sinilah peran HR dibahas.

begin;

grant execute on function foto_acuan_wajah(text) to authenticated;

commit;

-- ─────────────────────────────────────────────────────────────────────
-- Memeriksanya
-- ─────────────────────────────────────────────────────────────────────
--
-- 1. 'hr' sah sebagai peran:
--
--      select pg_get_constraintdef(oid) from pg_constraint
--      where conname = 'employees_role_check';
--
-- 2. HR ada di empat kebijakan employees, dua kebijakan attendance, dan
--    tiga kebijakan ember absensi:
--
--      select tablename, policyname, cmd
--      from pg_policies
--      where coalesce(qual, with_check) like '%hr%'
--      order by tablename, cmd;
--
-- 3. HR TIDAK ada di payroll. Yang keluar harus kosong:
--
--      select policyname from pg_policies
--      where tablename in ('employee_payroll')
--        and coalesce(qual, with_check) like '%''hr''%';


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 103 dari 122 — hentikan_langganan.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo - berhenti berlangganan, dan aturan kunci yang baru.
--
-- Jalankan SETELAH peran_hr.sql. Aman diulang.
--
-- ── Dua hal, dan keduanya soal kapan aplikasinya boleh dipakai ──────
--
-- 1. Merchant bisa menyatakan berhenti berlangganan sendiri, dan
--    penghentiannya BERLAKU DI TANGGAL TAGIHAN BERIKUTNYA — bukan
--    seketika. Yang sudah membayar bulan ini berhak memakai bulan ini;
--    mematikannya di detik dia menekan tombol berarti menjual sebulan
--    lalu mengambil sisanya kembali.
--
-- 2. Aplikasinya hanya bisa dipakai kalau merchant sedang mencoba atau
--    sedang berlangganan. Di luar itu — belum pernah disetel, masa
--    percobaannya habis, atau langganannya sudah lewat tanggal berhenti
--    — terkunci.
--
-- ── Yang berubah arahnya ─────────────────────────────────────────────
--
-- Sebelumnya merchant yang tidak pernah disentuh KaataGo Admin berjalan
-- apa adanya: tanpa paket, tanpa percobaan, tanpa kunci. Itu memang
-- disengaja waktu itu — supaya merchant lama tidak tiba-tiba mati pada
-- hari fitur paket dipasang.
--
-- Sekarang aturannya dibalik: tidak ada paket berarti tidak ada akses.
-- Sebelum menjalankan berkas ini, hitung siapa yang kena:
--
--   select r.id, r.name,
--          (select count(*) from employees e
--            where e.resto_id = r.id and e.active) as karyawan_aktif
--   from restaurants r
--   left join resto_billing b on b.resto_id = r.id
--   where b.paket is null and b.trial_until is null;
--
-- Yang punya karyawan aktif di daftar itu akan kehilangan aksesnya
-- begitu berkas ini dijalankan. Beri mereka percobaan dulu.

begin;

-- ─────────────────────────────────────────────────────────────────────
-- 1. Kolom penghentian
-- ─────────────────────────────────────────────────────────────────────
--
-- Dua kolom, bukan satu bendera.
--
-- `dihentikan_at` menjawab kapan dia memutuskannya, `aktif_sampai`
-- menjawab sampai kapan dia masih boleh memakai. Satu bendera "berhenti"
-- saja memaksa tanggalnya dihitung ulang tiap kali ditanya — dan
-- hitungan yang diulang di beberapa tempat akan berbeda di salah
-- satunya, biasanya pada bulan yang tanggal tagihnya tidak ada.

alter table resto_billing
  add column if not exists dihentikan_at timestamptz,
  add column if not exists aktif_sampai date,
  add column if not exists alasan_berhenti text;

commit;

-- ─────────────────────────────────────────────────────────────────────
-- 2. Menghentikan langganan
-- ─────────────────────────────────────────────────────────────────────

begin;

create or replace function hentikan_langganan(
  p_resto_id uuid,
  p_alasan text)
returns date
language plpgsql
security definer
set search_path = public
as $fn$
declare
  v_b record;
  v_hari integer;
  -- Tanggal di dalam bulannya, sebagai ANGKA.
  --
  -- Variabel tersendiri, bukan menumpang v_sampai. Versi sebelumnya
  -- menaruh angka hari ke dalam v_sampai yang bertipe date — Postgres
  -- mencoba mengubah "10" jadi tanggal dan menolaknya dengan "invalid
  -- input syntax for type date". Setiap merchant yang tanggal tagihnya
  -- bukan tanggal 1 gagal berhenti berlangganan, dan pesannya tidak
  -- menyebut-nyebut langganan sama sekali.
  v_tgl integer;
  v_bulan date;
  v_ini date := (now() at time zone 'Asia/Jakarta')::date;
  v_sampai date;
begin
  -- Hanya Owner dan Finance.
  --
  -- Berhenti berlangganan adalah keputusan belanja, dan yang paling
  -- terkena adalah orang-orang yang tidak menekan tombolnya: kasir yang
  -- besok tidak bisa membuka shift, dapur yang berhenti menerima
  -- pesanan. Kasir yang bisa menekannya sendiri adalah kasir yang bisa
  -- mematikan restonya karena salah tekan.
  if not is_resto_employee(p_resto_id, array['owner', 'finance']) then
    raise exception 'Cuma Owner dan Finance yang bisa menghentikan '
                    'langganan.';
  end if;

  select * into v_b from resto_billing where resto_id = p_resto_id;

  if v_b is null or v_b.paket is null then
    raise exception 'Merchant ini sedang tidak berlangganan.';
  end if;

  if v_b.dihentikan_at is not null then
    raise exception 'Langganannya sudah dihentikan, berlaku % .',
      to_char(v_b.aktif_sampai, 'DD Mon YYYY');
  end if;

  -- Berlaku di tanggal tagihan BERIKUTNYA.
  --
  -- Kalau tanggal tagihnya bulan ini belum lewat, itulah batasnya;
  -- kalau sudah lewat, bulan depan. Tanggal 29-31 di bulan yang lebih
  -- pendek jatuh di hari terakhirnya, sama seperti penagihannya
  -- sendiri — dua aturan tanggal yang berbeda untuk satu siklus adalah
  -- selisih yang baru ketahuan dari orang yang merasa dikunci kecepatan
  -- sehari.
  v_hari := coalesce(v_b.billing_day, 1);

  v_tgl := least(
    v_hari,
    extract(day from (date_trunc('month', v_ini)
                      + interval '1 month - 1 day'))::integer
  );
  v_sampai := date_trunc('month', v_ini)::date + (v_tgl - 1);

  if v_sampai <= v_ini then
    v_bulan := (date_trunc('month', v_ini) + interval '1 month')::date;
    v_tgl := least(
      v_hari,
      extract(day from (date_trunc('month', v_bulan)
                        + interval '1 month - 1 day'))::integer
    );
    v_sampai := v_bulan + (v_tgl - 1);
  end if;

  update resto_billing
  set dihentikan_at = now(),
      aktif_sampai = v_sampai,
      alasan_berhenti = nullif(trim(coalesce(p_alasan, '')), ''),
      updated_at = now()
  where resto_id = p_resto_id;

  return v_sampai;
end;
$fn$;

revoke all on function hentikan_langganan(text, text) from public, anon;
grant execute on function hentikan_langganan(text, text) to authenticated;

-- Membatalkan penghentian, selama tanggalnya belum lewat.
--
-- Ada karena keputusan berhenti sering dibuat saat kesal lalu ditarik
-- kembali keesokan harinya — dan tanpa jalan pulang, yang tersisa cuma
-- menghubungi KaataGo dan menunggu seseorang membetulkannya dari sisi
-- sana.
create or replace function lanjutkan_langganan(p_resto_id uuid)
returns void
language plpgsql
security definer
set search_path = public
as $fn$
declare
  v_b record;
begin
  if not is_resto_employee(p_resto_id, array['owner', 'finance']) then
    raise exception 'Cuma Owner dan Finance yang bisa melanjutkan '
                    'langganan.';
  end if;

  select * into v_b from resto_billing where resto_id = p_resto_id;

  if v_b is null or v_b.dihentikan_at is null then
    raise exception 'Langganannya memang sedang tidak dihentikan.';
  end if;

  if v_b.aktif_sampai < (now() at time zone 'Asia/Jakarta')::date then
    raise exception 'Masa aktifnya sudah lewat. Ajukan langganan baru '
                    'lewat menu Paket Langganan.';
  end if;

  update resto_billing
  set dihentikan_at = null,
      aktif_sampai = null,
      alasan_berhenti = null,
      updated_at = now()
  where resto_id = p_resto_id;
end;
$fn$;

revoke all on function lanjutkan_langganan(text) from public, anon;
grant execute on function lanjutkan_langganan(text) to authenticated;

commit;

-- ─────────────────────────────────────────────────────────────────────
-- 3. Aturan kunci yang baru
-- ─────────────────────────────────────────────────────────────────────

begin;

drop function if exists keadaan_langganan(text);

create or replace function keadaan_langganan(p_resto_id uuid)
returns table (
  paket text,
  nama_paket text,
  harga bigint,
  trial_until date,
  trial_days integer,
  trial_paket text,
  sisa_hari integer,
  dalam_percobaan boolean,
  percobaan_habis boolean,
  status_pengajuan text,
  alasan_tolak text,
  terkunci_paket boolean,
  dihentikan boolean,
  aktif_sampai date,
  alasan_berhenti text
)
language sql
stable
security definer
set search_path = public
as $$
  with boleh as (
    select is_super_admin()
        or is_resto_employee(p_resto_id, peran_karyawan()) as ya
  ),
  s as (
    select * from resto_billing where resto_id = p_resto_id
  ),
  r as (
    select status, alasan_tolak
    from subscription_requests
    where resto_id = p_resto_id
    order by diajukan_at desc
    limit 1
  ),
  hari as (
    select (now() at time zone 'Asia/Jakarta')::date as ini
  ),
  hitung as (
    select
      h.ini,
      s.*,
      -- Sedang mencoba.
      coalesce(s.paket is null and s.trial_until is not null
               and h.ini <= s.trial_until, false) as v_coba,
      -- Berlangganan dan masih dalam masa aktifnya.
      coalesce(s.paket is not null
               and (s.aktif_sampai is null or h.ini <= s.aktif_sampai),
               false) as v_langganan
    from hari h left join s on true
  )
  select
    c.paket,
    p.nama,
    coalesce(p.harga_bulanan, c.monthly_price, 0),
    c.trial_until,
    c.trial_days,
    case when c.trial_until is not null
         then coalesce(c.trial_paket, 'premium') end,
    (c.trial_until - c.ini)::integer,
    c.v_coba,
    coalesce(c.paket is null and c.trial_until is not null
             and c.ini > c.trial_until, false),
    r.status,
    case when r.status = 'ditolak' then r.alasan_tolak end,
    -- TERKUNCI kalau bukan keduanya.
    --
    -- Baris yang tidak ada sama sekali ikut terkunci: `c.v_coba` dan
    -- `c.v_langganan` keduanya false di situ, dan merchant tanpa baris
    -- billing memang merchant yang belum pernah diberi apa pun.
    not (coalesce(c.v_coba, false) or coalesce(c.v_langganan, false)),
    c.dihentikan_at is not null,
    c.aktif_sampai,
    c.alasan_berhenti
  from hitung c
  cross join boleh b
  left join paket_langganan p on p.kode = c.paket
  left join r on true
  where b.ya;
$$;

grant execute on function keadaan_langganan(text) to authenticated;

commit;

-- ─────────────────────────────────────────────────────────────────────
-- 4. KaataGo Admin melihat siapa yang berhenti
-- ─────────────────────────────────────────────────────────────────────

begin;

drop function if exists keadaan_langganan_semua();

create or replace function keadaan_langganan_semua()
returns table (
  resto_id uuid,
  paket text,
  trial_until date,
  trial_days integer,
  trial_paket text,
  sisa_hari integer,
  dalam_percobaan boolean,
  percobaan_habis boolean,
  status_pengajuan text,
  dihentikan boolean,
  aktif_sampai date,
  alasan_berhenti text
)
language sql
stable
security definer
set search_path = public
as $$
  with hari as (
    select (now() at time zone 'Asia/Jakarta')::date as ini
  )
  select
    b.resto_id,
    b.paket,
    b.trial_until,
    b.trial_days,
    case when b.trial_until is not null
         then coalesce(b.trial_paket, 'premium') end,
    (b.trial_until - h.ini)::integer,
    coalesce(b.paket is null and b.trial_until is not null
             and h.ini <= b.trial_until, false),
    coalesce(b.paket is null and b.trial_until is not null
             and h.ini > b.trial_until, false),
    (select status from subscription_requests r
      where r.resto_id = b.resto_id
      order by r.diajukan_at desc limit 1),
    b.dihentikan_at is not null,
    b.aktif_sampai,
    b.alasan_berhenti
  from resto_billing b
  cross join hari h
  where is_super_admin();
$$;

grant execute on function keadaan_langganan_semua() to authenticated;

commit;

-- ─────────────────────────────────────────────────────────────────────
-- 5. Paket yang disetujui menghapus penghentian sebelumnya
-- ─────────────────────────────────────────────────────────────────────
--
-- Tanpa ini, merchant yang berhenti lalu berlangganan lagi tetap
-- membawa tanggal berhentinya yang lama — dan aplikasinya mati di
-- tanggal itu meski dia baru saja membayar.

begin;

create or replace function _bersihkan_penghentian()
returns trigger
language plpgsql
as $fn$
begin
  if new.paket is not null and new.paket is distinct from old.paket then
    new.dihentikan_at := null;
    new.aktif_sampai := null;
    new.alasan_berhenti := null;
  end if;
  return new;
end;
$fn$;

drop trigger if exists trg_bersihkan_penghentian on resto_billing;
create trigger trg_bersihkan_penghentian
  before update on resto_billing
  for each row execute function _bersihkan_penghentian();

commit;

-- ─────────────────────────────────────────────────────────────────────
-- Memeriksanya
-- ─────────────────────────────────────────────────────────────────────
--
--   select resto_id, paket, trial_until, dihentikan_at, aktif_sampai
--   from resto_billing order by resto_id;
--
--   select * from keadaan_langganan_semua() where dihentikan;
--
-- Dan yang paling penting — siapa yang sekarang terkunci:
--
--   select r.id, r.name from restaurants r
--   join resto_billing b on b.resto_id = r.id
--   where not (
--     (b.paket is null and b.trial_until is not null
--       and (now() at time zone 'Asia/Jakarta')::date <= b.trial_until)
--     or (b.paket is not null and (b.aktif_sampai is null
--       or (now() at time zone 'Asia/Jakarta')::date <= b.aktif_sampai))
--   );


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 104 dari 122 — setelan_platform.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo - setelan milik KaataGo sendiri, bukan milik merchant.
--
-- Jalankan kapan saja. Aman diulang.
--
-- ── Untuk apa ────────────────────────────────────────────────────────
--
-- Tautan situs KaataGo di layar Tentang KaataGo dulu ditulis mati di
-- dalam APK. Mengganti alamatnya — pindah domain, pindah hosting —
-- berarti merilis APK baru, dan HP yang belum memperbarui tetap
-- membuka alamat lama selamanya. Justru HP-HP itulah yang paling perlu
-- diarahkan ke tempat yang benar.
--
-- ── Kenapa bukan tabel `settings` ────────────────────────────────────
--
-- `settings` adalah setelan pembayaran PER MERCHANT — satu baris per
-- resto, dijaga Admin dan Finance resto itu. Tautan situs KaataGo bukan
-- milik merchant mana pun, dan menaruhnya di sana berarti memilih satu
-- resto secara acak untuk menampungnya.
--
-- ── Siapa yang boleh apa ─────────────────────────────────────────────
--
-- Baca: siapa pun, termasuk yang belum login. Layar Tentang KaataGo
-- bisa dibuka dari halaman login, dan yang membukanya sering justru
-- orang yang belum punya akun.
--
-- Ubah: KaataGo Admin saja. Tautan yang bisa diubah merchant adalah
-- tautan yang bisa diarahkan ke halaman palsu yang meminta kata sandi —
-- dari dalam aplikasi resmi, dengan kepercayaan penuh pembacanya.

begin;

create table if not exists setelan_platform (
  kunci text primary key,
  nilai text not null,
  updated_at timestamptz not null default now(),
  updated_by text
);

-- Tautan harus https.
--
-- Diperiksa di basis data, bukan cuma di layar editornya: tautan
-- `http://` atau `javascript:` yang lolos ke sini dibuka apa adanya oleh
-- setiap HP yang membaca layar Tentang.
alter table setelan_platform drop constraint if exists setelan_platform_tautan_https;
alter table setelan_platform add constraint setelan_platform_tautan_https
  check (kunci not like 'tautan_%' or nilai ~ '^https://[^\s]+$');

alter table setelan_platform enable row level security;

drop policy if exists "setelan_platform: baca" on setelan_platform;
create policy "setelan_platform: baca" on setelan_platform
  for select using (true);

drop policy if exists "setelan_platform: super admin ubah" on setelan_platform;
create policy "setelan_platform: super admin ubah" on setelan_platform
  for all using (is_super_admin()) with check (is_super_admin());

grant select on setelan_platform to anon, authenticated;
grant insert, update, delete on setelan_platform to authenticated;

-- Nilai awalnya alamat yang sekarang tertulis di APK, supaya memasang
-- berkas ini tidak mengubah apa pun yang dilihat orang.
--
-- ⚠ `do nothing`, jadi ini HANYA berlaku untuk pasang-baru.
--
-- Basis data yang sudah punya barisnya tetap memegang nilai lamanya —
-- dan itu memang disengaja: nilai itu bisa diubah KaataGo Admin lewat
-- Setelan Platform, dan berkas migrasi tidak boleh menimpa pilihan
-- orang hanya karena ia dijalankan ulang.
--
-- Akibatnya, saat pindah ke kaatago.app nanti, mengubah berkas ini
-- TIDAK cukup. Perlu satu perintah terpisah:
--
--   update setelan_platform
--   set nilai = 'https://kaatago.app/KaataGo-LandingPage/'
--   where kunci = 'tautan_situs';
--
-- Atau diubah dari Superadmin → Setelan Platform, yang justru alasan
-- nilai ini diparameterisasi sejak awal.
insert into setelan_platform (kunci, nilai)
values ('tautan_situs', 'https://bujejuki-spec.github.io/KaataGo-LandingPage/')
on conflict (kunci) do nothing;

commit;

-- ─────────────────────────────────────────────────────────────────────
-- Memeriksanya
-- ─────────────────────────────────────────────────────────────────────
--
--   select * from setelan_platform;
--
-- Dan dari luar, sebagai pengunjung yang belum login:
--
--   curl -s 'https://rqxuwcylaackdoojjycv.supabase.co/rest/v1/setelan_platform?kunci=eq.tautan_situs' \
--     -H 'apikey: <anon key>'


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 105 dari 122 — bukti_bayar_qris_statis.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo - pelanggan membayar QRIS Statis dari HP-nya sendiri.
--
-- Jalankan kapan saja. Aman diulang.
--
-- ── Apa yang berubah ─────────────────────────────────────────────────
--
-- Sebelumnya QRIS Statis diperlakukan sama persis dengan tunai: pesanan
-- masuk, lalu pelanggan disuruh ke meja kasir. Padahal justru QRIS yang
-- paling tidak perlu ke kasir — QR-nya bisa dipindai dari HP sendiri,
-- dan buktinya ada di HP itu juga.
--
-- Sekarang pelanggan melihat QR merchant di layarnya, membayar, lalu
-- mengunggah bukti transfernya. Yang memastikan tetap kasir, karena QR
-- statis tidak membawa nominal dan tidak ada kabar apa pun yang datang
-- dari penyedia pembayaran.
--
-- ── Kenapa fungsi, bukan melonggarkan kebijakan `orders` ─────────────
--
-- UPDATE pada `orders` menuntut karyawan resto. Pelanggan — apalagi tamu
-- yang tidak login — tidak termasuk, dan memang tidak boleh: tabel itu
-- juga memuat status dapur, total, dan diskon. Melonggarkannya supaya
-- satu kolom bisa diisi berarti membuka seluruh barisnya.
--
-- Fungsi di bawah hanya menyentuh satu kolom, dan hanya untuk pesanan
-- yang memang sedang menunggu dibayar lewat QRIS Statis.

begin;

alter table orders add column if not exists bukti_bayar_url text;

commit;

-- ─────────────────────────────────────────────────────────────────────
-- Melampirkan bukti — PINDAH ke gambar_base64.sql
-- ─────────────────────────────────────────────────────────────────────
--
-- `lampirkan_bukti_bayar` dulu didefinisikan di sini, menyimpan JALUR
-- berkas di Storage. Sejak gambar unggahan pindah ke base64, fungsinya
-- menulis ke kolom yang berbeda — dan definisinya ikut pindah.
--
-- Sengaja tidak ditinggalkan salinannya di sini. Dua berkas yang
-- mendefinisikan satu fungsi berarti mana yang berlaku bergantung pada
-- urutan dijalankannya, dan yang kalah tidak pernah berbunyi: ia cuma
-- menulis ke kolom yang tidak dibaca siapa pun.

-- ─────────────────────────────────────────────────────────────────────
-- Ember bukti bayar
-- ─────────────────────────────────────────────────────────────────────
--
-- Tertutup, tidak seperti `qris-statis` yang memang gambar publik.
-- Bukti transfer memuat nama pengirim, nomor rekening sebagian, dan
-- nominalnya — tidak satu pun pantas bisa dibuka siapa saja yang
-- menebak alamatnya.

begin;

insert into storage.buckets (id, name, public)
values ('bukti-bayar', 'bukti-bayar', false)
on conflict (id) do update set public = false;

-- Menulis: siapa pun, TAPI hanya ke pesanan yang benar-benar ada,
-- belum lunas, dan memang memilih QRIS Statis.
--
-- Jalurnya `<resto_id>/<order_id>.jpg`, dan kedua bagiannya diperiksa.
-- Ember yang menerima tulisan tanpa syarat adalah tempat penyimpanan
-- gratis bagi siapa pun yang menemukannya.
drop policy if exists "bukti bayar: pelanggan menulis" on storage.objects;
create policy "bukti bayar: pelanggan menulis" on storage.objects
  for insert with check (
    bucket_id = 'bukti-bayar'
    and exists (
      select 1 from public.orders o
      -- `o.id::text`, bukan sebaliknya. Nama berkas yang bukan uuid
      -- akan MELEMPAR galat kalau dipaksa jadi uuid — dan galat di
      -- dalam kebijakan storage mematikan unggahan untuk semua orang,
      -- bukan cuma untuk yang salah menamai.
      where o.id::text = split_part((storage.foldername(name))[2], '.', 1)
        and o.resto_id = (storage.foldername(name))[1]
        and o.payment_method = 'qris_static'
        and o.payment_status = 'pending'
    )
  );

-- Membaca: yang memutuskan pembayarannya.
--
-- Kasir ikut, dan memang harus: dialah yang menyatakan lunas setelah
-- melihat buktinya. Chef tidak — antrean dapur tidak berurusan dengan
-- bukti transfer siapa pun.
drop policy if exists "bukti bayar: kasir membaca" on storage.objects;
create policy "bukti bayar: kasir membaca" on storage.objects
  for select using (
    bucket_id = 'bukti-bayar'
    and (
      public.is_super_admin()
      or public.is_resto_employee((storage.foldername(name))[1],
           array['owner', 'admin', 'finance', 'kasir'])
    )
  );

-- Mengubah: pelanggan yang salah unggah boleh menimpanya, dengan syarat
-- yang sama persis seperti menulis.
drop policy if exists "bukti bayar: pelanggan menimpa" on storage.objects;
create policy "bukti bayar: pelanggan menimpa" on storage.objects
  for update using (
    bucket_id = 'bukti-bayar'
    and exists (
      select 1 from public.orders o
      -- `o.id::text`, bukan sebaliknya. Nama berkas yang bukan uuid
      -- akan MELEMPAR galat kalau dipaksa jadi uuid — dan galat di
      -- dalam kebijakan storage mematikan unggahan untuk semua orang,
      -- bukan cuma untuk yang salah menamai.
      where o.id::text = split_part((storage.foldername(name))[2], '.', 1)
        and o.resto_id = (storage.foldername(name))[1]
        and o.payment_method = 'qris_static'
        and o.payment_status = 'pending'
    )
  );

commit;

-- ─────────────────────────────────────────────────────────────────────
-- Memeriksanya
-- ─────────────────────────────────────────────────────────────────────
--
--   select column_name from information_schema.columns
--   where table_name = 'orders' and column_name = 'bukti_bayar_url';
--
--   select id, public from storage.buckets where id = 'bukti-bayar';
--
--   select policyname, cmd from pg_policies
--   where tablename = 'objects' and policyname like 'bukti bayar%';
--
-- Yang benar: ember-nya TIDAK publik, dan ada tiga kebijakan —
-- menulis, membaca, menimpa.


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 106 dari 122 — gambar_base64.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo - gambar unggahan disimpan sebagai base64, bukan di Storage.
--
-- Jalankan kapan saja. Aman diulang.
--
-- ── Yang berubah ─────────────────────────────────────────────────────
--
-- Semua gambar yang diunggah orang kini tersimpan di basis data sebagai
-- base64: bukti bayar pelanggan, bukti transfer langganan, foto absensi
-- berikut surat sakitnya, QR statis merchant, dan foto menu.
--
-- Batasnya 2 MB SESUDAH dikecilkan, dan hanya JPG atau PNG yang
-- diterima — diperiksa dari isi berkasnya, bukan dari nama.
--
-- ── Kenapa foto menu punya TABELNYA SENDIRI ──────────────────────────
--
-- Kolom `products.photo_base64` masih ada, dan justru kolom itulah yang
-- dulu jadi masalah: aliran realtime Supabase tidak bisa memilih kolom.
-- `.stream()` selalu mengirim BARIS UTUH, dan payload perubahannya juga
-- baris utuh. Selama fotonya di sana, menandai satu barang habis berarti
-- mengirim ulang seluruh album ke setiap pelanggan yang sedang membuka
-- menu.
--
-- Dengan batas 2 MB per foto, menu berisi 30 produk berarti puluhan MB
-- terkirim ulang tiap kali stok berubah. Itu bukan kelambatan kecil;
-- itu kuota pelanggan.
--
-- Jadi fotonya berdiri di tabel terpisah yang TIDAK pernah dialirkan.
-- Baris produk tetap ringan, dan fotonya diambil sekali lalu diingat.
-- Jangan kembalikan ke `products` — kolom lamanya sengaja dibiarkan
-- kosong sebagai peninggalan, bukan sebagai tempat yang boleh dipakai
-- lagi.

begin;

-- ─────────────────────────────────────────────────────────────────────
-- 1. Kolom base64 di samping kolom lamanya
-- ─────────────────────────────────────────────────────────────────────
--
-- Kolom lama TIDAK dibuang. Baris yang sudah terlanjur menunjuk ke
-- Storage masih bisa dibaca, dan yang membacanya memilih mana yang ada:
-- base64 dulu, jalur lama sebagai cadangan. Membuangnya sekarang berarti
-- bukti absensi dan bukti transfer bertahun lalu berubah jadi kotak
-- kosong pada hari berkas ini dijalankan.

alter table orders add column if not exists bukti_bayar_base64 text;

alter table subscription_requests add column if not exists bukti_base64 text;

-- Kolom lamanya berhenti wajib.
--
-- `bukti_url` dideklarasikan `not null` saat buktinya memang berupa
-- jalur berkas. Sejak buktinya pindah ke `bukti_base64`, tidak ada lagi
-- yang mengisinya — dan `ajukan_langganan` di bawah menulis ke kolom
-- baru saja. Keharusan yang tertinggal itu membuat SETIAP pengajuan
-- langganan ditolak basis data:
--
--   null value in column "bukti_url" of relation "subscription_requests"
--   violates not-null constraint
--
-- Yang terlihat merchant cuma kalimat itu, di layar yang sedang ia
-- pakai untuk membayar. Tidak ada yang menyebut langganan, dan tidak
-- ada yang bisa ia lakukan sendiri.
--
-- Kewajiban buktinya sendiri TIDAK hilang: `ajukan_langganan` menolak
-- pengajuan tanpa bukti sebelum menyentuh tabelnya, dan itu penolakan
-- yang kalimatnya bisa dibaca orang.
alter table subscription_requests alter column bukti_url drop not null;

alter table attendance
  add column if not exists masuk_foto_base64 text,
  add column if not exists pulang_foto_base64 text,
  add column if not exists bukti_base64 text;

alter table employee_faces add column if not exists foto_base64 text;

alter table settings add column if not exists qris_static_base64 text;

commit;

-- ─────────────────────────────────────────────────────────────────────
-- 2. Foto menu, di tabelnya sendiri
-- ─────────────────────────────────────────────────────────────────────

begin;

create table if not exists product_photos (
  product_id text primary key,
  resto_id uuid not null,
  base64 text not null,
  updated_at timestamptz not null default now()
);

create index if not exists product_photos_resto_idx
  on product_photos (resto_id);

alter table product_photos enable row level security;

-- Membaca: siapa pun, termasuk pelanggan yang belum login.
--
-- Menu memang dipajang untuk umum — foto produk bukan rahasia, dan
-- pelanggan yang memindai QR meja tidak punya akun.
drop policy if exists "product_photos: baca umum" on product_photos;
create policy "product_photos: baca umum" on product_photos
  for select using (true);

-- Menulis: karyawan resto yang bersangkutan.
--
-- `resto_id` diperiksa, bukan sekadar "karyawan mana pun" — tanpa itu,
-- karyawan resto lain bisa menimpa foto menu resto ini.
drop policy if exists "product_photos: karyawan menulis" on product_photos;
create policy "product_photos: karyawan menulis" on product_photos
  for all using (
    is_super_admin()
    or is_resto_employee(resto_id, array['owner', 'admin'])
  ) with check (
    is_super_admin()
    or is_resto_employee(resto_id, array['owner', 'admin'])
  );

grant select on product_photos to anon, authenticated;
grant insert, update, delete on product_photos to authenticated;

commit;

-- ─────────────────────────────────────────────────────────────────────
-- 3. Pelanggan melampirkan bukti bayarnya sendiri
-- ─────────────────────────────────────────────────────────────────────
--
-- Menggantikan versi yang menyimpan jalur Storage. Syaratnya sama
-- persis: hanya pesanan yang benar-benar ada, belum lunas, dan memang
-- memilih QRIS Statis.

begin;

create or replace function lampirkan_bukti_bayar(
  p_order_id text,
  p_jalur text)
returns void
language plpgsql
security definer
set search_path = public
as $fn$
declare
  v_o record;
begin
  select * into v_o from orders where id::text = p_order_id;

  if v_o is null then
    raise exception 'Pesanannya tidak ditemukan.';
  end if;

  if v_o.payment_method is distinct from 'qris_static' then
    raise exception 'Pesanan ini tidak dibayar lewat QRIS Statis.';
  end if;

  if v_o.payment_status is distinct from 'pending' then
    raise exception 'Pesanan ini sudah selesai pembayarannya.';
  end if;

  -- Batas ukurannya ditegakkan di sini juga, bukan cuma di aplikasi.
  --
  -- Aplikasi memang sudah mengecilkan dan memeriksanya, tapi fungsi ini
  -- terbuka untuk `anon`: yang memanggilnya langsung bisa mengirim apa
  -- saja. Base64 membengkak kira-kira sepertiga, jadi 2 MB berkas
  -- menjadi sekitar 2,8 MB teks.
  if length(p_jalur) > 3000000 then
    raise exception 'Bukti bayarnya terlalu besar.';
  end if;

  update orders set bukti_bayar_base64 = p_jalur where id::text = p_order_id;
end;
$fn$;

revoke all on function lampirkan_bukti_bayar(text, text) from public;
grant execute on function lampirkan_bukti_bayar(text, text)
  to anon, authenticated;

commit;

-- ─────────────────────────────────────────────────────────────────────
-- Memeriksanya
-- ─────────────────────────────────────────────────────────────────────
--
--   select column_name from information_schema.columns
--   where column_name like '%base64%' order by table_name;
--
--   select policyname, cmd from pg_policies where tablename='product_photos';
--
-- Dan yang paling penting — baris produk harus tetap RINGAN:
--
--   select pg_size_pretty(avg(pg_column_size(p.*))::bigint) from products p;
--
-- Kalau angka itu melonjak, fotonya kembali masuk ke baris produk, dan
-- seluruh album akan terkirim ulang tiap kali stok berubah.

-- ─────────────────────────────────────────────────────────────────────
-- 4. Fungsi yang menyimpan gambar ikut pindah kolom
-- ─────────────────────────────────────────────────────────────────────
--
-- Tanda tangannya SENGAJA tidak diubah. Nama parameternya memang jadi
-- sedikit usang — `p_bukti_url` kini membawa base64, bukan jalur — tapi
-- mengubah daftar parameter berarti membuat fungsi KEDUA dengan nama
-- yang sama, dan aplikasi yang belum diperbarui memanggil yang lama
-- tanpa satu pun galat yang menjelaskan kenapa buktinya tidak muncul.
--
-- Yang berubah cuma kolom yang ditulis.

begin;

create or replace function ajukan_tidak_masuk(
  p_resto_id uuid,
  p_tanggal date,
  p_status text,
  p_alasan text,
  p_bukti_url text default null)
returns void
language plpgsql
security definer
set search_path = public
as $fn$
declare
  v_email text := lower(coalesce(auth.jwt() ->> 'email', ''));
begin
  if v_email = '' then
    raise exception 'Harus masuk dulu.';
  end if;

  if not is_resto_employee(p_resto_id, peran_karyawan()) then
    raise exception 'Kamu bukan karyawan merchant ini.';
  end if;

  if p_status not in ('izin', 'sakit', 'cuti') then
    raise exception 'Statusnya harus izin, sakit, atau cuti.';
  end if;

  if p_tanggal > (now() at time zone 'Asia/Jakarta')::date then
    raise exception 'Belum bisa mengajukan untuk tanggal yang belum tiba.';
  end if;

  if length(coalesce(p_bukti_url, '')) > 3000000 then
    raise exception 'Bukti suratnya terlalu besar.';
  end if;

  -- Hari yang sudah terlanjur absen masuk tidak bisa diubah jadi izin
  -- oleh yang bersangkutan sendiri. Kalau memang keliru, atasannya yang
  -- membetulkan — dan itu meninggalkan jejak siapa yang mengubahnya.
  if exists (select 1 from attendance
             where resto_id = p_resto_id
               and lower(employee_email) = v_email
               and tanggal = p_tanggal
               and masuk_at is not null) then
    raise exception 'Hari itu sudah tercatat masuk. Minta Admin yang '
                    'membetulkannya.';
  end if;

  insert into attendance (
    resto_id, employee_email, tanggal, status, alasan, bukti_base64)
  values (p_resto_id, v_email, p_tanggal, p_status, p_alasan, p_bukti_url)
  on conflict (resto_id, employee_email, tanggal) do update
    set status = excluded.status,
        alasan = excluded.alasan,
        bukti_base64 =
          coalesce(excluded.bukti_base64, attendance.bukti_base64);
end;
$fn$;

create or replace function ajukan_langganan(
  p_resto_id uuid,
  p_paket text,
  p_bukti_url text,
  p_catatan text default null)
returns uuid
language plpgsql
security definer
set search_path = public
as $fn$
declare
  v_email text := auth.jwt() ->> 'email';
  v_harga bigint;
  v_id uuid;
begin
  if v_email is null then
    raise exception 'Harus masuk dulu.';
  end if;

  -- Owner saja. Berlangganan adalah keputusan yang mengikat merchantnya
  -- pada pembayaran bulanan, dan itu bukan keputusan yang pantas bisa
  -- diambil setiap orang yang bisa menambah menu.
  if not (is_super_admin() or is_resto_employee(p_resto_id, array['owner'])) then
    raise exception 'Hanya Owner yang bisa berlangganan.';
  end if;

  if p_paket not in ('basic', 'premium') then
    raise exception 'Paketnya harus Basic atau Premium.';
  end if;

  if p_bukti_url is null or btrim(p_bukti_url) = '' then
    raise exception 'Bukti transfernya wajib diunggah.';
  end if;

  if length(p_bukti_url) > 3000000 then
    raise exception 'Bukti transfernya terlalu besar.';
  end if;

  if exists (select 1 from subscription_requests
             where resto_id = p_resto_id and status = 'verifikasi') then
    raise exception 'Pengajuanmu yang sebelumnya masih diperiksa.';
  end if;

  select harga_bulanan into v_harga from paket_langganan where kode = p_paket;
  if v_harga is null then
    raise exception 'Paket % tidak dikenal.', p_paket;
  end if;

  insert into subscription_requests (
    resto_id, paket, harga, bukti_base64, catatan, diajukan_oleh)
  values (p_resto_id, p_paket, v_harga, btrim(p_bukti_url), p_catatan, v_email)
  returning id into v_id;

  return v_id;
end;
$fn$;

commit;


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 107 dari 122 — absensi_baca_super_admin.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo - KaataGo Admin bisa membuka berkas di ember `absensi`.
--
-- Jalankan SETELAH absensi_payroll.sql. Aman diulang.
--
-- ── Apa yang keliru ──────────────────────────────────────────────────
--
-- Kebijakan baca ember ini cuma menanyakan `is_resto_employee(...)`.
-- KaataGo Admin bukan karyawan resto mana pun — dia yang mengurus
-- semuanya dari luar — jadi jawabannya selalu tidak.
--
-- Akibatnya jatuh persis di tempat yang paling salah: bukti transfer
-- langganan diunggah ke ember ini, dan yang wajib memeriksanya sebelum
-- menyetujui pembayaran adalah KaataGo Admin. Yang dia lihat "Gagal
-- dimuat", dan satu-satunya jalan yang tersisa menyetujui pembayaran
-- tanpa pernah melihat buktinya.
--
-- Kebijakan tulis dan ubah sengaja TIDAK diubah. KaataGo Admin tidak
-- perlu menaruh atau menimpa berkas di ember milik merchant, dan hak
-- yang tidak dibutuhkan sebaiknya tidak ada.
--
-- ── Sebatas map bukti transfer, bukan seluruh ember ──────────────────
--
-- Ember ini menyimpan dua hal yang sangat berbeda. Bukti transfer, yang
-- memang urusan KaataGo Admin. Dan foto wajah karyawan berikut surat
-- keterangan sakitnya, yang sama sekali bukan.
--
-- Jalurnya sudah memisahkan keduanya sejak awal: bukti transfer selalu
-- `<resto>/langganan/...`, sedangkan foto absen dan surat sakit ada di
-- map lain. Jadi haknya diikat ke map itu.
--
-- Membuka seluruh ember memang lebih ringkas ditulis, dan akibatnya
-- pengelola KaataGo bisa membuka wajah tiap karyawan tiap merchant
-- tanpa satu pun dari mereka tahu. Tidak ada yang membutuhkan itu untuk
-- menyetujui pembayaran.

begin;

drop policy if exists "absensi: baca atasan" on storage.objects;
create policy "absensi: baca atasan" on storage.objects
  for select using (
    bucket_id = 'absensi'
    and (
      -- Disebut lengkap dengan skemanya. Policy pada storage.objects
      -- tidak dijalankan PostgREST melainkan layanan Storage, yang
      -- menyambung dengan search_path-nya sendiri — dan nama tanpa
      -- skema di sana bisa tidak ditemukan. Galatnya baru muncul saat
      -- seseorang benar-benar membuka gambarnya, bukan saat policy-nya
      -- dibuat.
      (public.is_super_admin()
        and (storage.foldername(name))[2] = 'langganan')
      or public.is_resto_employee((storage.foldername(name))[1],
           array['owner', 'admin', 'finance'])
    )
  );

commit;

-- ─────────────────────────────────────────────────────────────────────
-- Memeriksanya
-- ─────────────────────────────────────────────────────────────────────
--
--   select policyname, coalesce(qual, with_check)
--   from pg_policies
--   where schemaname = 'storage' and tablename = 'objects'
--     and policyname like 'absensi%';
--
-- Yang benar: kebijakan SELECT menyebut is_super_admin() BERIKUT
-- syarat map 'langganan'-nya, dan dua kebijakan lainnya tidak menyebut
-- is_super_admin() sama sekali.


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 108 dari 122 — shift_opening_check.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo — perkiraan modal awal saat shift dibuka.
--
-- Jalankan SETELAH cashier_shift.sql. Aman diulang.
--
-- Menutup shift sudah punya pembanding: uang yang dihitung tangan
-- dibandingkan dengan yang seharusnya ada. Membuka shift belum punya
-- apa-apa — modal awal diketik apa adanya, dan tidak ada yang
-- memeriksanya.
--
-- Akibatnya selisih bisa lahir sebelum jualan dimulai. Kasir yang salah
-- ketik modal awal — atau menerima laci yang isinya sudah tidak sesuai
-- sejak semalam — baru mengetahuinya delapan jam kemudian, saat shiftnya
-- ditutup dan selisihnya sudah jadi tanggung jawabnya sendiri.

-- Berapa yang seharusnya ada di laci sekarang, sebelum shift dibuka.
--
-- Titik awalnya uang yang DIHITUNG pada penutupan terakhir, bukan yang
-- seharusnya ada saat itu. Kalau shift kemarin kurang Rp 10.000, yang
-- betul-betul tertinggal di laci memang jumlah yang kurang itu — dan
-- kekurangannya sudah punya tagihannya sendiri di `cash_variances`.
-- Memakai angka "seharusnya" berarti menagihkan kekurangan yang sama dua
-- kali, kepada dua orang yang berbeda.
--
-- Lalu ditambah-kurangi apa pun yang terjadi sesudah penutupan itu:
-- penjualan tunai di sela-sela shift, setoran, dan penarikan petty cash.
-- Biasanya kosong — tapi "biasanya" bukan alasan untuk tidak
-- menghitungnya.
create or replace function expected_opening_cash(p_resto_id uuid)
returns table (ada boolean, jumlah bigint)
language sql
stable
security definer
set search_path = public
as $$
  with terakhir as (
    select s.counted_cash, s.closed_at
    from cashier_shifts s
    where s.resto_id = p_resto_id
      and s.closed_at is not null
      and s.counted_cash is not null
    order by s.closed_at desc
    limit 1
  )
  select
    exists (select 1 from terakhir),
    coalesce((
      select t.counted_cash
           + coalesce((
               select sum(o.total)
               from orders o
               where o.resto_id = p_resto_id
                 and o.payment_status = 'paid'
                 and o.payment_method = 'cash'
                 and o.created_at >= t.closed_at
             ), 0)
           - coalesce((
               select sum(d.amount)
               from cash_deposits d
               where d.resto_id = p_resto_id
                 and d.status <> 'rejected'
                 and d.created_at >= t.closed_at
             ), 0)
           - coalesce((
               select sum(p.amount)
               from petty_cash_entries p
               where p.resto_id = p_resto_id
                 and p.source = 'cash_withdrawal'
                 and p.status <> 'rejected'
                 and p.created_at >= t.closed_at
             ), 0)
      from terakhir t
    ), 0)::bigint
  from terakhir
  -- Merchant yang belum pernah menutup shift sekali pun tetap dapat satu
  -- baris, dengan `ada` = false. Daftar kosong akan terbaca aplikasi
  -- sebagai "gagal", padahal artinya "belum ada pembandingnya".
  right join (select 1) satu on true;
$$;

grant execute on function expected_opening_cash(text) to authenticated;

-- ─────────────────────────────────────────────────────────────────────
-- Memeriksanya
-- ─────────────────────────────────────────────────────────────────────
--
--   select * from expected_opening_cash('<resto_id>');
--
--   -- Pada merchant yang belum pernah menutup shift, hasilnya
--   -- (false, 0) — bukan daftar kosong.


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 109 dari 122 — support_tickets.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo — pengaduan, tiket, dan percakapannya.
--
-- Jalankan kapan saja setelah schema.sql. Aman diulang.
--
-- Selama ini satu-satunya jalan mengadu adalah WhatsApp ke nomor
-- KaataGo Admin. Itu bekerja saat merchantnya lima. Pada merchant
-- kelima puluh, tidak ada yang tahu keluhan mana yang sudah dijawab,
-- mana yang tenggelam di bawah percakapan lain, dan mana yang sebenarnya
-- masalah yang sama muncul untuk ketiga kalinya.
--
-- Tiket menjawab tiga hal yang tidak bisa dijawab gulungan obrolan:
-- keluhan ini sudah selesai atau belum, siapa yang sedang menunggu siapa,
-- dan sudah berapa lama.

begin;

create table if not exists support_tickets (
  id uuid primary key default gen_random_uuid(),

  -- Yang mengadu. Emailnya kunci — bukan perangkatnya: yang mengadu dari
  -- HP lama harus menemukan tiketnya di HP baru.
  reporter_email text not null,
  reporter_name text,

  -- 'customer' atau 'merchant'. Bukan sekadar catatan: keduanya datang
  -- dengan masalah yang berbeda, dan admin yang tahu ini sebelum membuka
  -- percakapannya menjawab lebih cepat.
  reporter_kind text not null default 'customer'
    check (reporter_kind in ('customer', 'merchant')),

  -- Diisi kalau yang mengadu pegawai merchant.
  resto_id uuid references restaurants (id) on delete set null,

  subject text not null,

  -- open           — masuk, belum disentuh admin
  -- on_progress    — admin sedang menanganinya
  -- confirm_customer — admin sudah menjawab, giliran pengadu menanggapi
  -- closed         — selesai
  status text not null default 'open'
    check (status in ('open', 'on_progress', 'confirm_customer', 'closed')),

  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),

  -- Pesan terakhir, untuk mengurutkan daftar tanpa membaca seluruh
  -- percakapan tiap tiket.
  last_message_at timestamptz,
  last_message_body text,
  last_message_from_admin boolean not null default false,

  -- Kapan tiap pihak terakhir membuka percakapannya. Penanda belum
  -- dibaca dihitung dari sini, bukan dari bendera per pesan: satu
  -- stempel waktu tidak bisa berbeda pendapat dengan dirinya sendiri.
  reporter_read_at timestamptz,
  admin_read_at timestamptz,

  closed_at timestamptz,
  closed_by text,

  -- Ditutup sendiri karena pengadunya tidak menanggapi. Dibedakan dari
  -- yang ditutup orang: tiket yang mati karena didiamkan bukan tiket
  -- yang selesai, dan yang membaca laporannya nanti berhak tahu bedanya.
  auto_closed boolean not null default false
);

create index if not exists support_tickets_reporter_idx
  on support_tickets (reporter_email, created_at desc);
create index if not exists support_tickets_status_idx
  on support_tickets (status, last_message_at desc);

create table if not exists support_messages (
  id uuid primary key default gen_random_uuid(),
  ticket_id uuid not null references support_tickets (id) on delete cascade,

  sender_email text not null,
  sender_name text,

  -- Siapa yang bicara. Disimpan, bukan disimpulkan dari emailnya saat
  -- dibaca: orang bisa berhenti jadi admin, dan percakapan lama tidak
  -- boleh berubah artinya karenanya.
  from_admin boolean not null default false,

  body text not null,

  -- Tangkapan layar keluhan, base64. Satu saja — pengaduan yang butuh
  -- lima gambar sebenarnya butuh percakapan, dan itu sudah tersedia di
  -- sini.
  photo_base64 text,

  -- Ditulis sistem, bukan orang: "Tiket ditutup otomatis", "Status
  -- diubah jadi Sedang Diproses". Ditandai supaya bisa ditampilkan
  -- berbeda dan tidak terbaca seolah admin yang mengetiknya.
  is_system boolean not null default false,

  created_at timestamptz not null default now()
);

create index if not exists support_messages_ticket_idx
  on support_messages (ticket_id, created_at);

alter table support_tickets enable row level security;
alter table support_messages enable row level security;

-- Pengadu melihat tiketnya sendiri; KaataGo Admin melihat semuanya.
--
-- Pegawai merchant lain TIDAK melihat pengaduan rekannya. Keluhan
-- sering berisi hal yang tidak ingin dibaca seruangan — termasuk
-- keluhan tentang orang di ruangan itu.
drop policy if exists "support_tickets: read" on support_tickets;
create policy "support_tickets: read" on support_tickets
  for select using (
    is_super_admin() or reporter_email = auth.jwt() ->> 'email'
  );

drop policy if exists "support_tickets: reporter insert" on support_tickets;
create policy "support_tickets: reporter insert" on support_tickets
  for insert with check (reporter_email = auth.jwt() ->> 'email');

-- Sengaja tidak ada policy update. Status dan penanda baca diubah lewat
-- fungsi di bawah — kalau barisnya bisa disunting langsung, pengadu bisa
-- menutup tiket atas nama admin, atau sebaliknya.

drop policy if exists "support_messages: read" on support_messages;
create policy "support_messages: read" on support_messages
  for select using (
    exists (
      select 1 from support_tickets t
      where t.id = support_messages.ticket_id
        and (is_super_admin() or t.reporter_email = auth.jwt() ->> 'email')
    )
  );

-- Menulis hanya ke tiket sendiri, dan hanya selama tiketnya belum
-- ditutup. Tiket tertutup yang masih bisa ditulisi adalah tiket yang
-- tidak pernah benar-benar selesai.
drop policy if exists "support_messages: write" on support_messages;
create policy "support_messages: write" on support_messages
  for insert with check (
    sender_email = auth.jwt() ->> 'email'
    and is_system = false
    and exists (
      select 1 from support_tickets t
      where t.id = support_messages.ticket_id
        and t.status <> 'closed'
        and (is_super_admin() or t.reporter_email = auth.jwt() ->> 'email')
    )
  );

commit;

-- ─────────────────────────────────────────────────────────────────────
-- Realtime
-- ─────────────────────────────────────────────────────────────────────
--
-- Dibungkus penangkap galat: `add table` gagal kalau tabelnya sudah
-- terdaftar, dan galatnya menghentikan sisa bagiannya.
do $$ begin
  alter publication supabase_realtime add table support_messages;
exception when duplicate_object then null;
end $$;

do $$ begin
  alter publication supabase_realtime add table support_tickets;
exception when duplicate_object then null;
end $$;

-- ─────────────────────────────────────────────────────────────────────
-- Ringkasan tiket ikut pesan terakhirnya
-- ─────────────────────────────────────────────────────────────────────
--
-- Ditulis pemicu supaya tidak pernah ada jalan mengirim pesan tanpa
-- daftar tiketnya ikut bergerak. Daftar yang urutannya bergantung pada
-- aplikasi yang ingat memperbaruinya adalah daftar yang cepat atau
-- lambat menampilkan tiket mati di paling atas.
create or replace function touch_support_ticket()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  update support_tickets
     set last_message_at = new.created_at,
         last_message_body = left(new.body, 160),
         last_message_from_admin = new.from_admin,
         updated_at = new.created_at,
         -- Pesan dari pengadu membangunkan tiket yang sedang menunggu
         -- jawabannya. Tanpa ini, tiket yang baru saja dijawab pengadu
         -- tetap berstatus "menunggu pengadu" — lalu ditutup sendiri
         -- oleh penjadwal, tepat setelah orangnya membalas.
         status = case
           when status = 'confirm_customer' and new.from_admin = false
             then 'on_progress'
           else status
         end
   where id = new.ticket_id;
  return new;
end;
$$;

drop trigger if exists trg_touch_support_ticket on support_messages;
create trigger trg_touch_support_ticket
  after insert on support_messages
  for each row execute function touch_support_ticket();

-- ─────────────────────────────────────────────────────────────────────
-- Membuat tiket
-- ─────────────────────────────────────────────────────────────────────

create or replace function open_support_ticket(
  p_subject text,
  p_body text,
  p_kind text default 'customer',
  p_resto_id uuid default null,
  p_name text default null,
  p_photo text default null)
returns support_tickets
language plpgsql
security definer
set search_path = public
as $$
declare
  v_email text := auth.jwt() ->> 'email';
  v_row support_tickets;
begin
  if v_email is null then
    raise exception 'Harus masuk dulu untuk membuat pengaduan.';
  end if;
  if btrim(coalesce(p_subject, '')) = '' then
    raise exception 'Judul pengaduannya belum diisi.';
  end if;
  if btrim(coalesce(p_body, '')) = '' then
    raise exception 'Ceritakan dulu keluhannya.';
  end if;

  insert into support_tickets (
    reporter_email, reporter_name, reporter_kind, resto_id, subject,
    reporter_read_at)
  values (
    v_email, p_name,
    case when p_kind = 'merchant' then 'merchant' else 'customer' end,
    p_resto_id, btrim(p_subject), now())
  returning * into v_row;

  insert into support_messages (
    ticket_id, sender_email, sender_name, from_admin, body, photo_base64)
  values (v_row.id, v_email, p_name, false, btrim(p_body), p_photo);

  select * into v_row from support_tickets where id = v_row.id;
  return v_row;
end;
$$;

-- ─────────────────────────────────────────────────────────────────────
-- Mengubah status
-- ─────────────────────────────────────────────────────────────────────
--
-- Admin boleh ke status mana pun. Pengadu hanya boleh menutup — dan itu
-- memang haknya: yang paling tahu keluhannya sudah selesai adalah orang
-- yang mengeluh.
create or replace function set_support_status(p_id uuid, p_status text)
returns support_tickets
language plpgsql
security definer
set search_path = public
as $$
declare
  v_email text := auth.jwt() ->> 'email';
  v_admin boolean := is_super_admin();
  v_row support_tickets;
  v_label text;
begin
  if v_email is null then
    raise exception 'Harus masuk dulu.';
  end if;

  select * into v_row from support_tickets where id = p_id;
  if v_row is null then
    raise exception 'Tiketnya tidak ditemukan.';
  end if;

  if not v_admin and v_row.reporter_email <> v_email then
    raise exception 'Tiket ini bukan milikmu.';
  end if;

  if not v_admin and p_status <> 'closed' then
    raise exception 'Hanya KaataGo Admin yang bisa mengubah status ini.';
  end if;

  if p_status not in ('open', 'on_progress', 'confirm_customer', 'closed') then
    raise exception 'Status tidak dikenal.';
  end if;

  if v_row.status = p_status then
    return v_row;
  end if;

  v_label := case p_status
    when 'open' then 'Dibuka'
    when 'on_progress' then 'Sedang Diproses'
    when 'confirm_customer' then 'Menunggu Konfirmasi Pelapor'
    else 'Selesai'
  end;

  update support_tickets
     set status = p_status,
         updated_at = now(),
         closed_at = case when p_status = 'closed' then now() else null end,
         closed_by = case when p_status = 'closed' then v_email else null end,
         auto_closed = false
   where id = p_id
  returning * into v_row;

  -- Perubahan status ikut jadi pesan di percakapannya.
  --
  -- Status yang cuma berubah di kepala tabel tidak pernah terbaca orang
  -- yang sedang membuka percakapannya — dan justru itu satu-satunya
  -- layar yang dia buka.
  insert into support_messages (
    ticket_id, sender_email, sender_name, from_admin, body, is_system)
  values (p_id, v_email, null, v_admin, 'Status diubah jadi ' || v_label, true);

  return v_row;
end;
$$;

-- ─────────────────────────────────────────────────────────────────────
-- Penanda sudah dibaca
-- ─────────────────────────────────────────────────────────────────────

create or replace function mark_support_read(p_id uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_email text := auth.jwt() ->> 'email';
begin
  if v_email is null then return; end if;

  if is_super_admin() then
    update support_tickets set admin_read_at = now() where id = p_id;
  else
    update support_tickets set reporter_read_at = now()
     where id = p_id and reporter_email = v_email;
  end if;
end;
$$;

-- ─────────────────────────────────────────────────────────────────────
-- Menutup sendiri tiket yang didiamkan
-- ─────────────────────────────────────────────────────────────────────
--
-- Hanya tiket yang sedang menunggu jawaban pengadunya, dan hanya kalau
-- pesan terakhirnya memang dari admin. Tiket yang pesan terakhirnya dari
-- pengadu berarti bolanya ada di KaataGo — menutupnya karena "tidak ada
-- jawaban" akan menghukum orang yang justru sudah menjawab.
create or replace function close_idle_support_tickets()
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
  v_jumlah integer := 0;
  t record;
begin
  for t in
    select id from support_tickets
    where status = 'confirm_customer'
      and last_message_from_admin = true
      and coalesce(last_message_at, updated_at) < now() - interval '24 hours'
  loop
    update support_tickets
       set status = 'closed',
           closed_at = now(),
           closed_by = null,
           auto_closed = true,
           updated_at = now()
     where id = t.id;

    insert into support_messages (
      ticket_id, sender_email, sender_name, from_admin, body, is_system)
    values (t.id, 'system', null, true,
            'Tiket ditutup otomatis karena tidak ada tanggapan selama '
            '24 jam. Buat pengaduan baru kalau masalahnya belum selesai.',
            true);

    v_jumlah := v_jumlah + 1;
  end loop;

  return v_jumlah;
end;
$$;

select cron.unschedule('close-idle-support')
where exists (select 1 from cron.job where jobname = 'close-idle-support');

-- Tiap jam. Ketepatan menitnya tidak penting — yang dijanjikan "24 jam",
-- bukan "24 jam nol menit".
select cron.schedule('close-idle-support', '0 * * * *',
  $cron$select close_idle_support_tickets();$cron$);

grant execute on function open_support_ticket(text, text, text, text, text, text)
  to authenticated;
grant execute on function set_support_status(uuid, text) to authenticated;
grant execute on function mark_support_read(uuid) to authenticated;

-- ─────────────────────────────────────────────────────────────────────
-- Memeriksanya
-- ─────────────────────────────────────────────────────────────────────
--
--   select subject, reporter_email, status, last_message_at, auto_closed
--   from support_tickets order by last_message_at desc nulls last;
--
--   select t.subject, m.from_admin, m.is_system, m.body, m.created_at
--   from support_messages m join support_tickets t on t.id = m.ticket_id
--   order by m.created_at desc limit 20;
--
--   select close_idle_support_tickets();


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 110 dari 122 — support_push.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo — notifikasi untuk KaataGo Support.
--
-- Jalankan SETELAH support_tickets.sql dan push_notifications.sql.
-- Aman diulang.
--
-- Penanda di dalam aplikasi hanya terlihat oleh orang yang sedang
-- membuka aplikasinya. Yang mengadu lalu menutup HP-nya — dan itulah
-- yang dilakukan hampir semua orang setelah mengadu — tidak akan pernah
-- tahu keluhannya sudah dijawab sampai ia kebetulan membuka KaataGo
-- lagi. Balasan yang tidak sampai sama saja dengan tidak dibalas.

-- Satu pemicu untuk kedua arah.
--
-- Perubahan status pun ikut lewat sini, karena `set_support_status`
-- menuliskannya sebagai pesan sistem. Menambah pemicu terpisah di tabel
-- tiket berarti dua tempat yang harus sepakat soal siapa yang dikabari
-- — dan yang kedua akan tertinggal.
create or replace function queue_push_support()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  t support_tickets;
  v_nama text;
  v_cuplikan text;
  v_admin record;
begin
  select * into t from support_tickets where id = new.ticket_id;
  if t is null then return new; end if;

  -- Isi pesannya dipotong, bukan dikirim utuh. Notifikasi Android
  -- memotongnya sendiri di tengah kata, dan pengaduan yang panjang jadi
  -- terbaca setengah kalimat tanpa ujung.
  v_cuplikan := left(regexp_replace(new.body, E'[\n\r]+', ' ', 'g'), 90);

  if new.from_admin then
    -- Ke pelapor. Tepat satu orang, jadi audiensnya email.
    insert into push_outbox (resto_id, event, payload) values (
      t.resto_id, 'support_message',
      jsonb_build_object(
        'audience', 'email',
        'email', t.reporter_email,
        'ticket_id', t.id::text,
        'title', 'KaataGo Support — ' || t.subject,
        'body', v_cuplikan
      )
    );
  else
    v_nama := coalesce(nullif(btrim(coalesce(t.reporter_name, '')), ''),
                       split_part(t.reporter_email, '@', 1));

    -- Ke KaataGo Admin, satu baris per orang, disasar lewat emailnya.
    --
    -- Sempat memakai audiens 'role' dengan peran super_admin, dan itu
    -- gagal dengan "tidak ada perangkat terdaftar": baris token hanya
    -- punya peran kalau perangkatnya mendaftar setelah orangnya masuk
    -- sebagai KaataGo Admin. Satu perangkat yang pernah dipakai masuk
    -- sebagai peran lain, atau yang barisnya ditulis versi lama, tidak
    -- akan pernah terjaring.
    --
    -- Emailnya jauh lebih tahan: ia ditulis di setiap pendaftaran token,
    -- apa pun peran yang sedang dipegang saat itu.
    --
    -- Konsekuensinya satu baris outbox per admin, bukan satu untuk
    -- semuanya. Jumlah KaataGo Admin dihitung jari, dan kabar yang
    -- sampai lebih berharga daripada satu baris yang rapi.
    for v_admin in
      select distinct e.email
      from employees e
      where e.role = 'super_admin'
        and coalesce(e.active, true) = true
        and e.email is not null
    loop
      insert into push_outbox (resto_id, event, payload) values (
        null, 'support_message',
        jsonb_build_object(
          'audience', 'email',
          'email', v_admin.email,
          'ticket_id', t.id::text,
          'title', 'Pengaduan dari ' || v_nama,
          'body', v_cuplikan
        )
      );
    end loop;
  end if;

  return new;
end;
$$;

drop trigger if exists trg_queue_push_support on support_messages;
create trigger trg_queue_push_support
  after insert on support_messages
  for each row execute function queue_push_support();

-- ─────────────────────────────────────────────────────────────────────
-- Memeriksanya
-- ─────────────────────────────────────────────────────────────────────
--
--   select event, payload ->> 'title', payload ->> 'audience',
--          payload ->> 'ticket_id', sent_at, error
--   from push_outbox where event = 'support_message'
--   order by created_at desc limit 10;
--
--   -- Yang gagal terkirim menyisakan `error`; yang belum terkirim
--   -- menyisakan sent_at kosong.


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 111 dari 122 — support_auto_reply.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo — sapaan otomatis, dan penanda belum dibaca yang tahan
-- terhadapnya.
--
-- Jalankan SETELAH support_tickets.sql. Aman diulang.
--
-- Yang baru mengadu tidak tahu pengaduannya sampai atau tidak. Layar
-- yang diam sesudah tombol kirim ditekan terbaca sebagai "hilang", dan
-- yang merasa keluhannya hilang akan mengirimkannya lagi — atau berhenti
-- memakai aplikasinya sama sekali.
--
-- Tapi sapaan itu tidak boleh membuat tiketnya terlihat sudah dijawab.
-- Di sisi KaataGo Admin ia harus tetap berdiri sebagai pengaduan yang
-- belum dibaca, karena memang belum ada manusia yang membacanya.

begin;

-- ─────────────────────────────────────────────────────────────────────
-- Dua stempel waktu, bukan satu
-- ─────────────────────────────────────────────────────────────────────
--
-- Penanda belum dibaca semula disimpulkan dari `last_message_from_admin`:
-- ada kabar baru untuk admin kalau pesan terakhir BUKAN dari admin.
-- Cara itu runtuh begitu ada sapaan otomatis — pesan terakhirnya jadi
-- "dari admin", dan pengaduan yang belum dibaca siapa pun langsung
-- terlihat beres.
--
-- Yang benar: catat kapan masing-masing pihak terakhir bicara, lalu
-- bandingkan dengan kapan lawan bicaranya terakhir membaca. Dua
-- pertanyaan yang berbeda tidak bisa dijawab satu kolom.
alter table support_tickets
  add column if not exists last_reporter_at timestamptz,
  add column if not exists last_admin_at timestamptz;

-- Baris lama diisi dari percakapannya sendiri.
update support_tickets t
   set last_reporter_at = (
         select max(m.created_at) from support_messages m
         where m.ticket_id = t.id and m.from_admin = false),
       last_admin_at = (
         select max(m.created_at) from support_messages m
         where m.ticket_id = t.id and m.from_admin = true)
 where t.last_reporter_at is null and t.last_admin_at is null;

commit;

-- ─────────────────────────────────────────────────────────────────────
-- Ringkasan tiket
-- ─────────────────────────────────────────────────────────────────────

create or replace function touch_support_ticket()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  update support_tickets
     set last_message_at = new.created_at,
         last_message_body = left(new.body, 160),
         last_message_from_admin = new.from_admin,
         last_reporter_at = case
           when new.from_admin then last_reporter_at else new.created_at end,
         last_admin_at = case
           when new.from_admin then new.created_at else last_admin_at end,
         updated_at = new.created_at,
         -- Pesan dari pengadu membangunkan tiket yang sedang menunggu
         -- jawabannya. Tanpa ini, tiket yang baru saja dijawab pengadu
         -- tetap berstatus "menunggu pengadu" — lalu ditutup sendiri
         -- oleh penjadwal, tepat setelah orangnya membalas.
         status = case
           when status = 'confirm_customer' and new.from_admin = false
             then 'on_progress'
           else status
         end
   where id = new.ticket_id;
  return new;
end;
$$;

-- ─────────────────────────────────────────────────────────────────────
-- Membuka tiket, berikut sapaannya
-- ─────────────────────────────────────────────────────────────────────

create or replace function open_support_ticket(
  p_subject text,
  p_body text,
  p_kind text default 'customer',
  p_resto_id uuid default null,
  p_name text default null,
  p_photo text default null)
returns support_tickets
language plpgsql
security definer
set search_path = public
as $$
declare
  v_email text := auth.jwt() ->> 'email';
  v_row support_tickets;
  v_nama text;
  v_sebutan text;
begin
  if v_email is null then
    raise exception 'Harus masuk dulu untuk membuat pengaduan.';
  end if;
  if btrim(coalesce(p_subject, '')) = '' then
    raise exception 'Judul pengaduannya belum diisi.';
  end if;
  if btrim(coalesce(p_body, '')) = '' then
    raise exception 'Ceritakan dulu keluhannya.';
  end if;

  insert into support_tickets (
    reporter_email, reporter_name, reporter_kind, resto_id, subject,
    reporter_read_at)
  values (
    v_email, p_name,
    case when p_kind = 'merchant' then 'merchant' else 'customer' end,
    p_resto_id, btrim(p_subject), now())
  returning * into v_row;

  insert into support_messages (
    ticket_id, sender_email, sender_name, from_admin, body, photo_base64)
  values (v_row.id, v_email, p_name, false, btrim(p_body), p_photo);

  v_nama := coalesce(nullif(btrim(coalesce(p_name, '')), ''),
                     split_part(v_email, '@', 1));

  -- Percakapan bebas disebut "chat", pengaduan disebut "pengaduan".
  -- Judulnya harus sama persis dengan `kSubjekChatUmum` di aplikasi;
  -- ada tes yang menjaga keduanya tidak berpisah.
  v_sebutan := case
    when btrim(p_subject) = 'Chat dengan KaataGo Admin' then 'chat'
    else 'pengaduan'
  end;

  -- Sapaannya dikirim sebagai pesan biasa dari admin, bukan pesan
  -- sistem: yang membacanya harus merasa disambut orang, bukan dibalas
  -- mesin.
  --
  -- Emailnya 'system:greeting' — dipakai pemicu notifikasi untuk
  -- melewatinya. Orang yang baru saja menekan kirim sedang menatap
  -- layarnya; membunyikan HP-nya detik itu juga bukan kabar, cuma
  -- kebisingan.
  insert into support_messages (
    ticket_id, sender_email, sender_name, from_admin, body)
  values (
    v_row.id, 'system:greeting', null, true,
    'Halo ' || v_nama || ', mohon bersabar KaataGo Admin akan meresponse '
      || v_sebutan || ' secepatnya, terimakasih sudah berkenan menunggu.');

  select * into v_row from support_tickets where id = v_row.id;
  return v_row;
end;
$$;

-- ─────────────────────────────────────────────────────────────────────
-- Notifikasi melewati sapaannya
-- ─────────────────────────────────────────────────────────────────────

create or replace function queue_push_support()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  t support_tickets;
  v_nama text;
  v_cuplikan text;
  v_admin record;
begin
  -- Sapaan otomatis tidak dikabarkan. Lihat catatan di
  -- open_support_ticket.
  if new.sender_email = 'system:greeting' then
    return new;
  end if;

  select * into t from support_tickets where id = new.ticket_id;
  if t is null then return new; end if;

  v_cuplikan := left(regexp_replace(new.body, E'[\n\r]+', ' ', 'g'), 90);

  if new.from_admin then
    insert into push_outbox (resto_id, event, payload) values (
      t.resto_id, 'support_message',
      jsonb_build_object(
        'audience', 'email',
        'email', t.reporter_email,
        'ticket_id', t.id::text,
        'title', 'KaataGo Support — ' || t.subject,
        'body', v_cuplikan
      )
    );
  else
    v_nama := coalesce(nullif(btrim(coalesce(t.reporter_name, '')), ''),
                       split_part(t.reporter_email, '@', 1));

    for v_admin in
      select distinct e.email
      from employees e
      where e.role = 'super_admin'
        and coalesce(e.active, true) = true
        and e.email is not null
    loop
      insert into push_outbox (resto_id, event, payload) values (
        null, 'support_message',
        jsonb_build_object(
          'audience', 'email',
          'email', v_admin.email,
          'ticket_id', t.id::text,
          'title', 'Pengaduan dari ' || v_nama,
          'body', v_cuplikan
        )
      );
    end loop;
  end if;

  return new;
end;
$$;

-- ─────────────────────────────────────────────────────────────────────
-- Memeriksanya
-- ─────────────────────────────────────────────────────────────────────
--
--   -- Tiket baru harus punya dua pesan: keluhannya, lalu sapaannya —
--   -- dan `last_reporter_at` tetap terisi walau pesan terakhirnya dari
--   -- admin.
--   select subject, last_reporter_at, last_admin_at, admin_read_at,
--          last_message_from_admin
--   from support_tickets order by created_at desc limit 3;
--
--   -- Sapaannya tidak boleh melahirkan baris push:
--   select count(*) from push_outbox
--   where payload ->> 'body' like 'Halo %mohon bersabar%';


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 112 dari 122 — support_chat_rules.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo — chat bebas bukan pengaduan, dan tiket kembar tidak lahir
-- dua kali.
--
-- Jalankan SETELAH support_auto_reply.sql. Aman diulang.

-- ─────────────────────────────────────────────────────────────────────
-- Tiket kembar
-- ─────────────────────────────────────────────────────────────────────
--
-- Dua ketukan cepat pada tombol Kirim melahirkan dua tiket berisi
-- kalimat yang sama persis. Aplikasi sudah menjaganya sejak 2.16.0, tapi
-- penjaga yang hanya ada di aplikasi bukan penjaga: HP yang belum
-- diperbarui, permintaan yang diulang jaringan, atau proses yang mati
-- lalu dicoba lagi semuanya lolos begitu saja.
--
-- Penjaganya di sini: pengaduan dengan judul dan isi yang sama, dari
-- orang yang sama, dalam sepuluh detik terakhir, dianggap satu — dan
-- yang kedua mengembalikan tiket yang pertama alih-alih membuat yang
-- baru.
--
-- Sepuluh detik, bukan satu jam. Yang benar-benar mengirim dua keluhan
-- serupa berjarak semenit sedang menambahkan sesuatu, bukan salah
-- pencet.
create or replace function open_support_ticket(
  p_subject text,
  p_body text,
  p_kind text default 'customer',
  p_resto_id uuid default null,
  p_name text default null,
  p_photo text default null)
returns support_tickets
language plpgsql
security definer
set search_path = public
as $$
declare
  v_email text := auth.jwt() ->> 'email';
  v_row support_tickets;
  v_nama text;
  v_sebutan text;
begin
  if v_email is null then
    raise exception 'Harus masuk dulu untuk membuat pengaduan.';
  end if;
  if btrim(coalesce(p_subject, '')) = '' then
    raise exception 'Judul pengaduannya belum diisi.';
  end if;
  if btrim(coalesce(p_body, '')) = '' then
    raise exception 'Ceritakan dulu keluhannya.';
  end if;

  -- Kembar yang baru saja lahir.
  select t.* into v_row
  from support_tickets t
  join support_messages m on m.ticket_id = t.id
  where t.reporter_email = v_email
    and t.subject = btrim(p_subject)
    and t.created_at > now() - interval '10 seconds'
    and m.from_admin = false
    and m.body = btrim(p_body)
  order by t.created_at desc
  limit 1;

  if v_row.id is not null then
    return v_row;
  end if;

  insert into support_tickets (
    reporter_email, reporter_name, reporter_kind, resto_id, subject,
    reporter_read_at)
  values (
    v_email, p_name,
    case when p_kind = 'merchant' then 'merchant' else 'customer' end,
    p_resto_id, btrim(p_subject), now())
  returning * into v_row;

  insert into support_messages (
    ticket_id, sender_email, sender_name, from_admin, body, photo_base64)
  values (v_row.id, v_email, p_name, false, btrim(p_body), p_photo);

  v_nama := coalesce(nullif(btrim(coalesce(p_name, '')), ''),
                     split_part(v_email, '@', 1));

  v_sebutan := case
    when btrim(p_subject) = 'Chat dengan KaataGo Admin' then 'chat'
    else 'pengaduan'
  end;

  insert into support_messages (
    ticket_id, sender_email, sender_name, from_admin, body)
  values (
    v_row.id, 'system:greeting', null, true,
    'Halo ' || v_nama || ', mohon bersabar KaataGo Admin akan meresponse '
      || v_sebutan || ' secepatnya, terimakasih sudah berkenan menunggu.');

  select * into v_row from support_tickets where id = v_row.id;
  return v_row;
end;
$$;

-- ─────────────────────────────────────────────────────────────────────
-- Chat tidak pernah ditutup sendiri
-- ─────────────────────────────────────────────────────────────────────
--
-- Percakapan bebas tidak punya tahapan dan tidak menuntut keputusan
-- siapa pun. Menutupnya karena "tidak ada tanggapan selama 24 jam"
-- adalah menutup obrolan yang memang sudah selesai dengan sendirinya —
-- lalu memaksa orangnya membuka percakapan baru hanya untuk bertanya
-- lagi besok.
create or replace function close_idle_support_tickets()
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
  v_jumlah integer := 0;
  t record;
begin
  for t in
    select id from support_tickets
    where status = 'confirm_customer'
      and subject <> 'Chat dengan KaataGo Admin'
      and last_message_from_admin = true
      and coalesce(last_message_at, updated_at) < now() - interval '24 hours'
  loop
    update support_tickets
       set status = 'closed',
           closed_at = now(),
           closed_by = null,
           auto_closed = true,
           updated_at = now()
     where id = t.id;

    insert into support_messages (
      ticket_id, sender_email, sender_name, from_admin, body, is_system)
    values (t.id, 'system', null, true,
            'Tiket ditutup otomatis karena tidak ada tanggapan selama '
            '24 jam. Buat pengaduan baru kalau masalahnya belum selesai.',
            true);

    v_jumlah := v_jumlah + 1;
  end loop;

  return v_jumlah;
end;
$$;

-- ─────────────────────────────────────────────────────────────────────
-- Membersihkan tiket kembar yang terlanjur lahir
-- ─────────────────────────────────────────────────────────────────────
--
-- Yang dibuang hanya yang benar-benar kembar: judul, pelapor, dan isi
-- pesan pertamanya sama, lahir dalam menit yang sama, dan BELUM pernah
-- dibalas manusia. Yang sudah ada percakapannya tidak disentuh —
-- menghapus percakapan yang sudah dijawab jauh lebih merugikan daripada
-- menyisakan satu baris kembar.
with kembar as (
  select t.id,
         row_number() over (
           partition by t.reporter_email, t.subject,
                        date_trunc('minute', t.created_at)
           order by t.created_at
         ) as urutan
  from support_tickets t
  where not exists (
    select 1 from support_messages m
    where m.ticket_id = t.id
      and m.from_admin = true
      and m.sender_email <> 'system:greeting'
  )
)
delete from support_tickets
where id in (select id from kembar where urutan > 1);

-- ─────────────────────────────────────────────────────────────────────
-- Memeriksanya
-- ─────────────────────────────────────────────────────────────────────
--
--   select subject, count(*) from support_tickets
--   group by subject order by 2 desc;
--
--   -- Satu tiket harus berisi dua pesan saja saat baru dibuat:
--   select t.subject, count(m.id)
--   from support_tickets t join support_messages m on m.ticket_id = t.id
--   group by t.id, t.subject order by t.created_at desc limit 5;


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 113 dari 122 — support_pesan_kembar.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo — pesan kembar di dalam satu percakapan.
--
-- Jalankan SETELAH support_chat_rules.sql. Aman diulang.
--
-- Bagian 61 menjaga TIKET tidak lahir dua kali. Ia tidak menjaga
-- PESAN — dan percakapan yang sudah terlanjur berisi pesan ganda tetap
-- berisi pesan ganda selamanya, karena chat bebas memang sengaja
-- memakai percakapan yang sama terus-menerus.
--
-- Dua hal dikerjakan di sini: membersihkan yang sudah telanjur, dan
-- membuat pengulangannya mustahil.

begin;

-- ─────────────────────────────────────────────────────────────────────
-- Membersihkan yang sudah telanjur
-- ─────────────────────────────────────────────────────────────────────
--
-- Yang dibuang hanya yang benar-benar kembar: percakapan yang sama,
-- pengirim yang sama, isi yang sama persis, dalam detik yang sama. Yang
-- tertua disimpan.
--
-- Batas satu detik sengaja sempit. Orang yang mengirim "iya" dua kali
-- berjarak beberapa detik memang mengirimnya dua kali, dan menghapus
-- yang kedua berarti menghapus ucapan yang benar-benar diucapkan.
with kembar as (
  select id,
         row_number() over (
           partition by ticket_id, sender_email, body,
                        date_trunc('second', timezone('UTC', created_at))
           order by created_at
         ) as urutan
  from support_messages
)
delete from support_messages
where id in (select id from kembar where urutan > 1);

-- ─────────────────────────────────────────────────────────────────────
-- Membuat pengulangannya mustahil
-- ─────────────────────────────────────────────────────────────────────
--
-- Bukan lagi bergantung pada urutan pemeriksaan di aplikasi maupun di
-- fungsi. Basis data yang menolak barisnya, dan penolakan itu berlaku
-- untuk semua jalan masuk sekaligus — tombol yang diketuk dua kali,
-- permintaan yang diulang jaringan, maupun proses yang mati lalu
-- mencoba lagi.
--
-- `timezone('UTC', ...)` dipakai supaya ekspresinya immutable; Postgres
-- menolak mengindeks `date_trunc` atas timestamptz apa adanya, karena
-- hasilnya bergantung zona waktu sesi.
create unique index if not exists support_messages_tanpa_kembar
  on support_messages (
    ticket_id,
    sender_email,
    md5(body),
    date_trunc('second', timezone('UTC', created_at)));

-- Sapaan otomatis paling banyak satu per percakapan.
--
-- Terpisah dari indeks di atas karena alasannya berbeda: yang ini bukan
-- soal ketukan ganda, melainkan soal sapaan yang tidak boleh muncul lagi
-- setiap kali fungsinya dijalankan ulang.
create unique index if not exists support_messages_satu_sapaan
  on support_messages (ticket_id)
  where sender_email = 'system:greeting';

commit;

-- ─────────────────────────────────────────────────────────────────────
-- Memeriksanya
-- ─────────────────────────────────────────────────────────────────────
--
--   -- Harus kosong:
--   select ticket_id, sender_email, body, count(*)
--   from support_messages
--   group by ticket_id, sender_email, body,
--            date_trunc('second', timezone('UTC', created_at))
--   having count(*) > 1;
--
--   -- Percakapan yang baru dibuat harus berisi tepat dua pesan:
--   select t.subject, count(m.id) as pesan
--   from support_tickets t join support_messages m on m.ticket_id = t.id
--   group by t.id, t.subject
--   order by max(m.created_at) desc limit 5;


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 114 dari 122 — support_push_wording.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo — judul notifikasi chat tidak menyebut "pengaduan".
--
-- Jalankan SETELAH support_auto_reply.sql. Aman diulang.
--
-- Notifikasi chat selama ini berjudul "Pengaduan dari Budi". Yang
-- membacanya di layar kunci tidak punya cara tahu itu sebenarnya
-- pertanyaan biasa — dan yang mengirimnya merasa dituduh mengadu
-- padahal cuma bertanya.

create or replace function queue_push_support()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  t support_tickets;
  v_nama text;
  v_cuplikan text;
  v_admin record;
  v_chat boolean;
begin
  -- Sapaan otomatis tidak dikabarkan: orang yang baru menekan kirim
  -- sedang menatap layarnya.
  if new.sender_email = 'system:greeting' then
    return new;
  end if;

  select * into t from support_tickets where id = new.ticket_id;
  if t is null then return new; end if;

  v_chat := t.subject = 'Chat dengan KaataGo Admin';

  v_cuplikan := left(regexp_replace(new.body, E'[\n\r]+', ' ', 'g'), 90);

  if new.from_admin then
    insert into push_outbox (resto_id, event, payload) values (
      t.resto_id, 'support_message',
      jsonb_build_object(
        'audience', 'email',
        'email', t.reporter_email,
        'ticket_id', t.id::text,
        'title', case
          when v_chat then 'Balasan KaataGo Admin'
          else 'KaataGo Support — ' || t.subject
        end,
        'body', v_cuplikan
      )
    );
  else
    v_nama := coalesce(nullif(btrim(coalesce(t.reporter_name, '')), ''),
                       split_part(t.reporter_email, '@', 1));

    for v_admin in
      select distinct e.email
      from employees e
      where e.role = 'super_admin'
        and coalesce(e.active, true) = true
        and e.email is not null
    loop
      insert into push_outbox (resto_id, event, payload) values (
        null, 'support_message',
        jsonb_build_object(
          'audience', 'email',
          'email', v_admin.email,
          'ticket_id', t.id::text,
          'title', case
            when v_chat then 'Chat dari ' || v_nama
            else 'Pengaduan dari ' || v_nama
          end,
          'body', v_cuplikan
        )
      );
    end loop;
  end if;

  return new;
end;
$$;

-- ─────────────────────────────────────────────────────────────────────
-- Memeriksanya
-- ─────────────────────────────────────────────────────────────────────
--
--   select payload ->> 'title', payload ->> 'email', sent_at, error
--   from push_outbox where event = 'support_message'
--   order by created_at desc limit 5;
--
--   -- Siapa saja yang dianggap KaataGo Admin, dan sudah punya perangkat
--   -- terdaftar atau belum:
--   select e.email, d.token is not null as punya_perangkat, d.updated_at
--   from employees e
--   left join device_tokens d on d.email = e.email
--   where e.role = 'super_admin';


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 115 dari 122 — akun_gl_perusahaan_lengkap.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo — bagan akun perusahaan yang lengkap, dan jurnal yang
-- terlewat selama akunnya belum ada.
--
-- Jalankan SETELAH qris_statis.sql dan jurnal_cash_pickup_benar.sql.
-- Aman diulang.
--
-- ═══════════════════════════════════════════════════════════════════
-- Apa yang sebenarnya terjadi
-- ═══════════════════════════════════════════════════════════════════
--
-- Resto baru dibuatkan bagan akunnya oleh pemicu `trg_seed_gl_accounts`
-- lewat `seed_gl_accounts()`, yang membaca `_default_gl_accounts()`.
--
-- Fungsi itu dinyatakan ulang di tiga berkas, dan yang berlaku —
-- `qris_statis.sql`, posisi 91 — menjatuhkan EMPAT akun yang ada di
-- versi sebelumnya:
--
--   cash_pickup · cash_variance · company_cash · opening_balance
--
-- Sementara `company_bank` tidak pernah ada di satu pun dari ketiganya.
-- Ia hanya pernah dibuat oleh insert sekali-jalan di
-- `saldo_perusahaan.sql` — `from restaurants r` — yang menjangkau resto
-- yang SUDAH ADA saat itu, bukan yang lahir sesudahnya.
--
-- Jadi tiap merchant yang dibuat sesudah itu kehilangan lima akun.
--
-- ── Dan kehilangannya tidak berbunyi ─────────────────────────────────
--
-- Fungsi yang menulis jurnal memeriksa dulu:
--
--   if v_gl.gl_code is not null and v_gl.gl_code <> '' then ... end if;
--
-- Akunnya tidak ada berarti barisnya tidak ditulis — dan tindakannya
-- tetap SUKSES. Serah terima cash pickup tercatat diterima, uangnya
-- dinyatakan sampai, lalu tidak muncul di Saldo Perusahaan. Tanpa galat,
-- tanpa peringatan.
--
-- Periksa Pembukuan pun diam, karena pemeriksaannya ber-JOIN ke
-- `gl_accounts` yang sama: tidak ada akun berarti tidak ada temuan.
--
-- ═══════════════════════════════════════════════════════════════════
-- 1. Bagan akun bawaan, lengkap
-- ═══════════════════════════════════════════════════════════════════
--
-- Gabungan dari ketiga versi, ditambah `company_bank` yang belum pernah
-- ada. Nomornya mengikuti yang sudah dipakai di berkas-berkas
-- sebelumnya, supaya resto lama dan resto baru memakai nomor yang sama.

begin;

create or replace function _default_gl_accounts()
returns table (payment_method text, gl_code text, gl_name text)
language sql
immutable
as $$
  values
    -- Pemasukan
    ('cash',             '1950001', 'GL Kas Tunai'),
    ('qris',             '1950002', 'GL Penerimaan QRIS Dinamis'),
    ('transfer',         '1950003', 'GL Penerimaan Transfer'),
    -- Uangnya mendarat langsung di rekening merchant, tanpa penyedia
    -- pembayaran di tengahnya. Karena itu ia tidak pernah muncul di
    -- pencairan gateway, dan akunnya harus terpisah supaya angka yang
    -- menunggu dicairkan tidak menghitung uang yang sudah sampai.
    ('qris_static',      '1950004', 'GL Penerimaan QRIS Statis'),
    ('income_aggregate', '1950000', 'GL Pemasukan'),
    -- Keduanya juga pernah disemai dengan pola `from restaurants r`
    -- yang sama — insert sekali-jalan — jadi resto yang lahir
    -- sesudahnya tidak kebagian. Uang modal yang disetor dan selisih
    -- laci yang berlebih sama-sama hilang tanpa galat.
    ('capital',          '1940001', 'GL Setoran Modal'),
    ('other_income',     '1950009', 'GL Pendapatan Lain-lain'),
    -- Pajak & service
    ('ppn',              '1960001', 'GL PPN Keluaran'),
    ('service',          '1960002', 'GL Biaya Service'),
    -- Petty cash
    ('petty_cash',       '1980001', 'GL Petty Cash'),
    -- Total saldo & uang yang benar-benar dipegang perusahaan
    ('total_balance',    '1990001', 'GL Total Saldo'),
    ('company_cash',     '1990002', 'GL Saldo Cash Perusahaan'),
    ('company_bank',     '1990003', 'GL Saldo Bank Perusahaan'),
    ('opening_balance',  '1990004', 'GL Saldo Awal'),
    -- Suspense — titipan yang belum diakui masuk ke mana pun
    ('suspense',         '2100001', 'GL Suspense Setoran'),
    ('suspense_petty',   '2100002', 'GL Suspense Petty Cash'),
    ('cash_pickup',      '2100004', 'GL Cash Pickup'),
    -- Payment gateway, diskon, selisih laci
    ('gateway_fee',      '2200001', 'GL Biaya Payment Gateway'),
    ('discount',         '2200002', 'GL Diskon Penjualan'),
    ('cash_variance',    '2100003', 'GL Selisih Kasir');
$$;

commit;

-- ═══════════════════════════════════════════════════════════════════
-- 2. Resto yang sudah ada ikut dilengkapi
-- ═══════════════════════════════════════════════════════════════════
--
-- `seed_gl_accounts` memakai `on conflict do nothing`, jadi nomor yang
-- sudah disetel sendiri lewat Mapping GL Account TIDAK ditimpa. Yang
-- diisi hanya yang belum ada.

begin;

do $$
declare r record;
begin
  for r in select id from restaurants loop
    perform seed_gl_accounts(r.id);
  end loop;
end $$;

commit;

-- ═══════════════════════════════════════════════════════════════════
-- 3. Jurnal non-tunai yang terlewat → Saldo Bank Perusahaan
-- ═══════════════════════════════════════════════════════════════════
--
-- Ditanggalkan menurut tanggal PESANANNYA, bukan hari ini. Entri yang
-- semuanya bertanggal hari ini akan menggeser laporan tiap periode yang
-- sudah ditutup.
--
-- Aman diulang: pesanan yang sudah punya barisnya dilewati.
--
-- ⚠ YANG PERLU DIKETAHUI SEBELUM MENJALANKAN
--
-- Yang diisi hanya PENDAPATAN non-tunai. Uang yang pernah KELUAR dari
-- rekening — biaya yang dibayar transfer, penarikan, apa pun yang tidak
-- pernah dicatat di aplikasi ini — tidak ikut dikurangkan, karena
-- catatannya tidak ada.
--
-- Jadi angka Saldo Bank sesudah ini adalah TOTAL YANG PERNAH MASUK,
-- bukan sisa yang benar-benar ada di rekening sekarang. Kalau yang
-- diinginkan angka yang cocok dengan mutasi bank hari ini, yang tepat
-- bukan bagian ini melainkan satu baris saldo awal lewat menu Saldo
-- Perusahaan.

begin;

insert into gl_journal_entries (
  resto_id, entry_date, entry_time, gl_code, gl_name,
  reference_type, reference_id, amount, entry_type, description
)
select
  o.resto_id,
  (o.created_at at time zone 'Asia/Jakarta')::date,
  (o.created_at at time zone 'Asia/Jakarta')::time,
  a.gl_code,
  a.gl_name,
  'order',
  o.id::text,
  o.total,
  'credit',
  'Masuk rekening #' || upper(substr(o.id::text, 1, 8)) || ' (backfill)'
from orders o
join gl_accounts a
  on a.resto_id = o.resto_id
 and a.payment_method = 'company_bank'
 and coalesce(a.gl_code, '') <> ''
where o.payment_status = 'paid'
  -- Tunai tidak ikut: ia masuk laci, dan perjalanannya ke perusahaan
  -- lewat setoran atau cash pickup — bukan lewat rekening.
  and _normalize_payment_method(o.source, o.payment_method)
        in ('qris', 'qris_static', 'transfer')
  -- Pembukuan KaataGo sendiri tidak punya penjualan resto.
  and o.resto_id <> 'kaatago'
  and not exists (
    select 1 from gl_journal_entries j
    where j.resto_id = o.resto_id
      and j.reference_type = 'order'
      and j.reference_id = o.id::text
      and j.gl_code = a.gl_code
  );

commit;

-- ═══════════════════════════════════════════════════════════════════
-- 4. Jurnal serah terima cash pickup yang terlewat
-- ═══════════════════════════════════════════════════════════════════
--
-- Dua kaki, sama seperti yang ditulis `terima_pickup`:
--
--   debit  GL Cash Pickup              — uang meninggalkan titipan
--   kredit GL Saldo Cash Perusahaan    — dan sampai di perusahaan
--
-- Ditanggalkan menurut `received_at`, saat serah terimanya benar-benar
-- terjadi — bukan `now()`, yang akan menaruh serah terima bulan lalu di
-- bulan ini.
--
-- Nominalnya `received_amount`, yang benar-benar dihitung saat diterima,
-- bukan `amount` yang dicatat kasir. Kalau keduanya berbeda, itu
-- selisihnya — dan yang masuk perusahaan adalah yang dihitung.

begin;

-- Kaki pertama: titipan dilepas.
insert into gl_journal_entries (
  resto_id, entry_date, entry_time, gl_code, gl_name,
  reference_type, reference_id, amount, entry_type, description
)
select
  d.resto_id,
  (d.received_at at time zone 'Asia/Jakarta')::date,
  (d.received_at at time zone 'Asia/Jakarta')::time,
  a.gl_code,
  a.gl_name,
  'cash_deposit',
  d.id::text,
  coalesce(d.received_amount, d.amount),
  'debit',
  'Serah terima pickup #' || upper(substr(d.id::text, 1, 8)) || ' (backfill)'
from cash_deposits d
join gl_accounts a
  on a.resto_id = d.resto_id
 and a.payment_method = 'cash_pickup'
 and coalesce(a.gl_code, '') <> ''
where coalesce(d.method, 'setor') = 'pickup'
  and d.received_at is not null
  and not exists (
    select 1 from gl_journal_entries j
    where j.resto_id = d.resto_id
      and j.reference_type = 'cash_deposit'
      and j.reference_id = d.id::text
      and j.gl_code = a.gl_code
  );

-- Kaki kedua: uangnya sampai di perusahaan.
insert into gl_journal_entries (
  resto_id, entry_date, entry_time, gl_code, gl_name,
  reference_type, reference_id, amount, entry_type, description
)
select
  d.resto_id,
  (d.received_at at time zone 'Asia/Jakarta')::date,
  (d.received_at at time zone 'Asia/Jakarta')::time,
  a.gl_code,
  a.gl_name,
  'cash_deposit',
  d.id::text,
  coalesce(d.received_amount, d.amount),
  'credit',
  'Terima cash pickup #' || upper(substr(d.id::text, 1, 8)) || ' (backfill)'
from cash_deposits d
join gl_accounts a
  on a.resto_id = d.resto_id
 and a.payment_method = 'company_cash'
 and coalesce(a.gl_code, '') <> ''
where coalesce(d.method, 'setor') = 'pickup'
  and d.received_at is not null
  and not exists (
    select 1 from gl_journal_entries j
    where j.resto_id = d.resto_id
      and j.reference_type = 'cash_deposit'
      and j.reference_id = d.id::text
      and j.gl_code = a.gl_code
  );

commit;

-- ═══════════════════════════════════════════════════════════════════
-- Memeriksanya
-- ═══════════════════════════════════════════════════════════════════
--
-- Yang terisi barusan, per merchant:
--
--   select r.name, j.gl_name, count(*) as baris,
--          to_char(sum(j.amount), 'FM999G999G999G999') as total
--   from gl_journal_entries j
--   join restaurants r on r.id = j.resto_id
--   where j.description like '%(backfill)'
--   group by r.name, j.gl_name
--   order by r.name, j.gl_name;
--
-- Masih ada merchant yang akunnya belum lengkap?
--
--   select r.name, p.pm as akun_yang_hilang
--   from restaurants r
--   cross join (values ('company_cash'), ('company_bank'),
--                      ('cash_pickup'), ('opening_balance'),
--                      ('cash_variance')) p(pm)
--   where not exists (
--     select 1 from gl_accounts a
--     where a.resto_id = r.id and a.payment_method = p.pm
--       and coalesce(a.gl_code, '') <> ''
--   )
--   order by r.name, p.pm;


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 116 dari 122 — lunas_langsung_disiapkan.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo — pesanan yang lunas langsung masuk Diproses.
--
-- Jalankan SETELAH mark_order_paid.sql. Aman diulang.
--
-- ═══════════════════════════════════════════════════════════════════
-- Kenapa di basis data, bukan di aplikasi
-- ═══════════════════════════════════════════════════════════════════
--
-- `payment_status` jadi 'paid' dari enam tempat yang berbeda:
--
--   mark_order_paid()        — pelanggan QRIS dari HP-nya sendiri
--   payment_gateway          — webhook penyedia pembayaran
--   qris_hangus              — pelunasan setelah QR kedaluwarsa
--   settleCashPayment()      — kasir menerima tunai (UPDATE langsung)
--   settlePayment()          — kasir mengganti cara bayarnya
--   insert pesanan           — penjualan kasir yang lahir sudah lunas
--
-- Tiga yang pertama fungsi SQL, dua berikutnya UPDATE langsung dari
-- aplikasi, yang terakhir INSERT. Menaruh aturannya di aplikasi berarti
-- menuliskannya enam kali dan melupakannya di tempat ketujuh — dan yang
-- terlupa tidak akan berbunyi: pesanannya cuma diam di Menunggu
-- Diproses sampai ada yang menyadarinya.
--
-- Satu pemicu BEFORE menjangkau keenamnya.
--
-- ── Kenapa BEFORE, bukan AFTER ───────────────────────────────────────
--
-- BEFORE mengubah barisnya sebelum ditulis: satu kali tulis, dan tidak
-- ada pemicu yang memanggil dirinya sendiri. AFTER harus menjalankan
-- UPDATE kedua — yang membangunkan pemicu ini lagi, mengirim dua
-- payload realtime untuk satu perubahan, dan membuat tiap pelanggan yang
-- membuka menu menerima barisnya dua kali.

begin;

create or replace function _pesanan_lunas_langsung_disiapkan()
returns trigger
language plpgsql
as $fn$
begin
  -- Hanya dari 'waiting'.
  --
  -- Sengaja bukan "apa pun selain done": pesanan yang sudah ditandai
  -- selesai lalu cara bayarnya diperbaiki kasir TIDAK boleh kembali ke
  -- Diproses. Yang terlihat waiter adalah pesanan selesai yang
  -- tiba-tiba muncul lagi di antrean, tanpa ada yang memesannya.
  --
  -- 'cancelled' juga tidak ikut, dengan alasan yang sama.
  if new.payment_status = 'paid'
     and coalesce(new.kitchen_status, 'waiting') = 'waiting' then
    new.kitchen_status := 'onProgress';
  end if;
  return new;
end;
$fn$;

-- `update of payment_status` saja, bukan seluruh kolom.
--
-- Baris pesanan diperbarui sering — status dapur, barang yang sudah
-- siap, catatan. Pemicu yang bangun di tiap perubahan itu bekerja
-- berkali-kali untuk menjawab pertanyaan yang jawabannya tidak berubah.
--
-- `kitchen_status` sengaja TIDAK ikut dalam daftar. Kalau ikut, siapa
-- pun yang nanti menambahkan tombol "kembalikan ke Menunggu" akan
-- mendapati tombolnya tidak bekerja — statusnya dilontarkan balik ke
-- Diproses di dalam transaksi yang sama, tanpa jejak.
drop trigger if exists trg_lunas_langsung_disiapkan on orders;
create trigger trg_lunas_langsung_disiapkan
  before insert or update of payment_status on orders
  for each row execute function _pesanan_lunas_langsung_disiapkan();

commit;

-- ═══════════════════════════════════════════════════════════════════
-- Pesanan hari ini yang sudah lunas tapi masih menunggu
-- ═══════════════════════════════════════════════════════════════════
--
-- Mereka berada di keadaan yang sudah tidak ada lagi dalam alur baru:
-- lunas, tapi menunggu konfirmasi yang tombolnya dicabut.
--
-- ── Kenapa hanya hari ini ────────────────────────────────────────────
--
-- `watchAktif` — yang mengisi layar Status Pesanan — tidak menyaring
-- tanggal; ia mengambil sejumlah pesanan terbaru. Mendorong SELURUH
-- pesanan lunas-tapi-menunggu sejak hari pertama ke Diproses berarti
-- membangkitkan pesanan berbulan lalu ke dalam antrean waiter hari ini.
--
-- Yang kemarin dan sebelumnya ditinggalkan apa adanya. Itu riwayat, dan
-- riwayat tidak perlu diperbaiki supaya cocok dengan alur yang baru.

begin;

update orders
set kitchen_status = 'onProgress'
where payment_status = 'paid'
  and coalesce(kitchen_status, 'waiting') = 'waiting'
  and created_at >= date_trunc('day', now() at time zone 'Asia/Jakarta')
                      at time zone 'Asia/Jakarta';

commit;

-- ═══════════════════════════════════════════════════════════════════
-- Memeriksanya
-- ═══════════════════════════════════════════════════════════════════
--
-- Pemicunya terpasang?
--
--   select tgname, tgenabled
--   from pg_trigger
--   where tgrelid = 'orders'::regclass and not tgisinternal;
--
-- Masih ada yang lunas tapi menunggu? (hari ini harus 0)
--
--   select (created_at at time zone 'Asia/Jakarta')::date as tanggal,
--          count(*)
--   from orders
--   where payment_status = 'paid'
--     and coalesce(kitchen_status, 'waiting') = 'waiting'
--   group by 1
--   order by 1 desc;


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 117 dari 122 — push_pending_payment_qris.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo — pesanan pelanggan yang menunggu dibayar juga berbunyi
-- untuk QRIS Statis, bukan cuma tunai.
--
-- Jalankan SETELAH push_notifications.sql. Aman diulang.
--
-- ═══════════════════════════════════════════════════════════════════
-- Yang salah
-- ═══════════════════════════════════════════════════════════════════
--
-- `queue_push_pending_payment` menyaring `new.payment_method = 'cash'`.
-- Waktu ia ditulis, tunai memang satu-satunya cara bayar yang
-- menyisakan pekerjaan di kasir.
--
-- QRIS Statis menyisakan pekerjaan yang sama — kasir yang menyatakan
-- lunasnya, karena QR statis tidak membawa nominal dan tidak ada kabar
-- apa pun dari penyedia pembayaran. Tapi saringan itu tidak pernah
-- ikut diperlebar, jadi pesanan QRIS Statis masuk ke Pending Payment
-- tanpa satu pun pemberitahuan.
--
-- Tidak ada galat. Pesanannya ada di daftar, cuma tidak ada yang tahu
-- ia datang.
--
-- ── Memakai `isAwaitingPayment`-nya aplikasi, bukan daftar cara bayar
--
-- Aplikasi menentukan "menunggu dibayar" begitu: pesanan dari pelanggan
-- yang pembayarannya masih pending — tanpa menyebut cara bayarnya sama
-- sekali (`CustomerOrder.isAwaitingPayment`).
--
-- Fungsi ini sekarang bertanya dengan cara yang sama. Daftar cara bayar
-- yang ditulis tangan di sini adalah daftar yang akan ketinggalan lagi
-- pada cara bayar berikutnya — persis yang baru saja terjadi.

begin;

create or replace function queue_push_pending_payment()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_cara text;
begin
  -- Tidak menyaring cara bayarnya.
  --
  -- Pesanan pelanggan yang pembayarannya masih pending SELALU
  -- menyisakan pekerjaan di kasir, cara bayarnya apa pun. Yang
  -- membedakan cuma kalimatnya.
  if new.source = 'customer' and new.payment_status = 'pending' then
    v_cara := case new.payment_method
      when 'cash' then 'Pelanggan memilih bayar tunai di kasir'
      when 'qris_static' then 'Pelanggan bayar QRIS — tunggu bukti transfernya'
      else 'Menunggu pembayaran'
    end;

    insert into push_outbox (resto_id, event, payload) values (
      new.resto_id, 'pending_payment',
      jsonb_build_object(
        -- Sama dengan yang punya akses menu Pending Payment di
        -- `lib/utils/katalog_menu.dart`. Peran yang tidak bisa membuka
        -- layarnya tidak perlu dibangunkan olehnya.
        'audience', 'role', 'roles', array['kasir', 'admin', 'owner'],
        'title', 'Pesanan menunggu dibayar',
        'body', v_cara || ' — #' || upper(substr(new.id::text, 1, 8))
      )
    );
  end if;
  return new;
end;
$$;

commit;

-- ═══════════════════════════════════════════════════════════════════
-- Memeriksanya
-- ═══════════════════════════════════════════════════════════════════
--
-- Pemicunya masih terpasang? (fungsinya diganti, pemicunya tidak)
--
--   select tgname from pg_trigger
--   where tgrelid = 'orders'::regclass
--     and tgname = 'trg_queue_push_pending_payment';
--
-- Yang terkirim belakangan — isi kalimatnya menyebut cara bayarnya,
-- jadi tidak perlu disambungkan ke tabel pesanan:
--
--   select payload->>'body' as kabar, created_at
--   from push_outbox
--   where event = 'pending_payment'
--     and created_at > now() - interval '2 days'
--   order by created_at desc
--   limit 20;
--
-- Masih ada pesanan menunggu bayar yang TIDAK punya barisnya?
-- (harus 0 untuk pesanan sesudah query ini dijalankan)
--
--   select o.id, o.payment_method, o.created_at
--   from orders o
--   where o.source = 'customer'
--     and o.payment_status = 'pending'
--     and o.created_at > now() - interval '1 day'
--     and not exists (
--       select 1 from push_outbox p
--       where p.event = 'pending_payment'
--         and p.resto_id = o.resto_id
--         and p.payload->>'body' like '%' ||
--             upper(substr(o.id::text, 1, 8))
--     );


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 118 dari 122 — uam_paket.sql
-- ═══════════════════════════════════════════════════════════════════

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


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 119 dari 122 — transfer_saldo_cash.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo — Transfer Saldo Cash: memindahkan uang tunai ke non-tunai.
--
-- Aman diulang.
--
-- ── Kenapa tabel sendiri ─────────────────────────────────────────────
--
-- Uang yang disetor ke rekening bukan pemasukan dan bukan pengeluaran:
-- jumlah uang merchant tidak berubah sepeser pun, cuma tempatnya yang
-- pindah. Mencatatnya sebagai pengeluaran akan membuat total saldonya
-- turun untuk uang yang masih utuh; mencatatnya sebagai pemasukan di
-- sisi bank akan membuatnya naik dua kali.
--
-- Jadi ia dicatat apa adanya — sebagai perpindahan — dan Total Saldo
-- mengurangkannya dari kantong tunai lalu menambahkannya ke kantong
-- non-tunai.
--
-- ── Tanpa persetujuan ────────────────────────────────────────────────
--
-- Tidak ada alur pengajuan di sini: yang memindahkan uang perusahaan
-- memang yang berwenang atasnya. Yang dijaga jejaknya — tiap baris
-- menyebut siapa yang memindahkan dan kapan, dan itu tidak bisa diubah
-- sesudahnya.

begin;

create table if not exists cash_transfers (
  id uuid primary key default gen_random_uuid(),
  resto_id uuid not null references restaurants(id),
  amount integer not null check (amount > 0),

  -- Bukti transfernya OPSIONAL.
  --
  -- Disimpan base64 di barisnya, sama seperti nota pengeluaran dan
  -- bukti setoran — tidak ada bucket baru yang perlu disiapkan dan
  -- dijaga izinnya.
  --
  -- Mewajibkannya berarti pemindahan yang buktinya belum sempat
  -- difoto tidak tercatat sama sekali, dan yang tidak tercatat
  -- membuat saldo tunai terlihat lebih besar daripada isi laci.
  proof_base64 text,

  note text,

  -- Email yang memindahkan. Bukan user_id: yang membaca riwayatnya
  -- mencari orang, dan email adalah yang mereka kenali.
  created_by text not null,
  created_at timestamptz not null default now()
);

create index if not exists cash_transfers_resto_waktu_idx
  on cash_transfers (resto_id, created_at desc);

alter table cash_transfers enable row level security;

-- Yang memegang uangnya yang memindahkannya.
drop policy if exists "cash_transfers: staff read" on cash_transfers;
create policy "cash_transfers: staff read" on cash_transfers
  for select using (
    is_resto_employee(resto_id, array['owner', 'admin', 'finance', 'kasir']));

drop policy if exists "cash_transfers: staff insert" on cash_transfers;
create policy "cash_transfers: staff insert" on cash_transfers
  for insert with check (
    is_resto_employee(resto_id, array['owner', 'admin', 'finance', 'kasir']));

-- Menghapus perpindahan mengubah kedua saldo sekaligus, jadi hanya
-- yang bertanggung jawab atas keduanya yang boleh.
drop policy if exists "cash_transfers: finance delete" on cash_transfers;
create policy "cash_transfers: finance delete" on cash_transfers
  for delete using (
    is_resto_employee(resto_id, array['owner', 'admin', 'finance']));

commit;


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 120 dari 122 — employee_jejak_audit.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo — jejak waktu dan hapus yang bisa dibatalkan di tabel employees.
--
-- Jalankan SETELAH employee_surrogate_key.sql. Aman dijalankan
-- berulang kali.
--
-- Empat kolom:
--
--   created_date  kapan barisnya dibuat
--   updated_date  kapan terakhir diubah, diisi trigger
--   last_login    kapan orangnya terakhir masuk
--   is_delete     1 = dihapus dari layar, 0 = masih ada
--
-- is_delete menggantikan DELETE yang sesungguhnya. Yang menghapus
-- karyawan dari layar admin sering salah orang, dan sampai sekarang
-- satu-satunya cara memperbaikinya adalah mendaftarkannya lagi dari
-- nol — kehilangan sejak kapan dia bekerja dan kapan terakhir masuk.
-- Dengan penanda, barisnya tetap utuh dan bisa dikembalikan.

begin;

alter table employees
  add column if not exists created_date timestamptz not null default now(),
  add column if not exists updated_date timestamptz not null default now(),
  add column if not exists last_login timestamptz,
  add column if not exists is_delete smallint not null default 0;

-- Hanya 0 atau 1. Tanpa ini, satu salah ketik (is_delete = 2) membuat
-- barisnya hilang dari daftar yang hidup DAN dari daftar yang terhapus
-- — tidak terlihat di mana pun, tanpa ada yang tahu.
do $$
begin
  if not exists (
    select 1 from pg_constraint
    where conrelid = 'employees'::regclass
      and conname = 'employees_is_delete_check'
  ) then
    alter table employees add constraint employees_is_delete_check
      check (is_delete in (0, 1));
  end if;
end $$;

-- updated_date diisi database, bukan aplikasi.
--
-- Diisi aplikasi, ia mencatat jam perangkat yang mengirimnya — dan
-- ponsel kasir yang jamnya mundur dua hari akan menulis "terakhir
-- diubah" di masa lalu, di belakang perubahan yang sudah tersimpan.
create or replace function set_employee_updated_date()
returns trigger
language plpgsql
as $$
begin
  new.updated_date := now();
  -- created_date tidak boleh ikut berubah. Satu UPDATE yang membawa
  -- seluruh baris (dan aplikasinya memang begitu) akan menimpanya
  -- dengan nilai apa pun yang dikirim, termasuk now().
  new.created_date := old.created_date;
  return new;
end $$;

drop trigger if exists trg_employees_updated_date on employees;
create trigger trg_employees_updated_date
  before update on employees
  for each row execute function set_employee_updated_date();

-- Keunikan (email, resto_id) kini hanya berlaku untuk baris yang hidup.
--
-- Tetap berlaku untuk semuanya, mendaftarkan kembali orang yang pernah
-- dihapus akan ditolak sebagai duplikat — dan yang menolaknya adalah
-- baris yang sudah tidak terlihat di layar mana pun. Buntu yang tidak
-- bisa dijelaskan kepada yang mengalaminya.
drop index if exists employees_email_resto_uidx;
do $$
begin
  begin
    create unique index if not exists employees_email_resto_uidx
      on employees (email, resto_id) nulls not distinct
      where is_delete = 0;
  exception when syntax_error or feature_not_supported then
    create unique index if not exists employees_email_resto_uidx
      on employees (email, resto_id)
      where is_delete = 0;
  end;
end $$;

-- Daftar karyawan selalu menyaring is_delete.
create index if not exists idx_employees_hidup
  on employees (resto_id) where is_delete = 0;

commit;


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 121 dari 122 — menu_paket_segar.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo — daftar menu per paket disegarkan.
--
-- Jalankan SETELAH paket_langganan.sql. Aman dijalankan berulang kali.
--
-- Kedua daftar ini masih menyebut Riwayat Kasir dan Pesanan Masuk —
-- dua layar yang sudah dilebur jadi Riwayat Pesanan — dan belum tahu
-- sama sekali tentang Total Saldo, Transfer Saldo Cash, Pengeluaran,
-- dan Pengaturan.
--
-- Akibatnya: paket Basic TIDAK menutup keempat menu baru itu, karena
-- yang ditutupnya adalah selisih terhadap daftar "seluruh menu" yang
-- tidak pernah menyebutnya. Merchant Basic memakainya tanpa ada satu
-- pun galat yang memberitahukannya.
--
-- Basis data tidak bisa melihat katalog menu di dalam APK, jadi yang
-- menjaga keduanya tetap sama adalah `test/paket_langganan_test.dart`.

begin;

create or replace function _menu_semua()
returns text[]
language sql
immutable
as $$
  select array[
    'Shift Kasir', 'Kasir / Input Pesanan', 'Layar Pelanggan',
    'Pending Payment', 'Riwayat Pesanan', 'Status Pesanan',
    'Laporan Penjualan', 'Pemasukan', 'Saldo & Pengeluaran',
    'Total Saldo', 'Transfer Saldo Cash', 'Pengeluaran', 'Pengaturan',
    'Setor Saldo Cash', 'Terima Cash Pickup', 'Saldo Perusahaan',
    'Pembayaran dari KaataGo', 'Periksa Pembukuan', 'Tutup Buku',
    'Rekonsiliasi Bank', 'Mapping GL Account', 'Jurnal GL',
    'Laporan Transaksi', 'Pencairan Gateway', 'Tagihan Langganan',
    'Kelola Produk', 'Kelola Karyawan', 'Diskon', 'Kirim Pengumuman',
    'Kategori', 'Level', 'Info Merchant', 'QR Meja',
    'Pengaturan Pembayaran', 'Rekening Perusahaan',
    'Absensi', 'Absensi Karyawan', 'Payroll'
  ];
$$;

create or replace function _menu_paket_basic()
returns text[]
language sql
immutable
as $$
  select array[
    -- Penjualan
    'Kasir / Input Pesanan',
    'Layar Pelanggan',
    'Pending Payment',
    -- Riwayat Kasir dan Pesanan Masuk sudah dilebur jadi satu layar.
    'Riwayat Pesanan',
    -- Shift kasir
    'Shift Kasir',
    -- Keuangan harian
    'Saldo & Pengeluaran',
    'Setor Saldo Cash',
    -- Penerus ketiganya, sejak saldo merchant berdiri sendiri.
    -- Ditinggalkan di luar, Basic kehilangan kemampuan yang sudah
    -- dipakainya selama ini hanya karena menunya berganti nama.
    'Total Saldo',
    'Transfer Saldo Cash',
    'Pengeluaran',
    -- Setelan dasar: tanpa ini tidak ada cara mengganti tema atau
    -- membaca versi aplikasinya.
    'Pengaturan',
    -- Info merchant dan info pembayaran
    'Info Merchant',
    'Pengaturan Pembayaran',
    -- Absensi dirinya sendiri tetap dibuka: ia bukan fitur pembukuan,
    -- dan mengunci orang dari menyatakan dirinya sudah datang bekerja
    -- adalah pembatasan yang menyakiti orang yang salah.
    'Absensi'
  ];
$$;

commit;


-- ═══════════════════════════════════════════════════════════════════
-- BAGIAN 122 dari 122 — resto_uuid_employee_resto.sql
-- ═══════════════════════════════════════════════════════════════════

-- KaataGo — id resto jadi uuid, dan penempatan karyawan pindah ke
-- tabelnya sendiri. DATANYA DIBAWA, tidak dikosongkan.
--
-- Jalankan SETELAH seluruh berkas skema lain. Aman dijalankan berulang
-- kali: kalau id resto sudah uuid, ia berhenti tanpa mengubah apa pun.
--
-- ── Apa yang berubah ─────────────────────────────────────────────────
--
--   1. restaurants.id jadi uuid, dibuat database. Tidak ada lagi slug
--      yang diketik manusia.
--
--   2. Kolom resto_id di 61 tabel ikut jadi uuid, isinya DIPETAKAN
--      dari slug lamanya — bukan dibuang.
--
--   3. employees jadi murni data orang, satu baris per email.
--      Penempatannya pindah ke employee_resto.
--
-- ── ⚠️ STIKER QR MEJA YANG SUDAH TERCETAK BERHENTI BERFUNGSI ─────────
--
-- Isinya menyimpan id resto, dan id itu berubah. Gagalnya diam-diam:
-- tautannya tetap terbuka, menunya saja yang kosong. Tiap merchant
-- harus mencetak ulang seluruh stiker mejanya.
--
-- ── Versi sebelumnya mengosongkan semuanya ───────────────────────────
--
-- Berkas ini dulu dibuka dengan `truncate table restaurants cascade`,
-- yang menjalar ke 61 tabel. Itu diputuskan saat datanya memang akan
-- ditinggalkan. Sesudah data produksi dipindahkan antar proyek
-- Supabase, keputusan itu tidak berlaku lagi — jadi pemetaannya
-- ditulis ulang di sini: lebih panjang, tidak menghapus apa pun.
-- Versi lamanya disimpan sebagai `.LAMA-MENGOSONGKAN.sql`.

begin;

-- ─────────────────────────────────────────────────────────────────────
-- 1. Peta slug → uuid
-- ─────────────────────────────────────────────────────────────────────
--
-- Tabel biasa, bukan temporary: stiker QR meja yang sudah tercetak
-- menyimpan slug lamanya, jadi peta ini satu-satunya jembatan untuk
-- menelusuri merchant mana yang dulu bernama apa.
create table if not exists resto_id_lama (
  slug text primary key,
  uuid_baru uuid not null,
  dipetakan_pada timestamptz not null default now()
);

do $$
begin
  if (select data_type from information_schema.columns
       where table_schema = 'public' and table_name = 'restaurants'
         and column_name = 'id') = 'uuid' then
    raise exception 'restaurants.id sudah uuid — migrasi ini sudah pernah dijalankan.';
  end if;
end $$;

insert into resto_id_lama (slug, uuid_baru)
select id, gen_random_uuid() from restaurants
on conflict (slug) do nothing;

-- ─────────────────────────────────────────────────────────────────────
-- 2. Lepas seluruh foreign key yang menunjuk restaurants
-- ─────────────────────────────────────────────────────────────────────
--
-- Definisinya disimpan apa adanya lalu dipasang kembali di langkah 6.
-- Ditulis ulang dengan tangan, satu `on delete cascade` yang terlupa
-- menyisakan baris yatim yang baru ketahuan berbulan-bulan kemudian.
-- Bukan hanya yang menunjuk restaurants.
--
-- Ada kunci asing GABUNGAN yang menyebut resto_id tapi menunjuk tabel
-- lain — `expenses(resto_id, gl_code) → gl_accounts(resto_id, code)`,
-- misalnya. Begitu tipe satu sisinya berubah dan sisi lain belum,
-- Postgres menolak membangunnya kembali:
--
--   ERROR: foreign key constraint ... cannot be implemented
--
-- Jadi yang dilepas adalah SETIAP kunci asing yang menyentuh kolom
-- itu, dari sisi mana pun.
create temporary table _fk_resto on commit drop as
select con.conname as nama,
       con.conrelid::regclass::text as tabel,
       pg_get_constraintdef(con.oid) as definisi
  from pg_constraint con
 where con.contype = 'f'
   and connamespace = 'public'::regnamespace
   and (con.confrelid = 'restaurants'::regclass
        or pg_get_constraintdef(con.oid) ~ '\m(resto_id|restaurant_id)\M');

do $$
declare r record;
begin
  for r in select * from _fk_resto loop
    execute format('alter table %s drop constraint %I', r.tabel, r.nama);
  end loop;
end $$;

-- ─────────────────────────────────────────────────────────────────────
-- 3. Tulis ulang isinya: slug → uuid, masih sebagai teks
-- ─────────────────────────────────────────────────────────────────────
--
-- Dicari lewat katalog, bukan daftar yang ditulis tangan. Ada 61 tabel
-- berkolom resto_id; daftar manual sepanjang itu pasti meleset, dan
-- tabel yang terlewat akan menyimpan slug yang tidak menunjuk merchant
-- mana pun — tanpa galat, karena kunci asingnya sedang dilepas.
do $$
declare c record; n bigint; total bigint := 0;
begin
  for c in
    select table_name, column_name
      from information_schema.columns
     where table_schema = 'public'
       and column_name in ('resto_id', 'restaurant_id')
       and data_type in ('text', 'character varying')
       and table_name <> 'resto_id_lama'
  loop
    execute format(
      'update public.%I t set %I = p.uuid_baru::text
         from resto_id_lama p where t.%I = p.slug',
      c.table_name, c.column_name, c.column_name);
    get diagnostics n = row_count;
    total := total + n;
    if n > 0 then
      raise notice '  %.% → % baris', c.table_name, c.column_name, n;
    end if;
  end loop;
  raise notice 'Total % baris dipetakan.', total;
end $$;

-- Array jsonb yang menyimpan daftar id resto, bukan kolom tunggal.
--
-- `billing_discounts.resto_ids` dan `vouchers.resto_ids` berisi daftar
-- merchant yang berhak atas satu diskon atau voucher. Isinya slug, dan
-- gelung di atas hanya menyentuh kolom resto_id biasa — jadi tanpa ini
-- diskonnya tetap menunjuk merchant yang id-nya sudah tidak ada, dan
-- diam-diam berhenti berlaku untuk siapa pun.
do $$
declare c record; n bigint;
begin
  for c in
    select table_name, column_name
      from information_schema.columns
     where table_schema = 'public' and data_type = 'jsonb'
       and column_name in ('resto_ids', 'restaurant_ids')
  loop
    execute format($f$
      update public.%I t
         set %I = coalesce((
               select jsonb_agg(coalesce(p.uuid_baru::text, e.nilai))
                 from jsonb_array_elements_text(t.%I) e(nilai)
                 left join resto_id_lama p on p.slug = e.nilai
             ), t.%I)
       where jsonb_array_length(t.%I) > 0 $f$,
      c.table_name, c.column_name, c.column_name, c.column_name, c.column_name);
    get diagnostics n = row_count;
    if n > 0 then
      raise notice '  %.% (jsonb) → % baris', c.table_name, c.column_name, n;
    end if;
  end loop;
end $$;

update restaurants r set id = p.uuid_baru::text
  from resto_id_lama p where r.id = p.slug;

-- ─────────────────────────────────────────────────────────────────────
-- 4. employee_resto — dibangun SEBELUM resto_id dibuang
-- ─────────────────────────────────────────────────────────────────────
create table if not exists employee_resto (
  uuid uuid primary key default gen_random_uuid(),
  employee_uuid uuid not null,
  resto_uuid uuid not null,
  created_date timestamptz not null default now(),
  updated_date timestamptz not null default now(),
  is_delete smallint not null default 0 check (is_delete in (0, 1))
);

-- Satu orang satu baris employees; penempatannya jadi baris di sini.
--
-- Beberapa email punya baris ganda, karena dulu satu orang berarti
-- satu baris PER MERCHANT. Yang dipertahankan baris yang AKTIF dan
-- paling awal — menampilkan "nonaktif" untuk orang yang masih bekerja
-- di merchant lain adalah keterangan yang salah.
create temporary table _orang_utama on commit drop as
select distinct on (lower(email)) lower(email) as email, id
  from employees
 where coalesce(is_delete, 0) = 0
 order by lower(email), active desc, created_date nulls last, id;

insert into employee_resto (employee_uuid, resto_uuid, is_delete)
select o.id, e.resto_id::uuid, coalesce(e.is_delete, 0)
  from employees e
  join _orang_utama o on o.email = lower(e.email)
 where e.resto_id is not null and e.resto_id <> '';

-- Baris employees yang kembar dibuang; penempatannya sudah
-- terselamatkan di employee_resto di atas.
delete from employees e
 where coalesce(e.is_delete, 0) = 0
   and not exists (select 1 from _orang_utama o where o.id = e.id);

-- ─────────────────────────────────────────────────────────────────────
-- 5a. Lepas kebijakan RLS yang menyebut kolomnya
-- ─────────────────────────────────────────────────────────────────────
--
-- Postgres menolak mengubah tipe kolom yang dipakai definisi kebijakan:
--
--   ERROR: cannot alter type of a column used in a policy definition
--
-- Jadi seluruh kebijakan di skema public disimpan apa adanya, dilepas,
-- lalu dipasang kembali di langkah 6b. Disimpan SEMUA, bukan hanya
-- yang menyebut resto_id: yang menyebutnya lewat pemanggilan fungsi
-- tidak terlihat dari teks definisinya, dan satu yang terlewat berarti
-- satu tabel yang kehilangan penjagaannya tanpa ada yang tahu.
create temporary table _pol on commit drop as
select schemaname, tablename, policyname, permissive, roles, cmd, qual, with_check
  from pg_policies
 where schemaname = 'public';

do $$
declare r record;
begin
  for r in select * from _pol loop
    execute format('drop policy %I on %I.%I',
                   r.policyname, r.schemaname, r.tablename);
  end loop;
  raise notice '% kebijakan dilepas sementara.', (select count(*) from _pol);
end $$;

-- ─────────────────────────────────────────────────────────────────────
-- 5. Ubah tipe kolomnya jadi uuid
-- ─────────────────────────────────────────────────────────────────────
do $$
declare c record;
begin
  for c in
    select table_name, column_name
      from information_schema.columns
     where table_schema = 'public'
       and column_name in ('resto_id', 'restaurant_id')
       and data_type <> 'uuid'
       and table_name <> 'resto_id_lama'
  loop
    execute format(
      'alter table public.%I alter column %I type uuid using nullif(%I, '''')::uuid',
      c.table_name, c.column_name, c.column_name);
  end loop;
end $$;

alter table restaurants alter column id type uuid using id::uuid;
alter table restaurants alter column id set default gen_random_uuid();

-- ─────────────────────────────────────────────────────────────────────
-- 5b. Fungsi yang menerima id resto ikut berganti tipe
-- ─────────────────────────────────────────────────────────────────────
--
-- Ada puluhan fungsi bertanda tangan `p_resto_id text`. Dibiarkan,
-- kebijakan RLS yang memanggilnya dengan kolom uuid ditolak:
--
--   ERROR: function is_resto_deleted(uuid) does not exist
--
-- Yang diubah hanya tanda tangannya, bukan badannya: dengan parameter
-- bertipe uuid, perbandingan `resto_id = p_resto_id` di dalamnya tetap
-- sah tanpa satu baris pun disentuh.
--
-- Dijalankan SESUDAH kolomnya jadi uuid: badan fungsi berbahasa SQL
-- divalidasi saat dibuat, jadi ia harus melihat kolom yang sudah
-- bertipe baru.
-- Diulang sampai tuntas, bukan sekali jalan.
--
-- Sebagian fungsi memanggil fungsi lain yang juga sedang diubah —
-- `is_resto_employee` dipanggil puluhan kali. Yang diubah lebih dulu
-- mencari versi uuid milik tetangganya yang belum ada, dan gagal:
--
--   ERROR: function is_resto_employee(uuid, text[]) does not exist
--
-- Mengurutkannya dengan tangan berarti memetakan ketergantungan antar
-- 27 fungsi. Diulang beberapa kali jauh lebih sederhana: tiap putaran
-- menyelesaikan yang ketergantungannya sudah siap, dan berhenti saat
-- tidak ada lagi yang bisa diselesaikan.
do $$
declare
  f record; def text; galat text;
  n int; total int := 0; putaran int := 0;
begin
  loop
    putaran := putaran + 1;
    n := 0;
    for f in
      select p.oid, p.proname,
             pg_get_function_identity_arguments(p.oid) as args
        from pg_proc p
        join pg_namespace ns on ns.oid = p.pronamespace
       where ns.nspname = 'public'
         and pg_get_function_identity_arguments(p.oid) like '%p_resto_id text%'
    loop
      def := replace(pg_get_functiondef(f.oid), 'p_resto_id text', 'p_resto_id uuid');

      -- Dua pemakaian yang memang menuntut teks, bukan uuid:
      --
      --   `jsonb ? p_resto_id`  — operator "punya kunci ini" hanya ada
      --     untuk teks (dipakai _best_billing_discount)
      --   `… || p_resto_id`     — perangkaian teks (setel_saldo_awal)
      def := replace(def, '? p_resto_id', '? p_resto_id::text');
      def := replace(def, '|| p_resto_id', '|| p_resto_id::text');
      def := replace(def, 'p_resto_id ||', 'p_resto_id::text ||');

      -- Nilai bawaannya ikut bercap teks: pg_get_functiondef menulis
      -- `DEFAULT NULL::text`, dan tipenya saja yang berubah akan
      -- ditolak dengan `argument of DEFAULT must be type uuid, not
      -- type text` (dipakai register_device_token).
      def := replace(def, 'p_resto_id uuid DEFAULT NULL::text',
                          'p_resto_id uuid DEFAULT NULL::uuid');
      def := replace(def, 'p_resto_id uuid DEFAULT ''''::text',
                          'p_resto_id uuid DEFAULT NULL::uuid');

      begin
        execute def;
        execute format('drop function if exists public.%I(%s)', f.proname, f.args);
        n := n + 1;
      exception when others then
        -- Belum gilirannya: tetangganya belum berubah. Coba lagi di
        -- putaran berikutnya. Pesannya disimpan supaya yang benar-benar
        -- buntu di putaran terakhir bisa disebut namanya.
        galat := f.proname || ': ' || sqlerrm;
      end;
    end loop;
    total := total + n;
    exit when n = 0 or putaran > 10;
  end loop;

  n := (select count(*) from pg_proc p join pg_namespace ns on ns.oid = p.pronamespace
         where ns.nspname = 'public'
           and pg_get_function_identity_arguments(p.oid) like '%p_resto_id text%');
  raise notice '% fungsi diubah ke p_resto_id uuid dalam % putaran, % tersisa.',
               total, putaran, n;
  if n > 0 then
    raise exception '% fungsi masih bertipe teks. Galat terakhir — %', n, galat;
  end if;
end $$;

-- ─────────────────────────────────────────────────────────────────────
-- 6. Pasang kembali foreign key-nya
-- ─────────────────────────────────────────────────────────────────────
do $$
declare r record;
begin
  for r in select * from _fk_resto loop
    execute format('alter table %s add constraint %I %s',
                   r.tabel, r.nama, r.definisi);
  end loop;
end $$;

alter table employee_resto
  drop constraint if exists employee_resto_employee_fk;
alter table employee_resto
  add constraint employee_resto_employee_fk
    foreign key (employee_uuid) references employees (id) on delete cascade;

alter table employee_resto
  drop constraint if exists employee_resto_resto_fk;
alter table employee_resto
  add constraint employee_resto_resto_fk
    foreign key (resto_uuid) references restaurants (id) on delete cascade;

-- ─────────────────────────────────────────────────────────────────────
-- 6a. Fungsi penjaga akses, versi uuid
-- ─────────────────────────────────────────────────────────────────────
--
-- Dibuat SEBELUM kebijakannya dipasang kembali. Kebijakan memanggil
-- is_resto_employee(resto_id, ...), dan resto_id kini uuid — jadi
-- tanpa versi uuid-nya lebih dulu, pemasangan kebijakannya gagal:
--
--   ERROR: function is_resto_employee(uuid, text[]) does not exist
--
-- Hampir seluruh kebijakan bertanya lewat fungsi ini alih-alih membaca
-- employees sendiri. Satu penulisan ulang di sini memindahkan semuanya
-- sekaligus ke employee_resto, tanpa satu pun kebijakan perlu disentuh.
create or replace function is_resto_employee(
  p_resto_id uuid,
  p_roles text[] default array['admin', 'kasir', 'chef'])
returns boolean
language sql
security definer
set search_path = public
stable
as $$
  select exists (
    select 1
      from employees e
      join employee_resto er on er.employee_uuid = e.id
     where e.email = auth.jwt()->>'email'
       and er.resto_uuid = p_resto_id
       and e.active = true
       and coalesce(e.is_delete, 0) = 0
       and er.is_delete = 0
       and e.role = any(p_roles)
  );
$$;

-- Versi lamanya dibuang. Dibiarkan, ia bertahan sebagai kelebihan
-- beban bertipe teks yang masih membaca employees.resto_id yang sudah
-- tidak ada — dan Postgres memilihnya untuk pemanggilan yang
-- argumennya kebetulan teks.
drop function if exists is_resto_employee(text, text[]);

-- ─────────────────────────────────────────────────────────────────────
-- 6b. Pasang kembali kebijakannya
-- ─────────────────────────────────────────────────────────────────────
do $$
declare r record; m record;
begin
  for r in select * from _pol loop
    -- Kebijakan di employees yang menyebut resto_id sengaja TIDAK
    -- dipulihkan apa adanya. Kolom itu dibuang di langkah 7, dan
    -- memulihkannya lebih dulu membuat kolomnya tidak bisa dibuang:
    --
    --   ERROR: cannot drop column resto_id of table employees because
    --          other objects depend on it
    --
    -- Penggantinya ditulis di langkah 7b, lewat employee_resto.
    continue when r.tablename = 'employees'
              and (coalesce(r.qual,'') || coalesce(r.with_check,'')) like '%resto_id%';

    -- Definisi kebijakan dipotret saat kolomnya masih teks, jadi
    -- sebagian mengoper nilai teks ke fungsi yang kini bertipe uuid —
    -- misalnya elemen `jsonb_array_elements_text(resto_ids)` yang
    -- diserahkan ke is_resto_employee. Dipasang apa adanya, ia ditolak
    -- dengan `function is_resto_employee(text, text[]) does not exist`,
    -- dan pesannya tidak menyebut kebijakan mana penyebabnya.
    r.qual := replace(r.qual, 'is_resto_employee(t.rid,', 'is_resto_employee(t.rid::uuid,');
    r.with_check := replace(r.with_check, 'is_resto_employee(t.rid,', 'is_resto_employee(t.rid::uuid,');

    -- Sebagian kebijakan menuliskan slug secara harfiah, misalnya
    -- `resto_id = 'kaatago'::text` untuk merchant platform. Setelah
    -- kolomnya uuid, perbandingannya ditolak:
    --
    --   ERROR: operator does not exist: uuid = text
    --
    -- Literalnya dipetakan lewat tabel peta yang sama dengan datanya,
    -- jadi tidak ada slug yang perlu disebut di berkas ini.
    for m in select slug, uuid_baru from resto_id_lama loop
      r.qual := replace(r.qual,
        '''' || m.slug || '''::text', '''' || m.uuid_baru || '''::uuid');
      r.with_check := replace(r.with_check,
        '''' || m.slug || '''::text', '''' || m.uuid_baru || '''::uuid');
    end loop;

    execute format(
      'create policy %I on %I.%I as %s for %s to %s %s %s',
      r.policyname, r.schemaname, r.tablename,
      case when r.permissive = 'PERMISSIVE' then 'PERMISSIVE' else 'RESTRICTIVE' end,
      r.cmd,
      array_to_string(r.roles, ', '),
      case when r.qual is null then '' else 'using (' || r.qual || ')' end,
      case when r.with_check is null then '' else 'with check (' || r.with_check || ')' end);
  end loop;
  raise notice '% kebijakan dipasang kembali.', (select count(*) from _pol);
end $$;

-- ─────────────────────────────────────────────────────────────────────
-- 7. employees jadi murni data orang
-- ─────────────────────────────────────────────────────────────────────
drop index if exists employees_email_resto_uidx;
drop index if exists idx_employees_hidup;
alter table employees drop column if exists resto_id;

create unique index if not exists employees_email_uidx
  on employees (email) where is_delete = 0;

-- Satu orang satu kali per merchant, hanya di antara baris yang hidup.
-- Berlaku untuk semuanya, mendaftarkannya kembali sesudah dicabut akan
-- ditolak sebagai duplikat oleh baris yang tidak terlihat di layar
-- mana pun.
create unique index if not exists employee_resto_uidx
  on employee_resto (employee_uuid, resto_uuid) where is_delete = 0;
create index if not exists idx_employee_resto_resto
  on employee_resto (resto_uuid) where is_delete = 0;
create index if not exists idx_employee_resto_employee
  on employee_resto (employee_uuid) where is_delete = 0;

drop trigger if exists trg_employee_resto_updated_date on employee_resto;
create trigger trg_employee_resto_updated_date
  before update on employee_resto
  for each row execute function set_employee_updated_date();

-- ─────────────────────────────────────────────────────────────────────
-- 7b. Kebijakan employees, ditulis ulang lewat employee_resto
-- ─────────────────────────────────────────────────────────────────────
--
-- Yang lama bertanya `resto_id = …` langsung di barisnya. Kolom itu
-- sudah tidak ada; yang menentukan sekarang penempatannya.
drop policy if exists "employees: read own, resto admin, or super_admin" on employees;
create policy "employees: read own, resto admin, or super_admin" on employees
  for select using (
    is_super_admin()
    or email = auth.jwt()->>'email'
    or exists (
      select 1 from employee_resto er
       where er.employee_uuid = employees.id
         and er.is_delete = 0
         and is_resto_employee(er.resto_uuid, array['owner', 'admin'])
    )
  );

-- Menulis karyawan: KaataGo Admin, atau siapa pun yang jadi Owner/Admin
-- di suatu merchant.
--
-- Tidak bisa disempitkan ke "merchant orang yang sedang disunting",
-- karena saat baris karyawannya DIBUAT ia belum punya penempatan sama
-- sekali — penempatannya menyusul, dan kebijakan employee_resto yang
-- menjaga ke merchant mana ia boleh ditaruh.
create or replace function _boleh_kelola_karyawan()
returns boolean
language sql
security definer
set search_path = public
stable
as $$
  select is_super_admin() or exists (
    select 1
      from employees me
      join employee_resto er on er.employee_uuid = me.id
     where me.email = auth.jwt()->>'email'
       and me.role in ('owner', 'admin')
       and me.active = true
       and coalesce(me.is_delete, 0) = 0
       and er.is_delete = 0
  );
$$;

drop policy if exists "employees: admin or super_admin insert" on employees;
create policy "employees: admin or super_admin insert" on employees
  for insert with check (_boleh_kelola_karyawan());

drop policy if exists "employees: admin or super_admin update" on employees;
create policy "employees: admin or super_admin update" on employees
  for update using (_boleh_kelola_karyawan())
  with check (_boleh_kelola_karyawan());

drop policy if exists "employees: admin or super_admin delete" on employees;
create policy "employees: admin or super_admin delete" on employees
  for delete using (_boleh_kelola_karyawan());

-- ─────────────────────────────────────────────────────────────────────
-- 8. Kunci aksesnya lewat pemetaan itu
-- ─────────────────────────────────────────────────────────────────────
--
-- Hampir seluruh kebijakan RLS bertanya lewat fungsi ini alih-alih
-- membaca employees sendiri. Jadi satu penulisan ulang di sini
-- memindahkan semuanya sekaligus ke employee_resto, tanpa satu pun
-- kebijakan perlu disentuh.
-- (fungsinya dipindahkan ke langkah 6a — kebijakan RLS memanggilnya,
-- jadi ia harus sudah ada sebelum kebijakannya dipasang kembali.)


alter table employee_resto enable row level security;

drop policy if exists "employee_resto: baca" on employee_resto;
create policy "employee_resto: baca" on employee_resto
  for select using (
    is_super_admin()
    or is_resto_employee(resto_uuid, array['owner', 'admin'])
    or exists (select 1 from employees e
                where e.id = employee_uuid and e.email = auth.jwt()->>'email')
  );

drop policy if exists "employee_resto: kelola" on employee_resto;
create policy "employee_resto: kelola" on employee_resto
  for all using (
    is_super_admin() or is_resto_employee(resto_uuid, array['owner', 'admin'])
  ) with check (
    is_super_admin() or is_resto_employee(resto_uuid, array['owner', 'admin'])
  );

commit;
