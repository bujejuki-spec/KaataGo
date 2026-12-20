# Catatan Rilis KaataGo

Yang dibacakan ke kotak masuk tiap rilis. Ditulis tangan, bukan
dibangkitkan dari daftar commit — daftar yang ditulis mesin berisi hal
yang tidak dimengerti pembacanya, dan pengumuman yang tidak dimengerti
berhenti dibaca pada rilis berikutnya.

## Dua aturan yang berbeda

**Fitur baru disebut satu per satu.** Poin besar saja, ditulis dari
sudut pandang yang memakai — bukan "menambahkan RPC report_menu_sales",
tapi "laporan menu terlaris untuk Owner dan Admin". Orang berhenti
membaca pengumuman yang tidak memberi tahu apa yang sekarang bisa dia
lakukan.

**Perbaikan bug dirangkum jadi satu baris**, tanpa dirinci:

```
- Perbaikan bug dan penyempurnaan tampilan
```

Merinci bug berarti mengumumkan ke semua orang — termasuk yang tidak
berkepentingan baik — apa saja yang pernah bisa ditembus, dilewati, atau
dibuat berhenti bekerja di aplikasi ini. "Tombol Batal dulu membuat
dialog tidak bisa ditutup" terbaca sebagai keterbukaan; yang dibacanya
adalah peta.

Yang tetap dirinci: perubahan perilaku yang sudah terlanjur dipakai
orang. Kalau sebuah angka sekarang dihitung berbeda, atau sebuah tombol
pindah tempat, itu bukan perbaikan yang disembunyikan — itu hal yang
akan membingungkan kalau tidak diberitahukan.

Rinciannya tetap ditulis lengkap di pesan commit dan di TSD. Yang
dibatasi pengumumannya, bukan catatannya.

Formatnya dibaca `scripts/release.sh`: judul `## <versi>`, lalu
poin-poinnya. Versi yang tidak punya bagiannya di sini tetap terbit,
hanya pengumumannya memakai kalimat umum.

## 3.28.6

- Pemasukan: saringan tanggal tidak lagi meleset sehari
- QRIS Statis tidak lagi tercatat sebagai Tunai
- PPN kembali dihitung dari subtotal + Biaya Service
- Owner dan admin bisa mengatur PPN, Service, dan Pembulatan sendiri
- Pesanan masuk dan selesai menyegar sendiri tanpa pindah tab
- Riwayat Pesanan menyebut nama pelanggan, bukan email akun

## 3.28.5

- QRIS Statis kini bisa dinyalakan setelah QR-nya diunggah
- Versi dan hak cipta jadi satu baris di laci menu
- Perbaikan bug dan penyempurnaan tampilan

## 3.28.4

- QR statis tidak lagi hilang setelah diunggah, dan ukurannya lebih kecil
- Pilihan bank kini bisa dicari, urut A–Z, lengkap dengan kode banknya
- QRIS Dinamis bawaannya mati — dinyalakan sendiri kalau sudah siap
- Hak cipta juga tampil di laci menu
- Perbaikan bug dan penyempurnaan tampilan

## 3.28.3

- Menambah karyawan dan menambah produk tidak lagi ditolak dengan
  "tidak punya akses"
- Layar Kategori yang dibuka dari form produk kini punya judul dan
  tombol kembali
- Hak cipta juga tampil di laci menu
- Perbaikan bug dan penyempurnaan tampilan

## 3.28.2

- Keterangan hak cipta **PT Zero State Tech** di layar awal dan di
  Tentang KaataGo
- Perbaikan bug dan penyempurnaan tampilan

## 3.28.1

Dua perbaikan, keduanya soal hal yang tidak terlihat sampai dipakai.

- **Merchant yang sudah disetel KaataGo bisa masuk lagi.** Setelah paket
  langganan dibuang, syarat verifikasinya ikut kehilangan sumbernya —
  dan setiap merchant berhenti di layar "Menunggu Verifikasi" meski
  tagihannya sudah disetel lengkap. Verifikasinya kini centang
  tersendiri di KaataGo Admin, tanpa kaitan dengan paket.
- **Nada dering notifikasi kembali terdengar.** Notifikasi memang sampai
  dan berbunyi, tapi dengan nada bawaan Android. Kanal notifikasinya
  diperbarui supaya nada KaataGo dipakai lagi.

Setelan notifikasi per jenis di HP akan kembali ke bawaannya sekali ini
— Android tidak mengizinkan nada sebuah kanal diubah setelah kanal itu
dibuat, jadi kanal barulah satu-satunya jalan.

- Perbaikan bug dan penyempurnaan tampilan

## 3.28.0

Rilis ini soal **cara biaya aplikasi ditagih**, dan satu metode
pembayaran yang dicabut.

Yang berubah di sisi merchant:

- **Cara bayar biaya aplikasi kini mengikuti setelan KaataGo Admin.**
  Sebelumnya tombol minta Virtual Account muncul hanya berdasarkan
  nominal tagihan dan sama sekali tidak melihat setelan itu — merchant
  yang disetel transfer tetap melihat tombol VA. Sekarang yang tampil
  persis yang disetel, dan bisa dua-duanya sekaligus.
- **QRIS Dinamis tidak lagi ditawarkan.** Penyedianya sudah tidak
  dipakai; penggantinya sedang disiapkan. QRIS Statis, Tunai, dan
  Transfer tidak berubah.

Minimal Rp 20.000 untuk menerbitkan Virtual Account **tetap** dan tidak
berubah.

- Perbaikan bug dan penyempurnaan tampilan

## 3.27.0

Rilis ini **membuang banyak menu**, bukan menambah. Scope aplikasinya
dipersempit supaya yang tersisa adalah yang benar-benar dipakai
sehari-hari di kasir.

Yang dibuang dari sisi merchant:

- Absensi, Payroll, dan Slip Gaji — berikut peran HR
- Shift Kasir — kasir tidak perlu lagi membuka dan menutup shift
- Setor Saldo Cash, Terima Pickup, dan Saldo Perusahaan
- Periksa Pembukuan, Rekonsiliasi, dan Tutup Buku
- Pencairan Gateway dan Pembayaran dari KaataGo
- Paket Langganan — penagihan kini per transaksi
- Foto profil pelanggan

Transfer Saldo Cash, Pemasukan, Total Saldo, dan Pengeluaran **tetap
ada** dan tidak berubah.

- Perbaikan bug dan penyempurnaan tampilan

## 3.26.4

- Diskon persen dihitung dari harga barang, bukan harga yang sudah ber-PPN
- Dua promo berlaku bersamaan: bisa dipilih mana yang dipakai
- Diskon bisa dibatasi jumlah transaksi — berhenti sendiri saat kuotanya habis
- Pemasukan, Total Saldo, dan Pengeluaran kini ada untuk Kasir, Admin, dan Keuangan
- Kelompok menu yang kosong tidak lagi ditampilkan

## 3.26.3

- Daftar merchant, kotak masuk, dan layar tagihan jauh lebih ringan dibuka
- Gambar pengumuman ditampilkan saat pengumumannya dibuka

## 3.26.2

- Perbaikan bug dan penyempurnaan tampilan

## 3.26.1

- Nama kategori produk tidak bisa dipakai dua kali di satu merchant
- Perbaikan bug dan penyempurnaan tampilan

## 3.26.0

- **Diskon muncul di struk.** Potongan yang dipakai di sebuah penjualan
  sekarang tercetak sebagai barisnya sendiri, lengkap dengan nama
  diskonnya. Sebelumnya potongannya dikurangkan dari total tapi tidak
  pernah ditampilkan — struknya merinci barang senilai Rp 100.000 lalu
  menutup dengan total Rp 90.000, tanpa satu baris pun yang menjelaskan
  selisihnya. Berlaku di ketiganya: layar, gambar yang dibagikan, dan
  kertas printer. Persen Biaya Service dan PPN yang tercetak ikut
  dibetulkan — sebelumnya dihitung dari harga sebelum potongan, jadi
  tercetak lebih kecil daripada yang benar-benar dipakai. Penjualan
  SEBELUM versi ini tidak bisa diperbaiki surut: angkanya tidak pernah
  tersimpan
- **Rincian tiap pesanan di Riwayat Pesanan.** Dibuka satu pesanan,
  sekarang terlihat urutannya dari harga barang, diskon, Biaya Service,
  PPN, Biaya Layanan Aplikasi, pembulatan, sampai total — urutan yang
  sama persis dengan struknya
- **Kategori yang masih dipakai tidak bisa dihapus.** Dulu bisa, dan
  produk yang memakainya tertinggal menunjuk kategori yang sudah tidak
  ada — tidak muncul di kelompok mana pun dan tidak ada galat apa pun
  yang memberi tahu. Sekarang ditolak sambil menyebutkan berapa produk
  yang memakainya

## 3.25.1

