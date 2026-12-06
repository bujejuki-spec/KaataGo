-- KaataGo — dua kolom bukti keluar dari tabel `cash_deposits`.
--
-- Jalankan kapan saja. Aman diulang.
--
-- ── Kenapa ───────────────────────────────────────────────────────────
--
-- `cash_deposits` dialirkan realtime oleh `watchForResto`, dan
-- `.stream()` selalu mengirim baris utuh — tidak bisa memilih kolom.
--
-- Barisnya punya DUA gambar: `proof_base64` (bukti transfer saat
-- disetor, rata-rata 48 kB) dan `receipt_proof` (bukti serah terima
-- pickup, rata-rata 32 kB). Delapan puluh kilobyte per baris, dan
-- setiap perubahan status — diajukan, disetujui, diterima — menyiarkan
-- keduanya lagi ke setiap layar Finance yang sedang terbuka.
--
-- Ini yang paling kecil dampaknya dari empat kolom gambar yang
-- dipindahkan: aliranya hanya sampai ke layar Finance dan staf, bukan
-- ke pelanggan. Karena itu dikerjakan terakhir — bukan karena tidak
-- perlu.
--
-- ── Dicermin oleh pemicu, bukan oleh pemanggilnya ───────────────────
--
-- Yang menulis dua kolom ini ada tiga: `create()` dari Dart, dan dua
-- fungsi `terima_pickup` (satu di terima_cash_pickup.sql, satu yang
-- menggantinya di jurnal_cash_pickup_benar.sql). Mengubah ketiganya
-- berarti tiga tempat yang harus ingat menulis ke dua tempat.
--
-- Jadi yang menyalin ke tabel baru pemicu di `cash_deposits` sendiri.
-- Siapa pun yang mengisi kolom lamanya — hari ini, atau skrip yang
-- belum ditulis — ikut terisi di tabel baru tanpa tahu tabel itu ada.
--
-- ── Kolom lamanya belum dikosongkan ─────────────────────────────────
--
-- Memindahkan gambar TIDAK menghemat apa pun selama kolom lamanya
-- masih berisi — aliran realtime tetap mengirimnya. Yang mengosongkan
-- berkas terpisah, `bukti_setoran_kosongkan_kolom_lama.sql`, dan baru
-- boleh dijalankan sesudah aplikasi baru terpasang di web DAN di APK.
-- APK lama membaca `proof_base64`; mengosongkannya sekarang membuat
-- bukti setoran hilang dari layar orang yang belum memperbarui.

begin;

-- ─────────────────────────────────────────────────────────────────────
-- Penanda kecil yang tetap ikut mengalir
-- ─────────────────────────────────────────────────────────────────────
--
-- Layar Finance perlu tahu APAKAH ada buktinya untuk memutuskan
-- menampilkan tombol "lihat bukti" — itu harus sampai lewat aliran yang
-- sama. Yang ikut mengalir dua boolean; gambarnya diambil saat ada yang
-- menekan tombolnya.
alter table cash_deposits
  add column if not exists ada_bukti boolean not null default false,
  add column if not exists ada_bukti_terima boolean not null default false;

create table if not exists bukti_setoran (
  deposit_id uuid primary key references cash_deposits (id) on delete cascade,
  base64 text,
  receipt_base64 text,
  updated_at timestamptz not null default now()
);

alter table bukti_setoran enable row level security;

-- Hak bacanya sama dengan hak baca barisnya di `cash_deposits` —
-- bukan ditiru dengan daftar peran kedua yang harus setuju selamanya,
-- tapi ditanyakan ke barisnya langsung.
drop policy if exists "bukti_setoran: baca sejauh barisnya terbaca" on bukti_setoran;
create policy "bukti_setoran: baca sejauh barisnya terbaca" on bukti_setoran
  for select using (
    exists (select 1 from cash_deposits d where d.id = bukti_setoran.deposit_id)
  );

-- Tidak ada kebijakan menulis. Satu-satunya yang mengisi tabel ini
-- pemicu di bawah, yang security definer.

commit;

-- ─────────────────────────────────────────────────────────────────────
-- Pemicu: penanda sebelum, cerminan sesudah
-- ─────────────────────────────────────────────────────────────────────
--
-- Dua pemicu, karena satu tidak bisa mengerjakan keduanya: penanda
-- harus diubah SEBELUM barisnya tersimpan (`new.` hanya bisa ditulis di
-- `before`), sementara baris anak baru boleh dibuat SESUDAH induknya
-- ada — kalau tidak, kunci asingnya menolak.

