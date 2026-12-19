-- QRIS Statis tidak lagi menuntut URL.
--
-- Aturan lamanya:
--   CHECK ((NOT allow_qris_static) OR (qris_static_url IS NOT NULL))
--
-- Maksudnya benar: metode tidak boleh menyala tanpa QR, karena
-- pelanggan yang memilihnya akan berdiri memandangi layar kosong.
-- Tapi syaratnya sudah tidak bisa dipenuhi. Gambarnya pindah dari
-- Supabase Storage ke base64 — dulu yang disimpan tautan publik, dan
-- karena nama berkasnya tetap, QR yang diganti punya tautan yang sama
-- persis sementara CDN terus menyajikan gambar lama. Sejak itu
-- `qris_static_url` SELALU null.
--
-- Akibatnya: setiap kali merchant mengunggah QR, aplikasi mencoba
-- menyalakan `allow_qris_static` dengan url null, Postgres menolak
-- SELURUH barisnya, layar mengembalikan keadaan semula — dan QR yang
-- baru saja diunggah terlihat lenyap. Gambarnya sendiri tersimpan
-- dengan selamat di tabelnya sendiri; yang gagal cuma saklarnya.
--
-- Aturan barunya menerima base64 ATAU url.
--
-- CATATAN untuk nanti: gambar yang sebenarnya kini tinggal di
-- `qris_statis_foto`, dan CHECK tidak bisa melihat tabel lain.
-- `settings.qris_static_base64` masih ditulis sebagai salinan untuk
-- APK lama. Kalau salinan itu suatu saat dihentikan, aturan ini akan
-- menolak lagi dengan cara yang sama persis — buang constraint-nya
-- saat itu, dan serahkan penjagaannya ke aplikasi, yang memang sudah
-- memeriksa lewat `MetodeBayarMerchant.adaQrStatis`.

alter table settings drop constraint if exists settings_qris_static_check;

alter table settings add constraint settings_qris_static_check
  check (
    (not allow_qris_static)
    or qris_static_url is not null
    or qris_static_base64 is not null
  );
