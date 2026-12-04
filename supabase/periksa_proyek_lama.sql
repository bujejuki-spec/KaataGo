-- KaataGo — mencari apa pun di database yang masih menunjuk proyek lama.
--
-- BACA-SAJA. Tidak mengubah satu baris pun; ia cuma melaporkan.
-- Yang memperbaiki adalah `pindah_ref_proyek.sql`, dijalankan sesudah
-- laporan ini menunjukkan ada yang perlu diperbaiki.
--
-- Dijalankan di SQL Editor proyek BARU.
--
-- ── Kenapa hasilnya baris, bukan `raise notice` ─────────────────────
--
-- Versi pertama berkas ini memakai `raise notice`, dan di SQL Editor
-- Supabase hasilnya TIDAK TERLIHAT SAMA SEKALI: editor itu cuma
-- menampilkan tabel hasil, tidak punya tab pesan seperti psql atau
-- pgAdmin. Yang menjalankannya melihat "Success. No rows returned" dan
-- menyimpulkan tidak ada temuan — padahal seluruh laporannya memang
-- dibuang ke tempat yang tidak bisa dia buka.
--
-- Laporan yang tidak terbaca lebih buruk daripada tidak ada laporan,
-- karena ia terlihat seperti kabar baik.
--
-- ── Kenapa fungsi sementara ─────────────────────────────────────────
--
-- Pemeriksaan per kolom butuh `execute` dinamis, dan `execute` butuh
-- plpgsql. Dibuat di `pg_temp`, jadi ia hilang sendiri saat sesinya
-- ditutup dan tidak meninggalkan apa pun di database.
--
-- ── Empat tempat, karena pemindahan data hanya menyentuh yang pertama
--
--   data    — URL yang tersimpan sebagai isi kolom
--   fungsi  — URL yang ditulis di dalam badan fungsi
--   jadwal  — perintah pg_cron yang memanggil edge function
--   pemicu  — definisi trigger, termasuk webhook bawaan Supabase

create or replace function pg_temp.periksa_ref_lama()
returns table(bagian text, objek text, jumlah bigint)
language plpgsql
as $fn$
declare
  v_lama  text   := 'xizpwtycczigjhzxegen';
  v_pola  text   := '%xizpwtycczigjhzxegen%';
  r       record;
  n       bigint;
  ketemu  boolean := false;
begin
  -- 1. Isi kolom teks.
  --
  -- Hanya tabel nyata: memilih dari view bisa mahal, dan view yang
  -- berisi URL lama pasti mengambilnya dari tabel yang sudah diperiksa
  -- di sini juga.
  for r in
    select c.table_name, c.column_name
      from information_schema.columns c
      join information_schema.tables t
        on t.table_schema = c.table_schema
       and t.table_name   = c.table_name
     where c.table_schema = 'public'
       and t.table_type   = 'BASE TABLE'
       and c.data_type in ('text', 'character varying')
     order by c.table_name, c.column_name
  loop
    execute format('select count(*) from public.%I where %I like %L',
                   r.table_name, r.column_name, v_pola)
       into n;
    if n > 0 then
      bagian := 'data';
      objek  := r.table_name || '.' || r.column_name;
      jumlah := n;
      ketemu := true;
      return next;
    end if;
  end loop;

  -- 2. Badan fungsi.
  for r in
    select ns.nspname, p.proname
      from pg_proc p
      join pg_namespace ns on ns.oid = p.pronamespace
     where ns.nspname in ('public', 'extensions')
       and p.prosrc like v_pola
     order by ns.nspname, p.proname
  loop
    bagian := 'fungsi';
    objek  := r.nspname || '.' || r.proname || '()';
    jumlah := 1;
    ketemu := true;
    return next;
  end loop;

  -- 3. Jadwal pg_cron.
  --
  -- Dibungkus: pg_cron belum tentu terpasang, dan ketiadaannya bukan
  -- temuan — cuma berarti tidak ada jadwal untuk diperiksa. Ditulis
  -- sebagai `execute` supaya skema `cron` yang tidak ada tidak
  -- menggagalkan fungsinya saat dibuat.
  begin
    for r in execute
      format('select jobname from cron.job where command like %L', v_pola)
    loop
      bagian := 'jadwal';
      objek  := r.jobname;
      jumlah := 1;
      ketemu := true;
      return next;
    end loop;
  exception when others then
    null;
  end;

  -- 4. Definisi pemicu, termasuk webhook bawaan Supabase.
  for r in
    select tgname
      from pg_trigger
     where not tgisinternal
       and pg_get_triggerdef(oid) like v_pola
     order by tgname
  loop
    bagian := 'pemicu';
    objek  := r.tgname;
    jumlah := 1;
    ketemu := true;
    return next;
  end loop;

  -- Baris penutup, supaya hasil kosong tidak ambigu.
  --
  -- "0 rows" bisa berarti bersih, bisa berarti skripnya tidak berjalan.
  -- Keduanya terlihat sama persis, dan yang satu kabar baik sementara
  -- yang lain tidak memberi tahu apa-apa.
  if not ketemu then
    bagian := 'BERSIH';
    objek  := 'tidak ada yang menunjuk ' || v_lama;
    jumlah := 0;
    return next;
  end if;
end;
$fn$;

select * from pg_temp.periksa_ref_lama();
