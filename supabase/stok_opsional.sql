-- KaataGo — stok jadi catatan, bukan gerbang.
--
-- ── Kenapa ───────────────────────────────────────────────────────────
--
-- Pelanggan gagal memesan Dirty Latte Ala Mamen padahal kopinya ada di
-- belakang bar. Penyebabnya angka: `stock` tinggal 0 sementara
-- `out_of_stock` masih false — produknya tampil bisa dipesan, lalu
-- ditolak di detik terakhir dengan kalimat yang tidak bisa diperbuat
-- apa-apa oleh yang membacanya.
--
-- Angka stok tidak pernah seakurat rak. Yang tahu barangnya habis
-- adalah orang yang berdiri di depannya, dan ia sudah punya cara
-- mengatakannya: menandai produknya habis.
--
-- Mulai sekarang yang menentukan HANYA `out_of_stock`. Stok tetap
-- dikurangi sebagai catatan, dan boleh minus — minus itu justru kabar
-- yang berguna: sebanyak itu terjual melebihi yang tercatat.
--
-- ── Penyalaan otomatis ikut dibuang, dan itu disengaja ───────────────
--
-- Fungsi ini dulu menyalakan sendiri `out_of_stock` begitu stok
-- menyentuh nol. Membiarkannya berarti pesanan pertama tetap menutup
-- produknya — gerbang yang sama, cuma tertunda satu pesanan.
--
-- Akibat yang harus disadari: merchant yang dulu mengandalkan
-- penutupan otomatis kini harus menandai sendiri barang yang habis.
-- Sampai ia menandainya, pesanan tetap masuk.

create or replace function public.ambil_stok(p_resto_id uuid, p_items jsonb)
returns void
language plpgsql
security definer
set search_path to 'public'
as $function$
declare
  v_item record;
  v_kena int;
  v_nama text;
begin
  -- Diurutkan menurut id, dan itu bukan kerapian.
  --
  -- Dua pesanan yang memuat barang yang sama dalam urutan berbeda saling
  -- mengunci baris yang sedang ditunggu lawannya, dan Postgres memutus
  -- salah satunya sebagai deadlock. Urutan yang sama untuk semua orang
  -- membuat keadaan itu tidak bisa terbentuk.
  for v_item in
    select (e ->> 'productId') as id,
           sum((e ->> 'quantity')::int) as qty
    from jsonb_array_elements(p_items) e
    group by 1
    order by 1
  loop
    -- Dijumlahkan lebih dulu lewat group by: satu produk kini boleh
    -- menempati beberapa baris pesanan (pedas dan tidak pedas), dan
    -- memeriksanya baris per baris meloloskan dua kali satu porsi
    -- terakhir.
    --
    -- Syarat stoknya DIBUANG dari `where`. Yang tersisa cuma
    -- `out_of_stock = false`: satu-satunya penanda yang dipasang orang
    -- yang benar-benar melihat barangnya.
    update products
       set stock = case when stock is null then null else stock - v_item.qty end
     where id = v_item.id
       and resto_id = p_resto_id
       and out_of_stock = false;

    get diagnostics v_kena = row_count;

    if v_kena = 0 then
      -- Tidak ada baris yang kena berarti salah satu dari tiga hal:
      -- produknya ditandai habis, sudah dihapus, atau milik merchant
      -- lain. Yang pertama jauh paling sering, dan kalimatnya ditulis
      -- untuk itu.
      --
      -- Namanya dicari terpisah supaya pesannya bisa dibaca orang yang
      -- sedang memegang HP-nya, bukan berisi id yang tidak berarti
      -- apa-apa baginya.
      select name into v_nama from products where id = v_item.id;
      raise exception
        '% sedang tidak tersedia. Hapus dari keranjang lalu pesan lagi.',
        coalesce(v_nama, 'Salah satu barang');
    end if;
  end loop;
end;
$function$;

-- ── Pasangannya: mengembalikan stok tidak membuka kembali produknya ──
--
-- `kembalikan_stok` dulu mematikan sendiri `out_of_stock` begitu stok
-- kembali di atas nol. Dengan stok tidak lagi jadi gerbang, itu jadi
-- berbahaya ke arah sebaliknya: satu pesanan yang batal diam-diam
-- membuka kembali produk yang BARU SAJA ditandai habis oleh owner, dan
-- pelanggan berikutnya memesan barang yang memang tidak ada.
--
-- Penandaan itu milik orang yang melihat raknya. Tidak ada pesanan
-- batal yang tahu lebih banyak darinya.

create or replace function public.kembalikan_stok(p_resto_id uuid, p_items jsonb)
returns void
language plpgsql
security definer
set search_path to 'public'
as $function$
declare
  v_item record;
begin
  for v_item in
    select (e ->> 'productId') as id,
           sum((e ->> 'quantity')::int) as qty
    from jsonb_array_elements(p_items) e
    group by 1
    order by 1
  loop
    -- Hanya angkanya. `out_of_stock` tidak disentuh sama sekali.
    update products
       set stock = case when stock is null then null else stock + v_item.qty end
     where id = v_item.id
       and resto_id = p_resto_id;
  end loop;
end;
$function$;
