-- ─────────────────────────────────────────────────────────────────────
-- Sentinel 'kaatago' yang tertinggal di migrasi uuid
-- ─────────────────────────────────────────────────────────────────────
--
-- Pembukuan internal KaataGo diwakili satu baris di `restaurants` yang
-- dulu ber-id teks 'kaatago'. Sesudah id resto jadi uuid, baris itu
-- punya uuid sungguhan — tapi lima fungsi masih menuliskan literal
-- 'kaatago' ke kolom dan parameter uuid.
--
-- Akibatnya BUKAN sesuatu yang kelihatan di layar: fungsinya melempar
-- `invalid input syntax for type uuid: "kaatago"`, dan yang menelan
-- lemparan itu adalah pemanggilnya. Yang terbaca di aplikasi hanyalah
-- pekerjaan yang tidak terjadi:
--
--   log_billing_journal      → SETIAP pelunasan tagihan gagal. Uang
--                              masuk di Midtrans, tagihannya abadi
--                              "belum dibayar", restonya terkunci oleh
--                              pembayaran yang sudah diterima.
--   _jurnal_kaatago          → jurnal voucher tidak pernah tercatat
--                              (claim, pakai, terbitkan, kedaluwarsa).
--   log_balance_topup        → topup saldo salah golong.
--   jurnal_pendapatan_bank   → saringan "bukan resto KaataGo" melempar.
--   _rekening_kaatago        → rekening KaataGo tidak pernah dikenali.
--
-- Ditemukan dari uji pembayaran Midtrans: simulatornya menjawab
-- "successful", Midtrans menjawab "settlement", dan tagihannya tetap
-- unpaid. Yang menolak bukan Midtrans, bukan webhook, melainkan trigger
-- kami sendiri.
--
-- Jalankan sekali:  supabase db query --linked -f supabase/kaatago_id_uuid.sql

begin;

-- ─────────────────────────────────────────────────────────────────────
-- 1. Satu tempat yang tahu uuid-nya
-- ─────────────────────────────────────────────────────────────────────
--
-- Dicari lewat `is_platform`, BUKAN lewat nama.
--
-- Nama bisa dipakai merchant: seorang pemilik warung yang menamai
-- restonya "KaataGo" akan membuat pembukuan internal kami tertulis ke
-- bukunya, atau sebaliknya. `is_platform` ada justru untuk ini, dan
-- hanya satu baris yang memegangnya.
--
-- Diurutkan per id supaya jawabannya tetap sama tiap kali dipanggil
-- kalau suatu hari ada dua baris berpenanda; hari ini cuma satu.
--
-- Tidak memuat literal 'kaatago' sama sekali, dan itu disengaja:
-- langkah 2 di bawah menulis ulang setiap fungsi yang memuatnya. Kalau
-- fungsi ini memuatnya juga, ia akan ditulis ulang jadi memanggil
-- dirinya sendiri.
create or replace function _kaatago_id()
returns uuid
language sql
stable
security definer
set search_path = public
as $$
  select id from restaurants where is_platform is true order by id limit 1
$$;

-- Tidak ada barisnya berarti seluruh pembukuan internal tidak punya
-- pemilik, dan menulis null ke kolom not-null akan gagal nanti dengan
-- sebab yang jauh dari sini. Berhenti sekarang.
do $$
begin
  if _kaatago_id() is null then
    raise exception 'tidak ada baris restaurants dengan is_platform = true';
  end if;
end $$;

-- ─────────────────────────────────────────────────────────────────────
-- 2. Tulis ulang fungsi yang masih memuat literalnya
-- ─────────────────────────────────────────────────────────────────────
--
-- Dikerjakan dengan mengambil definisi yang BERJALAN lalu menukar satu
-- potong teks, bukan dengan menyalin kelima fungsi ke berkas ini.
--
-- Alasannya: menyalinnya berarti versi di berkas ini bersaing dengan
-- versi di berkas aslinya, dan yang dijalankan terakhir menang. Itu
-- pola yang sudah pernah merusak database ini — berkas lama dijalankan
-- ulang dan memundurkan daftar nilai sebuah batasan. Menukar satu
-- potong teks tidak bisa memundurkan apa pun: yang tidak disebut di
-- sini tetap apa adanya.
--
-- Kesepuluh kemunculannya sudah diperiksa satu per satu dan semuanya
-- di posisi NILAI — argumen fungsi, pembanding, atau kolom values.
-- Tidak ada yang di dalam teks maupun komentar, jadi tidak ada kalimat
-- yang ikut berubah artinya.
do $$
declare
  r record;
  n integer := 0;
