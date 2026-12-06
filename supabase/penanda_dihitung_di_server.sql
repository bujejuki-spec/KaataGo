-- KaataGo — penanda angka di sidebar dihitung di server.
--
-- Jalankan kapan saja. Aman diulang.
--
-- ── Kenapa ───────────────────────────────────────────────────────────
--
-- Penanda Kotak Masuk di konsol web menanyakan ulang SELURUH isi kotak
-- masuk tiap 40 detik, selama tab terbuka — seluruh `app_announcements`
-- dengan semua kolom, ditambah `inbox_states`, lalu disaring dan
-- dihitung di browser dan sisanya dibuang.
--
-- 131 pengumuman x ~1 kB = ~139 kB. Dikali 2.160 kali sehari = ~300 MB
-- sehari. Untuk satu angka di sebelah kata "Kotak Masuk". Jatah egress
-- gratis Supabase 5 GB sebulan; penanda itu sendirian menghabiskan 9 GB.
--
-- Penanda Customer Service lebih halus tapi sejenis: ia memegang
-- langganan realtime ke SELURUH tabel `support_tickets`, tanpa saringan
-- dan tanpa batas, juga demi satu angka.
--
-- Sesudah ini jawabannya satu bilangan — belasan byte.
--
-- ── Kenapa `sejak` dioper, bukan dihitung di sini ───────────────────
--
-- Aturan "pengumuman sebelum orangnya terdaftar tidak ditampilkan"
-- dihitung aplikasi dari beberapa jejak sekaligus, termasuk jejak yang
-- ikut pindah bersama datanya. Menghitung ulang di SQL berarti dua
-- tempat yang harus setuju selamanya, dan yang pertama kali tidak
-- setuju akan memberi angka yang berbeda dari isi layarnya sendiri —
-- persis jenis selisih yang paling membingungkan.
--
-- Jadi yang dipindah ke server cuma penghitungannya.

begin;

-- ─────────────────────────────────────────────────────────────────────
-- 1. Kotak masuk: berapa yang belum dibaca
-- ─────────────────────────────────────────────────────────────────────
create or replace function hitung_inbox_belum_dibaca(
  p_email   text,
  p_resto_id uuid default null,
  p_sejak   timestamptz default null
) returns integer
language sql
stable
security invoker
set search_path = public
as $$
  select count(*)::integer
    from app_announcements a
    left join inbox_states s
      on s.announcement_id = a.id
     and s.email = p_email
   where a.audience <> 'customers'
     -- Milik semua resto, atau milik resto orang ini.
     and (a.resto_id is null or a.resto_id = p_resto_id)
     -- Baris tanpa waktu terbit dianggap selalu terlihat: menyembunyikan
     -- diam-diam lebih buruk daripada menampilkan satu kabar lama.
     and (p_sejak is null or a.created_at is null or a.created_at >= p_sejak)
     and s.deleted_at is null
     and s.read_at is null;
$$;

-- ─────────────────────────────────────────────────────────────────────
-- 2. Customer Service: berapa tiket yang menunggu dijawab
-- ─────────────────────────────────────────────────────────────────────
--
-- Aturannya sama persis dengan SupportTicket.belumDibaca: yang
-- dibandingkan kapan LAWAN BICARA terakhir bicara, bukan siapa yang
-- paling terakhir bicara. Sapaan otomatis adalah pesan dari admin, dan
-- pengaduan yang baru disapa mesin tetap pengaduan yang belum dibaca
-- manusia.
create or replace function hitung_tiket_belum_dibaca(
  p_sebagai_admin boolean default true,
  p_email text default null
) returns integer
language sql
stable
security invoker
set search_path = public
as $$
  select count(*)::integer
    from support_tickets t
   where (p_sebagai_admin or t.reporter_email = p_email)
     and case when p_sebagai_admin
              then t.last_reporter_at is not null
                   and (t.admin_read_at is null
                        or t.last_reporter_at > t.admin_read_at)
              else t.last_admin_at is not null
                   and (t.reporter_read_at is null
                        or t.last_admin_at > t.reporter_read_at)
         end;
$$;

-- Keduanya security invoker: RLS tetap berlaku, jadi tidak ada yang
-- bisa menghitung kotak masuk atau tiket orang lain lewat fungsi ini.
grant execute on function hitung_inbox_belum_dibaca(text, uuid, timestamptz)
  to anon, authenticated;
grant execute on function hitung_tiket_belum_dibaca(boolean, text)
  to anon, authenticated;

commit;

-- ─────────────────────────────────────────────────────────────────────
-- Laporan
-- ─────────────────────────────────────────────────────────────────────
select 'fungsi terpasang' as bagian,
       p.proname as nama,
       pg_get_function_result(p.oid) as hasil
  from pg_proc p
  join pg_namespace n on n.oid = p.pronamespace
 where n.nspname = 'public'
   and p.proname in ('hitung_inbox_belum_dibaca', 'hitung_tiket_belum_dibaca')
 order by p.proname;