- **Label yang terpotong di dialog yang panjang.** Judul medan paling
  atas — "Nama Kelompok", "Biaya Layanan Aplikasi", dan beberapa lagi —
  terpotong rata tengah sampai terbaca seperti tulisan rusak. Sekarang
  utuh saat dialognya dibuka. Dialog yang isinya lebih tinggi daripada
  layar juga menampilkan batang gulir di tepi kanan, jadi yang lewat
  tepi atas terbaca sebagai "ada isi di atas sana", bukan sebagai
  huruf yang hilang

## 3.25.0

- **Medan wajib benar-benar wajib.** Sebelas layar memakai daftar
  bergulir yang hanya memasang medan yang terlihat, jadi medan yang
  tergulir keluar layar tidak ikut diperiksa — nama produk kosong bisa
  tersimpan. Semua medan sekarang diperiksa, terlihat atau tidak
- **Hapus produk.** Lewat layar Ubah Produk atau tekan-tahan di daftar.
  Produk yang masih punya pesanan belum selesai ditolak sampai semua
  pesanannya selesai atau dibatalkan
- **Produk tersimpan ke server lebih dulu.** Tambah dan ubah produk
  menunggu jawaban server, bukan mengirim diam-diam di belakang. Yang
  ditolak server sekarang terlihat, bukan hilang tanpa kabar
- **Pelanggan yang bayar tunai diberi tahu harus ke kasir.** Layarnya
  dulu bilang pesanannya sudah diteruskan ke dapur, padahal dapur tidak
  memasak sebelum pembayarannya selesai
- Perbaikan bug dan penyempurnaan tampilan

## 3.24.0

- **Biaya Layanan Aplikasi bisa dibagi.** Penanggungnya sekarang tiga:
  pelanggan, merchant, atau dibagi. Yang dibagi menampilkan hanya bagian
  pelanggan di checkout dan di struk — tarif Rp 1.000 dengan bagian 50%
  tampil Rp 500 — sementara yang ditagihkan ke merchant tetap tarif
  penuhnya, jadi selisihnya ditanggung merchant sendiri. Layar Tagihan
  Langganan menyebutkan pembagiannya, dan menyebutkan juga bahwa yang
  ditagihkan di sana tetap utuh. Disetel KaataGo Admin per merchant;
  yang penanggungnya tidak diubah tidak terpengaruh sama sekali
- **Nomor PKS, untuk KaataGo Admin.** Penomoran Perjanjian Kerja Sama
  berformat `0042/PKS-KTG/0137/2026` diterbitkan dan didaftar dari
  aplikasi, lengkap dengan merchant, tanggal, dan siapa yang
  menerbitkannya. Nomor yang salah terbit dibatalkan, bukan dihapus —
  dan tidak pernah dipakai ulang
- Perbaikan bug dan penyempurnaan tampilan

## 3.23.1

- **Owner bisa membuka Mapping GL Account lagi.** Nomor GL dan tarif
  PPN/Service terlihat dan bisa disimpan dari akun Owner — sebelumnya
  layarnya terbuka tapi isinya kosong. Datanya tidak pernah hilang;
  yang kurang izin membacanya
- Perbaikan bug dan penyempurnaan tampilan

## 3.23.0

- **Impor menu borongan dari Excel.** Unduh templatnya, isi nama, harga,
  kategori, level, topping, dan nama berkas fotonya, taruh fotonya di
  folder `foto/`, lalu zip keduanya dan impor. Levelnya dan toppingnya
  ikut terbentuk, fotonya ikut terpasang. Sebelum menyimpan, laporannya
  menyebutkan baris mana yang bermasalah dan apa sebabnya — nomor
  barisnya sama dengan yang terlihat di Excel. Ada di Pengelolaan →
  Impor Menu
- **Cetak Dapur, terpisah dari Cetak Struk.** Setelah pembayaran
  berhasil sekarang ada dua tombol. Tiket dapur memuat menu, jumlah,
  level, topping, dan catatannya — tanpa satu angka rupiah pun. Nama
  menunya dicetak tinggi ganda supaya terbaca dari jarak satu meter, dan
  catatannya berdiri sebagai barisnya sendiri, bukan berderet di
  belakang nama menu
- **Pembulatan total, bisa diatur per merchant.** Total Rp 68.765
  dibulatkan KE BAWAH jadi Rp 68.700, jadi tidak perlu lagi mencari uang
  receh. Selisihnya muncul sebagai baris "Pembulatan" di layar checkout
  dan di struk. Pilihannya Mati, Rp 100, Rp 500, atau Rp 1.000; disetel
  di Mapping GL Account. Bawaannya Mati, jadi yang sudah berjalan tidak
  berubah. Dibulatkan ke bawah, bukan ke terdekat — pelanggan tidak
  pernah membayar lebih dari harga menu yang dia lihat
- **Nama merchant di struk tidak lagi memakan empat baris.** Sebelumnya
  dicetak dua kali lebar, jadi nama sepanjang "Kaata Teman Jajan" pecah
  jadi dua baris setinggi dua baris masing-masing. Sekarang satu baris,
  dan tetap lebih tinggi dari baris lainnya
- **Layar Menunggu Verifikasi: tombol KaataGo Support sekarang membuka
  daftar tiketnya**, bukan cuma formulir tiket baru. Tiket yang sudah
  dikirim dari layar itu bisa dibuka lagi, lengkap dengan penanda jumlah
  balasan yang belum dibaca
- Perbaikan bug dan penyempurnaan tampilan

## 3.22.0

- **Merchant yang belum diverifikasi KaataGo melihat layar
  penjelasannya**, bukan aplikasi yang setengah bekerja. Di layar itu
  ada tombol chat WhatsApp dan tombol KaataGo Support, supaya yang perlu
  ditanyakan bisa langsung ditanyakan
- **KaataGo Admin: menu Pendapatan Biaya Layanan.** Berapa yang sedang
  terkumpul dari tiap merchant di periode tagih yang sedang berjalan,
  dengan rincian per hari — berapa pesanan, berapa biayanya
- **Popup jumlah pesanan di tablet dirapikan.** Fotonya tidak lagi
  memakan separuh layar, dan pilihan level serta tambahan sekarang
  terlihat tanpa digeser dulu
- **Logo "Powered by KaataGo" di struk jadi satu baris** bersama
  tulisannya, bukan dua
- **Nama pengguna di halaman awal Waiters rata kiri.** Sebelumnya
  terdorong ke tengah oleh ruang tombol menu yang tidak ada di layar itu
- Perbaikan bug dan penyempurnaan tampilan

## 3.21.0

- **Biaya Layanan Aplikasi sekarang bisa ditanggung merchant, bukan
  pelanggan.** Kalau KaataGo menyetelnya begitu untuk merchantmu,
  biayanya tidak muncul di layar bayar kasir, tidak muncul di keranjang
  pelanggan, dan tidak tercetak di struk — pelanggan membayar persis
  harga pesanannya. Biayanya tetap ditagihkan kepadamu pada tanggal
  tagih, sebesar tarif dikali jumlah transaksi yang lunas. Yang sudah
  berjalan tidak berubah: bawaannya tetap ditanggung pelanggan
- **Layar Tagihan menyebutkan biaya itu beban siapa**, supaya tagihan
  yang datang untuk biaya yang tidak pernah kamu pungut dari siapa pun
  tidak datang tanpa keterangan
- **Logo restoran di struk jauh lebih besar** — sekitar 2,5 cm, dari
  yang sebelumnya seukuran dua baris teks. Ukurannya sama di printer
  58 mm maupun 80 mm
- **Kertas yang terbuang di ujung struk dipotong.** Jarak kosong sesudah
  "Terima kasih sudah memesan!" sebelumnya hampir empat sentimeter
- **Kasir: menu Kasir / Input Pesanan, Pending Payment, dan Status
  Pesanan sekarang langsung di halaman awal**, tidak lagi di dalam grup
  Penjualan — tiga menu yang dipakai sepanjang jam buka tidak perlu satu
  ketukan tambahan
- **Paket bisa disetel KaataGo tanpa lewat masa percobaan.** Sebelumnya
  satu-satunya tombol yang berfungsi adalah masa percobaan, yang habis
  sendiri setelah sekian hari
- Perbaikan bug dan penyempurnaan tampilan

## 3.20.0

- **Billing KaataGo berubah: Biaya Layanan Aplikasi per transaksi,
  bukan langganan bulanan.** Tagihan bulananmu sekarang dihitung dari
  berapa banyak kamu berjualan, bukan dari paket yang dipegang. Bulan
  yang sepi berarti tagihan yang kecil; bulan tanpa penjualan sama
  sekali berarti tidak ada tagihan. Tarifnya disetel KaataGo per
  merchant — bisa rupiah tetap per transaksi atau persen dari subtotal
- **Tarifnya muncul sebagai baris "Biaya Layanan Aplikasi"** di layar
  bayar kasir, di keranjang pelanggan, di layar pelanggan, dan di
  struknya. Barisnya baru ada setelah tarifnya disetel; sebelum itu
  tidak ada yang berubah di mana pun
- **Layar Tagihan menampilkan biaya yang sudah terkumpul bulan ini**,
  berjalan, sebelum tagihannya terbit. Tagihannya sendiri terbit tiap
  tanggal yang disepakati, untuk sebulan pemakaian sebelumnya, dengan
  jatuh tempo sekian hari sesudahnya
