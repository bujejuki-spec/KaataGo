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

## Langkah 2 — Siapkan peran dan skema yang diharapkan Supabase

Stack Supabase menganggap peran dan skema tertentu sudah ada. Di
Supabase Cloud itu dibuatkan saat proyeknya lahir; di Aiven tidak ada
yang membuatkannya.

Jalankan `supabase/aiven_bootstrap_roles.sql` sebagai `avnadmin`
**sebelum** menyalakan kontainer apa pun. Ia membuat peran `anon`,
`authenticated`, `service_role`, `authenticator`, dan dua pemilik skema
yang dipakai GoTrue serta Storage.

> Belum diuji terhadap Aiven. Berkas itu dirakit dari skrip bootstrap
> Supabase, dan beberapa pernyataannya mungkin ditolak karena butuh hak
> yang tidak dipegang `avnadmin`. Jalankan, lalu kabari galatnya —
> perbaikannya biasanya mengganti pemilik objek, bukan membongkar
> seluruh berkasnya.

---

## Langkah 3 — Nyalakan stack Supabase, arahkan ke Aiven

```bash
git clone --depth 1 https://github.com/supabase/supabase
cd supabase/docker
cp .env.example .env
```

Di `.env`, arahkan ke Aiven dan **matikan kontainer databasenya**:

```
POSTGRES_HOST=NAMA-PROYEK.aivencloud.com
POSTGRES_PORT=PORT
POSTGRES_DB=defaultdb
POSTGRES_PASSWORD=PASSWORD-AVNADMIN
```

Lalu buang layanan `db` dari `docker-compose.yml`, berikut setiap
`depends_on` yang menyebutnya. Dibiarkan, ia menyalakan Postgres lokal
dan separuh stack-nya menunjuk ke sana — gejalanya membingungkan:
sebagian data ada, sebagian hilang, tergantung komponen mana yang
menjawab.

Hal lain yang wajib diganti di `.env` sebelum jalan:

| Kunci | Kenapa |
|---|---|
| `JWT_SECRET` | Nilai contohnya publik. Dibiarkan, siapa pun bisa menerbitkan token sebagai siapa pun |
| `ANON_KEY`, `SERVICE_ROLE_KEY` | Harus diterbitkan ulang dari `JWT_SECRET` yang baru |
| `DASHBOARD_PASSWORD` | Sama alasannya |

Sambungan Aiven mewajibkan TLS. Kalau ada komponen yang gagal
menyambung, tambahkan `?sslmode=require` pada URL databasenya.

```bash
docker compose up -d
```

---

## Langkah 4 — Pasang skema KaataGo

Urutannya penting, dan berkas yang dipakai **bukan** `DDL-AIVEN.sql`.

Berkas itu dibuat untuk Postgres polos: seluruh RLS, fungsi, dan
pemicunya dibuang karena menyebut `auth.jwt()`. Dengan self-host,
`auth` ada — dan membuang RLS berarti membuang satu-satunya hal yang
menahan satu merchant membaca data merchant lain.

Jalankan, berurutan, lewat SQL client apa pun yang tersambung ke Aiven:

```bash
psql "$AIVEN_URL" -f supabase/JALANKAN-INI.sql
```

```bash
psql "$AIVEN_URL" -f supabase/seed_awal.sql
```

`JALANKAN-INI.sql` sudah memuat `resto_uuid_employee_resto.sql` di
bagian terakhirnya. Di database yang masih kosong, migrasi itu tidak
menghapus apa pun — ia hanya mengubah bentuk tabel yang baru saja
dibuat.

Ganti dulu blok PENGATURAN di `seed_awal.sql`: email KaataGo Admin dan
Owner merchant pertama. Tanpa itu tidak ada satu pun akun yang bisa
masuk sebagai karyawan.

Jangan jalankan apa pun dari `supabase/arsip/`. Isinya bundel rilis
lama yang membawa salinan fungsi versi lama — menjalankannya
mengembalikan fungsi itu ke bentuk sebelumnya, tanpa satu pun galat.

---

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
