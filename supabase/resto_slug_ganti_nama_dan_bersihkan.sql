-- resto_id_lama jadi resto_slug, dan slug warisan dibuang.
--
-- ── Kenapa namanya diganti ─────────────────────────────────────────
--
-- Nama `resto_id_lama` lahir saat restaurants.id dimigrasi dari text ke
-- uuid: isinya "id resto yang dulu". Sejak slug QR dibuat dari nama
-- merchant, tabel ini bukan lagi arsip — dia sumber alamat yang dipakai
-- setiap QR meja yang dicetak hari ini.
--
-- Bukan `resto`: di database yang sama sudah ada `restaurants`, dan dua
-- tabel bernama mirip berdampingan berarti orang berikutnya menulis
-- query ke yang salah. `resto_slug` menyebutkan isinya.
--
-- ── Kenapa slug warisan dibuang, dan apa yang hilang ───────────────
--
-- Ini keputusan pemiliknya, 7 Des 2026: "slug yang lama hapus aja biar
-- ga bingung".
--
-- Yang hilang nyata dan tidak bisa dibatalkan: `a`, `hh`, `aa`, `r`,
-- `nnn`, `rgh`, `kk`, `220896`, `8634678`, `kopi-mamen-real` adalah id
-- resto di versi sebelum uuid. Stiker QR yang sudah tertempel di meja
-- dan memuat salah satunya berhenti bekerja setelah berkas ini jalan —
-- tanpa galat yang bisa dilihat siapa pun, cuma menu yang tidak muncul.
-- Yang bisa dilakukan sesudahnya hanya mencetak ulang stikernya.
--
-- Laporan di bawah menampilkan tepat baris apa yang dibuang, sesudah
-- dibuang. Simpan keluarannya: itu satu-satunya catatan yang tersisa.
begin;

alter table resto_id_lama rename to resto_slug;

alter index if exists resto_id_lama_untuk_qr_idx
  rename to resto_slug_untuk_qr_idx;

-- Kebijakan RLS ikut pindah saat tabelnya diganti nama, tapi namanya
-- tidak. Dibuat ulang supaya tidak ada "resto_id_lama" yang tertinggal
-- di database sama sekali.
drop policy if exists "resto_id_lama: baca publik" on resto_slug;
drop policy if exists "resto_slug: baca publik" on resto_slug;
create policy "resto_slug: baca publik" on resto_slug
  for select using (true);

-- Fungsi tidak ikut diganti nama tabelnya: badannya teks, dan
-- `resto_id_lama` di dalamnya akan gagal saat trigger berikutnya jalan
-- — yaitu saat merchant berikutnya didaftarkan, bukan sekarang.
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
    v_dasar := 'resto-' || left(p_id::text, 8);
  end if;

  v_coba := v_dasar;
  loop
    exit when not exists (
      select 1 from resto_slug
       where slug = v_coba and uuid_baru is distinct from p_id);
    v_n := v_n + 1;
    v_coba := v_dasar || '-' || v_n::text;
  end loop;

  return v_coba;
end;
$$;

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

  if exists (select 1 from resto_slug
              where uuid_baru = p_id and untuk_qr and slug = v_slug) then
    return;
  end if;

  -- Slug QR sebelumnya tetap diturunkan, bukan dihapus. Ini bukan
  -- kasus yang sama dengan slug warisan yang dibuang di bawah:
  -- merchant yang berganti nama HARI INI punya stiker yang dicetak
  -- kemarin, dan itu masih harus bisa dipindai.
  update resto_slug set untuk_qr = false
   where uuid_baru = p_id and untuk_qr;

  insert into resto_slug (slug, uuid_baru, untuk_qr)
  values (v_slug, p_id, true)
  on conflict (slug) do update
    set untuk_qr = true
  where resto_slug.uuid_baru = p_id;
end;
$$;

commit;

-- Pembuangannya dan laporannya satu pernyataan: `returning` adalah
-- satu-satunya cara melihat baris yang sudah tidak ada.
with dibuang as (
  delete from resto_slug
   where not untuk_qr
  returning slug, uuid_baru
)
select coalesce(r.name, '(resto sudah tidak ada)') as resto,
       d.slug                                     as slug_yang_dibuang
  from dibuang d
  left join restaurants r on r.id = d.uuid_baru
 order by r.name, d.slug;