- **Paket tidak lagi dipilih dan diajukan dari aplikasi.** KaataGo yang
  menyetelnya bersama tarifnya, jadi layar Pilih Paket dan pengajuan
  berikut unggah buktinya sudah tidak ada. Paketmu sendiri tetap
  menentukan menu mana yang terbuka, seperti sebelumnya
- **Struk yang dicetak ke printer termal jauh lebih tajam.** Isinya
  sekarang dikirim sebagai teks, dicetak langsung oleh printernya,
  bukan sebagai gambar yang diperkecil lalu dipaksa jadi hitam-putih.
  Logo resto dan logo KaataGo tetap tercetak sebagai gambar. Satu
  akibat yang perlu diketahui: keterangan yang dulu tercetak samar atau
  tidak tercetak sama sekali — "Metode", "Dibayar", "Kasir" — sekarang
  terbaca jelas
- **Menu kasir tidak lagi disembunyikan sampai shift dibuka.** Kasir,
  Pending Payment, Status Pesanan, Riwayat, dan Printer selalu ada di
  sidebar. Shift Kasir sendiri tidak berubah; yang dibuang cuma
  penguncian menunya
- Perbaikan bug dan penyempurnaan tampilan

## 3.19.1

- **Nama orang yang sedang masuk muncul lagi di layar Waiters.** Lima
  ikon berjajar di bilah atas menelan ruangnya sampai tersisa satu
  huruf — padahal di perangkat yang dipakai bergantian sepanjang hari,
  nama itu yang memastikan pesanan tercatat atas orang yang benar.
  Absensi, Tampilan, dan Penilaian Pelanggan sekarang ada di menu titik
  tiga di sebelah kanan; Kotak Masuk tetap berupa ikon sendiri karena
  penanda belum dibacanya perlu terlihat
- **Menu yang dimatikan di Akses Menu kini benar-benar hilang di layar
  Waiters.** Absensi di layar itu tidak ikut membaca pengaturannya, jadi
  mematikannya dari Akses Menu selama ini tidak berpengaruh apa pun di
  sana
- Perbaikan bug dan penyempurnaan tampilan

## 3.19.0

- **Menu Printer baru — struk dicetak langsung ke printer Bluetooth.**
  Pasangkan printer termalnya sekali di menu Printer, lalu Cetak berarti
  cetak: tidak ada lagi dialog cetak Android yang harus dilewati tiap
  kali di depan antrean. Ada tombol Cetak Struk Uji untuk memastikan
  lebar kertasnya benar, dan pilihan kertas 58 mm atau 80 mm. Tersedia
  untuk Owner, Admin, dan Kasir
- **Dialog cetak yang lama tetap ada sebagai cadangan.** Kalau
  printernya mati, kertasnya habis, atau Bluetooth-nya tidak menyahut,
  struknya tidak hilang — aplikasi menyebutkan alasannya lalu membuka
  dialog bawaan seperti sebelumnya
- **Popup jumlah pesanan di tablet dilebarkan.** Di layar lega ia tetap
  sekurus layar ponsel, jadi isinya harus digulir untuk hal yang
  sebenarnya cukup muat
- Perbaikan bug dan penyempurnaan tampilan

## 3.18.2

- **Tombol pindah merchant di layar Waiters dirapikan.** Ia muncul di
  atas antrean pesanan dan mendorongnya ke bawah — padahal antrean itu
  yang dibaca sambil berjalan membawa piring. Sekarang duduk di bagian
  atas, dan tidak lagi muncul untuk Owner yang memang sudah punya
  pemindah merchant di halaman utamanya
- Perbaikan bug dan penyempurnaan tampilan

## 3.18.1

- **Perbaikan penting sesudah pindah server.** Sebagian merchant
  membuka Kasir dan menemukan katalognya kosong, padahal produknya utuh
  di server. Salinan di perangkat masih menyimpan penomoran merchant
  yang lama, dan penarikan dari server tidak bisa menimpanya. Sekarang
  pulih sendiri saat aplikasi dibuka — tidak perlu memasang ulang
- **Pengumuman lama muncul lagi di Kotak Masuk.** Perpindahan server
  membuat semua akun terhitung baru, dan penyaring "kotak masuk bersih
  untuk pendaftar baru" ikut menyembunyikan kabar yang seharusnya
  terlihat
- Perbaikan bug dan penyempurnaan tampilan

## 3.18.0

- **Aplikasi jauh lebih hemat kuota data.** Foto menu tidak lagi
  diunduh ulang setiap kali daftar menu dibuka — dan yang paling boros,
  tidak lagi dikirim ulang ke tiap pelanggan yang sedang membuka menu
  setiap kali ada pesanan masuk. Sekali diunduh, fotonya tersimpan di
  perangkat sampai merchant menggantinya. Layar kasir dan menu
  pelanggan juga terasa lebih cepat terbuka
- **Pindah server.** KaataGo berpindah ke server baru yang lebih lega.
  **Perbarui aplikasimu sekarang** — versi lama masih tersambung ke
  server lama, dan pesanan yang masuk ke sana tidak akan terlihat di
  versi baru
- **QR meja yang sudah tercetak tetap berfungsi.** Penomoran merchant
  di balik layar berubah, tapi stiker lama tetap dikenali dan diarahkan
  ke merchant yang benar — tidak perlu mencetak ulang apa pun
- **Satu karyawan kini satu baris, meski memegang beberapa merchant.**
  Sebelumnya orang yang sama muncul berkali-kali di Kelola Karyawan,
  satu baris per merchant — dan mengubah namanya di satu baris tidak
  mengubah yang lain. Sekarang namanya, NIP-nya, dan perannya satu,
  dan merchantnya didaftar di dalam satu formulir
- Perbaikan bug dan penyempurnaan tampilan

## 3.17.0

- **Harga menu kini ditampilkan tanpa PPN, dan PPN jadi barisnya
  sendiri saat membayar.** Harga barang, Biaya Service, dan PPN berdiri
  masing-masing lengkap dengan persentasenya — di kartu menu, keranjang,
  layar bayar, layar pelanggan, dan struk. **Totalnya tidak berubah sama
  sekali**; yang berubah cara membacanya. Sebelumnya PPN dilipat ke
  dalam harga menu, jadi angka di kartu tidak pernah cocok dengan satu
  baris pun di struknya
- **Struk menulis cara bayar yang benar-benar dipakai.** Pesanan
  pelanggan yang dibayar tunai di kasir dulu tetap tercetak QRIS di
  struknya — sekarang mengikuti yang dipilih kasir saat menerima
  pembayarannya
- **Struk langsung terbuka begitu pembayaran diterima** di Pending
  Payment, siap dicetak, tanpa perlu dicari lagi di Riwayat Pesanan
- **Formulir karyawan bisa digulir.** Karyawan dengan banyak merchant
  dulu membuat judul dan saklar Aktif terdorong ke luar layar
- Perbaikan bug dan penyempurnaan tampilan

## 3.16.0

- **Rincian pajak di layar bayar dan di struk sekarang sama persis.**
  Harga barang, Biaya Service, dan PPN berdiri sebagai barisnya
  masing-masing, lengkap dengan persentasenya — di layar checkout, di
  struk, dan di detail pembayaran tertunda. Sebelumnya struk merinci
  PPN sebagai baris tersendiri sementara layar bayar melipatnya ke
  dalam harga, jadi tidak satu pun angka di struk cocok dengan yang
  baru saja disetujui pelanggan. **Totalnya tidak berubah sama
  sekali** — yang berubah cuma cara membacanya. Baris menu di layar
  bayar ikut memakai harga sebelum PPN supaya kolomnya bisa
  dijumlahkan ke bawah
- **Waiters yang memegang lebih dari satu merchant bisa berpindah
  cabang**, lewat tombol merchant di atas antrean. Sebelumnya hanya
  antrean cabang pertamanya yang pernah terlihat
- **Merchant yang terkunci tidak lagi mengunci merchant lain.** Yang
  memegang dua merchant dan salah satunya belum dibayar sekarang bisa
  pindah ke merchant yang lunas langsung dari layar kuncinya — tidak
  perlu keluar akun dulu
- **Karyawan yang terhapus bisa dikembalikan.** Salah hapus cukup
  dibatalkan lewat tombol yang muncul sesudahnya, lengkap dengan
  seluruh riwayatnya. Daftar karyawan juga menyebut **sejak kapan
  terdaftar dan kapan terakhir masuk** — cara paling cepat menemukan
  email yang salah ketik sebelum orangnya mengeluh
- **Kotak masuk yang baru mendaftar dimulai dari kosong.** Pengumuman
  yang terbit sebelum akunnya dibuat tidak lagi ikut masuk — versi yang
  sudah lama terpasang, promo yang sudah lewat, dan gangguan yang sudah
  selesai sebelum dia mengenal KaataGo. Akun yang sudah lama memakai
  aplikasinya tetap melihat seluruh riwayatnya
- Perbaikan bug dan penyempurnaan tampilan

## 3.13.5

