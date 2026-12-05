-- KaataGo — owner boleh memperbarui pesanan restonya sendiri.
--
-- Dijalankan di SQL Editor proyek KaataGo. Aman diulang.
--
-- ── Yang dilaporkan ──────────────────────────────────────────────────
--
-- Pesanan di tab "Diproses" tidak bisa diselesaikan. Tombol "Tandai
-- Pesanan Selesai" ditekan, tidak ada reaksi apa pun, dan pesanannya
-- tetap di sana — sudah ribuan menit.
--
-- ── Sebabnya ─────────────────────────────────────────────────────────
--
-- Kebijakan "orders: employees update" menyebut tiga peran:
--
--   array['admin', 'kasir', 'chef']
--
-- Owner tidak ada di situ. `is_resto_employee` mencocokkan perannya
-- persis, jadi owner yang menekan tombol itu melakukan UPDATE yang
-- TIDAK MENGENAI SATU BARIS PUN.
--
-- Dan PostgREST tidak menganggap itu kesalahan: baris yang tidak lolos
-- kebijakan bukan galat, ia cuma tidak ikut terpilih. Jawabannya 200,
-- aplikasinya menerima sukses, tidak ada toast galat yang muncul, dan
-- satu-satunya tanda bahwa tidak terjadi apa-apa adalah pesanan yang
-- masih di tempatnya.
--
-- Yang paling terdampak: merchant yang karyawannya CUMA owner. Di
-- proyek ini ada satu — seluruh pesanan "onProgress" yang menggantung
-- lebih dari sehari milik merchant itu. Tidak ada satu orang pun yang
-- bisa menutupnya, dan tidak akan pernah ada.
--
-- ── Kenapa menambah owner, bukan sesuatu yang lain ──────────────────
--
-- 36 kebijakan lain di proyek ini menyebut 'owner' secara eksplisit di
-- daftar perannya. Jadi konvensinya memang menyebutkan owner di tempat
-- owner boleh bertindak, dan yang satu ini terlewat — bukan keputusan
-- yang sengaja diambil.
--
-- Yang TIDAK diubah: "orders: admin delete". Menghapus pesanan adalah
-- hal yang berbeda dari menutupnya, dan tidak ada yang melaporkan owner
-- butuh itu. Pelonggaran yang tidak diminta bukan perbaikan.

begin;

drop policy if exists "orders: employees update" on orders;

create policy "orders: employees update" on orders
  for update
  using (is_resto_employee(resto_id, array['owner', 'admin', 'kasir', 'chef']))
  with check (
    is_resto_employee(resto_id, array['owner', 'admin', 'kasir', 'chef']));

commit;

-- ── Laporan ─────────────────────────────────────────────────────────
--
-- Pesanan yang menggantung TIDAK ditutup otomatis di sini. Menutupnya
-- dari skrip berarti menyatakan pesanan selesai tanpa ada yang pernah
-- memastikan makanannya benar-benar keluar — dan yang paling mungkin
-- membaca itu nanti adalah laporan penjualan.
--
-- Sekarang tombolnya bekerja; biar orangnya yang menutup.

select
  r.name as resto,
  count(*) filter (where o.kitchen_status = 'onProgress') as diproses,
  count(*) filter (where o.kitchen_status = 'waiting')    as menunggu
from orders o
join restaurants r on r.id = o.resto_id
where o.kitchen_status in ('onProgress', 'waiting')
  and o.created_at < now() - interval '1 day'
group by r.name
order by diproses desc, menunggu desc;
