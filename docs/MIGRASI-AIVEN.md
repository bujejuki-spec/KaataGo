# Memindahkan KaataGo ke Aiven PostgreSQL

Jalur yang dipilih: **self-host stack Supabase**, menunjuk ke Postgres di
Aiven. Strukturnya saja yang pindah — data merchantnya mulai dari
kosong.

Dipilih karena aplikasinya nyaris tidak berubah. Ia bicara ke database
lewat 206 panggilan tabel, 68 RPC, 19 stream, dan 20 panggilan login —
semuanya lewat pustaka Supabase. Selama PostgREST, GoTrue, dan Realtime
tetap ada di depan databasenya, yang perlu diganti cuma alamat dan
kuncinya. Dan yang lebih penting: **RLS tetap bekerja**, jadi yang
menahan satu merchant membaca data merchant lain tidak ikut hilang.

---

## Sebelum mulai: yang tidak akan ikut pindah

Dua hal di skema ini terikat pada Supabase Cloud, bukan pada Postgres.
Keduanya harus diputuskan sebelum pindah, bukan ditemukan sesudahnya.

### 1. `pg_net` tidak ada di Aiven

Ekstensi ini buatan Supabase. Di skema KaataGo ia dipakai dua tempat:

| Berkas | Yang dikerjakan |
|---|---|
| `push_trigger_pg_net.sql` | Memanggil Edge Function pengirim push, tiap kali ada baris notifikasi baru |
| `voucher_payouts.sql` | Memanggil endpoint pencairan voucher |

Tanpa `pg_net`, keduanya gagal diam-diam: pemicunya tetap jalan,
panggilannya tidak pernah terkirim, dan tidak ada galat yang muncul di
mana pun. **Push notification berhenti bekerja tanpa ada yang tahu.**

Gantinya ada dua, pilih satu:

- **Pindahkan panggilannya ke sisi aplikasi.** Yang menulis baris
  notifikasi juga yang memanggil pengirimnya. Pemicunya dibuang.
- **Jalankan pekerja kecil** yang membaca tabel notifikasi secara
  berkala lalu mengirimkannya. Pemicunya diganti antrean.

Yang pertama lebih sederhana dan cukup untuk beban sekarang.

### 2. Edge Function tidak ikut

Enam pemanggilan Edge Function di kode, termasuk `publish-release` yang
dipakai `scripts/release.sh` untuk mengumumkan versi baru. Self-host
Supabase bisa menjalankan Edge Runtime, tapi itu komponen tersendiri
yang harus ikut dipasang — atau fungsinya dipindahkan ke server biasa.

### 3. Storage

Tujuh pemakaian. Self-host Supabase menyediakan Storage API, tapi
berkasnya butuh tempat sendiri (disk server atau S3) — Aiven hanya
menyimpan databasenya.

---

## Langkah 0 — Perkakas

```bash
brew install libpq && brew link --force libpq
```

```bash
scripts/migrasi_aiven.sh periksa
```

Perintah kedua memeriksa `pg_dump`, `psql`, kedua sambungan, dan
ekstensi yang aktif di Aiven — sebelum apa pun ditulis. Ia tidak
menyentuh database mana pun.

Sambungannya dioper lewat variabel lingkungan, bukan ditulis di berkas:

```bash
export SUMBER='postgresql://postgres.xxx:SANDI@…pooler.supabase.com:5432/postgres'
```

```bash
export TUJUAN='postgres://avnadmin:SANDI@…aivencloud.com:PORT/defaultdb?sslmode=require'
```

## Langkah 1 — Siapkan Postgres di Aiven

Buat layanan PostgreSQL (versi 15 ke atas), lalu catat URI
sambungannya. Bentuknya:

```
postgres://avnadmin:PASSWORD@NAMA-PROYEK.aivencloud.com:PORT/defaultdb?sslmode=require
```

Aiven **tidak memberi akses superuser**. `avnadmin` punya hampir semua
hak, tapi tidak semuanya — dan di situlah sebagian skrip bawaan Supabase
tersandung. Langkah 2 mengatasinya.

Aktifkan ekstensi yang dibutuhkan dari konsol Aiven atau lewat SQL:

```sql
create extension if not exists pgcrypto;
create extension if not exists pg_cron;
```

`pg_cron` dipakai satu pekerjaan terjadwal (`supabase/cron.sql`). Di
Aiven ia hanya bisa dipasang di database `defaultdb`.

---

## Langkah 2 — Peran yang diharapkan stack Supabase

Ganti dulu ketiga kata sandi di blok PENGATURAN, lalu:

```bash
psql "$TUJUAN" -f supabase/aiven_bootstrap_roles.sql
```

Pakai nilai yang sama persis di `.env` stack-nya nanti. Beda satu huruf
berarti komponen yang memakainya diam-diam tidak pernah bisa masuk.

## Langkah 3 — Pindahkan skema dan datanya

```bash
scripts/migrasi_aiven.sh ambil
```

