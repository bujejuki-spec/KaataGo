-- KaataGo — mengosongkan kolom gambar QRIS lama di `settings`.
--
-- ⚠ JANGAN dijalankan sebelum aplikasi yang membaca tabel baru sudah
--   terpasang di semua tempat: konsol web DAN APK.
--
-- ── Kenapa terpisah dari pemindahannya ──────────────────────────────
--
-- Memindahkan gambar ke tabelnya sendiri tidak menghemat apa pun
-- selama kolom lamanya masih terisi: Postgres tetap mengirimnya di
-- setiap baris, tidak peduli aplikasinya membaca atau tidak. Aliran
-- `settings` tetap membawa 82 kB ke tiap pelanggan yang membuka
-- checkout.
--
-- Penghematannya baru terjadi di sini. Tapi aplikasi yang belum
-- diperbarui membaca QR-nya dari kolom ini, dan kolom yang mendadak
-- kosong berarti pelanggan melihat kotak putih di layar pembayaran —
-- lalu membayar ke tempat lain, atau tidak membayar sama sekali.
--
-- Jadi urutannya terkunci:
--   1. qris_statis_keluar_dari_settings.sql  (salin)
--   2. rilis aplikasi yang membaca tabel baru (web + APK)
--   3. berkas ini                            (kosongkan)
--
-- ── Dikosongkan, bukan kolomnya dibuang ─────────────────────────────
--
-- Kolomnya ditinggal ada supaya APK lama yang menulis ke sana tidak
-- gagal menyimpan — tulisannya cuma tidak terbaca siapa pun. Kolom
-- yang hilang membuat penyimpanannya error, dan merchant melihat
-- "gagal menyimpan" tanpa tahu kenapa.

begin;

-- Pengaman: menolak mengosongkan kalau tabel barunya belum berisi.
-- Tanpa ini, menjalankan berkas ini duluan menghapus satu-satunya
-- salinan QRIS setiap merchant.
do $$
declare
  v_baru int;
  v_lama int;
begin
  select count(*) into v_baru from qris_statis_foto;
  select count(*) into v_lama from settings
   where qris_static_base64 is not null and qris_static_base64 <> '';

  if v_lama > 0 and v_baru < v_lama then
    raise exception
      'Tabel baru berisi % baris, kolom lama % baris. '
      'Jalankan qris_statis_keluar_dari_settings.sql dulu.',
      v_baru, v_lama;
  end if;
end $$;

update settings
   set qris_static_base64 = null
 where qris_static_base64 is not null;

commit;

-- ─────────────────────────────────────────────────────────────────────
-- Laporan
-- ─────────────────────────────────────────────────────────────────────
select 'di tabel barunya' as bagian,
       count(*)::text as jumlah,
       pg_size_pretty(coalesce(sum(length(base64)),0)::bigint) as ukuran
  from qris_statis_foto
union all
select 'masih di settings (harus 0)',
       count(*)::text,
       pg_size_pretty(coalesce(sum(length(qris_static_base64)),0)::bigint)
  from settings
 where qris_static_base64 is not null and qris_static_base64 <> ''
union all
select 'rata-rata baris settings sekarang',
       count(*)::text,
       pg_size_pretty(coalesce(avg(pg_column_size(s.*)),0)::bigint)
  from settings s;