begin;

create or replace function _tandai_bukti_setoran()
returns trigger
language plpgsql
as $$
begin
  -- Penandanya tidak pernah mundur jadi false karena kolom lamanya
  -- dikosongkan nanti: yang menentukan "sudah pernah ada buktinya"
  -- dibaca dari kolomnya saat masih terisi, lalu dari penandanya
  -- sendiri.
  new.ada_bukti := coalesce(btrim(new.proof_base64), '') <> ''
                   or coalesce(new.ada_bukti, false);
  new.ada_bukti_terima := coalesce(btrim(new.receipt_proof), '') <> ''
                          or coalesce(new.ada_bukti_terima, false);
  return new;
end;
$$;

drop trigger if exists tandai_bukti_setoran on cash_deposits;
create trigger tandai_bukti_setoran
  before insert or update on cash_deposits
  for each row
  execute function _tandai_bukti_setoran();

create or replace function _cermin_bukti_setoran()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if coalesce(btrim(new.proof_base64), '') = ''
     and coalesce(btrim(new.receipt_proof), '') = '' then
    return null;
  end if;

  insert into bukti_setoran (deposit_id, base64, receipt_base64, updated_at)
  values (new.id, nullif(btrim(new.proof_base64), ''),
          nullif(btrim(new.receipt_proof), ''), now())
  on conflict (deposit_id) do update set
    -- coalesce: pembaruan yang hanya menyentuh satu gambar tidak
    -- menghapus yang satunya.
    base64 = coalesce(excluded.base64, bukti_setoran.base64),
    receipt_base64 = coalesce(excluded.receipt_base64, bukti_setoran.receipt_base64),
    updated_at = now();

  return null;
end;
$$;

drop trigger if exists cermin_bukti_setoran on cash_deposits;
create trigger cermin_bukti_setoran
  after insert or update on cash_deposits
  for each row
  execute function _cermin_bukti_setoran();

commit;

-- ─────────────────────────────────────────────────────────────────────
-- Baris yang sudah ada
-- ─────────────────────────────────────────────────────────────────────

begin;

insert into bukti_setoran (deposit_id, base64, receipt_base64, updated_at)
select d.id,
       nullif(btrim(d.proof_base64), ''),
       nullif(btrim(d.receipt_proof), ''),
       now()
  from cash_deposits d
 where coalesce(btrim(d.proof_base64), '') <> ''
    or coalesce(btrim(d.receipt_proof), '') <> ''
on conflict (deposit_id) do update set
  base64 = coalesce(excluded.base64, bukti_setoran.base64),
  receipt_base64 = coalesce(excluded.receipt_base64, bukti_setoran.receipt_base64),
  updated_at = now();

update cash_deposits
   set ada_bukti = coalesce(btrim(proof_base64), '') <> '' or ada_bukti,
       ada_bukti_terima = coalesce(btrim(receipt_proof), '') <> '' or ada_bukti_terima
 where coalesce(btrim(proof_base64), '') <> ''
    or coalesce(btrim(receipt_proof), '') <> '';

commit;

-- ─────────────────────────────────────────────────────────────────────
-- Laporan
-- ─────────────────────────────────────────────────────────────────────

select 'baris cash_deposits' as hal, count(*)::text as jumlah from cash_deposits
union all
select 'punya proof_base64', count(*)::text from cash_deposits
 where coalesce(btrim(proof_base64), '') <> ''
union all
select 'punya receipt_proof', count(*)::text from cash_deposits
 where coalesce(btrim(receipt_proof), '') <> ''
union all
select 'baris bukti_setoran', count(*)::text from bukti_setoran
union all
select 'penanda ada_bukti', count(*)::text from cash_deposits where ada_bukti
union all
select 'penanda ada_bukti_terima', count(*)::text from cash_deposits where ada_bukti_terima
union all
select 'berat kolom lama di cash_deposits',
       pg_size_pretty(sum(coalesce(length(proof_base64), 0)
                        + coalesce(length(receipt_proof), 0))::bigint)
  from cash_deposits
 order by 1;
