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
