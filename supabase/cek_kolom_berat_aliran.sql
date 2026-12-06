-- Hanya membaca.
--
-- .stream() selalu mengirim BARIS UTUH dan tidak bisa memilih kolom.
-- Jadi satu kolom gemuk di tabel yang dialirkan terkirim ulang tiap
-- ada perubahan, ke setiap perangkat yang mendengarkan.
--
-- Berkas ini mencari kolom gemuk di tiap tabel yang dialirkan, dan
-- sekaligus memastikan products.photo_base64 memang sudah kosong
-- seperti yang dijanjikan komentar di gambar_base64.sql.
do $$
declare
  t text;
  k text;
  hasil text := '';
begin
  create temp table if not exists _berat(
    tabel text, kolom text, rata bigint, besar bigint, terisi bigint)
    on commit drop;
  delete from _berat;

  foreach t in array array['orders','products','support_tickets',
                           'support_messages','sessions','restaurants',
                           'settings','cash_deposits',
                           'petty_cash_entries','customer_displays']
  loop
    for k in
      select a.attname from pg_attribute a
       where a.attrelid = t::regclass and a.attnum > 0
         and not a.attisdropped
    loop
      execute format(
        'insert into _berat
         select %L, %L,
                coalesce(avg(pg_column_size(to_jsonb(x.*) -> %L)),0)::bigint,
                coalesce(max(pg_column_size(to_jsonb(x.*) -> %L)),0)::bigint,
                count(*) filter (
                  where pg_column_size(to_jsonb(x.*) -> %L) > 200)
           from %I x', t, k, k, k, k, t);
    end loop;
  end loop;
end $$;

select tabel,
       kolom,
       pg_size_pretty(rata) as rata_rata,
       pg_size_pretty(besar) as terbesar,
       terisi::text || ' baris >200B' as terisi
  from _berat
 where besar > 300
 order by besar desc
 limit 20;
