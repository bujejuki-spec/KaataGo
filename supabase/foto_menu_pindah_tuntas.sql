-- KaataGo — menuntaskan pemindahan foto menu keluar dari baris produk.
--
-- Aman dijalankan berulang kali. Menyalin saja; tidak menghapus apa pun.
--
-- ── Keadaan yang ditemukan ───────────────────────────────────────────
--
-- Tabel `product_photos` sudah ada, dan penggambarnya sudah
-- mengutamakannya. Tapi pemindahannya baru jalan 4 dari 33 foto, jadi
-- 29 produk masih mengandalkan kolom lama `products.photo_base64` —
-- dan selama ada yang mengandalkannya, query tidak bisa berhenti
-- memintanya.
--
-- Ongkosnya terukur: satu muat daftar menu 1,37 MB dengan kolom itu,
-- 22,8 KB tanpanya. Enam puluh kali lipat, dan dibayar ulang setiap
-- kali kasir membuka layar, pelanggan memindai QR, dan setiap kali stok
-- berubah karena aliran realtime mengirim ulang barisnya.
--
-- Berkas ini memindahkan sisanya, supaya query boleh berhenti meminta
-- kolom itu.

begin;

insert into product_photos (product_id, resto_id, base64, updated_at)
select p.id, p.resto_id, p.photo_base64, now()
  from products p
 where p.photo_base64 is not null
   and p.photo_base64 <> ''
on conflict (product_id) do update
  set base64 = excluded.base64,
      resto_id = excluded.resto_id,
      updated_at = now()
-- Yang sudah ada di tabel foto tidak ditimpa kalau isinya sama.
-- Menimpanya mengubah updated_at, dan perangkat yang sudah menyimpan
-- fotonya akan mengunduh ulang seluruhnya tanpa ada yang berubah.
where product_photos.base64 is distinct from excluded.base64;

commit;

-- ── Sesudah aplikasinya dirilis dan terbukti jalan ───────────────────
--
-- Baru setelah itu kolom lamanya dikosongkan. Dipisah sengaja: selama
-- masih ada APK lama yang membaca `products.photo_base64`, mengosongkan
-- kolomnya membuat menunya kehilangan foto di perangkat itu.
--
-- Jalankan terpisah, nanti:
--
--   update products set photo_base64 = null where photo_base64 is not null;
--   vacuum full products;
