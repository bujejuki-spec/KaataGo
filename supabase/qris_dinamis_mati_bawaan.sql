-- QRIS Dinamis bawaannya mati.
--
-- Kolomnya dulu `default true`, jadi setiap baris settings baru lahir
-- dengan QRIS Dinamis menyala. Ia satu-satunya metode yang tidak bisa
-- dipakai begitu saja — merchant perlu penyedia pembayaran dulu.
--
-- Baris yang sudah ada TIDAK disentuh: merchant yang memang sudah
-- memakainya tidak boleh kehilangan metode bayarnya karena perubahan
-- bawaan.

alter table settings alter column allow_qris set default false;
