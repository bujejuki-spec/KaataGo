-- KaataGo — mencari apa pun di database yang masih menunjuk proyek lama.
--
-- BACA-SAJA. Tidak mengubah satu baris pun; ia cuma melaporkan.
-- Yang memperbaiki adalah `pindah_ref_proyek.sql`, dijalankan sesudah
-- laporan ini menunjukkan ada yang perlu diperbaiki.
--
-- Dijalankan di SQL Editor proyek BARU.
--
-- ── Kenapa ini perlu, padahal datanya sudah dipindahkan ──────────────
--
-- Acuan yang tertinggal TIDAK gagal selama proyek lama masih hidup. Ia
-- berhasil — menulis ke database yang tidak dibaca siapa pun, atau
-- memanggil edge function yang berdiri di proyek sebelah. Tidak ada
-- galat, tidak ada yang curiga, dan baru ketahuan pada hari proyek lama
-- dimatikan.
--
-- Empat tempat diperiksa, karena pemindahan data hanya menyentuh yang
-- pertama:
--
--   1. isi kolom teks  — URL yang tersimpan sebagai data
--   2. badan fungsi    — URL yang ditulis di dalam plpgsql/sql
--   3. jadwal pg_cron  — perintah terjadwal yang memanggil edge function
--   4. webhook         — pemicu HTTP bawaan Supabase

do $$
declare
  v_lama text := 'xizpwtycczigjhzxegen';
  r record;
  n bigint;
  total bigint := 0;
begin
  raise notice '';
  raise notice '── 1. Isi kolom teks ──────────────────────────────────';
  for r in
    select table_name, column_name
      from information_schema.columns
     where table_schema = 'public'
       and data_type in ('text', 'character varying')
     order by table_name, column_name
  loop
    execute format('select count(*) from public.%I where %I like %L',
                   r.table_name, r.column_name, '%' || v_lama || '%')
       into n;
    if n > 0 then
      raise notice '  ✗ %.% → % baris', r.table_name, r.column_name, n;
      total := total + n;
    end if;
  end loop;

  raise notice '';
  raise notice '── 2. Badan fungsi ────────────────────────────────────';
  for r in
    select p.proname, n.nspname
      from pg_proc p
      join pg_namespace n on n.oid = p.pronamespace
     where n.nspname in ('public', 'extensions')
       and p.prosrc like '%' || v_lama || '%'
     order by n.nspname, p.proname
  loop
    raise notice '  ✗ %.%()', r.nspname, r.proname;
    total := total + 1;
  end loop;

  raise notice '';
  raise notice '── 3. Jadwal pg_cron ──────────────────────────────────';
  -- Dibungkus: pg_cron belum tentu terpasang, dan ketiadaannya bukan
  -- temuan — cuma berarti tidak ada jadwal untuk diperiksa.
  begin
    for r in
      execute format(
        'select jobname, command from cron.job where command like %L',
        '%' || v_lama || '%')
    loop
      raise notice '  ✗ jadwal "%"', r.jobname;
      total := total + 1;
    end loop;
  exception when undefined_table or invalid_schema_name then
    raise notice '  (pg_cron tidak terpasang — dilewati)';
  end;

  raise notice '';
  raise notice '── 4. Webhook bawaan ──────────────────────────────────';
  begin
    for r in
      execute format(
        'select hook_table_id::text as t, request_id::text as q '
        'from supabase_functions.hooks limit 0')
    loop
      null;
    end loop;
    -- Konfigurasinya ada di definisi pemicunya, bukan di tabel hooks.
    for r in
      select tgname, pg_get_triggerdef(oid) as def
        from pg_trigger
       where not tgisinternal
         and pg_get_triggerdef(oid) like '%' || v_lama || '%'
    loop
      raise notice '  ✗ pemicu "%"', r.tgname;
      total := total + 1;
    end loop;
  exception when undefined_table or invalid_schema_name then
    raise notice '  (supabase_functions tidak ada — dilewati)';
  end;

  raise notice '';
  if total = 0 then
    raise notice '✓ BERSIH — tidak ada yang menunjuk proyek lama.';
  else
    raise notice '✗ % temuan. Jalankan supabase/pindah_ref_proyek.sql.', total;
  end if;
  raise notice '';
end $$;
