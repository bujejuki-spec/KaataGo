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
