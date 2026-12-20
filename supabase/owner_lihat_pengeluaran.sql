-- KaataGo — owner bisa melihat pengeluaran merchantnya sendiri.
--
-- ── Gejalanya ────────────────────────────────────────────────────────
--
-- Kasir mencatat lima pengeluaran; layar Pengeluaran milik owner
-- menampilkan "0 pengeluaran". Yang lebih berbahaya: saldonya pun ikut
-- berbeda — Rp 1.476.500 di owner melawan Rp 1.431.000 di kasir, selisih
-- Rp 45.500, persis jumlah pengeluaran tunai yang tidak terlihat.
--
-- Jadi owner tidak sekadar kehilangan daftarnya. Ia membaca saldo yang
-- SALAH, dan tidak ada apa pun di layar yang memberitahunya.
--
-- ── Sebabnya ─────────────────────────────────────────────────────────
--
-- Kebijakan bacanya mendaftar admin, finance, dan kasir. `owner` tidak
-- pernah ada di daftar itu, dan `is_resto_employee` tidak
-- memperlakukannya istimewa — tidak ada cabang yang meloloskan owner
-- diam-diam.
--
-- Pemilik merchant adalah orang yang paling berkepentingan atas uang
-- yang keluar dari kantongnya sendiri. Ia dikunci dari angkanya oleh
-- daftar peran yang lupa menyebutkan dia.
--
-- Aman diulang: tiap kebijakan dibuang lebih dulu, termasuk dengan
-- NAMA BARUNYA. Tanpa itu, menjalankan berkas ini dua kali gagal
-- dengan 42710 — buangnya mengincar nama lama yang sudah tidak ada,
-- sementara buatnya menabrak nama baru yang sudah ada.
--
-- Tiga tabel kena pola yang sama, dan ketiganya dibetulkan sekaligus:
-- membetulkan `expenses` saja menyembuhkan daftarnya tapi menyisakan
-- saldo yang masih meleset.

drop policy if exists "expenses: finance/admin/kasir read" on public.expenses;
drop policy if exists "expenses: owner/finance/admin/kasir read" on public.expenses;
create policy "expenses: owner/finance/admin/kasir read" on public.expenses
  for select using (
    is_resto_employee(resto_id, array['owner','admin','finance','kasir'])
  );

drop policy if exists "petty_cash_entries: finance/admin/kasir read"
  on public.petty_cash_entries;
drop policy if exists "petty_cash_entries: owner/finance/admin/kasir read"
  on public.petty_cash_entries;
create policy "petty_cash_entries: owner/finance/admin/kasir read"
  on public.petty_cash_entries
  for select using (
    is_resto_employee(resto_id, array['owner','admin','finance','kasir'])
  );

drop policy if exists "petty_cash_entries: staff read" on public.petty_cash_entries;
create policy "petty_cash_entries: staff read" on public.petty_cash_entries
  for select using (
    is_resto_employee(resto_id, array['owner','admin','finance','kasir'])
  );

drop policy if exists "cash_deposits: staff read" on public.cash_deposits;
create policy "cash_deposits: staff read" on public.cash_deposits
  for select using (
    is_resto_employee(resto_id, array['owner','admin','finance','kasir'])
  );
