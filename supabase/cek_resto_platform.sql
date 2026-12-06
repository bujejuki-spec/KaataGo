-- Hanya membaca. Tidak mengubah apa pun.
--
-- Memastikan baris penyewa platform selamat melewati migrasi UUID, dan
-- memberi tahu UUID barunya.
select 'baris platform' as bagian,
       id::text as nilai,
       name as keterangan
  from restaurants
 where is_platform = true
union all
select 'peta slug lama',
       uuid_baru::text,
       slug
  from resto_id_lama
 where slug = 'kaatago'
union all
select 'rekening atas nama platform',
       count(*)::text,
       'baris di resto_bank_accounts'
  from resto_bank_accounts
 where resto_id in (select id from restaurants where is_platform = true);
