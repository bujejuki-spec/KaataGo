-- KaataGo — menggabungkan bank kembar, dan menutup pintu yang
-- melahirkannya.
--
-- ── Dari mana kembarnya datang ───────────────────────────────────────
--
-- `sync-bank-codes` mencocokkan baris berdasarkan NAMA. Daftar bawaan
-- kita memakai nama pendek yang dikenal orang ("Mandiri", "BCA"),
-- sumber luarnya memakai nama resmi ("Bank Mandiri"). Karena namanya
-- berbeda, Get Latest tidak memperbaruinya — ia MENAMBAH baris baru.
-- Satu kali jalan melahirkan 31 pasang kembar.
--
-- ── Kenapa sandi saja tidak cukup jadi kunci ─────────────────────────
--
-- Sandi bank TIDAK unik, dan itu bukan kesalahan data:
--
--   022  CIMB Niaga [BNIAIDJA]   vs  CIMB Niaga Syariah [SYNAIDJ1]
--   023  UOB Indonesia [BBIJIDJA] vs  TMRW [tanpa BIC]
--   046  DBS Indonesia            vs  digibank
--   213  SMBC [SUNIIDJA]          vs  Jenius [tanpa BIC]
--   484  KEB Hana Bank            vs  LINE Bank
--
-- Menggabungkan berdasarkan sandi akan membunuh CIMB Niaga Syariah dan
-- seluruh merek digital itu. Kuncinya SANDI + BIC, dan hanya saat
-- keduanya terisi — pasangan itulah yang benar-benar menunjuk satu
-- bank yang sama.
--
-- ── Nama yang menang bukan yang terpanjang ───────────────────────────
--
-- Rekening yang sudah tersimpan memakai KEDUA nama: ada yang "Mandiri",
-- ada yang "Bank Mandiri", dan "Blu BCA Digital" dipakai dua rekening.
-- Menghapus salah satunya membuat rekening itu menunjuk bank yang tidak
-- ada lagi — diam-diam, karena nama bank disimpan sebagai teks, bukan
-- sebagai tautan.
--
-- Jadi yang menang adalah nama yang PALING BANYAK DIPAKAI rekening yang
-- ada; kalau seri, yang lebih dulu dibuat. Rujukan yang kalah dipindah
-- ke nama pemenang, baru barisnya dihapus.

begin;

create temp table gabung on commit drop as
with kandidat as (
  select
    b.id, b.nama, b.sandi, b.bic, b.aktif, b.created_at,
    (select count(*) from bank_accounts a where a.bank_name = b.nama)
      as dipakai
  from bank_codes b
  where b.sandi is not null and b.sandi <> ''
    and b.bic   is not null and b.bic   <> ''
),
peringkat as (
  select *,
         row_number() over (
           partition by sandi, bic
           order by dipakai desc, created_at asc, id asc
         ) as urut,
         count(*) over (partition by sandi, bic) as sejumlah
    from kandidat
)
select
  k.id    as id_kalah,
  k.nama  as nama_kalah,
  m.id    as id_menang,
  m.nama  as nama_menang
from peringkat k
join peringkat m
  on m.sandi = k.sandi and m.bic = k.bic and m.urut = 1
where k.sejumlah > 1 and k.urut > 1;

-- Rujukan dipindah lebih dulu, selagi nama lamanya masih ada.
update bank_accounts a set bank_name = g.nama_menang
  from gabung g where a.bank_name = g.nama_kalah;
update cash_deposits a set bank_name = g.nama_menang
  from gabung g where a.bank_name = g.nama_kalah;
update employee_payroll a set bank_name = g.nama_menang
  from gabung g where a.bank_name = g.nama_kalah;
update settings a set bank_name = g.nama_menang
  from gabung g where a.bank_name = g.nama_kalah;
update customer_displays a set bank_name = g.nama_menang
  from gabung g where a.bank_name = g.nama_kalah;

-- Yang menang mewarisi "aktif" kalau salah satu kembarannya menyala.
-- Mematikan bank yang tadinya ditawarkan hanya karena barisnya yang
-- terpilih kebetulan mati adalah perubahan yang tidak diminta siapa pun.
update bank_codes m
   set aktif = true
  from gabung g, bank_codes k
 where m.id = g.id_menang and k.id = g.id_kalah and k.aktif;

delete from bank_codes where id in (select id_kalah from gabung);

commit;

-- ── Pintunya ditutup ─────────────────────────────────────────────────
--
-- Tanpa ini, Get Latest berikutnya melahirkan kembar yang sama lagi.
-- Indeksnya hanya berlaku saat sandi DAN BIC terisi, jadi merek digital
-- yang memang belum punya BIC tetap boleh berbagi sandi dengan induknya.
create unique index if not exists bank_codes_sandi_bic_unik
  on public.bank_codes (sandi, bic)
  where sandi is not null and sandi <> ''
    and bic   is not null and bic   <> '';
