-- KaataGo — penomoran PKS (Perjanjian Kerja Sama).
--
-- Jalankan kapan saja. Aman diulang.
--
-- ── Bentuk nomornya ──────────────────────────────────────────────────
--
--   0042/PKS-KTG/0137/2026
--   ───┬ ───┬─── ───┬ ──┬─
--      │     │       │   └─ tahun terbit, waktu Jakarta
--      │     │       └───── nomor urut yang TIDAK PERNAH reset
--      │     └───────────── tetap, penanda dokumen KaataGo
--      └─────────────────── nomor urut dalam tahun itu, reset tiap tahun
--
-- Dua counter, dan keduanya memang perlu ada. Yang pertama menjawab
-- "PKS keberapa tahun ini", yang kedua "PKS keberapa sejak KaataGo
-- berdiri" — dan yang kedua itulah yang membuat nomor dari dua tahun
-- berbeda tidak bisa tertukar meski segmen pertamanya sama.
--
--   PKS ke-42, Desember 2026   0042/PKS-KTG/0042/2026
--   PKS ke-43, Januari 2027    0001/PKS-KTG/0043/2027
--
-- ── Tahunnya waktu Jakarta, bukan UTC ───────────────────────────────
--
-- PKS yang diterbitkan 1 Januari pukul 07.00 WIB masih 31 Desember di
-- UTC. Dihitung dari UTC, nomor pertama tahun baru terbit dengan tahun
-- yang sudah lewat — dan karena segmen pertamanya ikut salah reset,
-- nomor itu bentrok dengan nomor yang sudah dipakai Desember.
--
-- ── Kenapa nomornya dikunci, bukan dihitung saat dibaca ─────────────
--
-- Dua admin yang menekan Terbitkan pada detik yang sama sama-sama
-- membaca `max(urut) = 42` dan sama-sama menuliskan 43. Dua PKS dengan
-- nomor yang sama adalah dua dokumen hukum yang tidak bisa dibedakan
-- satu dari yang lain.
--
-- Jadi: `pg_advisory_xact_lock` sebelum menghitung, dan batasan unik
-- sebagai jaring kedua. Yang pertama membuat bentrokannya tidak
-- terjadi, yang kedua membuatnya tidak pernah tersimpan kalau toh
-- terjadi.
--
-- ── Nomor tidak pernah dipakai ulang ────────────────────────────────
--
-- Tidak ada hapus, cuma batal. Nomor yang salah terbit tetap tercatat
-- berikut alasannya, dan counternya tidak diputar kembali: nomor yang
-- sudah pernah keluar dari aplikasi mungkin sudah tertulis di dokumen,
-- sudah dikirim, sudah ditandatangani. Dipakai ulang, dua perjanjian
-- berbeda berbagi satu nomor — dan yang menemukannya belakangan tidak
-- punya cara memastikan mana yang mana.

-- ─────────────────────────────────────────────────────────────────────
-- 1. Daftarnya
-- ─────────────────────────────────────────────────────────────────────

begin;

create table if not exists pks_numbers (
  id uuid primary key default gen_random_uuid(),

  -- Nomor lengkapnya, sudah terbentuk. Disimpan, bukan disusun ulang
  -- tiap kali dibaca: yang tertulis di dokumen adalah teks ini, dan
  -- teks itu tidak boleh berubah karena formatnya kelak disesuaikan.
  nomor text not null unique,

  urut integer not null,
  urut_global integer not null unique,
  tahun smallint not null,

  resto_id uuid not null references restaurants (id) on delete restrict,

  -- Nama merchant saat nomornya terbit, disalin.
  --
  -- Merchant bisa berganti nama; dokumen yang sudah ditandatangani
  -- tidak. Dibaca ulang dari tabel merchant, daftar PKS lama perlahan
  -- menyebut nama yang tidak pernah ada di dokumennya.
  nama_merchant text not null,

  catatan text,

  batal boolean not null default false,
  alasan_batal text,

  diterbitkan_oleh text,
  created_at timestamptz not null default now(),
  dibatalkan_pada timestamptz,

  -- Satu nomor urut per tahun. Jaring kedua di belakang advisory lock.
  constraint pks_numbers_urut_tahun_key unique (tahun, urut),

  -- Batal harus menyebut alasannya, dan yang tidak batal tidak boleh
  -- membawa alasan batal.
  constraint pks_numbers_alasan_batal_check check (
    (batal = false and alasan_batal is null and dibatalkan_pada is null)
    or (batal = true and alasan_batal is not null)
  )
);

create index if not exists idx_pks_numbers_resto
  on pks_numbers (resto_id, created_at desc);

create index if not exists idx_pks_numbers_terbit
  on pks_numbers (created_at desc);

alter table pks_numbers enable row level security;

-- KaataGo Admin saja, baca maupun tulis.
--
-- Isinya kesepakatan antara KaataGo dan tiap merchant. Dibuka ke
-- merchant, satu merchant bisa membaca daftar seluruh merchant lain
-- berikut tanggal mereka bergabung.
drop policy if exists "pks_numbers: super admin" on pks_numbers;
create policy "pks_numbers: super admin" on pks_numbers
  for all using (is_super_admin()) with check (is_super_admin());

