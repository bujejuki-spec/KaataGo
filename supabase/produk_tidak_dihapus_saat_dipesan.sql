-- Produk tidak boleh dihapus selama masih ada pesanan berjalan.
--
-- ── Kenapa ini penting ──────────────────────────────────────────────
--
-- Pesanan menyimpan nama dan harga produknya SENDIRI, di dalam
-- kolom items. Jadi menghapus produk tidak merusak riwayat: struk
-- bulan lalu tetap terbaca utuh, dan itu memang yang diharapkan orang
-- yang menghapus menu yang sudah tidak dijual.
--
-- Yang rusak adalah pesanan yang SEDANG berjalan. Dapur masih
-- memasaknya, kasir masih menagihnya, pelanggan masih menunggunya —
-- dan menunya baru saja lenyap dari daftar. Layar dapur kehilangan
-- acuan stok dan toppingnya, dan tidak ada satu pun layar yang
-- menjelaskan ke mana perginya.
--
-- ── Kenapa di server, bukan di aplikasi ─────────────────────────────
--
-- Hapus produk bisa dari dua tempat: tekan-lama di daftar, dan tombol
-- di layar Edit Produk. Pemeriksaan yang ditulis di aplikasi harus
-- ditulis dua kali, dan yang ketiga -- kapan pun ia dibuat -- akan
-- lupa.
--
-- Pemicu di sini berlaku untuk SEMUA jalan masuk, termasuk yang belum
-- ada.
--
-- ── Apa yang dihitung "berjalan" ────────────────────────────────────
--
-- Selesai (kitchen_status = 'done') dan batal ('cancelled') boleh.
-- Selain itu -- waiting, onProgress -- menahan. Pesanan yang belum
-- dibayar juga menahan: uangnya belum masuk, jadi urusannya belum
-- selesai meski dapurnya sudah.

-- products.id bertipe TEXT, bukan uuid — id produk dibuat di
-- aplikasi, bukan oleh database. Versi uuid dibuang kalau sempat
-- terbuat, supaya tidak ada dua fungsi senama yang dipilih berdasarkan
-- tipe argumen dan menjawab berbeda.
drop function if exists pesanan_berjalan_untuk_produk(uuid);

create or replace function pesanan_berjalan_untuk_produk(p_product_id text)
returns bigint
language sql
stable
security definer
set search_path to public
as $fn$
  select count(*)
    from orders o
   where exists (
           select 1
             from jsonb_array_elements(o.items) e
            where e->>'productId' = p_product_id
         )
     and (
           o.kitchen_status not in ('done', 'cancelled')
           or o.payment_status = 'pending'
         );
$fn$;

create or replace function _produk_ditahan_pesanan_berjalan()
returns trigger
language plpgsql
-- security definer: yang menghapus produk adalah pemilik atau kasir,
-- dan kebijakan baca orders tidak selalu memperlihatkan SELURUH
-- pesanan kepadanya. Pemeriksaan yang cuma melihat sebagian akan
-- meloloskan penghapusan yang seharusnya ditahan.
security definer
set search_path to public
as $fn$
declare
  v_berjalan bigint;
begin
  select pesanan_berjalan_untuk_produk(old.id) into v_berjalan;

  if v_berjalan > 0 then
    -- 23514 (batasan check) dipilih supaya aplikasi menampilkannya
    -- sebagai kode yang bisa ditelusuri, bukan sebagai gangguan.
    raise exception
      'Produk masih dipakai % pesanan yang belum selesai', v_berjalan
      using errcode = '23514';
  end if;

  return old;
end;
$fn$;

drop trigger if exists trg_produk_ditahan_pesanan_berjalan on products;
create trigger trg_produk_ditahan_pesanan_berjalan
  before delete on products
  for each row
  execute function _produk_ditahan_pesanan_berjalan();

-- ── Bukti ───────────────────────────────────────────────────────────
--
-- Berapa produk yang SEKARANG tertahan, dan berapa pesanan yang
-- menahannya. Nol produk tertahan bukan berarti penjaganya tidak
-- bekerja -- bisa saja memang tidak ada pesanan berjalan hari ini.
select
  (select count(*) from orders
    where kitchen_status not in ('done', 'cancelled')
       or payment_status = 'pending') as pesanan_berjalan,
  (select count(*) from products p
    where pesanan_berjalan_untuk_produk(p.id) > 0) as produk_tertahan,
  (select count(*) from pg_trigger
    where tgrelid = 'products'::regclass
      and tgname = 'trg_produk_ditahan_pesanan_berjalan') as pemicu_terpasang;
