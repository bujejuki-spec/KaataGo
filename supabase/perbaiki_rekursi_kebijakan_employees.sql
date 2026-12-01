-- KaataGo — memutus rekursi kebijakan employees ⇄ employee_resto.
--
-- MENDESAK: tanpa ini tidak ada yang bisa login.
--
--   PostgrestException(message: infinite recursion detected in policy
--   for relation "employees", code: 42P17)
--
-- ── Sebabnya ────────────────────────────────────────────────────────
--
-- Kebijakan baca `employees` bertanya ke employee_resto:
--
--   exists (select 1 from employee_resto er where er.employee_uuid = …)
--
-- dan kebijakan baca `employee_resto` bertanya balik ke employees:
--
--   exists (select 1 from employees e where e.id = employee_uuid …)
--
-- Masing-masing memicu kebijakan yang lain, dan Postgres menolak
-- keduanya alih-alih berputar selamanya.
--
-- ── Perbaikannya ────────────────────────────────────────────────────
--
-- Rujukan silangnya dipindahkan ke fungsi `security definer`. Fungsi
-- itu berjalan sebagai pemiliknya, yang melewati RLS — jadi
-- pertanyaannya tidak memicu kebijakan tabel seberang, dan lingkarannya
-- putus.
--
-- Bukan dengan melonggarkan aksesnya: yang boleh dilihat siapa tetap
-- sama persis. Yang berubah hanya lewat mana pertanyaannya diajukan.

begin;

-- Apakah saya boleh melihat baris karyawan ini?
--
-- Boleh kalau saya Owner/Admin di salah satu merchant tempat dia
-- ditempatkan.
create or replace function _boleh_lihat_karyawan(p_employee uuid)
returns boolean
language sql
security definer
set search_path = public
stable
as $$
  select exists (
    select 1
      from employee_resto er
     where er.employee_uuid = p_employee
       and er.is_delete = 0
       and is_resto_employee(er.resto_uuid, array['owner', 'admin'])
  );
$$;

-- Apakah baris penempatan ini milik saya sendiri?
create or replace function _penempatan_saya(p_employee uuid)
returns boolean
language sql
security definer
set search_path = public
stable
as $$
  select exists (
    select 1 from employees e
     where e.id = p_employee
       and e.email = auth.jwt()->>'email'
  );
$$;

drop policy if exists "employees: read own, resto admin, or super_admin" on employees;
create policy "employees: read own, resto admin, or super_admin" on employees
  for select using (
    is_super_admin()
    or email = auth.jwt()->>'email'
    or _boleh_lihat_karyawan(id)
  );

drop policy if exists "employee_resto: baca" on employee_resto;
create policy "employee_resto: baca" on employee_resto
  for select using (
    is_super_admin()
    or is_resto_employee(resto_uuid, array['owner', 'admin'])
    or _penempatan_saya(employee_uuid)
  );

commit;