- **Status Pesanan kini menyebut nama pelanggannya**, berikut mejanya
  atau Take Away — di baris paling atas tiap kartu, sebelum lama
  menunggunya. Nomor antrean dipakai memanggil, namanya dipakai
  memastikan
- **Tab Diproses diurutkan yang masuk duluan di paling atas.** Antrean
  dibaca dari atas, dan pesanan yang paling lama menunggu tidak lagi
  terdorong ke bawah oleh pesanan baru
- Nomor antrean **tidak lagi muncul dua kali** di kartu yang sama
- **Penanda merah berangka di menu Status Pesanan**, untuk Owner dan
  Kasir. Angkanya sama dengan jumlah pesanan di tab Diproses, jadi
  antrean yang tertinggal terlihat dari beranda tanpa perlu membuka
  layarnya
- **Status Pesanan pindah ke depan** di beranda Owner, di luar grup
  Penjualan — bersama Kasir / Input Pesanan dan Pending Payment
- Peran **Waiters** kini disebut Waiters juga di pilihan peran saat
  menambah atau mengubah karyawan; sebelumnya masih tertulis "Chef" di
  satu tempat itu
- Perbaikan bug dan penyempurnaan tampilan

## 3.13.4

- **Pesanan yang sudah lunas langsung masuk Diproses.** Tidak perlu lagi
  dinyatakan mulai disiapkan oleh siapa pun — pembayarannya sendiri yang
  menyatakannya, dari cara bayar mana pun. Tombol "Mulai Disiapkan" di
  Pesanan Masuk ikut dicabut karena tidak akan pernah muncul lagi
- **Kasir / Input Pesanan dan Pending Payment pindah ke depan** di
  beranda mitra, di luar grup Penjualan. Keduanya dibuka sepanjang hari,
  dan menu yang harus dicari di dalam grup pada saat tersibuk adalah
  menu yang dilewati
- **Notifikasi pesanan menunggu dibayar berbunyi lagi**, dan sekarang
  juga untuk **QRIS Statis** — sebelumnya hanya tunai. Berbunyi baik
  saat aplikasi terbuka maupun tertutup, dan **Owner ikut menerimanya**,
  bukan cuma kasir dan admin
- **Pelanggan yang membayar QRIS Statis wajib mengunggah bukti
  transfernya.** Sebelumnya bisa dilewati, dan yang melewatinya merasa
  urusannya selesai padahal kasir tidak punya apa pun untuk dicocokkan
- **Saldo Perusahaan yang sebelumnya kosong kini terisi.** Sebagian
  merchant tidak pernah dibuatkan akun GL perusahaannya, jadi uang yang
  masuk tidak punya tempat dicatat — tanpa satu pun pesan galat.
  Akunnya dilengkapi, dan pemasukan non-tunai serta serah terima cash
  pickup yang terlewat ikut dicatatkan pada tanggalnya masing-masing
- Perbaikan bug dan penyempurnaan tampilan

## 3.13.3

- Peran **Chef kini bernama Waiters**. Yang membuka layarnya mengantar
  makanan, bukan memutuskan mana yang mulai dikerjakan
- Menu **Layar Dapur kini bernama Status Pesanan**, dan tinggal dua tab:
  Diproses dan Selesai. Nomor antreannya dibesarkan, lengkap dengan
  sudah berapa lama pesanan itu menunggu dan berapa barangnya yang siap
- **Kasir yang menyatakan pesanan mulai disiapkan**, di tempat
  pesanannya diterima. Tombolnya hanya muncul untuk pesanan yang sudah
  lunas. Kasir juga kini bisa membuka Status Pesanan
- Pelanggan bisa **membayar QRIS Statis dari HP-nya sendiri** lalu
  mengunggah bukti bayarnya. Buktinya tampil di Pending Payment, dan
  untuk pesanan itu mitra tidak ditanya lagi cara bayarnya — pembayaran
  QRIS tidak bisa lagi tercatat sebagai tunai
- **Riwayat pesanan pelanggan yang memesan dari QR meja tidak lagi
  hilang** saat halamannya dimuat ulang
- Foto yang diunggah kini **otomatis dikecilkan**, dan hanya JPG dan PNG
  yang diterima
- Beranda: **grup yang isinya cuma satu menu tidak dibungkus grup lagi**,
  dan laporan-laporan dikumpulkan ke grup baru bernama **Report**
- **Notifikasi pesanan masuk sekarang berbunyi**
- **QRIS Dinamis dan Virtual Account belum tersedia**, dan sekarang
  menyebutkannya apa adanya saat dicoba — penyedia pembayarannya belum
  siap
- Perbaikan bug dan penyempurnaan tampilan

## 3.13.2

- Header di beranda dibuat lebih ringkas, jadi menu kerja tidak lagi
  terdorong ke separuh bawah layar
- Peran **HR (Human Resource)** kini muncul di pilihan peran saat
  menambah atau mengubah karyawan
- Perbaikan bug dan penyempurnaan tampilan

## 3.13.1

- **Peran baru: HR.** Berandanya berisi Kelola Karyawan, Absensi, dan
  Absensi Karyawan. Gaji sengaja tidak termasuk — yang mencatat
  kehadiran bukan orang yang sama dengan yang menentukan bayaran
- **Kamera absen sekarang di dalam aplikasi**, lengkap dengan bingkai
  tempat kepala diletakkan, dan benar-benar membuka kamera depan
- Tombol **Izin / Sakit / Cuti** kini selalu terlihat di menu Absensi —
  sebelumnya ikut bersembunyi saat wajah belum didaftarkan, jadi yang
  sakit di hari pertamanya tidak punya cara menyatakannya
- **Reset wajah** bisa dilakukan Owner, Admin, Finance, dan HR langsung
  dari layar perbandingan foto di Absensi Karyawan
- Owner dan Finance bisa **berhenti berlangganan** sendiri. Aplikasinya
  tidak langsung mati — masih bisa dipakai sampai tanggal tagihan
  berikutnya, dan bisa dibatalkan sebelum tanggal itu
- Aplikasinya kini hanya bisa dipakai selama **masa percobaan atau
  langganan yang aktif**. Di luar itu terkunci, dan alasannya disebut
  apa adanya
- HR (Human Resource) kini juga bisa membuka KaataGo dari komputer:
  Absensi Karyawan dan Kelola Karyawan
- Tautan **Situs KaataGo** di layar Tentang KaataGo sekarang diatur
  KaataGo Admin, jadi selalu mengarah ke alamat terbaru tanpa perlu
  memperbarui aplikasi
- Perbaikan bug dan penyempurnaan tampilan

## 3.12.0

- Absen wajah kini diperiksa **sebelum fotonya diunggah**, jadi kalau
  bukan orangnya ketahuan langsung — tidak perlu menunggu unggahan
  selesai dulu
- Berlangganan sekarang lewat **satu pintu saja**: pengajuan langganan
  yang disetujui KaataGo Admin. Biaya bulanan mengikuti harga paket,
  tidak lagi diketik terpisah
- Pengajuan langganan bisa dicari dengan nama merchant, riwayatnya
  menampilkan hari ini dan bisa dipilih periodenya, dan bukti
  transfernya bisa dilipat biar daftarnya tidak kepanjangan
- Tagihan yang dibatalkan tidak lagi ikut tampil di daftar tagihan
- Lencana paket di beranda hanya bisa ditekan Owner dan Finance —
  peran lain tetap melihatnya sebagai keterangan
- Harga paket di halaman web KaataGo kini mengikuti harga yang berlaku
- Perbaikan bug dan penyempurnaan tampilan

## 3.11.0

- **Pengenalan wajah untuk absensi diganti dengan model terlatih.** Cara
  sebelumnya membandingkan bentuk wajah, dan pada wajah sungguhan ia
  meloloskan orang yang berbeda. **Semua karyawan yang sudah
  mendaftarkan wajah harus mendaftar ulang sekali** — pendaftaran lama
  tidak bisa dibandingkan dengan yang baru dan sudah dihapus
- Sebelum wajahnya didaftarkan, karyawan membaca syarat pemakaian
  datanya dan mencentang persetujuan. Tanpa centang itu pendaftarannya
  tidak jalan, dan versi teks yang disetujui ikut tercatat
- Pengenalannya berjalan di HP: foto wajah tidak dikirim ke pihak mana
  pun
- KaataGo Admin kini bisa membuka bukti transfer langganan, dan hanya
  bukti transfer — bukan foto wajah atau surat sakit karyawan merchant
- Masa percobaan tidak lagi ditawarkan untuk merchant yang sudah
  berlangganan, karena memberikannya akan membatalkan langganannya
- Perbaikan bug dan penyempurnaan tampilan

## 3.10.2

- Kasir dan Chef kini bisa mendaftarkan wajah dan mengunggah foto absen.
  Sebelumnya unggahannya ditolak tanpa keterangan yang bisa dibaca
- Perbaikan bug dan penyempurnaan tampilan

## 3.10.1

- Foto acuan dan foto absen kini benar-benar tampil di Absensi Karyawan.
  Foto yang sudah terlanjur tersimpan ikut tampil, tidak perlu diulang
