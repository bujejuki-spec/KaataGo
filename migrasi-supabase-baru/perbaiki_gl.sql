-- Memuat ulang dua tabel GL yang bertabrakan saat 'pulihkan'.
--
-- Penyebabnya pemicu di restaurants: begitu restonya masuk, server
-- menyemai sendiri bagan akun dari _default_gl_accounts(). Barisnya
-- sudah ada sebelum CSV-nya sempat dimuat, dan \copy tidak bisa
-- menimpa — ia menyerah di baris pertama.
--
-- Yang disemai pemicu itu 20 akun; proyek lama punya 24. Selisihnya
-- suntingan yang justru paling tidak boleh hilang, jadi di sini baris
-- barunya ditambahkan dan yang sudah ada disesuaikan isinya.

begin;

create temp table _gl (
  resto_id uuid, payment_method text, gl_code text, gl_name text
) on commit drop;

\copy _gl from 'migrasi-supabase-baru/gl_accounts.csv' with (format csv)

insert into gl_accounts (resto_id, payment_method, gl_code, gl_name)
select resto_id, payment_method, gl_code, gl_name from _gl
on conflict (resto_id, payment_method) do update
   set gl_code = excluded.gl_code,
       gl_name = excluded.gl_name;

create temp table _eg (
  id uuid, resto_id uuid, gl_code text, gl_name text, created_at timestamptz
) on commit drop;

\copy _eg from 'migrasi-supabase-baru/expense_gl_accounts.csv' with (format csv)

-- id-nya sengaja TIDAK ikut: baris yang sudah ada mempertahankan
-- id-nya sendiri, dan yang baru mendapat id dari default kolomnya.
-- Memaksakan id lama akan menabrak kunci primer tanpa guna.
insert into expense_gl_accounts (resto_id, gl_code, gl_name, created_at)
select resto_id, gl_code, gl_name, created_at from _eg
on conflict (resto_id, gl_code) do update
   set gl_name = excluded.gl_name;

commit;

select 'gl_accounts' as tabel, count(*) as baris from gl_accounts
union all
select 'expense_gl_accounts', count(*) from expense_gl_accounts;