begin
  -- `offset 0` bukan hiasan.
  --
  -- pg_get_functiondef MELEMPAR kalau diberi agregat: "array_agg is an
  -- aggregate function". Menaruh saringan prokind di WHERE yang sama
  -- tidak menolongnya — Postgres bebas memeriksa syaratnya dalam urutan
  -- apa pun, dan ia memang memilih memanggil fungsinya lebih dulu.
  -- `offset 0` menahan subquery-nya supaya tidak dilebur ke query luar,
  -- jadi prokind benar-benar disaring sebelum definisinya diminta.
  for r in
    select q.oid
    from (
      select p.oid
      from pg_proc p
      join pg_namespace ns on ns.oid = p.pronamespace
      where ns.nspname = 'public'
        and p.prokind = 'f'
      offset 0
    ) q
    where pg_get_functiondef(q.oid) like '%' || quote_literal('kaatago') || '%'
  loop
    execute replace(
      pg_get_functiondef(r.oid),
      quote_literal('kaatago'),
      '_kaatago_id()'
    );
    n := n + 1;
  end loop;

  raise notice 'fungsi ditulis ulang: %', n;

  -- Nol berarti sudah pernah dijalankan; lebih dari delapan berarti ada
  -- yang belum pernah saya lihat dan layak dibaca orang dulu.
  if n > 8 then
    raise exception 'ada % fungsi, lebih banyak dari yang diperiksa', n;
  end if;
end $$;

commit;

-- ─────────────────────────────────────────────────────────────────────
-- 3. Laporan
-- ─────────────────────────────────────────────────────────────────────

select
  _kaatago_id()::text as uuid_kaatago,
  (select count(*) from (
     select p.oid
     from pg_proc p
     join pg_namespace ns on ns.oid = p.pronamespace
     where ns.nspname = 'public' and p.prokind = 'f'
     offset 0
   ) q
   where pg_get_functiondef(q.oid) like '%' || quote_literal('kaatago') || '%'
  ) as sisa_literal,
  (select count(*) from billing_invoices where status = 'unpaid') as tagihan_unpaid;

-- ─────────────────────────────────────────────────────────────────────
-- 4. Nama resto yang jatuh kembali ke id-nya
-- ─────────────────────────────────────────────────────────────────────
--
-- Lapisan kedua dari hutang migrasi yang sama, dan ia baru muncul
-- SESUDAH langkah 2 memperbaiki yang pertama: `coalesce(v_resto,
-- new.resto_id)` memadukan nama resto (text) dengan id-nya (kini uuid),
-- dan Postgres menolak — "COALESCE types text and uuid cannot be
-- matched".
--
-- Maksudnya tetap benar: kalau nama restonya tidak ketemu, pakai
-- id-nya supaya barisnya masih bisa ditelusuri. Yang kurang cuma
-- pengubahan tipenya.
--
-- Diperiksa dulu ke seluruh fungsi di skema ini: hanya satu yang
-- memadukan coalesce dengan resto_id seperti ini.

do $$
declare
  r record;
  n integer := 0;
begin
  for r in
    select q.oid
    from (
      select p.oid
      from pg_proc p
      join pg_namespace ns on ns.oid = p.pronamespace
      where ns.nspname = 'public'
        and p.prokind = 'f'
      offset 0
    ) q
    where pg_get_functiondef(q.oid) like '%coalesce(v_resto, new.resto_id)%'
  loop
    execute replace(
      pg_get_functiondef(r.oid),
      'coalesce(v_resto, new.resto_id)',
      'coalesce(v_resto, new.resto_id::text)'
    );
    n := n + 1;
  end loop;

  raise notice 'fungsi ditulis ulang: %', n;
end $$;

select
  (select count(*) from (
     select p.oid
     from pg_proc p
     join pg_namespace ns on ns.oid = p.pronamespace
     where ns.nspname = 'public' and p.prokind = 'f'
     offset 0
   ) q
   where pg_get_functiondef(q.oid) like '%coalesce(v_resto, new.resto_id)%'
  ) as sisa_coalesce;