Menyalin ke `migrasi-aiven/` di repo ini — yang sudah masuk
`.gitignore`, karena isinya seluruh data merchant apa adanya: pesanan,
bukti bayar base64, kunci gateway, token perangkat. Git menyimpan tiap
versi berkas selamanya, jadi satu commit yang tidak sengaja tidak bisa
ditarik kembali.

Tambahkan `--tanpa-data` kalau mau mulai dari kosong.

Periksa isinya, lalu:

```bash
scripts/migrasi_aiven.sh pulihkan
```

```bash
scripts/migrasi_aiven.sh bandingkan
```

Perintah terakhir menghitung baris tiap tabel di kedua sisi dan
berhenti dengan galat kalau ada yang tidak cocok. Jangan alihkan
aplikasinya sebelum perintah ini lolos — selisih satu tabel berarti ada
yang tidak terbawa, dan yang paling sering tidak terbawa adalah yang
paling jarang dibuka orang: jurnal, rekonsiliasi, riwayat shift.

## Langkah 4 — Yang tidak terbawa oleh dump

Salinan di Langkah 3 membawa skema `public` seutuhnya — 63 tabel, 163
fungsi, seluruh kebijakan RLS. Yang **tidak** ikut, dan harus diurus
sendiri:

**Pemicu yang memanggil `pg_net`.** Ekstensinya tidak ada di Aiven,
jadi fungsinya gagal dibuat atau terpasang tapi melempar saat
dijalankan. Dua tempat: pemicu push notification dan pencairan voucher.
Buang pemicunya, pindahkan panggilannya ke sisi aplikasi.

```sql
drop trigger if exists trg_push_on_notification on notifications;
```

**Objek storage.** Yang terbawa cuma metadatanya. Berkasnya dipindah
terpisah — untuk KaataGo ini kecil, karena sebagian besar gambar
tersimpan sebagai base64 di dalam tabel, bukan di Storage.

**Edge Function.** `publish-release` yang dipakai `scripts/release.sh`
harus di-deploy ke Edge Runtime yang kamu jalankan sendiri, atau
dipindahkan jadi endpoint biasa.

**Jangan jalankan `supabase/JALANKAN-INI.sql`.** Bundel itu untuk
memasang skema dari nol. Dijalankan di atas skema yang baru saja
dipulihkan, ia menyatakan ulang 163 fungsi dengan versi yang mungkin
lebih lama daripada yang sudah ada — dan tidak ada galat yang
memberitahukannya.

## Langkah 5 — Arahkan aplikasinya

Di `lib/supabase_config.dart`:

```dart
static const url = 'https://alamat-stack-mu';   // bukan *.supabase.co lagi
static const anonKey = 'ANON_KEY dari .env';
```

`googleWebClientId` tetap sama — ia milik Google, bukan Supabase. Tapi
GoTrue yang baru harus diberi tahu sendiri soal penyedia Google:
Client ID dan Client Secret dipasang di `.env` stack-nya
(`GOTRUE_EXTERNAL_GOOGLE_*`), dan **alamat callback yang baru harus
didaftarkan di Google Cloud Console**. Dilewati, loginnya gagal dengan
pesan `redirect_uri_mismatch` yang tidak menyebut sebabnya.

---

## Langkah 6 — Periksa sebelum dipakai sungguhan

Diperiksa satu per satu, bukan "aplikasinya kebuka berarti beres".
Sebagian besar yang rusak di migrasi seperti ini rusak diam-diam.

- [ ] Login Google tembus, dan perannya terbaca (bukan jatuh ke layar pelanggan)
- [ ] **RLS menahan**: masuk sebagai karyawan merchant A, pastikan daftar produk/pesanan merchant B tidak terbaca. Ini yang paling penting dan paling mudah terlewat
- [ ] Buat pesanan, bayar, cetak struk
- [ ] Layar yang memakai stream ikut berubah tanpa pindah menu (Pending Payment, Kotak Masuk)
- [ ] 68 RPC: buka Laporan Penjualan, Total Saldo, Tutup Buku, Shift Kasir
- [ ] Merchant baru lahir lengkap — level menu, akun GL, baris langganan terisi sendiri oleh pemicunya
- [ ] Push notification — **akan gagal** sampai `pg_net` diganti (lihat bagian atas)

---

## Yang belum diuji

Seluruh runbook ini dirakit dari membaca skema dan dokumentasi, bukan
dari menjalankannya. Tidak ada `psql` maupun layanan Aiven di mesin
tempat berkas ini ditulis, jadi tidak satu pun perintah di atas pernah
dieksekusi.

Yang paling mungkin tersandung, berurut dari yang paling mungkin:

1. Peran dan kepemilikan skema di Langkah 2 — Aiven tidak memberi
   superuser, dan skrip bootstrap Supabase menganggapnya ada
2. Komponen stack yang gagal menyambung karena TLS
3. `pg_net` — ini bukan kemungkinan, ini kepastian
