-- KaataGo — kasir, admin, dan owner bisa mengubah isi pesanan yang
-- belum dibayar.
--
-- ── Kenapa di server, bukan di aplikasi ──────────────────────────────
--
-- Yang berubah di sini bukan cuma baris pesanan: stoknya ikut bergeser.
-- Menambah satu kopi harus MENGAMBIL stok, dan menguranginya harus
-- MENGEMBALIKAN. Dikerjakan aplikasi, dua kasir yang menyunting pesanan
-- yang sama hampir bersamaan masing-masing menghitung selisih dari
-- keadaan yang sudah basi, dan stok akhirnya tidak cocok dengan satu pun
-- dari keduanya.
--
-- Di sini keduanya terjadi dalam satu transaksi: gagal mengambil stok
-- berarti pesanannya tidak jadi berubah sama sekali.
--
-- ── Selisihnya, bukan seluruhnya ─────────────────────────────────────
--
-- Stok yang diambil cuma SELISIHNYA. Mengembalikan seluruh isi lama
-- lalu mengambil seluruh isi baru akan bekerja pada stok yang cukup,
-- tapi gagal justru saat stoknya tipis: barang terakhir yang sudah
-- dipegang pesanan ini akan dilepas sesaat, dan pesanan lain yang
-- masuk pada saat itu bisa mengambilnya.
--
-- ── Rinciannya dipercayakan ke pemanggil ─────────────────────────────
--
-- Total, PPN, service, dan pembulatannya dihitung aplikasi dan dikirim
-- ke sini. Bukan karena lebih aman, melainkan karena hitungannya sudah
-- ada di satu tempat yang dipakai keranjang kasir, keranjang pelanggan,
-- dan layar checkout — dan menulis ulang rumus yang sama di PL/pgSQL
-- berarti dua rumus yang harus selalu sepakat.
--
-- Yang TIDAK dipercayakan: siapa yang boleh menyunting, pesanan mana
-- yang masih boleh disentuh, dan stoknya. Ketiganya diperiksa di sini.

-- Dibuang lebih dulu, bukan sekadar `create or replace`.
--
-- `p_discount_id` dulu dideklarasikan `uuid`, padahal `discounts.id`
-- dan `orders.discount_id` dua-duanya `text` -- nomor diskonnya
-- berbentuk "1797695477399951", bukan UUID. Akibatnya SETIAP pesanan
-- berdiskon gagal disimpan saat kasir mengubahnya, dengan
-- `22P02 invalid input syntax for type uuid`. Bukan kadang-kadang:
-- selalu, dan hanya pada pesanan yang memakai diskon.
--
-- Postgres tidak mengizinkan tipe parameter diubah lewat `create or
-- replace`, dan tanda tangan baru tanpa membuang yang lama berarti dua
-- fungsi bernama sama -- PostgREST akan menolak dengan "could not
-- choose the best candidate function".
drop function if exists public.ubah_pesanan_tertunda(
  uuid, jsonb, integer, integer, integer, integer, integer, integer,
  integer, uuid, text, text);

create or replace function public.ubah_pesanan_tertunda(
  p_order_id       uuid,
  p_items          jsonb,
  p_total          integer,
  p_base_amount    integer,
  p_service_amount integer,
  p_ppn_amount     integer,
  p_app_fee_amount integer,
  p_rounding_amount integer,
  p_discount_amount integer,
  p_discount_id    text,
  p_discount_name  text,
  p_payment_method text
)
returns void
language plpgsql
security definer
set search_path to 'public'
as $function$
declare
  v_o      record;
  v_tambah jsonb;
  v_kurang jsonb;