- Bukti transfer langganan ikut diperbaiki
- Rincian absensi harian tidak lagi terpotong di layar kecil
- Perbaikan bug dan penyempurnaan tampilan

## 3.10.0

- **Absen wajah sekarang langsung bisa dipakai** — tanpa unduhan tambahan
  apa pun. Wajah didaftarkan sekali, lalu tiap absen dicocokkan dengan
  bentuk wajah itu berikut titik GPS-nya
- **Jam kerja** dihitung dari absen masuk sampai absen pulang, dan ikut di
  rekap maupun cetakannya
- Admin dan Finance tidak lagi diikat radius merchant. Kantor mereka
  memang bisa berbeda dari restonya; titik GPS-nya tetap dicatat
- Foto acuan dan foto absen bisa dibuka bersebelahan di Absensi Karyawan,
  supaya yang memutuskan gaji bisa memeriksanya sendiri
- Hari yang kemiripan wajahnya kurang meyakinkan ditandai, bukan ditolak —
  cahaya pagi yang berbeda tidak boleh mengunci orang dari pekerjaannya
- Masa percobaan kini menyebut paketnya: yang dicobakan Basic melihat
  Basic sejak hari pertama, bukan mencicipi Premium lalu kehilangan
  separuh menunya saat mulai membayar
- Lencana paket di beranda menyebut sisa hari percobaan, dan yang sudah
  berlangganan bisa langsung pindah paket dari situ
- Harga paket bisa diubah KaataGo Admin dari aplikasi
- Ukuran berkas pembaruan di Kotak Masuk kini menyebut angka yang
  sebenarnya, bukan angka lama yang ditulis tangan
- Memperbaiki kotak-kotak kosong yang muncul di cetakan Absensi & Payroll
- Perbaikan bug dan penyempurnaan tampilan

## 3.9.1

- Memperbaiki layar yang tertutup lapisan abu-abu di versi 3.9.0. Semua
  menu dan tombol kembali seperti semula; tidak ada data yang terpengaruh

## 3.9.0

- **Absensi karyawan dengan wajah dan titik lokasi.** Semua peran absen
  masuk dan pulang lewat kamera depan; wajahnya dicocokkan dengan yang
  didaftarkan sekali di awal, dan absen di luar radius merchant ditolak
  berikut jaraknya. Yang tidak masuk bisa mengajukan izin, sakit, atau
  cuti — dengan lampiran surat kalau ada
- **Payroll.** Owner dan Finance menyetel gaji tiap karyawan, tanggal
  gajian, jumlah hari kerja per periode, dan potongan BPJS. Gaji
  disesuaikan otomatis dengan hari yang tidak masuk, dan rekapnya bisa
  dicetak jadi PDF atau XLSX berikut kode bank untuk daftar transfer
- **Slip gaji** yang bisa diunduh sendiri oleh karyawan, dirinci sampai
  ke asal tiap potongan
- **Laporan Penjualan sekarang bergrafik.** Tren omzet, jumlah pesanan,
  atau porsi terjual — harian, mingguan, atau bulanan — plus pembagian
  omzet menurut cara bayar, jenis pesanan, asal pesanan, atau kategori
  menu. Jam ramai ikut jadi grafik 24 jam
- **Periksa Pembukuan** untuk Owner dan Finance: memeriksa enam aturan
  yang tidak boleh dilanggar dan hanya melaporkan yang dilanggar
- **Saldo awal** kas dan rekening perusahaan bisa dinyatakan per tanggal,
  supaya angka yang tercatat cocok dengan mutasi bank sungguhan
- Tab "Selesai" di layar dapur kini menampilkan satu hari saja, bawaannya
  hari ini, dengan pemilih tanggal untuk hari-hari sebelumnya. Sebelumnya
  seluruh riwayat menumpuk jadi satu daftar
- Layar pelanggan kini menyebut dari mana totalnya berasal — subtotal,
  biaya service, dan potongan — dan QR-nya hilang begitu kasir mengakui
  pembayarannya selesai
- Penanda shift berjalan pindah ke bawah layar dan bisa digeser ke mana
  pun. Kasir yang belum membuka shift juga mendapat penandanya sendiri
- Pilihan mode terang/gelap pindah ke header beranda sebagai tiga tombol,
  menggantikan menu "Tampilan" yang dulu ada di daftar menu
- Paket langganan Basic dan Premium mulai tersedia untuk merchant baru.
  Tidak ada yang berubah bagi merchant yang sudah berjalan — akses dan
  tagihannya tetap seperti sekarang sampai KaataGo menghubungi langsung
- Perbaikan bug dan penyempurnaan tampilan

## 3.8.0

- Shift yang sedang berjalan kini ditandai di atas layar, di halaman mana
  pun — berikut sudah berapa lama berjalan dan tombol untuk mengakhirinya
- Perbaikan bug dan penyempurnaan tampilan

## 3.7.0

- Saldo & Pengeluaran kini menyebut angka yang sama untuk semua peran.
  Isi laci dijawab server — angka yang sama persis dengan yang dipakai
  saat tutup shift — bukan dihitung dari daftar yang isinya berbeda-beda
  tergantung siapa yang membukanya
- Pelunasan selisih kasir lewat transfer tidak lagi dihitung di Saldo Non
  Cash; uangnya sudah tercatat di Saldo Bank Perusahaan
- Pengeluaran yang dibayar dari kas atau rekening perusahaan tidak lagi
  mengurangi sisa Petty Cash kasir
- Perbaikan bug dan penyempurnaan tampilan

## 3.6.0

- Shift kasir hanya bisa ditutup oleh yang membukanya. Owner dan Admin
  tetap melihat shift yang sedang berjalan dan riwayatnya, tapi tidak
  lagi bisa menutupnya — selisih laci tercatat atas nama kasirnya, dan
  yang menandatanganinya harus orang yang hadir saat uangnya dihitung
- Riwayat shift menampilkan hari ini; tanggal lain dipilih lewat kalender
  di samping judulnya
- Beranda kasir sebelum membuka shift hanya menawarkan Shift Kasir, Kotak
  Masuk, dan Keluar. Menu lainnya terbuka setelah shiftnya dibuka
- Menu baru Pembayaran dari KaataGo untuk Finance dan Owner: voucher yang
  ditebus di merchant ini, berapa yang sudah dibayar, dan berapa yang
  masih menggantung
- Rekening bank di Saldo & Pengeluaran kini satu kartu per rekening,
  dengan yang utama diberi tanda
- Nama dan keterangan menu di semua beranda diperbarui
- Perbaikan bug dan penyempurnaan tampilan

## 3.5.0

- Isi pengumuman di Kotak Masuk kini ditampilkan sebagai daftar berbutir
  yang rapi, tidak lagi patah di tengah kalimat
- Tindakan di List Merchant berkumpul di satu tombol; aktif/nonaktif
  merchant pindah ke dalam form Ubah, berikut konfirmasinya
- Bagian Setoran ke Bank, Pengeluaran Perusahaan, dan Setoran Modal di
  menu Saldo Perusahaan bisa dilipat, dengan tombolnya di ujung judul
- Layar Bayar dengan Transfer menampilkan rekening utama saja
- Kartu Rekening Bank di Saldo & Pengeluaran kini membaca daftar Rekening
  Perusahaan — sebelumnya menampilkan rekening lama yang sudah tidak
  dipakai
- Daftar fitur di Tentang KaataGo disegarkan
- Perbaikan bug dan penyempurnaan tampilan

## 3.4.0

- Setor tunai yang disetujui kini mendarat di Saldo Bank Perusahaan, dan
  cash pickup di Saldo Cash Perusahaan — keduanya berhenti dihitung
  sebagai Saldo Non Cash merchant, supaya uang yang sama tidak muncul di
  dua layar
- Selisih kasir yang dilunasi lewat transfer ikut masuk Saldo Bank
- Top Up Modal pindah ke menu Saldo Perusahaan, tetap memilih masuk ke
  Saldo Cash atau Saldo Bank
- Menu Saldo Perusahaan bisa mencatat pengeluaran yang dibayar dari uang
  perusahaan, dengan akun GL Pengeluaran yang dipilih sendiri; pencatatan
  di Saldo & Pengeluaran kembali khusus Petty Cash
- Selisih lebih yang diakui sebagai pendapatan kini muncul di menu
  Pemasukan, pada tanggal saat diakuinya
- Kartu Penghasilan di Saldo & Pengeluaran dilepas — angkanya sudah
  terbaca dari Saldo Cash dan Saldo Non Cash di atasnya
- Perbaikan bug dan penyempurnaan tampilan

## 3.3.0

- Penjualan QRIS, QRIS Statis, dan Transfer kini masuk ke Saldo Bank
  setiap jam 5 pagi WIB, bukan seketika — mengikuti kenyataan bahwa
  uangnya baru cair belakangan dari penyedia pembayaran
- Top up modal di merchant memilih kantongnya: masuk ke Saldo Cash atau
  Saldo Bank, sesuai cara uangnya diserahkan
