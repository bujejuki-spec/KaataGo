-- Membuat merchant gagal: "Akun ini tidak punya akses ke data
-- tersebut."
--
-- `resto_slug` menyalakan RLS dengan SATU policy -- `baca publik`,
-- SELECT saja. Tidak ada policy tulis, untuk siapa pun. KaataGo Admin
-- pun tidak, karena yang tidak ada tidak bisa dipenuhi peran mana pun.
--
-- Yang menulis ke sana adalah trigger `trg_slug_qr_insert` di
-- `restaurants`, lewat `_pasang_slug_qr`. Dan fungsi itu BUKAN
-- `security definer`, jadi ia menulis dengan hak akun yang menekan
-- tombolnya. Insert-nya ditolak, dan karena trigger AFTER INSERT ikut
-- dalam transaksi yang sama, pembuatan merchantnya ikut batal.
--
-- Jadi bukan cuma slug QR-nya yang gagal: SELURUH pembuatan merchant
-- mustahil, dan begitu juga mengganti nama merchant -- trigger
-- `trg_slug_qr_rename` memanggil fungsi yang sama.
--
-- Galat yang terlihat menyesatkan ke arah yang salah. "Akun ini tidak
-- punya akses" menunjuk ke peran orangnya, dan di layar itu orangnya
-- memang KaataGo Admin -- peran tertinggi yang ada. Yang ditolak
-- bukan dia, melainkan trigger yang berjalan atas namanya ke tabel
-- yang tidak pernah dimaksudkan ditulis siapa pun secara langsung.
--
-- Perbaikannya `security definer` pada fungsi penulisnya, BUKAN
-- policy tulis baru di `resto_slug`.
--
-- Policy tulis akan memberi setiap akun yang masuk kemampuan menulis
-- slug apa pun ke tabel itu -- dan slug adalah yang menentukan QR meja
-- siapa mengarah ke merchant mana. Seseorang yang bisa menyisipkan
-- slug bisa membelokkan pesanan dari QR merchant lain ke miliknya.
--
-- Dengan definer, tidak ada akun yang mendapat hak menulis apa pun.
-- Satu-satunya jalan masuk tetap trigger ini, dan yang ditulisnya
-- dihitung sendiri dari nama restonya -- bukan dari apa yang dikirim
-- siapa pun.
--
-- `set search_path to public` wajib menyertainya. Tanpa itu, fungsi
-- definer menjalankan nama tabel yang bisa dibelokkan pemanggilnya
-- lewat search_path-nya sendiri, dan ia berjalan dengan hak
-- pemiliknya.

create or replace function _pasang_slug_qr(p_id uuid, p_nama text)
returns void
language plpgsql
security definer
set search_path to public
as $function$
declare
  v_slug text;
begin
  v_slug := _slug_qr_bebas(p_nama, p_id);

  if exists (select 1 from resto_slug
              where uuid_baru = p_id and untuk_qr and slug = v_slug) then
    return;
  end if;

  -- Slug QR sebelumnya tetap diturunkan, bukan dihapus. Merchant yang
  -- berganti nama HARI INI punya stiker yang dicetak kemarin, dan itu
  -- masih harus bisa dipindai.
  update resto_slug set untuk_qr = false
   where uuid_baru = p_id and untuk_qr;

  insert into resto_slug (slug, uuid_baru, untuk_qr)
  values (v_slug, p_id, true)
  on conflict (slug) do update
    set untuk_qr = true
  where resto_slug.uuid_baru = p_id;
end;
$function$;

-- Pembantu yang dipanggilnya ikut, supaya ia tetap bekerja kalau
-- suatu saat dipanggil dari tempat lain. Keduanya hanya MEMBACA, jadi
-- tidak ada hak tulis yang bertambah.
create or replace function _slug_qr_bebas(p_nama text, p_id uuid)
returns text
language plpgsql
security definer
set search_path to public
as $function$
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
$function$;

-- Bukti: keduanya definer, dan `resto_slug` TETAP tanpa policy tulis.
select
  (select count(*) from pg_proc
    where proname in ('_pasang_slug_qr', '_slug_qr_bebas')
      and prosecdef) as fungsi_definer,
  (select count(*) from pg_policy
    where polrelid = 'resto_slug'::regclass
      and polcmd <> 'r') as policy_tulis,
  (select count(*) from pg_proc
    where proname = '_pasang_slug_qr'
      and 'search_path=public' = any(proconfig)) as search_path_terkunci;
