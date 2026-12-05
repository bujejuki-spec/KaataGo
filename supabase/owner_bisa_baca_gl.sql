-- KaataGo — owner boleh membaca dan menyetel GL-nya sendiri.
--
-- ── Yang dilaporkan ──────────────────────────────────────────────────
--
-- "Nomor GL default dari semua resto kok hilang?"
--
-- Tidak hilang. Di database ada 344 baris, 17 merchant, masing-masing
-- 20 baris dan SEMUANYA berkode. Yang hilang izin membacanya.
--
-- ── Sebabnya ─────────────────────────────────────────────────────────
--
-- Kebijakan `gl_accounts: finance/admin read` hanya menyebut
-- array['admin', 'finance']. `is_resto_employee` mencocokkan perannya
-- dengan tegas — owner tidak termasuk, dan `owner` BUKAN peran yang
-- mewarisi apa pun di sini.
--
-- Tapi Mapping GL Account ADA di hub Owner dan ada di katalog UAM peran
-- owner. Jadi Owner membuka layar yang memang disediakan untuknya, lalu
-- melihat 20 kotak kosong. Tidak ada galat: SELECT yang tidak lolos RLS
-- bukan kesalahan, ia cuma mengembalikan nol baris.
--
-- Yang lebih buruk daripada tidak terbaca: Owner yang MENGISI kotak
-- kosong itu lalu menekan Simpan. INSERT dan UPDATE-nya juga tidak
-- menyebut owner, jadi tulisannya ditolak diam-diam — dan dia
-- menyangka nomor GL-nya tersimpan. Pembukuan merchant itu kemudian
-- memakai pemetaan yang tidak pernah ada.
--
-- ── Keluarga bug yang sama ───────────────────────────────────────────
--
-- Ini kedua kalinya: `orders: employees update` juga melewatkan owner,
-- dan akibatnya owner Loadhauze tidak bisa menutup pesanannya sendiri
-- (`owner_bisa_menutup_pesanan.sql`). Pola yang sama — daftar peran
-- ditulis dari sudut pandang "siapa yang biasanya mengerjakan ini",
-- bukan "siapa saja yang punya layarnya".
--
-- Aman diulang.

begin;

-- SELECT
drop policy if exists "gl_accounts: finance/admin read" on gl_accounts;
create policy "gl_accounts: finance/admin read"
  on gl_accounts for select
  using (is_resto_employee(resto_id,
                           array['owner', 'admin', 'finance']));

-- INSERT
drop policy if exists "gl_accounts: finance/admin write" on gl_accounts;
create policy "gl_accounts: finance/admin write"
  on gl_accounts for insert
  with check (is_resto_employee(resto_id,
                                array['owner', 'admin', 'finance']));

-- UPDATE
--
-- `with check` ikut disebut, tidak dibiarkan mewarisi `using`.
-- Diwariskan ia memang sama, tapi kebijakan UPDATE tanpa `with check`
-- yang tegas adalah tempat baris berpindah resto tanpa tertahan.
drop policy if exists "gl_accounts: finance/admin update" on gl_accounts;
create policy "gl_accounts: finance/admin update"
  on gl_accounts for update
  using (is_resto_employee(resto_id,
                           array['owner', 'admin', 'finance']))
  with check (is_resto_employee(resto_id,
                                array['owner', 'admin', 'finance']));

commit;

-- ─────────────────────────────────────────────────────────────────────
-- GL pengeluaran: layar yang sama, kebijakan yang terpisah
-- ─────────────────────────────────────────────────────────────────────
--
-- Mapping GL Account membaca `expense_gl_accounts` juga, dan tabel itu
-- punya kebijakannya sendiri yang melewatkan owner dengan cara yang
-- sama. Diperbaiki yang satu saja, Owner melihat separuh layarnya
-- terisi dan separuhnya kosong — dan menyimpulkan bahwa yang kosong
-- itulah yang hilang.
--
-- Nama kebijakan SELECT-nya sudah berganti jadi ".../kasir read" oleh
-- `kasir_balance_access.sql`: kasir perlu membacanya untuk memilih akun
-- saat mencatat pengeluaran. Kasir tetap ikut di sini — menghapusnya
-- berarti memperbaiki satu hal dengan merusak yang lain.
begin;

drop policy if exists "expense_gl_accounts: finance/admin read"
  on expense_gl_accounts;
drop policy if exists "expense_gl_accounts: finance/admin/kasir read"
  on expense_gl_accounts;
create policy "expense_gl_accounts: finance/admin/kasir read"
  on expense_gl_accounts for select
  using (is_resto_employee(resto_id,
                           array['owner', 'admin', 'finance', 'kasir']));

drop policy if exists "expense_gl_accounts: finance/admin insert"
  on expense_gl_accounts;
create policy "expense_gl_accounts: finance/admin insert"
  on expense_gl_accounts for insert
  with check (is_resto_employee(resto_id,
                                array['owner', 'admin', 'finance']));

-- Hapus TIDAK dibuka untuk kasir, cuma untuk owner. Akun GL yang
-- dihapus membuat pengeluaran lama kehilangan tempatnya di pembukuan,
-- dan itu bukan tindakan yang dikerjakan di tengah jam sibuk.
drop policy if exists "expense_gl_accounts: finance/admin delete"
  on expense_gl_accounts;
create policy "expense_gl_accounts: finance/admin delete"
  on expense_gl_accounts for delete
  using (is_resto_employee(resto_id,
                           array['owner', 'admin', 'finance']));

commit;

-- ─────────────────────────────────────────────────────────────────────
-- Tarif PPN & service: layar yang sama, penjaga yang sama
-- ─────────────────────────────────────────────────────────────────────
--
-- Tarifnya disetel dari Mapping GL Account juga, dan `set_tax_rates`
-- hanya mengizinkan finance/admin. Dibiarkan, Owner yang membuka layar
-- yang sekarang bisa dia baca akan tetap gagal saat menekan Simpan —
-- kali ini dengan galat, karena fungsinya melempar.
--
-- Diselaraskan dengan `set_rounding_step`, yang sejak awal menyebut
-- ketiganya.
begin;

create or replace function set_tax_rates(
  p_resto_id uuid,
  p_ppn_percent numeric,
  p_service_percent numeric
)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  if not (is_super_admin()
          or is_resto_employee(p_resto_id,
                               array['owner', 'finance', 'admin'])) then
    raise exception 'Tidak punya akses mengubah tarif PPN/service';
  end if;

  if p_ppn_percent < 0 or p_ppn_percent > 100
     or p_service_percent < 0 or p_service_percent > 100 then
    raise exception 'Tarif harus antara 0 dan 100';
  end if;

  update restaurants
     set ppn_percent = p_ppn_percent,
         service_percent = p_service_percent
   where id = p_resto_id;
end;
$$;

commit;

-- ─────────────────────────────────────────────────────────────────────
-- Laporan
-- ─────────────────────────────────────────────────────────────────────
select tablename as tabel,
       cmd as perintah,
       policyname as kebijakan,
       (coalesce(qual, with_check) like '%owner%')::text as menyebut_owner
  from pg_policies
 where schemaname = 'public'
   and tablename in ('gl_accounts', 'expense_gl_accounts')
   and policyname not like '%super admin%'
 order by tablename, cmd, policyname;
