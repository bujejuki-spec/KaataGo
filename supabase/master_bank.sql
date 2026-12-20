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
