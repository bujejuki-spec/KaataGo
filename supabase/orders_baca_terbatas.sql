-- KaataGo — menutup pembacaan `orders` yang selama ini terbuka untuk
-- siapa saja.
--
-- ── Apa yang terbuka ─────────────────────────────────────────────────
--
-- Kebijakan "orders: public read" berbunyi `using (true)`. Artinya
-- siapa pun yang memegang kunci anon — dan kunci itu ikut terkirim di
-- dalam APK, jadi siapa pun yang mengunduhnya memegangnya — bisa
-- membaca SELURUH pesanan: nama pelanggan, isi pesanan, dan totalnya.
-- Terbukti: peran `anon` membaca 35 baris lintas merchant.
--
-- Sekarang baru satu merchant, jadi dampaknya terbatas. Tapi syaratnya
-- `true`, bukan "merchant sendiri", jadi merchant kedua yang masuk
-- langsung terbuka kepada yang pertama — dan tidak ada satu pun galat
-- yang akan memberitahukannya.
--
-- ── Kenapa tidak cukup "pakai auth.uid()" ────────────────────────────
--
-- Pelanggan di sini ANONIM. Tabel `sessions` cuma menyimpan id, resto,
-- dan nomor meja — tidak ada tautan ke akun. Yang dipegang pelanggan
-- hanyalah UUID sesinya, dan UUID bukan sesuatu yang bisa diperiksa
-- RLS: yang menyebutkannya dianggap memilikinya.
--
-- Jadi tiga jalan masuk dibuka terpisah, masing-masing sesempit yang
-- bisa:
--
--   1. Karyawan — pesanan merchantnya sendiri. Diperiksa penuh.
--   2. Pelanggan yang masuk — pesanan atas namanya sendiri, dicocokkan
--      dengan email di JWT-nya. Diperiksa penuh.
--   3. Tamu yang memindai QR — pesanan milik sesi yang MASIH AKTIF.
--
-- Yang ketiga masih bisa ditebak oleh yang punya kunci anon, tapi
-- jangkauannya menyusut dari "seluruh riwayat, selamanya" jadi "sesi
-- meja yang sedang berjalan". Riwayat pesanan yang sudah selesai
-- tertutup, dan itu bagian terbesar dari yang tadinya terbuka.
--
-- Menutupnya sama sekali berarti mematikan layar status pelanggan,
-- karena alirannya realtime dan realtime menilai RLS tanpa membawa
-- header apa pun yang bisa membuktikan kepemilikan sesi. Itu pertukaran
-- yang harus diputuskan orang, bukan diam-diam dipilih di sini.

drop policy if exists "orders: public read" on public.orders;

-- 1. Karyawan merchantnya sendiri, dan super admin.
--
-- `orders: super admin read` sudah ada dan dibiarkan — kebijakan SELECT
-- berganda bersifat ATAU, jadi membiarkannya tidak melonggarkan apa pun.
drop policy if exists "orders: staf baca merchantnya" on public.orders;
create policy "orders: staf baca merchantnya" on public.orders
  for select using (
    is_resto_employee(resto_id,
      array['owner', 'admin', 'kasir', 'chef', 'finance', 'waiters'])
  );

-- 2. Pelanggan yang masuk: pesanan atas namanya.
--
-- `customer_label` memang berisi emailnya — itu yang dipakai Kotak
-- Masuk pelanggan untuk menemukan merchant yang pernah dipesannya.
drop policy if exists "orders: pelanggan baca pesanannya" on public.orders;
create policy "orders: pelanggan baca pesanannya" on public.orders
  for select using (
    customer_label is not null
    and customer_label = (auth.jwt() ->> 'email')
  );

-- 3. Tamu: pesanan milik sesi meja yang masih aktif.
drop policy if exists "orders: sesi meja yang aktif" on public.orders;
create policy "orders: sesi meja yang aktif" on public.orders
  for select using (
    session_id is not null
    and exists (
      select 1 from sessions s
       where s.id = orders.session_id
         and s.active
    )
  );
