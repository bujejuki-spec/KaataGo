-- KaataGo — isi awal setelah skemanya dibangun ulang.
--
-- Jalankan SETELAH resto_uuid_employee_resto.sql.
--
-- Migrasi itu mengosongkan seluruh data merchant. Berkas ini mengisi
-- kembali yang paling sedikit supaya aplikasinya bisa dibuka: satu
-- KaataGo Admin, satu merchant, dan satu tim di dalamnya.
--
-- ⚠️  GANTI SELURUH ALAMAT EMAIL DI BLOK PENGATURAN DI BAWAH sebelum
-- menjalankannya. Email itulah yang menentukan siapa bisa masuk sebagai
-- apa — alamat yang salah ketik berarti akun yang tidak pernah bisa
-- masuk, dan tidak ada galat yang menyebutkannya karena barisnya sah
-- sepenuhnya.
--
-- Aman dijalankan berulang kali: merchant dikenali dari namanya dan
-- karyawan dari emailnya, jadi menjalankannya dua kali memperbarui
-- barisnya alih-alih membuat kembar.
--
-- Yang TIDAK perlu disebut di sini, karena pemicu di tabel restaurants
-- sudah mengerjakannya sendiri begitu merchantnya masuk:
--
--   - level/grup menu bawaan   (trg_seed_level_groups)
--   - daftar akun GL bawaan    (trg_seed_gl_accounts)
--   - baris langganan awal     (trg_seed_resto_billing)

begin;

do $$
declare
  -- ── PENGATURAN ────────────────────────────────────────────────────
  --
  -- KaataGo Admin: tidak terikat merchant mana pun, dan dialah yang
  -- bisa mendaftarkan merchant berikutnya dari dalam aplikasi.
  v_email_super text := 'ganti-aku@gmail.com';
  v_nama_super  text := 'KaataGo Admin';

  -- Merchant pertama.
  v_nama_resto     text := 'Merchant Contoh';
  v_alamat_resto   text := 'Jl. Contoh No. 1';
  v_telepon_resto  text := '081234567890';
  v_ppn_persen     numeric := 11;
  v_service_persen numeric := 5;

  -- Tim di merchant itu. Kosongkan emailnya untuk melewati salah satu.
  --
  -- Owner sengaja diisi: dialah satu-satunya yang bisa mengelola
  -- karyawan lain dari dalam aplikasi, dan merchant tanpa Owner hanya
  -- bisa diurus lewat SQL Editor.
  v_email_owner text := 'ganti-owner@gmail.com';
  v_email_admin text := '';
  v_email_kasir text := '';
  v_email_chef  text := '';

  -- Paket awal merchantnya, dan panjang masa percobaannya.
  v_paket          text := 'basic';
  v_hari_percobaan integer := 30;
  -- ──────────────────────────────────────────────────────────────────

  v_resto uuid;
  v_orang uuid;
  r       record;
begin
  if v_email_super is null or v_email_super = ''
     or v_email_super like 'ganti-%' then
    raise exception
      'Ganti dulu v_email_super di blok PENGATURAN dengan email Google-mu.';
  end if;

  -- ── 1. KaataGo Admin ───────────────────────────────────────────────
  insert into employees (email, name, role, active)
  values (lower(v_email_super), v_nama_super, 'super_admin', true)
  on conflict (email) where is_delete = 0
  do update set name = excluded.name,
                role = excluded.role,
                active = true;

  -- ── 2. Merchant pertama ────────────────────────────────────────────
  --
  -- Dicari dulu dari namanya supaya menjalankan ulang berkas ini tidak
  -- menumpuk merchant kembar. Id-nya dibuat database — tidak ada lagi
  -- slug yang dikarang dari nama merchantnya.
  select id into v_resto from restaurants where name = v_nama_resto limit 1;

  if v_resto is null then
    insert into restaurants (name, address, phone, ppn_percent,
                             service_percent, active)
    values (v_nama_resto, v_alamat_resto, v_telepon_resto,
            v_ppn_persen, v_service_persen, true)
    returning id into v_resto;
  else
    update restaurants
       set address         = v_alamat_resto,
           phone           = v_telepon_resto,
           ppn_percent     = v_ppn_persen,
           service_percent = v_service_persen,
           active          = true
     where id = v_resto;
  end if;

  -- ── 3. Tim merchantnya ─────────────────────────────────────────────
  --
  -- Satu gelung untuk keempat perannya, bukan empat salinan: empat
  -- salinan berarti empat tempat yang harus ikut berubah, dan yang
  -- terlewat menyimpan peran yang salah tanpa terlihat.
  for r in
    select * from (values
      (v_email_owner, 'owner', 'Owner'),
      (v_email_admin, 'admin', 'Admin'),
      (v_email_kasir, 'kasir', 'Kasir'),
      (v_email_chef,  'chef',  'Waiters')
    ) as t(email, peran, nama)
  loop
    continue when r.email is null or r.email = '' or r.email like 'ganti-%';

    insert into employees (email, name, role, active)
    values (lower(r.email), r.nama, r.peran, true)
    on conflict (email) where is_delete = 0
    do update set role = excluded.role, active = true;

    -- Dibaca ulang, bukan diambil dari RETURNING.
    --
    -- RETURNING pada INSERT ... ON CONFLICT tidak mengembalikan baris
    -- kalau tidak ada yang ditulis, dan id kosong di sini berarti
    -- penempatan yang diam-diam tidak pernah terpasang.
    select id into v_orang
      from employees
     where email = lower(r.email) and is_delete = 0
     limit 1;

    insert into employee_resto (employee_uuid, resto_uuid)
    values (v_orang, v_resto)
    on conflict (employee_uuid, resto_uuid) where is_delete = 0
    do nothing;

    raise notice '  % → % (%)', lower(r.email), r.peran, v_nama_resto;
  end loop;

  -- ── 4. Paket dan masa percobaannya ─────────────────────────────────
  --
  -- terapkan_paket menulis akses menu merchantnya dari daftar paket,
  -- jadi menunya terbuka sesuai paket sejak hari pertama — bukan kosong
  -- sampai ada yang menekan "Isi dari paket" di layar UAM.
  perform terapkan_paket(v_resto, v_paket, lower(v_email_super));
  perform set_trial_resto(v_resto, v_hari_percobaan);

  raise notice 'Merchant "%" siap, id %', v_nama_resto, v_resto;
  raise notice 'KaataGo Admin: %', lower(v_email_super);
  raise notice 'Paket %, percobaan % hari.', v_paket, v_hari_percobaan;
end $$;

commit;
