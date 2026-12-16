select c.relname || '.' || t.tgname as pemicu
  from pg_trigger t
  join pg_class c on c.oid = t.tgrelid
  join pg_namespace n on n.oid = c.relnamespace
 where n.nspname='public' and not t.tgisinternal
 order by 1;