grant select on pks_numbers to authenticated;

commit;

-- ─────────────────────────────────────────────────────────────────────
-- 2. Menerbitkan satu nomor
-- ─────────────────────────────────────────────────────────────────────

begin;

create or replace function terbitkan_nomor_pks(
  p_resto_id uuid,
  p_catatan text default null
)
returns pks_numbers
language plpgsql
security definer
set search_path = public
as $$
declare
  v_tahun smallint;
  v_urut integer;
  v_global integer;
  v_nama text;
  v_baris pks_numbers;
begin
  if not is_super_admin() then
    raise exception 'Hanya KaataGo Admin yang boleh menerbitkan nomor PKS.';
  end if;

  select r.name into v_nama from restaurants r where r.id = p_resto_id;
  if v_nama is null then
    raise exception 'Merchant tidak ditemukan.';
  end if;

  -- Dikunci sebelum menghitung. Dua admin yang menekan Terbitkan pada
  -- detik yang sama akan berbaris, bukan menuliskan nomor yang sama.
  --
  -- Advisory lock, bukan `lock table`: ia lepas sendiri saat transaksi
  -- berakhir, dan tidak menahan yang cuma membaca daftarnya.
  perform pg_advisory_xact_lock(hashtext('pks_numbers'));

  -- Tahun terbit, waktu Jakarta.
  v_tahun := extract(year from (now() at time zone 'Asia/Jakarta'))::smallint;

  -- Yang batal IKUT dihitung. Nomornya sudah pernah keluar dari
  -- aplikasi dan mungkin sudah tertulis di dokumen; melewatinya
  -- berarti menerbitkannya untuk kedua kali.
  select coalesce(max(p.urut), 0) + 1 into v_urut
    from pks_numbers p where p.tahun = v_tahun;

  select coalesce(max(p.urut_global), 0) + 1 into v_global
    from pks_numbers p;

  insert into pks_numbers (
    nomor, urut, urut_global, tahun, resto_id, nama_merchant, catatan,
    diterbitkan_oleh)
  values (
    lpad(v_urut::text, 4, '0') || '/PKS-KTG/'
      || lpad(v_global::text, 4, '0') || '/' || v_tahun::text,
    v_urut, v_global, v_tahun, p_resto_id, v_nama,
    nullif(btrim(coalesce(p_catatan, '')), ''),
    auth.jwt() ->> 'email')
  returning * into v_baris;

  return v_baris;
end;
$$;

revoke all on function terbitkan_nomor_pks(uuid, text) from public, anon;
grant execute on function terbitkan_nomor_pks(uuid, text) to authenticated;

commit;

-- ─────────────────────────────────────────────────────────────────────
-- 3. Membatalkan — tanpa memutar counternya kembali
-- ─────────────────────────────────────────────────────────────────────

begin;

create or replace function batalkan_nomor_pks(p_id uuid, p_alasan text)
returns pks_numbers
language plpgsql
security definer
set search_path = public
as $$
declare
  v_baris pks_numbers;
begin
  if not is_super_admin() then
    raise exception 'Hanya KaataGo Admin yang boleh membatalkan nomor PKS.';
  end if;

  if btrim(coalesce(p_alasan, '')) = '' then
    raise exception 'Alasan pembatalan harus diisi.';
  end if;

  update pks_numbers
     set batal = true,
         alasan_batal = btrim(p_alasan),
         dibatalkan_pada = now()
   where id = p_id
     and batal = false
  returning * into v_baris;

  if v_baris.id is null then
    raise exception 'Nomor PKS tidak ditemukan, atau sudah dibatalkan.';
  end if;

  return v_baris;
end;
$$;

revoke all on function batalkan_nomor_pks(uuid, text) from public, anon;
grant execute on function batalkan_nomor_pks(uuid, text) to authenticated;

commit;

-- ─────────────────────────────────────────────────────────────────────
-- 4. Laporan
-- ─────────────────────────────────────────────────────────────────────
--
-- Nomor berikutnya diperagakan tanpa menerbitkannya: layar PKS
-- menampilkan ini sebagai ancang-ancang, dan angka yang dipajang di
-- sana tidak boleh ikut menghabiskan nomor.
select 'nomor PKS tercatat' as pemeriksaan,
       count(*)::text as hasil,
       'yang batal ikut terhitung — nomornya tidak dipakai ulang'
         as artinya
  from pks_numbers
union all
select 'nomor berikutnya',
       lpad((coalesce(max(urut) filter (
               where tahun = extract(year from
                 (now() at time zone 'Asia/Jakarta'))::smallint), 0)
             + 1)::text, 4, '0')
         || '/PKS-KTG/'
         || lpad((coalesce(max(urut_global), 0) + 1)::text, 4, '0')
         || '/'
         || extract(year from (now() at time zone 'Asia/Jakarta'))::text,
       'belum diterbitkan — ini cuma peragaan'
  from pks_numbers;
