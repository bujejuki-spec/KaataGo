-- Kasir ikut dihitungkan omzetnya di layar Saldo.
--
-- `report_sales_breakdown` membatasi dirinya ke owner dan admin:
--
--   and public.is_resto_employee(p_resto_id, array['owner', 'admin'])
--
-- Padahal layar Total Saldo SENGAJA dibuka untuk kasir — lihat
-- kasir_balance_access.sql: kasir yang memegang uang laci, jadi
-- membayar galon atau parkir dan mencatatnya memang bagian shiftnya.
-- Kebijakan `expenses` sudah dibuka untuknya; sumber pemasukannya
-- tidak.
--
-- Akibatnya layar itu menjumlahkan nol pemasukan dengan nol
-- pengeluaran dan menampilkan "Rp 0" — bukan "tidak boleh dilihat",
-- melainkan angka salah yang terlihat sah. Kasir yang baru menutup
-- sepuluh pesanan membaca saldonya kosong.
--
-- Nama tabelnya ditulis lengkap dengan skemanya. `set search_path`
-- pada fungsi baru berlaku saat ia DIJALANKAN, bukan saat dibuat —
-- dan sesi SQL Editor tidak selalu membawa `public` di search_path-nya,
-- jadi tanpa ini berkasnya gagal dengan "relation orders does not
-- exist" padahal tabelnya ada.
--
-- Yang dibuka hanya pembagian omzet. Fungsi report_* lainnya tetap
-- seperti semula, dan layar Laporan sendiri masih dijaga akses menu.

create or replace function public.report_sales_breakdown(
  p_resto_id uuid,
  p_from date,
  p_to date,
  p_dimensi text default 'payment_method'
)
returns table(kunci text, orders_count bigint, omzet bigint)
language sql
stable
security definer
set search_path to 'public'
as $function$
  select coalesce(nullif(btrim(
           case lower(coalesce(p_dimensi, 'payment_method'))
             when 'order_type' then o.order_type
             when 'source' then o.source
             when 'cashier' then coalesce(o.cashier_name, o.customer_label)
             else o.payment_method
           end), ''), 'lainnya'),
         count(*),
         coalesce(sum(o.total), 0)::bigint
  from public.orders o
  where o.resto_id = p_resto_id
    and o.payment_status = 'paid'
    and public.is_resto_employee(p_resto_id, array['owner', 'admin', 'kasir'])
    and (o.created_at at time zone 'Asia/Jakarta')::date
        between p_from and p_to
  group by 1
  order by 3 desc;
$function$;
