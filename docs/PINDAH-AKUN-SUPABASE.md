# Memindahkan KaataGo ke akun Supabase lain

Akun sekarang sedang dalam masa tenggang (grace) karena egress melewati
kuota tier gratis. Dokumen ini memindahkan seluruh proyeknya ke akun
Supabase baru.

---

## Baca ini dulu — urutannya berubah

### Egress-nya sudah ketemu sebabnya, dan sudah diperbaiki

Diukur langsung terhadap proyekmu:

| | |
|---|---|
| Satu muat daftar menu, `select=*` | **1,37 MB** |
| Tanpa kolom foto | **22,8 KB** |

Enam puluh kali lipat. Dan itu dibayar ulang tiap kali kasir membuka
layar, tiap pelanggan memindai QR, dan **tiap kali stok berubah** —
karena aliran realtime mengirim ulang baris produknya, lengkap dengan
fotonya, ke setiap perangkat pelanggan yang sedang membuka menu.

Sebabnya: foto sudah dipindahkan ke tabel `product_photos`, tapi
pemindahannya baru jalan **4 dari 33**. Sisanya masih di kolom lama
`products.photo_base64`, dan kolom itu ikut terkirim di setiap query —
meski tidak dipakai menggambar apa pun.

Perbaikannya ada di branch `cache-foto-menu`:

- Query produk menyebut kolomnya satu per satu, tanpa `photo_base64`
- Foto diambil dari `product_photos`, dan hanya yang `updated_at`-nya
  berubah — sisanya dari salinan di perangkat (sqflite), jadi membuka
  aplikasi berikutnya tidak mengunduh apa pun
- `supabase/foto_menu_pindah_tuntas.sql` memindahkan 29 foto yang
  tertinggal

### Karena itu: perbaiki dulu, baru pindah akun

Pindah akun memberi kuota 5 GB yang segar, tapi **tanpa perbaikan di
atas akun barunya masuk grace lagi dalam hitungan minggu** — sumber
pemborosannya ikut pindah.

Urutan yang benar:

1. Jalankan `supabase/foto_menu_pindah_tuntas.sql` di proyek **lama**
2. Rilis aplikasi dari branch `cache-foto-menu`
3. **Tunggu beberapa hari, lihat grafik egress di dashboard**
4. Kalau turun di bawah kuota — **kamu tidak perlu pindah akun sama
   sekali**, dan masa tenggangnya selesai sendiri
5. Kalau masih lewat, baru jalankan langkah-langkah di bawah

Langkah 3 bukan formalitas. Pindah akun itu berisiko — ada jendela
waktu di mana pesanan bisa masuk ke dua database berbeda (lihat
Cutover). Melakukannya padahal tidak perlu berarti mengambil risiko itu
tanpa alasan.

### Jebakan yang tetap berlaku kalau jadi pindah

Alamat dan kunci proyek tertanam di `lib/supabase_config.dart`, yang
ikut terkompilasi ke dalam APK. Merchant yang belum memperbarui akan
terus menulis ke database lama. Aplikasi ini belum punya gerbang versi
wajib, jadi tidak ada cara memaksa semua orang pindah serentak.

## Persiapan

`psql` dan `pg_dump` belum ada di mesin ini, dan prosedur resmi Supabase
memerlukannya. Dipasang lewat Homebrew, tanpa perlu Docker:

```bash
brew install libpq && brew link --force libpq
```

```bash
psql --version && pg_dump --version
```

Lalu siapkan dua alamat sambungan, dari Dashboard → Connect di
masing-masing proyek. Pakai **Session pooler** kalau jaringanmu tidak
punya IPv6.

```bash
export LAMA='postgresql://postgres.xxx:SANDI@aws-0-….pooler.supabase.com:5432/postgres'
export BARU='postgresql://postgres.yyy:SANDI@aws-0-….pooler.supabase.com:5432/postgres'
```

---

## Langkah 1 — Buat proyek baru

Di akun yang baru: buat proyek, **pilih region yang sama** dengan yang
lama (Singapore, kalau proyek sekarang di sana — ini menentukan jarak ke
merchant). Catat password databasenya; ia hanya ditampilkan sekali.

Lalu aktifkan di proyek baru, sebelum memulihkan apa pun:

- Database Webhooks
- Ekstensi non-bawaan yang dipakai: `pg_net`, `pg_cron`, `pgcrypto`

Tanpa `pg_net`, pemicu push notification akan gagal dipasang saat
skemanya dipulihkan.

---

## Langkah 2 — Ambil salinan dari proyek lama

```bash
pg_dump "$LAMA" --schema-only --no-owner --no-privileges -f skema.sql
```

```bash
pg_dump "$LAMA" --data-only --column-inserts --schema=public -f data.sql
```

Gunakan `--column-inserts` supaya pemulihannya bertahan terhadap
perbedaan urutan kolom. Lebih lambat, tapi data KaataGo masih kecil —
95 pesanan, 47 produk.

**Jangan sertakan skema `auth`.** Alasannya ada di bawah.

---

## Langkah 3 — Pulihkan ke proyek baru

```bash
psql "$BARU" --single-transaction --variable ON_ERROR_STOP=1 -f skema.sql
```

