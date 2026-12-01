-- KaataGo — menulis ulang URL yang masih menunjuk proyek Supabase lama.
--
-- Dijalankan di proyek BARU, sesudah skema dan datanya dipulihkan.
-- Aman dijalankan berulang kali: yang sudah berisi ref baru tidak cocok
-- lagi dengan pola pencariannya, jadi tidak tersentuh.
--
-- ── Kenapa ini perlu ─────────────────────────────────────────────────
--
-- Lima kolom menyimpan alamat lengkap, bukan jalur relatif — jadi
-- ikut terbawa apa adanya saat datanya dipindahkan. Dibiarkan,
-- keduanya tetap "berfungsi" selama proyek lama masih hidup: foto menu
-- tetap tampil, push notification tetap terkirim. Tidak ada galat, dan
-- tidak ada yang curiga.
--
-- Yang terjadi kemudian: proyek lama dimatikan atau kuotanya habis,
-- lalu seluruh foto menu hilang serentak dan push berhenti — tanpa ada
-- perubahan apa pun di proyek baru yang bisa menjelaskannya.

begin;

do $$
declare
  -- ── PENGATURAN ────────────────────────────────────────────────────
  v_lama text := 'xizpwtycczigjhzxegen';
  v_baru text := 'rqxuwcylaackdoojjycv';
  -- ──────────────────────────────────────────────────────────────────
  r record;
  n bigint;
  total bigint := 0;
begin
  if v_lama = v_baru then
    raise exception 'Ref lama dan baru sama — tidak ada yang perlu diubah.';
  end if;

  -- Dicari lewat katalog, bukan daftar kolom yang ditulis tangan.
  --
  -- Daftar tangan benar hari ini dan diam-diam salah besok: satu kolom
  -- URL yang ditambahkan nanti tidak akan ikut tertulis ulang, dan
  -- yang menemukannya adalah merchant yang fotonya hilang.
  for r in
    select table_name, column_name
      from information_schema.columns
     where table_schema = 'public'
       and data_type in ('text', 'character varying')
     order by table_name, column_name
  loop
    execute format(
      'update public.%I set %I = replace(%I, %L, %L) where %I like %L',
      r.table_name, r.column_name, r.column_name, v_lama, v_baru,
      r.column_name, '%' || v_lama || '%');
    get diagnostics n = row_count;
    if n > 0 then
      raise notice '  %.% → % baris', r.table_name, r.column_name, n;
      total := total + n;
    end if;
  end loop;

  raise notice 'Total % baris ditulis ulang.', total;
end $$;

commit;