begin
  select id, resto_id, payment_status, items
    into v_o
    from orders
   where id = p_order_id
     for update;

  if not found then
    raise exception 'Pesanannya tidak ditemukan.';
  end if;

  if not (
    is_super_admin()
    or is_resto_employee(v_o.resto_id, array['owner', 'admin', 'kasir'])
  ) then
    raise exception
      'Hanya kasir, admin, atau owner merchant ini yang bisa mengubahnya.';
  end if;

  -- Pesanan yang sudah lunas tidak boleh berubah isinya. Uangnya sudah
  -- berpindah tangan dan struknya sudah tercetak; yang perlu diperbaiki
  -- sesudah itu adalah urusan pembatalan dan pesanan baru, bukan
  -- suntingan diam-diam atas catatan yang sudah jadi.
  if v_o.payment_status <> 'pending' then
    raise exception 'Pesanan ini sudah %. Isinya tidak bisa diubah lagi.',
      v_o.payment_status;
  end if;

  if jsonb_array_length(coalesce(p_items, '[]'::jsonb)) = 0 then
    raise exception
      'Pesanan tidak boleh kosong. Batalkan pesanannya kalau memang batal.';
  end if;

  -- ── Selisih stok ───────────────────────────────────────────────────
  --
  -- Dihitung dari dua daftar, bukan dari satu per satu barisnya: satu
  -- menu bisa muncul di beberapa baris (varian atau catatan berbeda),
  -- dan yang menentukan stok adalah jumlahnya, bukan barisnya.
  with lama as (
    select i ->> 'productId' as pid,
           sum((i ->> 'quantity')::int) as qty
      from jsonb_array_elements(coalesce(v_o.items, '[]'::jsonb)) i
     group by 1
  ),
  baru as (
    select i ->> 'productId' as pid,
           sum((i ->> 'quantity')::int) as qty
      from jsonb_array_elements(p_items) i
     group by 1
  ),
  selisih as (
    select coalesce(b.pid, l.pid) as pid,
           coalesce(b.qty, 0) - coalesce(l.qty, 0) as delta
      from baru b
      full outer join lama l on l.pid = b.pid
  )
  select
    coalesce(jsonb_agg(jsonb_build_object('productId', pid, 'quantity', delta))
             filter (where delta > 0), '[]'::jsonb),
    coalesce(jsonb_agg(jsonb_build_object('productId', pid, 'quantity', -delta))
             filter (where delta < 0), '[]'::jsonb)
    into v_tambah, v_kurang
    from selisih;

  -- Yang dikembalikan lebih dulu, baru yang diambil.
  --
  -- Urutan ini yang membuat "tukar dua kopi jadi dua teh" berhasil saat
  -- stok teh tinggal dua: kopinya kembali ke rak sebelum tehnya
  -- diminta. Terbalik, penukaran yang sebenarnya seimbang akan ditolak
  -- oleh stok yang sebentar lagi longgar.
  if jsonb_array_length(v_kurang) > 0 then
    perform kembalikan_stok(v_o.resto_id, v_kurang);
  end if;

  -- Galatnya sengaja dibiarkan naik: `ambil_stok` menyebut nama
  -- menunya, dan kalimat itulah yang perlu dibaca kasir.
  if jsonb_array_length(v_tambah) > 0 then
    perform ambil_stok(v_o.resto_id, v_tambah);
  end if;

  update orders
     set items            = p_items,
         total            = p_total,
         base_amount      = p_base_amount,
         service_amount   = p_service_amount,
         ppn_amount       = p_ppn_amount,
         app_fee_amount   = p_app_fee_amount,
         rounding_amount  = p_rounding_amount,
         discount_amount  = p_discount_amount,
         discount_id      = p_discount_id,
         discount_name    = p_discount_name,
         payment_method   = coalesce(p_payment_method, payment_method)
   where id = p_order_id;
end;
$function$;

revoke all on function public.ubah_pesanan_tertunda(
  uuid, jsonb, integer, integer, integer, integer, integer, integer,
  integer, text, text, text) from public;
grant execute on function public.ubah_pesanan_tertunda(
  uuid, jsonb, integer, integer, integer, integer, integer, integer,
  integer, text, text, text) to authenticated;