```bash
psql "$BARU" --single-transaction --variable ON_ERROR_STOP=1 --command 'SET session_replication_role = replica' -f data.sql
```

`session_replication_role = replica` mematikan pemicu selama pemulihan.
Tanpa itu, tiap baris pesanan yang masuk akan memicu jurnal, notifikasi,
dan pengurangan stok lagi — data yang sudah benar jadi terhitung dua
kali.

Kalau ada galat `ALTER ... OWNER TO "supabase_admin"`, komentari
baris-baris itu di `skema.sql` lalu ulangi.

---

## Langkah 4 — Akun pengguna: TIDAK perlu dipindahkan

Ini kabar baik, dan sudah diperiksa terhadap kode ini:

- **Tidak ada satu pun kolom yang menunjuk `auth.users`**
- Dart tidak pernah menyimpan id akun
- Karyawan dikenali lewat **email**, bukan id
- Dari 8 pemakaian `auth.uid()` di SQL, 7 hanya memeriksa "sudah login
  atau belum"; satu-satunya yang menyimpannya (`rekening_owner`) cuma
  jejak siapa yang membuat barisnya

Jadi orang cukup login Google lagi di aplikasi, mendapat id baru, dan
seluruh datanya tetap tersambung lewat emailnya. Tidak ada yang hilang.

Yang **harus** disetel ulang di proyek baru:

- **Authentication → Providers → Google**: Client ID dan Client Secret
- **Google Cloud Console**: daftarkan alamat callback proyek baru
  (`https://<ref-baru>.supabase.co/auth/v1/callback`). Terlewat, login
  gagal dengan `redirect_uri_mismatch` yang tidak menyebut sebabnya

---

## Langkah 5 — Storage, Edge Function, dan rahasia

Pemulihan di atas hanya membawa **metadata** storage, bukan berkasnya.

```bash
supabase login
supabase functions list --project-ref REF_LAMA
supabase functions download publish-release --project-ref REF_LAMA
supabase functions deploy publish-release --project-ref REF_BARU
```

Rahasia yang dipakai `scripts/release.sh` harus dipasang ulang di proyek
baru — fungsi `publish-release` memeriksanya:

```bash
supabase secrets set --project-ref REF_BARU KAATA_RELEASE_SECRET="$(cat ~/.config/kaatago/release-hook-secret)"
```

---

## Langkah 6 — Cutover

Urutannya menentukan seberapa besar jendela data terbelah.

1. **Pilih waktu sepi** — pagi sekali, sebelum merchant buka.
2. Ambil salinan dan pulihkan (Langkah 2–3). Data KaataGo masih kecil;
   ini hitungan menit, bukan jam.
3. Ganti `lib/supabase_config.dart` → `url` dan `anonKey` proyek baru.
4. `scripts/release.sh` — terbitkan versi baru. Pengumumannya otomatis
   masuk ke kotak masuk semua orang.
5. **Jangan hapus proyek lama.** Biarkan hidup beberapa hari sampai
   merchant memperbarui aplikasinya.
6. Sesudah semua pindah, ambil salinan terakhir proyek lama, periksa
   apakah ada pesanan yang masuk ke sana sesudah cutover, lalu pindahkan
   manual kalau ada.

Langkah 6 itu bukan kehati-hatian berlebihan: selama belum ada gerbang
versi wajib, pasti ada merchant yang belum memperbarui, dan pesanannya
mendarat di database lama tanpa ada yang tahu.

**Saran: pasang gerbang versi wajib sebelum cutover.** Aplikasi menolak
jalan kalau versinya di bawah ambang, dan menunjuk ke halaman unduh.
Dengan itu, jendela terbelahnya hilang sepenuhnya.

---

## Langkah 7 — Periksa sebelum menganggap selesai

- [ ] Login Google tembus di aplikasi yang sudah diperbarui
- [ ] Peran terbaca benar — owner, admin, kasir, waiters
- [ ] **RLS menahan**: karyawan merchant A tidak bisa membaca data merchant B
- [ ] Buat pesanan, bayar, cetak struk
- [ ] Laporan Penjualan dan Total Saldo keluar angkanya
- [ ] Pending Payment dan Kotak Masuk berubah tanpa pindah menu (realtime)
- [ ] Push notification sampai (butuh `pg_net` aktif)
- [ ] `scripts/release.sh --dry-run` jalan sampai akhir

---

## Sesudah ini

Kalau kamu sampai menjalankan seluruh dokumen ini, berarti perbaikan
egress sudah dipasang dan ternyata masih kurang. Yang tersisa:

1. **Kompresi foto saat diunggah** — `FotoMenuRepository.simpan` sudah
   mengecilkannya ke sisi 800 px mutu 78, tapi 29 foto lama masuk
   sebelum itu berlaku. Unggah ulang atau kompresi di tempat akan
   memperkecil unduhan pertama tiap perangkat.
2. **Kosongkan `products.photo_base64`** — baru setelah yakin tidak ada
   lagi APK lama yang membacanya. Perintahnya ada di bagian bawah
   `supabase/foto_menu_pindah_tuntas.sql`. Ini yang membuat baris
   produk benar-benar ringan di aliran realtime.
3. **Gerbang versi wajib** — supaya cutover berikutnya tidak punya
   jendela data terbelah.
