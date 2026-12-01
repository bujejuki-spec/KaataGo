-- KaataGo — pemicu push notification, diarahkan ke proyek baru.
--
-- Jalankan di proyek BARU, setelah Database Webhooks aktif dan Edge
-- Function `send-push` ter-deploy. Aman dijalankan berulang kali.
--
-- ── Kenapa ini tidak ikut terbawa pg_dump ────────────────────────────
--
-- Pemicunya memanggil `supabase_functions.http_request`, skema yang
-- baru ada setelah Database Webhooks diaktifkan. Saat skema dipulihkan,
-- skema itu belum ada — jadi barisnya ditolak dan sengaja dilewati
-- (tercatat di migrasi-aiven/dilewati.txt).
--
-- Dan isinya pun tidak bisa dipakai apa adanya: URL-nya menunjuk Edge
-- Function proyek LAMA. Dipulihkan begitu saja, push notification
-- merchantmu akan memanggil proyek lama — yang masih hidup, masih
-- menjawab, dan tidak ada satu pun galat yang memberitahukannya sampai
-- proyek lama dimatikan.

begin;

drop trigger if exists push_outbox_send on public.push_outbox;

create trigger push_outbox_send
  after insert on public.push_outbox
  for each row execute function supabase_functions.http_request(
    'https://rqxuwcylaackdoojjycv.supabase.co/functions/v1/send-push',
    'POST',
    '{"Content-type":"application/json"}',
    '{}',
    '5000');

-- Alamat yang dibaca aplikasi, bukan yang dibaca pemicu.
--
-- Keduanya menunjuk fungsi yang sama tapi disimpan di tempat berbeda,
-- dan yang terlewat salah satunya menghasilkan separuh jalur push yang
-- masih menunjuk proyek lama.
update push_config
   set function_url = 'https://rqxuwcylaackdoojjycv.supabase.co/functions/v1/send-push'
 where function_url is distinct from
       'https://rqxuwcylaackdoojjycv.supabase.co/functions/v1/send-push';

commit;
