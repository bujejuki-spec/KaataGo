-- KaataGo — UAM bawaan untuk merchant baru.
--
-- ── Kenapa disalin, bukan ditunjuk ───────────────────────────────────
--
-- Susunannya diambil dari Kopi Mamen, yang sudah diatur tangan sampai
-- benar. Tapi yang disimpan di sini NILAINYA, bukan tautan ke merchant
-- itu: merchant contoh adalah data, dan data bisa dihapus. Default yang
-- menunjuk ke sana akan ikut lenyap — atau lebih buruk, ikut berubah
-- diam-diam saat seseorang mengubah UAM Kopi Mamen untuk keperluannya
-- sendiri, dan tiba-tiba semua merchant baru mewarisi perubahan yang
-- tidak pernah dimaksudkan jadi kebijakan.
--
-- ── Tabel ini memuat PENGECUALIAN, bukan daftar izin ─────────────────
--
-- `AksesMenu.tingkat` memulangkan `TingkatAkses.ubah` untuk menu yang
-- tidak terdaftar. Jadi baris di sini hanya menu yang DITUTUP; yang
-- tidak disebut otomatis terbuka. Menambahkan seluruh menu dengan level
-- 'ubah' akan bekerja, tapi membuat tiap menu baru tertutup secara
-- bawaan sampai seseorang ingat mendaftarkannya.
--
-- ── Tetap bisa diubah per merchant ───────────────────────────────────
--
-- Ini nilai AWAL, dipasang sekali saat merchantnya lahir. Sesudah itu
-- KaataGo Admin bebas mengubahnya lewat layar Akses Menu (UAM), dan
-- perubahan di tabel ini TIDAK menyentuh merchant yang sudah ada.

create table if not exists public.default_menu_access (
  role     text not null,
  menu_key text not null,
  level    text not null,
  primary key (role, menu_key)
);

alter table public.default_menu_access drop constraint if exists
  default_menu_access_level_check;
alter table public.default_menu_access add constraint
  default_menu_access_level_check
  check (level in ('none', 'lihat', 'ubah'));

alter table public.default_menu_access enable row level security;

-- Dibaca siapa pun yang sudah masuk: layar UAM menampilkannya sebagai
-- pembanding, dan trigger di bawah berjalan sebagai definer.
drop policy if exists "default_menu_access: baca" on public.default_menu_access;
create policy "default_menu_access: baca" on public.default_menu_access
  for select using (true);

-- Ditulis hanya KaataGo. Ini kebijakan lintas-merchant.
drop policy if exists "default_menu_access: super admin kelola"
  on public.default_menu_access;
create policy "default_menu_access: super admin kelola"
  on public.default_menu_access
  for all using (is_super_admin()) with check (is_super_admin());

-- Isinya, disalin apa adanya dari susunan yang sudah terbukti dipakai.
--
-- Aman diulang: yang sudah ada dibiarkan, karena KaataGo Admin boleh
-- sudah mengubahnya sejak seed ini ditulis.
insert into public.default_menu_access (role, menu_key, level)
values
  ('admin', 'Kelola Karyawan',       'none'),
  ('admin', 'Kirim Pengumuman',      'none'),
  ('admin', 'Laporan Penjualan',     'none'),
  ('admin', 'Pengaturan Pembayaran', 'none'),
  ('kasir', 'Diskon',                'none'),
  ('owner', 'Kirim Pengumuman',      'none')
on conflict (role, menu_key) do nothing;

-- ── Dipasang saat merchantnya lahir ──────────────────────────────────
--
-- Lewat trigger, bukan lewat aplikasi. Merchant bisa dibuat dari layar
-- KaataGo Admin maupun dari pendaftaran mandiri, dan aturan yang
-- ditulis di salah satu jalur saja akan terlewat di jalur lain tanpa
-- ada yang menyadarinya.
--
-- `on conflict do nothing` menjaga trigger ini tidak pernah menimpa
-- apa pun: kalau barisnya sudah ada, yang ada itulah yang menang.

-- `sumber` mencatat asal barisnya, dan daftarnya perlu diperlebar.
--
-- Nilai yang diizinkan dulu cuma 'manual' dan 'paket' — dan 'paket'
-- adalah sisa fitur paket langganan yang sudah dibuang. Baris yang
-- lahir dari default ini bukan keduanya, dan menyamarkannya sebagai
-- 'manual' menghapus satu-satunya cara membedakan mana yang pernah
-- disentuh tangan orang.
alter table public.menu_access drop constraint if exists menu_access_sumber_check;
alter table public.menu_access add constraint menu_access_sumber_check
  check (sumber in ('manual', 'paket', 'bawaan'));

create or replace function public.pasang_uam_bawaan()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $function$
begin
  insert into menu_access (resto_id, role, menu_key, level, sumber)
  select new.id, d.role, d.menu_key, d.level, 'bawaan'
    from default_menu_access d
  on conflict do nothing;
  return new;
end;
$function$;

drop trigger if exists trg_pasang_uam_bawaan on public.restaurants;
create trigger trg_pasang_uam_bawaan
  after insert on public.restaurants
  for each row execute function public.pasang_uam_bawaan();
