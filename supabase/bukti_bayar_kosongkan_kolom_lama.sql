-- KaataGo — kosongkan `orders.bukti_bayar_base64`.
--
-- JANGAN DIJALANKAN SEKARANG.
--
-- Prasyaratnya dua:
--   1. `bukti_bayar_keluar_dari_orders.sql` sudah dijalankan.
--   2. Aplikasi yang membaca `BuktiBayarRepository` sudah terpasang di
--      konsol web DAN di APK yang dipakai orang.
--
-- `orders` tabel yang paling sering dialirkan di aplikasi ini — enam
-- langganan realtime. Di sinilah penghematannya paling besar, dan
-- karena itu juga paling besar risikonya kalau urutannya salah: kasir
-- yang memakai APK lama membaca `bukti_bayar_base64` langsung dari
-- barisnya, dan tanpa itu ia menolak pesanan yang sebenarnya sudah
-- dibayar.

begin;

do $$
declare
  v_lama int;
  v_baru int;
begin
  select count(*) into v_lama from orders
   where coalesce(btrim(bukti_bayar_base64), '') <> '';
  select count(*) into v_baru from bukti_bayar_pesanan
   where coalesce(btrim(base64), '') <> '';

  if v_baru < v_lama then
    raise exception
      'Batal: bukti_bayar_pesanan baru menampung % dari % bukti. Jalankan bukti_bayar_keluar_dari_orders.sql dulu.',
      v_baru, v_lama;
  end if;
end;
$$;

-- `ada_bukti_bayar` sengaja tidak disentuh: itu yang menggantikan
-- kolom ini sebagai penanda, dan mengosongkan keduanya membuat bukti
-- yang ada terlihat tidak pernah ada.
update orders
   set bukti_bayar_base64 = null
 where bukti_bayar_base64 is not null;

commit;

select 'berat kolom lama sekarang' as hal,
       pg_size_pretty(sum(coalesce(length(bukti_bayar_base64), 0))::bigint) as isi
  from orders
union all
select 'berat di bukti_bayar_pesanan',
       pg_size_pretty(sum(coalesce(length(base64), 0))::bigint)
  from bukti_bayar_pesanan
union all
select 'penanda ada_bukti_bayar masih utuh', count(*)::text
  from orders where ada_bukti_bayar;