- GL Setoran Modal tidak lagi dipetakan di merchant; setoran modal
  langsung mendarat di salah satu saldo perusahaan
- Saldo Non Cash berhenti menghitung pelunasan selisih kasir lama setiap
  hari; yang dihitung kini hanya pelunasan pada hari yang dilihat
- Menu atau kelompok menu yang disembunyikan tidak lagi meninggalkan
  jarak kosong di beranda
- Perbaikan bug dan penyempurnaan tampilan

## 3.2.0

- Menu baru Saldo Perusahaan untuk Finance dan Owner: uang tunai yang
  dipegang dan uang di rekening, masing-masing dengan saldonya sendiri,
  berikut tombol setor dari kas ke bank
- Pengeluaran kini menyebut sumber dananya — Petty Cash, Saldo Cash, atau
  Saldo Bank — dan kantong yang dipilih itu yang berkurang
- Saldo & Pengeluaran kini menampilkan hari ini untuk semua peran; angka
  perusahaan seluruhnya pindah ke menu Saldo Perusahaan
- Jurnal GL kini punya pilihan periode, dan yang dicetak mengikuti
  periode yang sedang dilihat
- Periode Jurnal GL dan Laporan Transaksi dibatasi satu bulan sekali
  ambil, supaya datanya tidak keberatan
- Di Billing Merchant, merchant yang punya tagihan belum dibayar ditandai
  angka merah
- GL Saldo Bank Perusahaan bisa dipetakan sendiri di Mapping GL Account
- Perbaikan bug dan penyempurnaan tampilan

## 3.1.0

- Rekening KaataGo kini punya menunya sendiri di KaataGo Admin — rekening
  tujuan transfer tagihan langganan merchant bisa ditambah dan diubah di
  sana, dan merchant yang ditagih lewat transfer benar-benar melihat
  nomornya
- GL Cash Pickup dan GL Saldo Cash Perusahaan bisa dipetakan sendiri di
  Mapping GL Account
- Arah debit dan kredit pada jurnal cash pickup diperbaiki, dan pickup
  yang ditolak kini dikembalikan dari GL Cash Pickup — bukan dari GL
  Suspense Setoran, yang tidak pernah menerima uang itu
- Setoran tunai kembali singgah di GL Suspense Setoran sampai Finance
  menyetujuinya
- Cash pickup tidak lagi dikonfirmasi atau ditolak dari layar Setor Saldo
  Cash; serah terimanya hanya di menu Terima Cash Pickup
- Menu Terima Cash Pickup menampilkan bukti yang diunggah kasir, dan
  kolom jumlah diterima dikosongkan supaya diisi dari uang yang
  benar-benar dihitung
- Perbaikan bug dan penyempurnaan tampilan

## 2.40.0

- Akses Menu (UAM) di KaataGo Admin: menu yang muncul dan yang boleh
  diubah kini diatur per merchant dan per peran — Tidak Ada, Lihat, atau
  Lihat & Ubah. Merchant yang belum diatur tidak berubah sama sekali
- Kelompok menu yang seluruh isinya dicabut ikut hilang, bukan
  meninggalkan pintu menuju halaman kosong
- Layar Pelanggan kini menampilkan rincian pesanan untuk semua cara
  bayar: tunai menampilkan ringkasan dan totalnya, QRIS Statis
  menampilkan QR merchant untuk dipindai, dan transfer menampilkan
  rekening tujuannya
- Kasir hanya melihat shift dan selisih atas namanya sendiri; shift orang
  lain tidak lagi terbaca dari perangkatnya
- Laci yang sedang dipegang orang lain terbaca sebagai aturan di kartu
  shift, bukan sebagai galat setelah tombol Buka Shift ditekan
- Tutup Buku kini bisa diakses Admin
- Terima Cash Pickup untuk Finance dan Owner: uang yang dijemput petugas
  singgah di GL Cash Pickup sampai serah terimanya selesai, lalu masuk ke
  GL Saldo Cash Perusahaan. Nomor segel, jumlah yang diterima, nama
  petugas, dan bukti terimanya dicatat
- Nomor rekening di dialog Setor Bank bisa disalin sekali ketuk
- Rekening merchant tidak lagi tampil dua kali di Info Pembayaran dan
  Pengaturan Pembayaran; semuanya membaca daftar Rekening Perusahaan
- Pesanan yang belum dibayar hangus setelah 10 menit, bukan 30 — stok
  yang dipesan kembali bisa dijual jauh lebih cepat
- Perbaikan bug dan penyempurnaan tampilan

## 2.39.0

- Owner dan Finance kini benar-benar bisa menambah rekening perusahaan;
  sebelumnya penyimpanannya ditolak dan hanya berhasil untuk Super Admin
- Nomor rekening yang sudah terdaftar dikenali dan dipakai ulang, bukan
  ditolak sebagai duplikat tanpa penjelasan
- Saldo & Pengeluaran untuk Kasir dan Admin kini menampilkan hari ini
  saja. Saldo Cash dan sisa Petty Cash tetap dihitung utuh — keduanya
  uang yang sedang dipegang, dan isinya tidak ikut berganti hari
- Perbaikan bug dan penyempurnaan tampilan

## 2.38.0

- Tutup buku harian: satu hari dikunci angkanya setelah diperiksa, dan
  koreksi yang datang belakangan terlihat sebagai selisih, bukan
  diam-diam mengubah angka yang sudah ditandatangani
- Rekonsiliasi mutasi bank: setoran dan pembayaran yang belum punya
  pasangan di rekening ditampilkan sendiri, dan bisa dicocokkan atau
  dilepas lagi kalau keliru
- Rekening perusahaan jadi data tersendiri — satu rekening bisa dipakai
  beberapa resto, dan nama banknya dipilih dari daftar, bukan diketik
- Setor bank kini dimulai dari nomor rekening; nama pemilik dan banknya
  mengikuti sendiri, dan bukti transfernya wajib dilampirkan
- Cash Pickup: nominal, catatan, nama yang menjemput, bukti, dan nomor
  seal kalau ada
- Penagihan langganan bisa diatur per merchant dari KaataGo Admin —
  Virtual Account atau transfer ke rekening KaataGo, yang nomornya
  tampil dan bisa disalin saat merchant membayar
- Pengingat tagihan lewat WhatsApp dan surel kini menyebut nominalnya
  berikut nomor VA atau nomor rekening tujuannya
- Bukti pembayaran tagihan wajib diunggah sebelum tagihannya diperiksa
- Perbaikan bug dan penyempurnaan tampilan

## 2.37.0

- QRIS Statis kini bisa dipilih juga saat melunasi pesanan di Pending
  Payment, bukan hanya di kasir
- Nama merchant, rekening, dan info pembayaran lain diambil dari data
  merchantnya — perangkat baru tidak lagi menampilkan "Toko Kamu" di
  layar QRIS dan Transfer
- Perbaikan bug dan penyempurnaan tampilan

## 2.36.0

- Metode pembayaran kini bisa dipilih merchant di Info Pembayaran —
  Tunai, QRIS Dinamis, QRIS Statis, dan Transfer. Yang dimatikan tidak
  lagi ditawarkan, baik di kasir maupun di HP pelanggan
- QRIS Statis: unggah QR cetak milik merchant sendiri, dan kasir
  menunjukkannya ke pelanggan. Gambarnya diperiksa dulu — yang bukan
  QRIS ditolak, dan nama merchant di dalamnya ditunjukkan sebelum
  dipasang
- Pesanan pelanggan yang memilih QRIS Statis masuk ke Pending Payment
  dan dilunasi di kasir, sama seperti tunai — QR statis tidak membawa
  nominal, jadi jumlahnya perlu dicocokkan
- QRIS lama kini bernama QRIS Dinamis, dan punya akun GL sendiri
  terpisah dari QRIS Statis. Yang statis tidak pernah masuk hitungan
  pencairan gateway karena uangnya langsung ke rekening merchant
- Kotak pencarian di List Merchant, Kelola Karyawan, dan kedua tab
  Billing
- Tab Tagihan dikelompokkan per merchant; yang punya tagihan menunggu
  diperiksa berada di atas
- Perbaikan bug dan penyempurnaan tampilan

## 2.35.0

- Email merchant kini bisa diisi Owner dan Admin lewat Info Merchant,
  tidak lagi hanya oleh KaataGo Admin
- Nomor HP wajib juga di Info Merchant, sama seperti di sisi KaataGo
  Admin
- List Merchant dirapikan: nama, alamat, dan ikon WhatsApp saja
- Perbaikan bug dan penyempurnaan tampilan

## 2.34.0

- Owner dan Admin merchant kini bisa menambah, mengubah, dan
  menonaktifkan karyawan sendiri — terbatas pada merchant yang dipetakan
  ke mereka, dan tidak bisa mengangkat KaataGo Admin
- Kelola Produk punya kotak pencarian dan dikelompokkan per kategori
- Ukuran foto di daftar menu kini seragam, tidak lagi ikut memendek pada
  menu yang keterangannya lebih panjang
