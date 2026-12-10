-- Tagihan Biaya Layanan Aplikasi Rp 200.000 untuk Kaata Teman Jajan.
--
-- Nominalnya diminta, bukan dihitung. Akrual merchant ini yang
-- sebenarnya Rp 5.000 -- dua transaksi, hari ini -- jadi tagihan ini
-- tidak punya transaksi di belakangnya.
--
-- Dua akibat yang perlu diketahui sebelum menjalankannya.
--
-- SATU. Ia utang sungguhan di mata aplikasi. Jatuh tempo 17 Desember,
-- masa tenggang nol, jadi pada 18 Desember BillingGate MENGUNCI
-- Kaata Teman Jajan: kasirnya tidak bisa menerima pesanan. Hapus
-- barisnya sebelum tanggal itu, atau tandai lunas.
--
-- DUA. Ia ber-id `INV-UJI` dengan sengaja, dan itu bukan kerapian.
-- Backfill penanda akrual dan beberapa penjaga lain mengecualikan
-- pola itu; tagihan uji yang bernomor seperti tagihan sungguhan akan
-- ikut terhitung sebagai "sudah menagih", dan biaya layanan di dalam
-- periodenya tidak akan pernah ditagih oleh siapa pun. Itu persis
-- yang sudah sekali terjadi.
--
-- Akrual Rp 5.000-nya TIDAK dikonsumsi. Pesanannya tidak ditandai,
-- jadi ia tetap akan ikut di tagihan sungguhan berikutnya. Menagihnya
-- di sini berarti Rp 5.000 itu hilang dari penagihan sekaligus tidak
-- benar-benar tertagih -- nominal tagihan ini bukan jumlah mereka.
--
-- Periodenya hari ini saja, bukan sebulan ke depan. Periode yang
-- menjangkau ke depan adalah yang dulu membekukan jendela penagihan.

insert into billing_invoices (
  id, resto_id, period_start, period_end, due_date, amount, status
)
select
  'INV-UJI-' || to_char(now(), 'MMDDHH24MISS'),
  r.id,
  hari_ini_wib(),
  hari_ini_wib(),
  hari_ini_wib() + coalesce(b.term_days, 7),
  200000,
  'unpaid'
from restaurants r
join resto_billing b on b.resto_id = r.id
where r.name = 'Kaata Teman Jajan'
on conflict (resto_id, period_start) do nothing;

-- Bukti: tagihannya ada, dan akrualnya masih utuh.
select
  r.name,
  i.id,
  i.amount,
  i.status,
  i.due_date,
  app_fee_belum_ditagih(r.id) as akrual_masih_menunggu
from billing_invoices i
join restaurants r on r.id = i.resto_id
where i.id like 'INV-UJI%'
order by i.id;
