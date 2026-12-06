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

begin;

-- Yang lama dicatat dulu, supaya terlihat di laporan apa yang diganti.
create temp table _sebelum on commit drop as
select nilai from setelan_platform where kunci = 'tautan_situs';

insert into setelan_platform (kunci, nilai)
values ('tautan_situs',
        'https://bujejuki-specgithubio.vercel.app/landing-page/')
on conflict (kunci) do update
   set nilai = excluded.nilai;

commit;

select 'sebelum' as kapan, coalesce(max(nilai), '(belum ada)') as tautan
  from _sebelum
union all
select 'sesudah', nilai
  from setelan_platform
 where kunci = 'tautan_situs';
