-- Pengaman pembulatan untuk pesanan yang DIUBAH, bukan cuma yang baru.
--
-- ── Kenapa ───────────────────────────────────────────────────────────
--
-- `trg_z_set_order_rounding` adalah `before insert` saja. Pesanan yang
-- diubah kasir lewat `ubah_pesanan_tertunda` tidak pernah melewatinya,
-- jadi apa pun total yang dikirim perangkat masuk apa adanya.
--
-- Itu yang terjadi antara 3.31.2 dan 3.33.0: aplikasi mengirim total
-- SEBELUM dibulatkan, server menerimanya tanpa memeriksa, dan lima
-- pesanan tersimpan Rp 120–293 lebih tinggi daripada uang yang
-- benar-benar diterima kasir. Dipulihkan lewat
-- `total_pesanan_telanjur_tak_dibulatkan.sql`.
--
-- Perangkat tidak dipercaya pada INSERT. Tidak ada alasan ia lebih
-- layak dipercaya pada UPDATE.
--
-- ── Kenapa dibatasi, bukan "update" polos ────────────────────────────
--
-- `before update` tanpa syarat akan menghitung ulang SETIAP baris yang
-- tersentuh, termasuk pesanan yang sudah lunas berbulan-bulan lalu.
-- Kalau merchant mengganti `rounding_step` sesudah itu, total pesanan
-- lama akan bergeser diam-diam pada sentuhan berikutnya — uang yang
-- sudah diterima, sudah dijurnal, dan sudah dicocokkan berubah sendiri.
--
-- Dua syaratnya:
--
--   * `payment_status = 'pending'` — pesanan lunas tidak disentuh.
--     `ubah_pesanan_tertunda` memang hanya boleh menyunting yang
--     pending, jadi ini tidak menutup jalan yang sah mana pun.
--
--   * `new.total is distinct from old.total` — baris yang totalnya
--     tidak berubah tidak punya apa pun untuk dibulatkan ulang.
--     Tanpa ini, tiap sentuhan lain (menandai dibaca, mengubah status
--     dapur) ikut menjalankan fungsinya tanpa alasan.
--
-- Fungsinya sendiri tidak diubah, dan ia idempoten: totalnya
-- dikembalikan dulu ke keadaan sebelum dibulatkan (`total -
-- rounding_amount`), baru dibulatkan lagi. Dijalankan dua kali atas
-- baris yang sama, hasilnya sama.
--
-- Namanya diawali `z` dengan alasan yang sama seperti pemicu
-- insert-nya: urutan pemicu di Postgres mengikuti abjad, dan
-- pembulatan harus berjalan SESUDAH pemicu biaya layanan menggeser
-- totalnya.

begin;

drop trigger if exists trg_z_set_order_rounding_update on orders;
create trigger trg_z_set_order_rounding_update
  before update on orders
  for each row
  when (new.payment_status = 'pending'
        and new.total is distinct from old.total)
  execute function set_order_rounding();

commit;

-- ─────────────────────────────────────────────────────────────────────
-- Laporan
-- ─────────────────────────────────────────────────────────────────────
select tgname as pemicu,
       case tgtype::integer & 4 when 4 then 'insert' else '' end ||
       case tgtype::integer & 16 when 16 then 'update' else '' end as pada
  from pg_trigger
 where tgname in ('trg_z_set_order_rounding', 'trg_z_set_order_rounding_update')
   and not tgisinternal
 order by tgname;