- Nomor HP jadi wajib di Info Merchant — dipakai KaataGo untuk
  menghubungi merchant soal tagihan dan kendala
- Analisa Pasar: merchant yang belum ada penghasilan bisa langsung
  dihubungi lewat WhatsApp
- Tagihan yang belum jatuh tempo otomatis dibatalkan kalau tanggal
  tagihnya diubah, jadi nomornya tidak menggantung terbuka. Tunggakan
  yang sudah lewat jatuh tempo tidak ikut dibatalkan
- Topping yang dipilih kini terlihat di keranjang, lembar varian, dan
  checkout — bukan cuma ikut terhitung di harganya
- Perbaikan bug dan penyempurnaan tampilan

## 2.33.0

- KaataGo Admin bisa menghubungi merchant lewat WhatsApp langsung dari
  List Merchant — tombolnya muncul kalau nomornya sudah diisi
- Email merchant kini bisa disimpan dan tampil di List Merchant, di
  sebelah nomor HP-nya
- Tagihan langganan yang belum dibayar bisa dikirim ke merchant lewat
  WhatsApp atau email, lengkap dengan nama resto, periode, nominal, dan
  jatuh temponya
- Pemindahan foto menu kini menampilkan kemajuannya sambil berjalan,
  berikut notifikasi seperti unduhan pembaruan — jadi tidak perlu
  ditunggui di layar
- Perbaikan bug dan penyempurnaan tampilan

## 2.32.0

- Pesanan QRIS yang tidak dibayar dalam 30 menit kini ikut dibatalkan
  sendiri, sama seperti pesanan bayar-di-kasir. Stoknya kembali bisa
  dijual
- Pelanggan diberi tahu sisa waktunya di layar pembayaran — baik QRIS
  maupun bayar di kasir — berikut keterangan bahwa pesanannya akan
  dibatalkan kalau lewat
- Pembayaran yang terlanjur masuk setelah pesanannya hangus tidak lagi
  hilang begitu saja; pesanannya dibangkitkan kembali jadi lunas
- Perbaikan bug dan penyempurnaan tampilan

## 2.31.0

- Melampirkan foto kini jalan juga dari konsol web — bukti setoran, nota
  pengeluaran, banner promo dan voucher, foto pengaduan dan chat
  Support, gambar pengumuman, ulasan merchant, bukti bayar tagihan, dan
  foto menu. Sebelumnya semuanya hanya bisa dari HP
- Perbaikan bug dan penyempurnaan tampilan

## 2.30.0

- Buka dan tutup shift kini dibandingkan dengan Saldo Cash merchant,
  bukan lagi dengan tutup shift sebelumnya. Angka yang dipakai sama
  persis dengan yang tampil di Saldo & Pengeluaran
- Modal awal yang diketik tidak lagi jadi dasar perhitungan shift-shift
  berikutnya, jadi satu salah ketik tidak lagi terbawa terus
- Angka yang seharusnya tetap tidak ditampilkan sebelum kasir selesai
  menghitung, dan masih bisa diperbaiki sebelum shift disimpan
- Perbaikan bug dan penyempurnaan tampilan

## 2.29.0

- Stok sekarang benar-benar menahan pesanan: kalau sisa satu dan dua
  orang memesan bersamaan, yang tercepat berhasil dan yang lain ditolak
  dengan menyebut nama barangnya. Produk yang stoknya menyentuh nol
  otomatis ditandai habis
- Produk yang stoknya tidak diisi tidak terpengaruh sama sekali dan
  tidak pernah ditolak
- Pesanan yang dibatalkan atau hangus mengembalikan stoknya
- Aplikasi jadi jauh lebih ringan dibuka: layar Pesanan Masuk, dapur,
  dan notifikasi tidak lagi mengunduh seluruh riwayat pesanan merchant
  tiap kali dibuka
- Riwayat Kasir kini dimuat bertahap dengan tombol "Muat transaksi
  lebih lama" — tidak ada transaksi yang hilang, hanya diambil saat
  diminta
- Foto menu pindah ke penyimpanan berkas, lewat tombol baru
  "Pindahkan foto menu" di Kelola Produk. Menu jadi lebih cepat terbuka
  buat pelanggan
- Perbaikan bug dan penyempurnaan tampilan

## 2.28.0

- Unduhan pembaruan kini berjalan di layanan latar: ia terus jalan saat
  layar dikunci atau kamu pindah ke aplikasi lain, dan aplikasi yang
  dibuka lagi menyambung kemajuannya
- Tombol Jeda kembali ada, dan sekarang benar-benar melanjutkan dari
  byte terakhir alih-alih mengulang dari nol
- Notifikasi unduhan bisa diketuk untuk langsung membuka layar pemasang
  begitu berkasnya selesai
- Perbaikan bug dan penyempurnaan tampilan

## 2.27.0

- Unduhan pembaruan sekarang berjalan terus meskipun aplikasinya
  ditutup atau HP-nya dikunci, dan menyambung sendiri saat sinyal putus
  lalu kembali. Kemajuannya terlihat di notifikasi, dan mengetuknya
  membuka layar pemasang
- Tombol Jeda tidak lagi ada di Android: unduhannya kini dipegang
  sistem, yang tidak menyediakan cara menjeda — tapi juga tidak lagi
  menghanguskan unduhan saat kamu berpindah aplikasi
- Tunai di Laci di Setor Saldo Cash kini memakai perhitungan yang sama
  persis dengan Saldo Cash, termasuk selisih shift kasir. Sebelumnya
  kedua layar bisa menampilkan angka berbeda
- Perbaikan bug dan penyempurnaan tampilan

## 2.26.0

- Kasir yang masih punya selisih kurang belum bisa membuka shift baru
  sebelum melunasinya — alasannya tertulis di kartu Shift Kasir, bukan
  muncul sebagai galat setelah tombolnya ditekan
- Selisih lebih tidak menahan siapa pun; uangnya ada di laci dan yang
  menelusurinya Finance
- Membuka shift sekarang khusus Kasir, Admin, dan Owner. Finance tetap
  membaca riwayat dan menutup selisih, tapi tidak lagi memegang laci
- Perbaikan bug dan penyempurnaan tampilan

## 2.25.0

- Selisih lebih saat tutup shift kini jadi pekerjaan yang bisa
  diselesaikan, bukan cuma angka yang lewat — Owner dan Finance memilih
  "penjualannya sudah diinput" atau "akui pendapatan lain-lain"
- Uang kelebihan di laci ikut dihitung Saldo Cash, supaya angkanya sama
  dengan yang benar-benar bisa dihitung tangan
- Bayar selisih kurang bisa tunai atau transfer — yang transfer masuk
  ke Saldo Non Cash, bukan kembali ke laci
- Setoran tunai sekarang terlihat di Saldo Non Cash, jadi Saldo Cash
  dan Non Cash berjumlah sama dengan Penghasilan
- Akun baru GL Pendapatan Lain-lain di Mapping GL Account
- Perbaikan bug dan penyempurnaan tampilan

## 2.24.0

- QR Meja untuk banyak meja sekaligus bisa dimulai dari nomor berapa
  pun, bukan selalu dari 1 — berguna saat menambah meja di lantai dua
- Perbaikan bug dan penyempurnaan tampilan

## 2.23.0

- Tombol lokasi merchant langsung membuka aplikasi peta di HP, tidak
  lagi lewat halaman peramban yang sering terbuka kosong
- Perbaikan bug dan penyempurnaan tampilan

## 2.22.0

- Alamat email karyawan boleh sampai 40 karakter — yang panjang tidak
  lagi ditolak saat didaftarkan di Kelola Karyawan
- Perbaikan bug dan penyempurnaan tampilan

## 2.21.0

- QR meja sekarang berisi tautan, jadi pelanggan bisa memindainya
  dengan kamera bawaan HP dan langsung memesan lewat web — tanpa
  memasang aplikasi. Cetak ulang QR mejamu dari menu QR Meja — yang
  lama tetap bisa dipindai dari dalam aplikasi, tapi tidak membuka web
- Konsol web KaataGo untuk Owner, Admin, Finance, dan KaataGo Admin:
  menunya di sidebar kiri, dibuka dari peramban di PC
- Kelola Produk dan Kategori tampil sebagai kartu, seperti Level
- Tombol Batal di dialog Top Up Saldo, hapus voucher, kirim bukti
  bayar, dan kelola karyawan pindah ke bawah tombol utamanya
- Tombol Simpan di Saldo & Pengeluaran memakai warna yang sama dengan
  tombol simpan lainnya
- Keterangan di Kirim Pengumuman dan Banner Promo terbaca di tema gelap
- Di tablet, popup tidak lagi melebar hampir selebar layar
- Perbaikan bug dan penyempurnaan tampilan

## 2.20.0

- Pesanan yang dibatalkan atau hangus tidak lagi menampilkan struk —
  tidak ada pembayaran yang bisa dibuktikan di sana
- Perbaikan bug dan penyempurnaan tampilan

## 2.19.0

- Notifikasi KaataGo Support kini muncul juga saat aplikasinya sedang
  dibuka — kecuali untuk percakapan yang sedang kamu baca
