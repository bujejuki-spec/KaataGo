-- KaataGo — kasir, admin, dan owner bisa membatalkan pesanan yang sudah
-- lewat tenggang bayar.
--
-- ── Kenapa perlu tangan orang ────────────────────────────────────────
--
-- Pesanan yang tidak dibayar seharusnya hangus sendiri lewat tugas
-- terjadwal `expire-unpaid-cash-orders`. Jadwal itu TIDAK terpasang di
-- proyek ini — skema `cron` tidak ikut berpindah saat database
-- dipindahkan — jadi komentar di `customer_order.dart` yang berbunyi
-- "tinggal menunggu giliran tugas terjadwal berikutnya" menjanjikan
-- giliran yang tidak pernah datang.
--
-- Akibatnya kasir menatap pesanan yang hitung mundurnya sudah habis,
-- tahu persis orangnya tidak jadi membayar, dan tidak punya satu pun
-- cara menyingkirkannya dari layar.
--
-- ── Tenggangnya 10 menit, mengikuti yang dilihat orangnya ────────────
--
-- `CustomerOrder.paymentWindow` di aplikasi bernilai 10 menit, dan itu
-- angka yang digambar hitung mundur di layar kasir.
-- `expire_unpaid_cash_orders` memakai 30 menit — dua kebenaran yang
-- sudah lama hidup berdampingan.
--
-- Yang dipakai di sini 10 menit, karena yang menekan tombolnya membaca
-- hitung mundur itu. Tenggang yang lebih panjang di sini berarti tombol
-- yang terlihat boleh ditekan tapi ditolak server, dan yang menekannya
-- tidak punya cara tahu kenapa.
--
-- ── Stoknya dikembalikan ─────────────────────────────────────────────
--
-- Pesanan yang masuk sudah mengambil stok. Membatalkannya tanpa
-- mengembalikannya membuat barang yang ada di rak berhenti bisa dijual,
-- dan tidak ada yang tahu kenapa angkanya berkurang.

create or replace function public.batalkan_pesanan_lewat_tenggang(
  p_order_id uuid
)
returns void
language plpgsql
security definer
set search_path to 'public'
as $function$
declare
  v_o record;
begin
  select id, resto_id, payment_status, created_at, items, source
    into v_o
    from orders
   where id = p_order_id;

  if not found then
    raise exception 'Pesanannya tidak ditemukan.';
  end if;

  if not (
    is_super_admin()
    or is_resto_employee(v_o.resto_id, array['owner', 'admin', 'kasir'])
  ) then
    raise exception
      'Hanya kasir, admin, atau owner merchant ini yang bisa membatalkannya.';
  end if;

  -- Sudah lunas, sudah batal, atau sudah hangus: tidak ada yang perlu
  -- dikerjakan. Dikatakan apa adanya, bukan didiamkan — dua kasir yang
  -- menekan tombol yang sama hampir bersamaan harus tahu mana yang
  -- benar-benar terjadi.
  if v_o.payment_status <> 'pending' then
    raise exception 'Pesanan ini sudah %. Tidak ada yang perlu dibatalkan.',
      v_o.payment_status;
  end if;

  if v_o.created_at > now() - interval '10 minutes' then
    raise exception
      'Tenggang bayarnya belum lewat. Tunggu hitung mundurnya habis dulu.';
  end if;

  update orders
     set payment_status = 'cancelled',
         kitchen_status = 'cancelled'
   where id = p_order_id;

  -- Stoknya kembali ke rak. `kembalikan_stok` sengaja tidak menyentuh
  -- `out_of_stock`: penandaan habis milik orang yang melihat raknya,
  -- dan pesanan yang batal tidak tahu lebih banyak darinya.
  perform kembalikan_stok(v_o.resto_id, v_o.items);
end;
$function$;

revoke all on function public.batalkan_pesanan_lewat_tenggang(uuid) from public;
grant execute on function public.batalkan_pesanan_lewat_tenggang(uuid)
  to authenticated;
