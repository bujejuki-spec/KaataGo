-- Memasang ulang pemicu push yang tidak ikut pindah.
--
-- Dua sebab, dan keduanya diam:
--
-- 1. Pemicunya memanggil supabase_functions.http_request — itu fitur
--    Database Webhooks. Skemanya belum ada di proyek baru, jadi
--    CREATE TRIGGER-nya ditolak saat skema dipulihkan.
--
-- 2. URL di dalamnya menunjuk proyek LAMA. Disalin apa adanya, proyek
--    baru akan memanggil edge function proyek lama — tetap jalan
--    sampai proyek lama ditutup, lalu mati tanpa penjelasan.
--
-- Nyalakan dulu Database Webhooks di dashboard proyek baru:
--   Integrations → Database Webhooks → Enable
-- Baru jalankan berkas ini.

do $$
begin
  if to_regnamespace('supabase_functions') is null then
    raise exception
      'Database Webhooks belum dinyalakan. Dashboard → Integrations → Database Webhooks → Enable, lalu ulangi.';
  end if;
end $$;

drop trigger if exists push_outbox_send on public.push_outbox;

create trigger push_outbox_send
  after insert on public.push_outbox
  for each row
  execute function supabase_functions.http_request(
    'https://ftqamhvrdwikocnamwpg.supabase.co/functions/v1/send-push',
    'POST',
    '{"Content-type":"application/json"}',
    '{}',
    '5000'
  );

select tgname as pemicu, 'terpasang' as keadaan
  from pg_trigger
 where tgrelid = 'public.push_outbox'::regclass and not tgisinternal;
