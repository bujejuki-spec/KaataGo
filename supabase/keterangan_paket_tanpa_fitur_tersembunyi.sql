-- KaataGo — keterangan paket disesuaikan dengan fitur yang dipajang.
--
-- Jalankan kapan saja. Aman diulang.
--
-- ── Kenapa ───────────────────────────────────────────────────────────
--
-- Empat fitur disembunyikan dari landing page: Rekening Perusahaan,
-- QRIS Dinamis, Payroll, dan Absensi. Tapi keterangan paket Premium —
-- yang dibaca halaman yang sama, lewat `paket_publik()` — masih
-- menyebut dua di antaranya:
--
--   "Seluruh fitur KaataGo: pembukuan lengkap, laporan bergrafik,
--    absensi wajah, payroll, dan semua fitur KaataGo."
--
-- Jadi bagian fitur berhenti menyebutkannya sementara kartu paket di
-- bawahnya tetap menjualnya. Yang membacanya bertanya soal fitur yang
-- memang belum mau ditawarkan — dan pertanyaan itu datang ke orang yang
-- tidak tahu kenapa ia muncul.
--
-- ── Yang diubah hanya teksnya ───────────────────────────────────────
--
-- Isi paketnya TIDAK disentuh. Yang menentukan menu mana terbuka untuk
-- Basic tetap `_menu_paket_basic()`, dan fiturnya tetap ada serta jalan
-- di aplikasi — termasuk Absensi, yang justru terbuka untuk Basic juga.
-- Yang ditunda cuma memajangnya di halaman penjualan.
--
-- Harga bulanannya juga tidak disentuh. Landing page sudah tidak
-- membacanya: ia menyebut "Gratis" berikut "ketentuan berlaku", karena
-- billing KaataGo berjalan per transaksi.
--
-- ── Keterangannya disusun dari daftar menunya, bukan dikarang ───────
--
-- Tiap hal yang disebut Premium di bawah memang ada di `_menu_semua()`
-- dan memang TIDAK ada di `_menu_paket_basic()` — jadi ia benar-benar
-- yang didapat merchant saat naik paket. Laporan di ujung berkas ini
-- memeriksanya sekali lagi.

begin;

update paket_langganan
   set keterangan = 'Penjualan dan keuangan harian: kasir, layar '
                    'pelanggan, riwayat pesanan, shift kasir, setor dan '
                    'transfer saldo cash, serta pengeluaran. Cukup untuk '
                    'warung yang ingin kasirnya rapi tanpa pembukuan '
                    'penuh.',
       updated_at = now(),
       updated_by = 'skrip keterangan_paket'
 where kode = 'basic';

update paket_langganan
   set keterangan = 'Seluruh fitur KaataGo, termasuk pembukuan lengkap '
                    'sampai Jurnal GL, laporan penjualan bergrafik, '
                    'tutup buku harian, rekonsiliasi mutasi bank, '
                    'kelola karyawan, diskon, dan impor menu borongan '
                    'dari Excel.',
       updated_at = now(),
       updated_by = 'skrip keterangan_paket'
 where kode = 'premium';

commit;

-- ─────────────────────────────────────────────────────────────────────
-- Laporan
-- ─────────────────────────────────────────────────────────────────────
--
-- Bagian pertama: teks yang akan dibaca landing page.
-- Bagian kedua: pemeriksaan bahwa yang disebut Premium memang bukan
-- milik Basic — keterangan yang menjanjikan hal yang sudah didapat
-- Basic membuat naik paket terasa tidak mengubah apa pun.
select 'keterangan' as bagian,
       kode,
       keterangan as isi
  from paket_langganan
union all
select 'cek: disebut Premium, dan memang bukan milik Basic',
       menu,
       case
         when not (menu = any (_menu_semua())) then 'TIDAK ADA di _menu_semua()'
         when menu = any (_menu_paket_basic()) then 'SALAH: Basic sudah punya'
         else 'benar: khusus Premium'
       end
  from unnest(array['Jurnal GL', 'Laporan Penjualan', 'Tutup Buku',
                    'Rekonsiliasi Bank', 'Kelola Karyawan', 'Diskon',
                    'Impor Menu']) as menu
union all
select 'cek: tidak lagi disebut keterangan mana pun',
       kata,
       case when exists (
              select 1 from paket_langganan p
               where p.keterangan ilike '%' || kata || '%')
            then 'MASIH DISEBUT' else 'bersih' end
  from unnest(array['absensi', 'payroll', 'gaji', 'rekening',
                    'QRIS Dinamis']) as kata
 order by 1, 2;
