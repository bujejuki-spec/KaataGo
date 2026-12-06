-- KaataGo — tombol "Situs KaataGo" menunjuk landing page yang baru.
--
-- Jalankan kapan saja. Aman diulang.
--
-- ── Kenapa perlu skrip, bukan cukup ganti kode ──────────────────────
--
-- Nilai yang BERLAKU ada di tabel `setelan_platform`. Yang di
-- `SetelanPlatformRepository.tautanSitusBawaan` cuma cadangan untuk
-- saat basis datanya belum terbaca.
--
-- Semaian aslinya memakai `on conflict do nothing`, jadi barisnya yang
-- sudah ada TIDAK ikut berubah betapapun seringnya semaian itu
-- dijalankan ulang. Itu disengaja — nilai yang disetel orang lewat
-- Superadmin tidak boleh ditimpa skrip. Tapi berarti perpindahan
-- seperti ini harus dinyatakan sendiri.
--
-- ── Alamat lamanya tetap hidup ──────────────────────────────────────
--
-- `bujejuki-spec.github.io/KaataGo-LandingPage/` tidak dimatikan: ia
-- sudah beredar, dan repo itu juga tempat APK dirilis. Yang berubah
-- cuma ke mana tombolnya mengarah mulai sekarang.

-- ── Satu pernyataan, bukan transaksi dengan tabel sementara ─────────
--
-- Versi pertama menyimpan nilai lama di `create temp table … on commit
-- drop`, lalu melaporkannya SESUDAH commit — yang berarti tabelnya
-- sudah dibuang saat laporannya jalan. Gagal dengan "relation
-- _sebelum does not exist".
--
-- Sebagai satu pernyataan, CTE `sebelum` membaca snapshot sebelum
-- penulisannya, jadi nilai lamanya tetap terbaca tanpa perlu
-- menyimpannya di mana pun.

with sebelum as (
  select nilai from setelan_platform where kunci = 'tautan_situs'
), ditulis as (
  insert into setelan_platform (kunci, nilai)
  values ('tautan_situs',
          'https://bujejuki-specgithubio.vercel.app/landing-page/')
  on conflict (kunci) do update
     set nilai = excluded.nilai
  returning nilai
)
select 'sebelum' as kapan,
       coalesce((select nilai from sebelum), '(belum ada)') as tautan
union all
select 'sesudah', nilai from ditulis;