- Penanda pesan baru dipisah: chat punya angkanya sendiri, pengaduan
  punya angkanya sendiri
- Notifikasi chat tidak lagi berjudul "pengaduan"
- Perbaikan bug dan penyempurnaan tampilan

## 2.18.0

- Chat KaataGo Admin dipisah tegas dari pengaduan — tanpa status, tanpa
  penutupan otomatis, dan punya tabnya sendiri di sisi KaataGo Admin
- Penanda unduhan pembaruan bisa diketuk lagi, dan popupnya punya Jeda,
  Batalkan, dan Tutup
- Unduhan yang dijeda dilanjutkan dari titik terakhir, bukan diulang
  dari nol
- Perbaikan bug dan penyempurnaan tampilan

## 2.17.0

- Pengaduan dan chat baru langsung dibalas sapaan, supaya jelas
  pesannya sampai dan sedang menunggu giliran
- Percakapan KaataGo Support urut seperti aplikasi chat pada umumnya —
  yang terbaru di paling bawah
- Perbaikan bug dan penyempurnaan tampilan

## 2.16.0

- Chat KaataGo Admin: pilihan baru di KaataGo Support untuk sekadar
  bertanya, tanpa harus membuat pengaduan
- Balasan KaataGo Admin menyebut nama penjawabnya
- KaataGo Admin bisa melihat pengaduan ini datang dari pelanggan atau
  dari merchant mana
- Tombol KaataGo Support jadi lebih kecil dan tidak lagi menutupi menu
- Perbaikan bug dan penyempurnaan tampilan

## 2.15.0

- KaataGo Support: tombol mengambang untuk mengadu langsung ke KaataGo,
  lengkap dengan tiket, status, dan percakapannya
- Status pengaduan Open, On Progress, Confirm Customer, dan Close —
  pengadu bisa menutup sendiri kalau masalahnya sudah selesai
- Pengaduan yang menunggu tanggapan lebih dari 24 jam ditutup sendiri
- Menu Customer Service untuk KaataGo Admin, berisi seluruh percakapan
  yang masuk
- Notifikasi saat pengaduan dibalas atau statusnya bergerak, dan diketuk
  langsung membuka percakapannya
- Perbaikan bug dan penyempurnaan tampilan

## 2.14.0

- Modal awal saat buka shift ikut diperiksa — kalau tidak cocok dengan
  yang ditinggalkan shift sebelumnya, nominalnya masih bisa diperbaiki
- Shift yang selisihnya sudah dibayar berbunyi "Pas", lengkap dengan
  rincian nominal, selisih, dan siapa yang membayarnya
- GL Selisih Kasir bisa dipetakan sendiri di Mapping GL Account
- Tombol simpan banner promo tidak lagi berputar selamanya saat
  tanggalnya ditolak
- Jarak tombol Shift Kasir di beranda Owner disamakan dengan lainnya

## 2.13.0

- Laporan Penjualan untuk Owner dan Admin: menu terlaris, menu yang
  tidak laku sama sekali, jam ramai, dan ringkasan omzetnya
- Selisih shift kasir sekarang masuk pembukuan lewat GL Selisih Kasir,
  dan jadi tagihan terbuka sampai dilunasi
- Menu Bayar Selisih untuk Owner, Finance, dan Admin — kasir bisa
  melihat tagihannya sendiri, tapi tidak menutupnya
- Saldo Cash ikut dikurangi selisih yang belum dibayar, supaya angkanya
  sama dengan uang yang benar-benar bisa dihitung tangan
- Alamat surel KaataGo ada di Tentang KaataGo dan di landing page

## 2.12.0

- Menu yang dipesan lagi bisa dinilai lagi — penilaian menempel pada
  pesanannya, bukan pada menunya
- Ajakan menilai hilang setelah seluruh menu di pesanan itu dinilai
- Bintang menu langsung muncul di kartu menu setelah dinilai
- Tombol Batal di semua dialog tidak lagi memunculkan pesan galat
- Saat menutup shift, selisihnya ditunjukkan lebih dulu dan nominalnya
  masih bisa diperbaiki sebelum disimpan

## 2.11.0

- Foto menu tidak lagi hilang setelah pesanan masuk
- Satu menu bisa didiskon di beberapa bagian sekaligus — centang topping
  dan tambahan ukuran mana saja yang ikut dipotong
- Pilihan baru "Harga menu utama": memotong harga menunya saja, tanpa
  ikut memotong topping yang ditambahkan pemesan
- Menu berlabel DISKON, saat diketuk, menjelaskan promonya — berapa
  potongannya, syaratnya, dan menu apa saja yang harus dibeli bersama
- Shift Kasir naik ke halaman utama, tidak lagi di dalam grup Keuangan

## 2.10.0

- Menu bisa diberi label BARU, TERLARIS, dan REKOMENDASI lewat Kelola
  Produk — labelnya tampil di layar kasir maupun di HP pelanggan
- Label DISKON muncul sendiri selama promonya berjalan, dan hilang
  sendiri saat promonya habis
- Pelanggan bisa menilai tiap menu yang pernah dipesannya, lewat tombol
  Nilai Menu di Riwayat Saya
- Bintang dan angka terjual tiap menu tampil di kartu menunya
- Ulasan menu bisa dibaca di Info Merchant, dikelompokkan per menu
- Menu baru Shift Kasir: buka shift dengan modal awal laci, tutup shift
  dengan menghitung uangnya, dan selisihnya langsung ketahuan hari itu
- Formulir Diskon Baru ditata ulang — daftar menu pindah ke halaman
  sendiri yang bisa dicari
- Nama merchant di kartu QR meja tidak lagi samar di mode gelap

## 2.9.4

- Voucher, diskon langganan, dan Voucher Saya dipisah antara yang masih
  berlaku dan yang sudah lewat
- Fasilitas merchant tampil sampai tepi kartu, sisanya di balik "+N"
- Merchant yang tutup tidak lagi muncul di saran terdekat
- Foto ulasan bisa dilihat selayar penuh
- Logo KaataGo di invoice langganan
- KaataGo tidak lagi muncul dua kali di Recent Apps

## 2.9.3

- Bintang merchant muncul langsung di daftar pilih merchant
- Fasilitas ditampilkan menyamping — tiga terlihat, sisanya di balik
  "+N" yang bisa diketuk

## 2.9.2

- Pesanan yang dibatalkan tidak lagi berstatus "Sedang Dimasak" atau
  "Menunggu Diproses", termasuk di Riwayat Pesanan

## 2.9.1

- Foto di ulasan bisa diketuk untuk dilihat selayar penuh
- Layar pelanggan menampilkan logo merchant dan tanda powered by KaataGo

## 2.9.0

- Kasih ulasan untuk merchant: bintang, komentar, dan foto — muncul di
  daftar pilih merchant dan di halaman Info Merchant
- Info Merchant baru: alamat, nomor telepon, fasilitas, jam buka, dan
  apa kata pelanggan lain
- Jam buka per hari, diatur merchant sendiri — yang sedang tutup
  ditandai dan turun ke bawah daftar
- Sejam sesudah bayar, KaataGo mengajak kamu menilai tempatnya
- Merchant bisa membaca seluruh penilaian yang masuk

## 2.8.1

- Jarak tombol Keluar di menu utama disamakan dengan tombol lainnya

## 2.8.0

- Kata "resto" diganti "merchant" — KaataGo tidak lagi hanya untuk
  rumah makan
- Nomor pesanan harian di tiap merchant, mulai dari 1 tiap hari — muncul
  sejak pesanan dibuat, bahkan saat pembayarannya masih menunggu
- Cari menu di halaman pesan, untuk kasir maupun pelanggan
- Fasilitas merchant (AC, Smoking Area, Live Music, dan lainnya) tampil
  saat pelanggan memilih tempat
- Halaman FAQ dan tombol chat langsung ke KaataGo Admin di Tentang
  KaataGo
- Peran Super Admin kini bernama KaataGo Admin
- Layar Pelanggan: buka KaataGo di perangkat kedua yang menghadap
  pelanggan, QR dan totalnya tampil di sana
- Notifikasi yang diketuk langsung membuka halaman yang dimaksud
- Menu tidak lagi berkedip, dan kategori yang dilipat tidak membuka
  sendiri
- Banner promo mengikuti ukuran gambarnya, tanpa pita di tepinya
- Banner yang masa berlakunya habis berhenti tampil ke pelanggan, tapi
  tetap ada di pengelolanya untuk dihapus sendiri

## 2.7.0

- Super Admin dan Owner yang belum memilih cabang kini menerima
  notifikasi
- Pengumuman untuk pelanggan tidak lagi membangunkan karyawan, dan
  sebaliknya

## 2.6.3

- Menu pelanggan tidak lagi memuat selamanya sesudah ditutup dan dibuka
  lagi

## 2.6.0

- Keranjang tampil sebagai panel di samping menu pada tablet
- Popup menu tidak lagi menutupi keranjang
- Halaman pembayaran bisa digulir penuh di layar pendek
- Tagihan langganan bisa diunduh sebagai invoice PDF
