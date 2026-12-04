-- KaataGo — menyalakan kembali Realtime di proyek baru.
--
-- ── Kenapa ini perlu ─────────────────────────────────────────────────
--
-- `pg_dump` tidak membawa keanggotaan publikasi. Realtime Supabase
-- bekerja lewat publikasi bernama `supabase_realtime`, dan di proyek
-- baru publikasi itu ADA tapi ISINYA KOSONG — nol tabel.
--
-- Kerabat persis dari sembilan jadwal cron yang juga tidak ikut pindah:
-- hal yang hidup di luar skema `public` tidak terbawa, tidak ada
-- galatnya, dan tidak ada yang memberi tahu.
--
-- ── Akibat yang sudah terjadi ────────────────────────────────────────
--
-- Tiap `.stream()` gagal berlangganan. Di layar Waiters itu muncul
-- sebagai pesan galat mentah di tengah layar, lengkap dengan nama
-- tabel, bentuk filter, dan UUID merchantnya — dibaca pegawai warung,
-- dan lewat jalur yang sama bisa dibaca pelanggan yang memindai QR di
-- meja. Pesannya sendiri sudah disaring (`lib/utils/pesan_galat.dart`),
-- tapi yang disaring cuma tampilannya; sebabnya di sini.
--
-- Yang hilang bukan datanya — pesanan tetap masuk dan tetap terbaca
-- saat layarnya dimuat ulang. Yang hilang pembaruan OTOMATISNYA: dapur
-- tidak melihat pesanan baru sampai seseorang menarik layarnya, dan
-- pesanan yang tidak terlihat adalah pesanan yang tidak dimasak.
--
-- ── Aman diulang ─────────────────────────────────────────────────────
--
-- `alter publication ... add table` melempar galat kalau tabelnya sudah
-- ada di sana, jadi tiap tabel diperiksa dulu. Tabel yang belum ada di
-- database DILEWATI, bukan menggagalkan sisanya.

create or replace function pg_temp.nyalakan_realtime()
returns table(tabel text, status text)
language plpgsql
as $fn$
declare
  t text;
begin
  -- Hanya tabel yang benar-benar di-`.stream()` aplikasi. Menyalakan
  -- realtime untuk tabel yang tidak didengarkan siapa pun berarti
  -- setiap perubahannya dikirim ke WAL replikasi tanpa ada yang
  -- membacanya — termasuk tabel keuangan yang isinya tidak perlu
  -- mengalir ke mana-mana.
  for t in select unnest(array[
      'orders',
      'sessions',
      'products',
      'restaurants',
      'settings',
      'customer_displays',
      'cash_deposits',
      'petty_cash_entries',
      'support_tickets',
      'support_messages'
    ])
  loop
    tabel := t;

    if not exists (
      select 1 from information_schema.tables
       where table_schema = 'public' and table_name = t
    ) then
      status := 'DILEWATI — tabelnya belum ada';
      return next;
      continue;
    end if;

    if exists (
      select 1 from pg_publication_tables
       where pubname = 'supabase_realtime'
         and schemaname = 'public' and tablename = t
    ) then
      status := 'sudah menyala';
      return next;
      continue;
    end if;

    execute format('alter publication supabase_realtime add table public.%I', t);
    status := 'dinyalakan';
    return next;
  end loop;
end;
$fn$;

select * from pg_temp.nyalakan_realtime() order by tabel;
