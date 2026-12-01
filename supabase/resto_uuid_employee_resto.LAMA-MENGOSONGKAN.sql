-- KaataGo — id resto jadi uuid, dan penempatan karyawan pindah ke
-- tabelnya sendiri.
--
-- ⚠️  MIGRASI INI MENGOSONGKAN SELURUH DATA MERCHANT.
--
-- Seluruh baris di restaurants dan ke-61 tabel yang menggantung
-- padanya — produk, pesanan, laporan, jurnal, absensi, langganan —
-- dibuang. Itu keputusan yang diambil sadar: id resto berubah bentuk,
-- dan memetakan slug lama ke uuid baru di 61 tabel sekaligus adalah
-- pekerjaan yang jauh lebih berisiko daripada mulai dari kosong.
--
-- Tiga hal yang ikut berubah, dan semuanya tidak bisa dibatalkan:
--
--   1. restaurants.id jadi uuid, dibuat sendiri oleh database. Tidak
--      ada lagi slug yang diketik manusia.
--
--   2. STIKER QR MEJA YANG SUDAH TERCETAK BERHENTI BERFUNGSI. Isinya
--      menyimpan id resto yang lama, dan id itu tidak ada lagi.
--      Gagalnya diam-diam: tautannya tetap terbuka, menunya saja yang
--      kosong. Tiap merchant harus mencetak ulang seluruh stiker
--      mejanya.
--
--   3. employees tidak lagi menyimpan resto_id. Ia kini murni data
--      orang. Penempatannya pindah ke employee_resto.
--
--   4. SELURUH AKUN KARYAWAN IKUT TERHAPUS, TERMASUK KaataGo Admin —
--      yaitu akunmu sendiri. Sampai `seed_awal.sql` dijalankan, tidak
--      ada satu pun email yang bisa masuk sebagai karyawan, dan
--      aplikasinya akan memperlakukan setiap yang masuk sebagai
--      pelanggan. Siapkan seed_awal.sql SEBELUM menjalankan berkas
--      ini, bukan sesudah kehilangan aksesnya.
--
-- Jalankan SETELAH seluruh berkas skema lain. Aman dijalankan berulang
-- kali — tapi tiap kali menjalankannya mengosongkan datanya lagi.

begin;

-- ─────────────────────────────────────────────────────────────────────
-- 1. Kosongkan
-- ─────────────────────────────────────────────────────────────────────
--
-- cascade menjalar ke setiap tabel yang menunjuk restaurants, jadi
-- tidak ada satu pun yang perlu disebut satu per satu di sini — dan
-- tidak ada yang bisa terlewat disebut.
truncate table restaurants cascade;
truncate table employees cascade;

-- ─────────────────────────────────────────────────────────────────────
-- 2. Lepas seluruh foreign key yang menunjuk restaurants
-- ─────────────────────────────────────────────────────────────────────
--
-- Definisinya disimpan dulu apa adanya, lalu dipasang kembali persis
-- seperti semula di langkah 4. Ditulis ulang dengan tangan, satu
-- `on delete cascade` yang terlupa akan menyisakan baris yatim yang
-- baru ketahuan berbulan-bulan kemudian.
create temporary table _fk_resto on commit drop as
select
  con.conname                                  as nama,
  con.conrelid::regclass::text                 as tabel,
  pg_get_constraintdef(con.oid)                as definisi
from pg_constraint con
where con.confrelid = 'restaurants'::regclass
  and con.contype = 'f';

do $$
declare r record;
begin
  for r in select * from _fk_resto loop
    execute format('alter table %s drop constraint %I', r.tabel, r.nama);
  end loop;
end $$;

-- ─────────────────────────────────────────────────────────────────────
-- 3. Ubah tipe setiap kolom resto_id jadi uuid
-- ─────────────────────────────────────────────────────────────────────
--
-- Dicari lewat katalog, bukan daftar yang ditulis tangan. Ada 61 tabel
-- yang punya kolom ini; daftar manual sepanjang itu pasti meleset, dan
-- kolom yang terlewat akan tetap bertipe teks — diam sampai ada yang
-- mencoba membandingkannya dengan uuid dan ditolak Postgres.
--
-- Tabelnya sudah kosong, jadi `using` tidak perlu mengubah apa pun.
do $$
declare c record;
begin
  for c in
    select table_name, column_name
    from information_schema.columns
    where table_schema = 'public'
      and column_name in ('resto_id', 'restaurant_id')
      and data_type <> 'uuid'
  loop
    execute format(
      'alter table public.%I alter column %I type uuid using %I::uuid',
      c.table_name, c.column_name, c.column_name);
  end loop;
end $$;

-- restaurants.id sendiri, berikut pembuat nilainya.
--
-- Defaultnya dipasang supaya tidak ada lagi yang perlu mengarang id
-- dari sisi aplikasi — dan tidak ada dua merchant yang bisa bertabrakan
-- karena namanya mirip.
alter table restaurants alter column id type uuid using id::uuid;
alter table restaurants alter column id set default gen_random_uuid();

