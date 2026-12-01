-- KaataGo — peran dan skema yang diharapkan stack Supabase.
--
-- Jalankan sebagai `avnadmin` di database Aiven, SEBELUM menyalakan
-- kontainer apa pun, dan sebelum JALANKAN-INI.sql.
--
-- Di Supabase Cloud, semua ini dibuatkan saat proyeknya lahir. Di Aiven
-- tidak ada yang membuatkannya — dan komponen stack-nya tidak membuat
-- sendiri: ia menganggap peran ini sudah ada, lalu gagal menyambung
-- dengan pesan yang menyebut "role does not exist" tanpa menjelaskan
-- peran itu seharusnya dibuat siapa.
--
-- ⚠️  GANTI SELURUH KATA SANDI DI BLOK PENGATURAN DI BAWAH, dan pakai
-- nilai yang sama persis di berkas `.env` stack-nya. Beda satu huruf
-- berarti komponen yang memakainya diam-diam tidak pernah bisa masuk.
--
-- Belum pernah diuji terhadap Aiven. Aiven tidak memberi superuser,
-- jadi sebagian pernyataan di sini mungkin ditolak. Yang ditolak
-- biasanya soal kepemilikan objek, bukan pembuatan perannya — dan
-- perbaikannya mengganti pemiliknya, bukan membongkar berkas ini.

begin;

do $$
declare
  -- ── PENGATURAN ────────────────────────────────────────────────────
  v_sandi_authenticator text := 'GANTI-AKU-authenticator';
  v_sandi_auth_admin    text := 'GANTI-AKU-auth-admin';
  v_sandi_storage_admin text := 'GANTI-AKU-storage-admin';
  -- ──────────────────────────────────────────────────────────────────
begin
  if v_sandi_authenticator like 'GANTI-AKU%' then
    raise exception
      'Ganti dulu ketiga kata sandi di blok PENGATURAN, lalu pakai '
      'nilai yang sama di .env stack Supabase-nya.';
  end if;

  -- ── Peran yang dipakai PostgREST ───────────────────────────────────
  --
  -- Ketiganya TIDAK bisa login sendiri. PostgREST masuk sebagai
  -- `authenticator`, lalu berpindah ke salah satu dari ketiganya
  -- menurut isi token yang dibawa permintaannya. Dibuat bisa login,
  -- ketiganya jadi pintu masuk tersendiri yang melewati seluruh
  -- pemeriksaan token.
  if not exists (select 1 from pg_roles where rolname = 'anon') then
    create role anon nologin noinherit;
  end if;

  if not exists (select 1 from pg_roles where rolname = 'authenticated') then
    create role authenticated nologin noinherit;
  end if;

  if not exists (select 1 from pg_roles where rolname = 'service_role') then
    -- bypassrls: inilah peran yang dipakai pekerjaan sisi server, dan
    -- ia memang harus bisa melewati RLS. Jangan pernah dipakai dari
    -- aplikasi.
    create role service_role nologin noinherit bypassrls;
  end if;

  -- ── Peran yang dipakai masuk ───────────────────────────────────────
  if not exists (select 1 from pg_roles where rolname = 'authenticator') then
    execute format(
      'create role authenticator login noinherit password %L',
      v_sandi_authenticator);
  else
    execute format('alter role authenticator password %L',
                   v_sandi_authenticator);
  end if;

  grant anon, authenticated, service_role to authenticator;

  -- ── Pemilik skema GoTrue dan Storage ───────────────────────────────
  --
  -- Keduanya memasang tabelnya sendiri saat pertama jalan, jadi mereka
  -- butuh peran yang boleh membuat objek di skemanya masing-masing.
  if not exists (
    select 1 from pg_roles where rolname = 'supabase_auth_admin') then
    execute format(
      'create role supabase_auth_admin login noinherit createrole password %L',
      v_sandi_auth_admin);
  else
    execute format('alter role supabase_auth_admin password %L',
                   v_sandi_auth_admin);
  end if;

  if not exists (
    select 1 from pg_roles where rolname = 'supabase_storage_admin') then
    execute format(
      'create role supabase_storage_admin login noinherit createrole password %L',
      v_sandi_storage_admin);
  else
    execute format('alter role supabase_storage_admin password %L',
                   v_sandi_storage_admin);
  end if;
