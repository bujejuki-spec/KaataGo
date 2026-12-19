-- Kunci paket dibuang dari gerbang tulis.
--
-- `is_resto_billing_locked` menjaga dua tabel: `products` dan `orders`.
-- Ia mengunci kalau SALAH SATU dari dua hal menyala — tagihan menunggak,
-- atau `terkunci_paket` dari `keadaan_langganan`.
--
-- Suku kedua itu berbunyi `not (sedang percobaan or punya paket aktif)`.
-- Sejak paket regular/platinum dibuang, `paket` SELALU null dan tidak ada
-- merchant yang punya trial — jadi keduanya selalu false, dan kuncinya
-- menyala untuk SETIAP merchant, selamanya.
--
-- Akibatnya bukan cuma tidak bisa menambah produk: tidak ada satu pun
-- pesanan yang bisa masuk. Nol pesanan di basis data bukan karena belum
-- ada yang memesan — karena tidak ada yang bisa.
--
-- Penagihan sekarang per transaksi, bukan langganan. Satu-satunya kunci
-- yang sah adalah tagihan yang belum dibayar.

create or replace function public.is_resto_billing_locked(p_resto_id uuid)
returns boolean
language sql
stable
security definer
set search_path to 'public'
as $function$
  select case
    when is_super_admin() then false
    else coalesce((select locked from resto_billing_state(p_resto_id)), false)
  end;
$function$;
