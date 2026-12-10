-- Slug QR dibuat dari nama merchant, dan dibuat sendiri oleh database.
--
-- ── Yang diperbaiki ────────────────────────────────────────────────
--
-- Dua lubang setelah slug_resto_untuk_qr.sql:
--
-- 1. Merchant BARU tidak dapat slug sama sekali. restaurant_repository
--    hanya menulis ke `restaurants`; tidak ada satu pun jalur di
--    aplikasi yang mengisi resto_id_lama. Jadi QR meja merchant baru
--    kembali memuat uuid — persis yang ingin disembunyikan.
--
-- 2. Sebagian merchant lama memakai slug warisan yang bukan namanya:
--    `hh`, `a`, `aa`, `r`, `nnn`, `rgh`, `220896`, `8634678`.
--
-- ── Kenapa slug lama TIDAK diubah atau dihapus ─────────────────────
--
-- Baris-baris itu bukan sekadar nama jelek: itu id resto di versi
-- sebelum uuid, dan stiker QR yang sudah tertempel di meja memuatnya.
-- Mengubah `a` menjadi `warung-hepi` berarti setiap stiker Warung Hepi
-- yang sudah dicetak berhenti bekerja — tanpa galat yang bisa dilihat
-- siapa pun, cuma menu yang tidak muncul.
--
-- Jadi slug baru DITAMBAHKAN, bukan menggantikan. Satu resto boleh
-- punya beberapa slug; `untuk_qr` menandai mana yang dipakai untuk QR
-- yang dibuat MULAI SEKARANG. Yang lama tetap bisa dipindai selamanya.
--
-- ── Kenapa trigger, bukan kode aplikasi ────────────────────────────
--
-- Merchant dibuat superadmin lewat aplikasi, tapi juga lewat SQL saat
-- menambal data. Di kode aplikasi, jalur yang terlewat baru terlihat
-- berbulan-bulan kemudian — sebagai satu merchant yang QR-nya memuat
-- uuid dan tidak ada yang tahu kenapa.
begin;

alter table resto_id_lama
  add column if not exists untuk_qr boolean not null default false;

-- Satu slug untuk QR per resto. Tanpa ini, trigger yang jalan dua kali
-- meninggalkan dua kandidat dan slugUntuk() memilih sembarang.
create unique index if not exists resto_id_lama_untuk_qr_idx
  on resto_id_lama (uuid_baru) where untuk_qr;

-- Slug bebas dari nama, dengan akhiran angka kalau sudah dipakai.
--
-- Mencari slug kosong satu per satu, bukan row_number(): saat dipanggil
-- dari trigger, yang perlu dihindari adalah slug yang sudah ada di
-- tabel — termasuk slug warisan yang kebetulan sama.
-- `security definer`: `resto_slug` ber-RLS tanpa policy tulis, jadi
-- trigger yang berjalan dengan hak pemanggilnya akan ditolak -- dan
-- karena ia AFTER INSERT, pembuatan merchantnya ikut batal. Policy
-- tulis BUKAN jalan keluarnya: slug menentukan QR meja mengarah ke
-- merchant mana, dan akun yang bisa menulisnya bisa membelokkan
-- pesanan dari QR merchant lain. Lihat slug_qr_boleh_ditulis_trigger.sql.
create or replace function _slug_qr_bebas(p_nama text, p_id uuid)
returns text
language plpgsql
security definer
set search_path to public
as $$
declare
  v_dasar text;
  v_coba  text;
  v_n     int := 1;
begin
  v_dasar := _slug_dari_nama(p_nama);
  if v_dasar is null then
    -- Nama yang seluruhnya tanda baca atau non-latin. Potongan uuid
    -- tetap lebih baik daripada uuid utuh: tidak bisa dipakai
    -- menebak id resto lain.
    v_dasar := 'resto-' || left(p_id::text, 8);
  end if;

  v_coba := v_dasar;
  loop
    exit when not exists (
      select 1 from resto_id_lama
       where slug = v_coba and uuid_baru is distinct from p_id);
    v_n := v_n + 1;
    v_coba := v_dasar || '-' || v_n::text;
  end loop;

  return v_coba;
end;
$$;

-- Memberi resto slug QR dari namanya. Idempoten.
create or replace function _pasang_slug_qr(p_id uuid, p_nama text)
returns void
language plpgsql
security definer
set search_path to public
as $$
declare
  v_slug text;
begin
  v_slug := _slug_qr_bebas(p_nama, p_id);

  -- Sudah benar? Jangan sentuh apa pun — termasuk dipetakan_pada.
  if exists (select 1 from resto_id_lama
              where uuid_baru = p_id and untuk_qr and slug = v_slug) then
    return;
  end if;

  -- Slug QR sebelumnya diturunkan, bukan dihapus: stiker yang memuatnya
  -- harus tetap bekerja sesudah merchant berganti nama.
  update resto_id_lama set untuk_qr = false
   where uuid_baru = p_id and untuk_qr;

  insert into resto_id_lama (slug, uuid_baru, untuk_qr)
  values (v_slug, p_id, true)
  on conflict (slug) do update
    set untuk_qr = true
  where resto_id_lama.uuid_baru = p_id;
end;
$$;

create or replace function _slug_qr_otomatis()
returns trigger
language plpgsql
as $$
begin
  perform _pasang_slug_qr(new.id, new.name);
  return new;
end;
$$;

drop trigger if exists trg_slug_qr_insert on restaurants;
create trigger trg_slug_qr_insert
  after insert on restaurants
  for each row execute function _slug_qr_otomatis();

-- Ganti nama ikut ganti slug QR. Yang lama tinggal sebagai slug biasa.
drop trigger if exists trg_slug_qr_rename on restaurants;
create trigger trg_slug_qr_rename
  after update of name on restaurants
  for each row when (new.name is distinct from old.name)
  execute function _slug_qr_otomatis();

-- Merchant yang sudah ada, termasuk yang slugnya warisan.
do $$
declare
  r record;
begin
  for r in select id, name from restaurants order by id loop
    perform _pasang_slug_qr(r.id, r.name);
  end loop;
end $$;

commit;

-- Laporan: slug mana yang dipakai QR baru, dan slug mana yang tetap
-- hidup untuk stiker yang sudah tercetak.
select r.name                                          as resto,
       m.slug                                           as slug_qr_baru,
       coalesce(
         (select string_agg(l.slug, ', ' order by l.slug)
            from resto_id_lama l
           where l.uuid_baru = r.id and not l.untuk_qr),
         '—')                                           as slug_lama_tetap_hidup
  from restaurants r
  left join resto_id_lama m on m.uuid_baru = r.id and m.untuk_qr
 order by r.name;