end $$;

-- ── Skema ────────────────────────────────────────────────────────────
--
-- `extensions` disebut sebagai tempat pg_net dan pg_cron di beberapa
-- berkas migrasi. pg_net sendiri TIDAK ADA di Aiven — lihat
-- docs/MIGRASI-AIVEN.md, bagian "yang tidak akan ikut pindah".
create schema if not exists auth authorization supabase_auth_admin;

-- auth.jwt() dan auth.uid() dibuat DI SINI, bukan menunggu GoTrue.
--
-- Fungsi seperti `is_resto_employee` ditulis `language sql`, dan badan
-- fungsi SQL DIVALIDASI saat dibuat — berbeda dengan plpgsql yang
-- badannya baru diperiksa saat dijalankan. Jadi memulihkan skema
-- KaataGo sebelum keduanya ada akan ditolak dengan:
--
--   ERROR: schema "auth" does not exist
--
-- dan yang gagal bukan satu fungsi, melainkan seluruh transaksi
-- pemulihannya.
--
-- GoTrue tidak keberatan skemanya sudah ada; ia menambahkan tabelnya
-- sendiri ke dalamnya.
--
-- Isinya sama dengan yang dipakai Supabase: membaca klaim token dari
-- setelan per-permintaan yang dipasang PostgREST.
create or replace function auth.jwt()
returns jsonb
language sql
stable
as $$
  select coalesce(
    nullif(current_setting('request.jwt.claim', true), ''),
    nullif(current_setting('request.jwt.claims', true), '')
  )::jsonb;
$$;

create or replace function auth.uid()
returns uuid
language sql
stable
as $$
  select coalesce(
    nullif(current_setting('request.jwt.claim.sub', true), ''),
    (nullif(current_setting('request.jwt.claims', true), '')::jsonb ->> 'sub')
  )::uuid;
$$;

create or replace function auth.role()
returns text
language sql
stable
as $$
  select coalesce(
    nullif(current_setting('request.jwt.claim.role', true), ''),
    (nullif(current_setting('request.jwt.claims', true), '')::jsonb ->> 'role')
  )::text;
$$;

create or replace function auth.email()
returns text
language sql
stable
as $$
  select coalesce(
    nullif(current_setting('request.jwt.claim.email', true), ''),
    (nullif(current_setting('request.jwt.claims', true), '')::jsonb ->> 'email')
  )::text;
$$;

grant usage on schema auth to anon, authenticated, service_role;
grant execute on function auth.jwt(), auth.uid(), auth.role(), auth.email()
  to anon, authenticated, service_role;
create schema if not exists storage authorization supabase_storage_admin;
create schema if not exists extensions;

-- ── Hak pada skema public ────────────────────────────────────────────
--
-- Tanpa ini PostgREST menyambung tapi tidak melihat satu tabel pun, dan
-- gejalanya menyesatkan: aplikasinya jalan, setiap daftar kosong, dan
-- tidak ada galat di mana pun.
--
-- Hak di sini bukan izin membaca datanya. Yang memutuskan siapa boleh
-- membaca baris mana tetap RLS — dan RLS-lah yang menahan satu merchant
-- membaca data merchant lain. Mematikannya untuk "mempermudah" berarti
-- membuka seluruh data seluruh merchant kepada siapa pun yang memegang
-- anon key, yang memang disimpan di dalam APK.
grant usage on schema public to anon, authenticated, service_role;
grant usage on schema extensions to anon, authenticated, service_role;

grant all on all tables in schema public
  to anon, authenticated, service_role;
grant all on all routines in schema public
  to anon, authenticated, service_role;
grant all on all sequences in schema public
  to anon, authenticated, service_role;

-- Berlaku juga untuk tabel yang dibuat SESUDAH berkas ini jalan.
--
-- Tanpa baris ini, hak di atas hanya mengenai tabel yang ada saat itu —
-- dan tiap migrasi berikutnya membuat tabel yang tidak terlihat
-- PostgREST sampai ada yang ingat memberi haknya satu per satu.
alter default privileges in schema public
  grant all on tables to anon, authenticated, service_role;
alter default privileges in schema public
  grant all on routines to anon, authenticated, service_role;
alter default privileges in schema public
  grant all on sequences to anon, authenticated, service_role;

commit;
