-- Menyetujui paket tidak lagi menerbitkan tagihan.
--
-- Penagihan sekarang per transaksi. Satu-satunya tagihan yang boleh
-- terbit adalah Biaya Layanan Aplikasi, dan ia terbit dari
-- generate_billing_invoices.
--
-- Yang masih terjadi: menyetujui pengajuan paket menuliskan satu baris
-- `billing_invoices` ber-id `<resto>-<YYYYMM>-langganan`, berstatus
-- lunas, sebesar harga paket, dengan periode satu bulan ke depan. Itu
-- sisa dari model langganan bulanan.
--
-- Tiga akibatnya, dari yang paling ringan:
--
--   * Merchant melihat "tagihan" Rp 99.000 di daftar Tagihan-nya yang
--     bukan tagihan — ia pembayaran yang sudah terjadi, bukan sesuatu
--     yang harus dibayar.
--   * Periodenya menjangkau ke depan, sampai sebulan dari hari
--     persetujuannya. Dulu itu menelan seluruh akrual biaya layanan
--     di dalam rentang tersebut; penagihan berbasis penanda sudah
--     menutup jalan itu, tapi barisnya tetap tidak punya alasan ada.
--   * `_nomor_tagihan` tidak dipakai, jadi nomornya tidak mengikuti
--     bentuk nomor tagihan yang lain — dan yang membaca daftar
--     tagihan tidak punya cara menduga mana yang mana.
--
-- Barisnya dihapus dari alurnya. TAPI tidak cukup menghapus
-- insert-nya saja: baris itulah yang memicu `log_billing_journal`,
-- jadi menghapusnya tanpa penggantinya menghilangkan pendapatan paket
-- dari buku KaataGo. Uang yang masuk tanpa jurnal tidak akan ketemu
-- oleh siapa pun sampai ada yang menghitung ulang seluruh setoran
-- tangan-demi-tangan.
--
-- Jadi jurnalnya ditulis langsung: satu baris kredit ke akun yang
-- sama dengan yang dipakai trigger-nya. Satu baris, bukan
-- berpasangan dengan debit — saldo KaataGo adalah total kredit
-- dikurangi total debit atas seluruh buku, jadi pasangan debit
-- membuat pendapatan ini tidak menaikkan saldo sama sekali.
--
-- `reference_type` 'paket', bukan 'billing': yang kedua milik tagihan,
-- dan memakainya di sini membuat jurnal paket terbaca sebagai tagihan
-- yang tidak punya barisnya. Penjaga ganda-nya ikut memakai pasangan
-- itu, jadi persetujuan yang terkirim dua kali tidak menjurnal dua
-- kali.

create or replace function putuskan_langganan(
  p_request_id uuid,
  p_setuju boolean,
  p_alasan text default null
)
returns void
language plpgsql
security definer
set search_path to public
as $function$
declare
  v_email text := auth.jwt() ->> 'email';
  v_req record;
  v_hari smallint;
  v_mulai date;
  v_gl record;
  v_now timestamptz := now();
  v_resto text;
begin
  if not is_super_admin() then
    raise exception 'Hanya KaataGo Admin yang bisa memutuskan pengajuan.';
  end if;

  select * into v_req from subscription_requests where id = p_request_id;
  if v_req is null then
    raise exception 'Pengajuannya tidak ditemukan.';
  end if;
  if v_req.status <> 'verifikasi' then
    raise exception 'Pengajuan ini sudah diputuskan.';
  end if;

  if not p_setuju then
    if p_alasan is null or btrim(p_alasan) = '' then
      raise exception 'Sebutkan alasannya — merchant perlu tahu apa yang '
                      'harus diperbaiki.';
    end if;
    update subscription_requests
    set status = 'ditolak',
        diputuskan_oleh = v_email,
        diputuskan_at = now(),
        alasan_tolak = btrim(p_alasan)
    where id = p_request_id;
    return;
  end if;

  -- Disetujui: paketnya berjalan mulai hari ini.
  v_mulai := (now() at time zone 'Asia/Jakarta')::date;
  v_hari := least(greatest(extract(day from v_mulai)::smallint, 1), 28);

  insert into resto_billing (
    resto_id, paket, monthly_price, billing_day, active, started_on,
    trial_until)
  values (v_req.resto_id, v_req.paket, v_req.harga, v_hari, true, v_mulai,
          null)
  on conflict (resto_id) do update
    set paket = excluded.paket,
        monthly_price = excluded.monthly_price,
        billing_day = excluded.billing_day,
        active = true,
        started_on = excluded.started_on,
        -- Masa percobaannya dilepas: ia sudah berlangganan, dan
        -- membiarkannya membuat layar merchant tetap menghitung
        -- mundur sesuatu yang sudah tidak berlaku.
        trial_until = null,
        updated_at = now();

  perform terapkan_paket(v_req.resto_id, v_req.paket, v_email);

  -- Uang paketnya dijurnal, tanpa menerbitkan tagihan.
  --
  -- Ia sudah dibayar — itulah yang barusan diperiksa KaataGo Admin.
  -- Yang dibutuhkan cuma catatan pendapatannya, dan tagihan adalah
  -- cara yang salah untuk mencatat uang yang sudah masuk.
  if coalesce(v_req.harga, 0) > 0
     and not exists (
       select 1 from gl_journal_entries
       where reference_type = 'paket'
         and reference_id = p_request_id::text
     )
  then
    select name into v_resto from restaurants where id = v_req.resto_id;
    select * into v_gl from _gl_account_for(_kaatago_id(), 'subscription');

    if v_gl.gl_code is not null and v_gl.gl_code <> '' then
      insert into gl_journal_entries (
        resto_id, entry_date, entry_time, gl_code, gl_name,
        reference_type, reference_id, amount, entry_type, description
      ) values (
        _kaatago_id(),
        (v_now at time zone 'Asia/Jakarta')::date,
        (v_now at time zone 'Asia/Jakarta')::time,
        v_gl.gl_code, v_gl.gl_name,
        'paket', p_request_id::text, v_req.harga, 'credit',
        'Paket ' || v_req.paket || ' — '
          || coalesce(v_resto, v_req.resto_id::text)
      );
    end if;
  end if;

  update subscription_requests
  set status = 'selesai',
      diputuskan_oleh = v_email,
      diputuskan_at = now()
  where id = p_request_id;
end;
$function$;

grant execute on function putuskan_langganan(uuid, boolean, text)
  to authenticated;

-- Bukti: tidak ada tagihan `-langganan` yang terbit sesudah ini, dan
-- pendapatan paketnya tetap punya jurnalnya.
select
  (select count(*) from billing_invoices where id like '%-langganan')
    as tagihan_langganan_lama,
  (select count(*) from gl_journal_entries where reference_type = 'paket')
    as jurnal_paket_baru,
  (select count(*) from pg_proc
    where proname = 'putuskan_langganan'
      and pg_get_functiondef(oid) like '%-langganan%')
    as masih_menerbitkan;
