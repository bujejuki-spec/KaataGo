-- KaataGo — menguji rantai push dari ujung ke ujung.
--
-- Aman: tidak ada perangkat yang dibunyikan.
--
-- ── Cara kerjanya ────────────────────────────────────────────────────
--
-- Satu baris dimasukkan ke push_outbox dengan sasaran alamat email yang
-- pasti tidak ada pemiliknya. Trigger berbunyi, pg_net memanggil Edge
-- Function, fungsinya mencari perangkat dengan email itu, tidak
-- menemukan satu pun, lalu menandai barisnya selesai dengan alasan
-- "tidak ada perangkat terdaftar".
--
-- Jadi yang diuji seluruh rantainya — trigger, pg_net, gerbang,
-- rahasia, dan tulis-balik ke database — tanpa satu notifikasi pun
-- benar-benar dikirim.
--
-- Yang TIDAK diuji: FCM_SERVICE_ACCOUNT. Kuncinya baru dipakai kalau
-- ada perangkat yang disasar, dan di sini sengaja tidak ada.
--
-- ── Membaca hasilnya ────────────────────────────────────────────────
--
--   "tidak ada perangkat terdaftar"  → seluruh rantai jalan. Berhasil.
--   masih (null), attempts 0         → tidak pernah sampai ke fungsinya.
--                                      Rahasianya beda antara
--                                      push_config dan PUSH_HOOK_SECRET.
--
-- Jalankan, tunggu beberapa detik, lalu jalankan lagi untuk melihat
-- hasilnya — pg_net bekerja di latar, jadi jawabannya tidak langsung
-- ada di jalan pertama.

insert into push_outbox (resto_id, event, payload)
select null, 'uji_rantai', jsonb_build_object(
         'audience', 'email',
         'email', 'uji-rantai-push@tidak-ada.invalid',
         'title', 'uji rantai',
         'body', 'tidak dikirim ke siapa pun')
 where not exists (
   select 1 from push_outbox
    where event = 'uji_rantai'
      and created_at > now() - interval '5 minutes');

select created_at::text as waktu,
       coalesce(sent_at::text, '(belum)') as terkirim,
       attempts,
       coalesce(error, '(null)') as hasil
  from push_outbox
 where event = 'uji_rantai'
 order by created_at desc
 limit 3;
