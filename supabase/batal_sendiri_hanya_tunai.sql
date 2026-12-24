-- KaataGo — pelanggan hanya boleh membatalkan pesanan TUNAI.
--
-- Jalankan SETELAH cancel_order.sql. Aman diulang.
--
-- ── Kenapa ───────────────────────────────────────────────────────────
--
-- Tombol "Batalkan Pesanan" di layar pelanggan menyala untuk setiap
-- pesanan mandiri yang belum dibayar dan belum dimasak -- termasuk
-- yang membayar lewat QRIS. Di sanalah tombol itu menjanjikan sesuatu
-- yang tidak bisa ditepatinya.
--
-- Pelanggan QRIS yang masih berstatus 'pending' hampir selalu BUKAN
-- orang yang belum membayar. Ia sudah memindai, sudah mengirim
-- uangnya, dan sedang menunggu konfirmasi yang datang dari pihak
-- ketiga -- kadang beberapa detik, kadang lebih lama dari kesabaran
-- siapa pun. Sepanjang jeda itu tombolnya mengundang.
--
-- Yang terjadi kalau ditekan: pesanannya batal, uangnya sudah
-- terkirim, dan pengembaliannya menjadi urusan manusia yang tidak
-- selesai lewat satu ketukan.
--
-- QRIS Statis ikut ditutup dengan alasan yang sama: pelanggan
-- mentransfer dulu lalu mengunggah buktinya. Yang ditunggunya mata
-- kasir, bukan keputusannya sendiri.
--
-- Tunai tidak punya masalah ini. Belum ada uang yang berpindah, jadi
-- membatalkannya tidak meninggalkan apa pun yang harus dikembalikan.
--
-- Pemeriksaannya di sini, bukan cuma di aplikasi. Tombol yang
-- disembunyikan tetap meninggalkan fungsinya terbuka bagi siapa pun
-- yang memanggilnya langsung.
--
-- Sisi kasir sudah lebih dulu terkunci lewat bolehDiubahKasir; yang
-- ini pasangannya untuk sisi pelanggan.

begin;

create or replace function cancel_my_order(
  p_order_id uuid,
  p_session_id text default null,
  p_email text default null
)
returns text
language plpgsql
security definer
set search_path = public
as $$
declare
  v_order orders%rowtype;
begin
  select * into v_order from orders where id = p_order_id;
  if not found then
    return 'Pesanan tidak ditemukan.';
  end if;

  -- Miliknya sendiri. Pelanggan yang login dikenali dari emailnya, tamu
  -- dari session id yang tersimpan di HP-nya. Tanpa pemeriksaan ini,
  -- nomor pesanan yang terbaca dari struk orang lain sudah cukup untuk
  -- membatalkan pesanannya.
  if not (
    (p_email is not null and v_order.customer_label = p_email)
    or (p_session_id is not null and v_order.session_id = p_session_id)
  ) then
    return 'Pesanan ini bukan milikmu.';
  end if;

  if v_order.source <> 'customer' then
    return 'Pesanan yang diinput kasir dibatalkan lewat kasir.';
  end if;

  if v_order.payment_status = 'paid' then
    return 'Pesanan sudah dibayar. Hubungi kasir untuk pembatalan.';
  end if;

  if v_order.payment_status <> 'pending' then
    return 'Pesanan ini sudah tidak aktif.';
  end if;

  -- Diperiksa SEBELUM status dapur, supaya pelanggan QRIS selalu
  -- mendapat kalimat yang menjelaskan keadaannya yang sebenarnya --
  -- bukan kalimat soal dapur yang kebetulan lebih dulu cocok.
  if _normalize_payment_method(v_order.source, v_order.payment_method)
       <> 'cash' then
    return 'Pembayaran lewat QRIS tidak bisa dibatalkan sendiri. '
           'Kalau uangnya sudah terkirim, tunggu konfirmasinya; '
           'kalau belum jadi membayar, hubungi kasir.';
  end if;

  -- Dapur sudah mulai memasak berarti bahannya sudah terpakai.
  -- Membatalkannya sepihak dari HP memindahkan kerugiannya ke resto,
  -- dan yang menanggungnya bukan pihak yang membuat keputusannya.
  if v_order.kitchen_status <> 'waiting' then
    return 'Pesanan sudah mulai dimasak. Hubungi kasir kalau mau batal.';
  end if;

  update orders set payment_status = 'cancelled' where id = p_order_id;
  return null;
end;
$$;

grant execute on function cancel_my_order(uuid, text, text) to anon, authenticated;

commit;
