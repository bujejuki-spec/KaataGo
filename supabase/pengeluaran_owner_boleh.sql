-- KaataGo — owner boleh mencatat pengeluaran perusahaan.
--
-- Jalankan kapan saja. Aman diulang.
--
-- ── Kenapa ───────────────────────────────────────────────────────────
--
-- Kebijakan INSERT `expenses` menyebut admin, finance, dan kasir --
-- owner tidak pernah ada di dalamnya. Tapi kebijakan SELECT menyebut
-- owner. Jadi owner boleh MELIHAT seluruh pengeluaran restonya dan
-- tidak boleh menambah satu pun.
--
-- Aplikasinya tidak tahu itu: dialog "Catat Pengeluaran Perusahaan"
-- tetap dibuka untuk owner, lengkap dengan tombol Simpan. Yang
-- ditekan owner selalu berakhir di kalimat "Akun ini tidak punya
-- akses ke data tersebut" -- kalimat yang menyarankan menghubungi
-- pemilik merchant, kepada orang yang memang pemilik merchant itu.
--
-- Yang diperbaiki kebijakannya, bukan dialognya. Pemilik usaha yang
-- tidak boleh mencatat uang keluar dari usahanya sendiri adalah
-- aturan yang tidak ada yang pernah memintanya.

drop policy if exists "expenses: finance/admin/kasir insert" on expenses;
drop policy if exists "expenses: owner/finance/admin/kasir insert" on expenses;

create policy "expenses: owner/finance/admin/kasir insert"
  on expenses for insert to authenticated
  with check (
    is_resto_employee(resto_id, array['owner', 'admin', 'finance', 'kasir'])
  );

select policyname, cmd, with_check
  from pg_policies where tablename = 'expenses' and cmd = 'INSERT';
