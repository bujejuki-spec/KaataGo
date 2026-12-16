-- diskon_terpakai berjalan dengan hak PEMANGGIL, bukan pemiliknya.
--
-- View di Postgres bawaannya security definer: ia menembus RLS tabel
-- di bawahnya, dan Supabase menandainya UNRESTRICTED. Di sini
-- akibatnya kebetulan nihil — kebijakan "public read" di discounts
-- dan orders syaratnya harfiah `true`, jadi view-nya tidak membuka
-- apa pun yang belum terbuka.
--
-- Tetap diperbaiki supaya view-nya ikut mengetat sendiri kalau
-- kebijakan dasarnya nanti diperketat. Tanpa ini, memperketat
-- discounts dan orders tidak ada gunanya: view-nya tetap menembus.
alter view diskon_terpakai set (security_invoker = on);

select c.relname as view,
       coalesce((select option_value from pg_options_to_table(c.reloptions)
                  where option_name='security_invoker'), 'off') as security_invoker
  from pg_class c
  join pg_namespace n on n.oid = c.relnamespace
 where n.nspname='public' and c.relname='diskon_terpakai';