-- ─────────────────────────────────────────────────────────────────────
-- 4. Pasang kembali foreign key-nya
-- ─────────────────────────────────────────────────────────────────────
do $$
declare r record;
begin
  for r in select * from _fk_resto loop
    execute format('alter table %s add constraint %I %s',
                   r.tabel, r.nama, r.definisi);
  end loop;
end $$;

-- ─────────────────────────────────────────────────────────────────────
-- 5. employees jadi murni data orang
-- ─────────────────────────────────────────────────────────────────────
--
-- Indeks (email, resto_id) ikut hilang bersama kolomnya. Penggantinya
-- ada di employee_resto, di mana keunikan yang sebenarnya berada:
-- satu orang tidak boleh terdaftar dua kali di merchant yang sama.
drop index if exists employees_email_resto_uidx;
drop index if exists idx_employees_hidup;
alter table employees drop column if exists resto_id;

-- Satu baris per orang, bukan per penempatan. Tanpa ini, satu orang
-- yang memegang tiga merchant masih bisa punya tiga baris employees
-- dengan nama dan NIP yang berbeda-beda.
create unique index if not exists employees_email_uidx
  on employees (email) where is_delete = 0;

-- ─────────────────────────────────────────────────────────────────────
-- 6. employee_resto — pemetaan orang ke merchant
-- ─────────────────────────────────────────────────────────────────────
create table if not exists employee_resto (
  uuid uuid primary key default gen_random_uuid(),
  employee_uuid uuid not null references employees (id) on delete cascade,
  resto_uuid uuid not null references restaurants (id) on delete cascade,
  created_date timestamptz not null default now(),
  updated_date timestamptz not null default now(),
  -- Penanda hapus, sama seperti di employees: mencabut seseorang dari
  -- satu merchant cukup sering salah orang, dan barisnya menyimpan
  -- sejak kapan dia di sana.
  is_delete smallint not null default 0 check (is_delete in (0, 1))
);

-- Satu orang satu kali per merchant — tapi hanya di antara baris yang
-- hidup. Berlaku untuk semuanya, mendaftarkannya kembali sesudah
-- dicabut akan ditolak sebagai duplikat oleh baris yang tidak terlihat
-- di layar mana pun.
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
-- 6b. Buang fungsi lama yang masih menerima id resto bertipe teks
-- ─────────────────────────────────────────────────────────────────────
--
-- Dibiarkan hidup, keduanya berdampingan sebagai kelebihan beban
-- (overload): yang bertipe teks dan yang bertipe uuid. Postgres lalu
-- memilih berdasarkan tipe argumen yang kebetulan dikirim — dan yang
-- bertipe teks masih membandingkan dengan kolom yang kini uuid, lalu
-- gagal di tengah pemakaian dengan pesan yang tidak menyebut sebabnya.
--
-- Dicari lewat katalog, bukan daftar tangan: ada 163 fungsi, dan yang
-- terlewat justru yang akan terpilih diam-diam.
do $$
declare p record;
begin
  for p in
    select n.nspname as skema, p.proname as nama,
           pg_get_function_identity_arguments(p.oid) as argumen
    from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public'
      and pg_get_function_identity_arguments(p.oid) like '%p_resto_id text%'
  loop
    execute format('drop function if exists %I.%I(%s)',
                   p.skema, p.nama, p.argumen);
  end loop;
end $$;

-- ─────────────────────────────────────────────────────────────────────
-- 7. Kunci aksesnya lewat pemetaan itu
-- ─────────────────────────────────────────────────────────────────────
--
-- Hampir seluruh kebijakan RLS di KaataGo bertanya lewat fungsi ini —
-- 34 kebijakan, dan semuanya memanggilnya alih-alih membaca employees
-- sendiri. Jadi satu penulisan ulang di sini memindahkan semuanya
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
      and e.is_delete = 0
      and er.is_delete = 0
      and e.role = any(p_roles)
  );
$$;

-- Versi lamanya dibuang — kalau tidak, ia bertahan sebagai kelebihan
-- beban (overload) bertipe teks yang tetap membaca employees.resto_id
-- yang sudah tidak ada, dan Postgres akan memilihnya untuk pemanggilan
-- yang argumennya kebetulan teks.
drop function if exists is_resto_employee(text, text[]);

alter table employee_resto enable row level security;

drop policy if exists "employee_resto: baca" on employee_resto;
create policy "employee_resto: baca" on employee_resto
  for select using (
    is_super_admin()
    or is_resto_employee(resto_uuid, array['owner', 'admin'])
    or exists (
      select 1 from employees e
      where e.id = employee_uuid and e.email = auth.jwt()->>'email'
    )
  );

drop policy if exists "employee_resto: kelola" on employee_resto;
create policy "employee_resto: kelola" on employee_resto
  for all using (
    is_super_admin() or is_resto_employee(resto_uuid, array['owner', 'admin'])
  ) with check (
    is_super_admin() or is_resto_employee(resto_uuid, array['owner', 'admin'])
  );

commit;
