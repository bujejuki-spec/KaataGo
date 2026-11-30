# Memindahkan KaataGo ke Prisma Postgres

Prisma Client jalan di Node/TypeScript, bukan di Dart. Jadi berbeda
dengan self-host Supabase — di mana aplikasinya cukup ganti alamat —
jalur ini **mewajibkan backend**. Aplikasi Flutter berhenti bicara ke
database, dan mulai bicara ke API milikmu sendiri.

Dokumen ini dimulai dari bagian yang paling mahal kalau salah, bukan
dari langkah pertama. Urutan membacanya sengaja begitu: yang paling
sering menggagalkan migrasi seperti ini bukan tabelnya, melainkan
otorisasinya.

---

## Bagian 1 — Otorisasi, dan kenapa ini yang paling berisiko

Sekarang, yang menahan satu merchant membaca data merchant lain adalah
RLS. Ia **deklaratif** dan ditegakkan database:

```
Lupa menulis kebijakan  →  query DITOLAK
```

Dipindahkan ke kode backend, arah gagalnya terbalik:

```
Lupa menulis pemeriksaan  →  query BERHASIL
```

Tidak ada galat, tidak ada yang mencurigakan di log. Data merchant A
terbaca merchant B, dan baru ketahuan kalau ada yang melaporkannya. 51
tabel dikali beberapa operasi — satu yang terlewat sudah cukup.

Jadi aturannya satu: **jangan tulis pemeriksaan di tiap endpoint.**
Tulis sekali, deklaratif, dan tolak apa pun yang tidak punya aturan.

### Aturan yang sebenarnya dipakai

315 kebijakan di `supabase/` terlihat banyak, tapi isinya menyusut jadi
empat primitif:

| Primitif | Dipakai | Artinya |
|---|---:|---|
| `is_resto_employee(resto_id, [peran…])` | dominan | Karyawan aktif di merchant itu, dengan salah satu peran tersebut |
| `is_super_admin()` | 337 | KaataGo Admin — melewati semuanya |
| `true` | 226 | Terbuka: menu, resto, promo — yang memang dilihat pelanggan tanpa login |
| `auth.jwt()->>'email'` | 11 | Barisnya sendiri: profil, penanda sudah dibaca |

Dan kombinasi perannya hanya belasan, bukan ratusan:

```
['admin']                              26×
['owner','finance']                    20×
['admin','finance']                    18×
['finance']                            16×
['owner','admin','finance']            15×
['admin','finance','kasir']            12×
['admin','hr']                          8×
…
```

Empat primitif dan belasan kombinasi itu bisa ditulis sebagai **satu
tabel aturan**, bukan disebar ke ratusan endpoint.

### Penegakannya: satu gerbang, bukan ratusan penjaga

Prisma punya Client Extension yang mencegat **setiap** operasi model.
Di situlah aturannya ditegakkan — sekali, untuk semua.

```ts
// auth/policy.ts
type Peran = 'owner' | 'admin' | 'kasir' | 'chef' | 'finance' | 'hr';
type Aksi  = 'read' | 'write';

type Aturan =
  | { jenis: 'publik' }                        // true
  | { jenis: 'merchant'; peran: Peran[] }      // is_resto_employee
  | { jenis: 'sendiri'; kolom: string }        // email == dirinya
  | { jenis: 'superadmin' };                   // hanya KaataGo Admin

// Satu-satunya tempat aturan akses ditulis. Mencerminkan kebijakan RLS
// yang dipindahkan dari supabase/, baris per baris, supaya keduanya
// bisa dibandingkan saat ada yang ragu.
export const ATURAN: Record<string, Partial<Record<Aksi, Aturan>>> = {
  restaurants:  { read: { jenis: 'publik' },
                  write: { jenis: 'merchant', peran: ['admin'] } },
  products:     { read: { jenis: 'publik' },
                  write: { jenis: 'merchant', peran: ['admin'] } },
  orders:       { read:  { jenis: 'merchant',
                           peran: ['owner','admin','kasir','chef'] },
                  write: { jenis: 'merchant', peran: ['admin','kasir'] } },
  expenses:     { read:  { jenis: 'merchant',
                           peran: ['owner','admin','finance'] },
                  write: { jenis: 'merchant', peran: ['admin','finance'] } },
  employees:    { read:  { jenis: 'sendiri', kolom: 'email' },
                  write: { jenis: 'superadmin' } },
  // … satu baris untuk tiap tabel
};
```

```ts
// db.ts
export function dbUntuk(sesi: Sesi) {
  return prisma.$extends({
    query: {
      $allModels: {
        async $allOperations({ model, operation, args, query }) {
          const aturan = ATURAN[tabelDari(model)]?.[aksiDari(operation)];

          // DITOLAK KALAU TIDAK ADA ATURANNYA.
          //
          // Inilah yang mengembalikan arah gagal RLS: tabel baru yang
          // belum didaftarkan tidak bisa dibaca siapa pun, alih-alih
          // bisa dibaca semua orang.
          if (!aturan) {
            throw new Error(`Tabel ${model} belum punya aturan akses.`);
          }

          if (sesi.superAdmin) return query(args);

          switch (aturan.jenis) {
            case 'publik':
              return query(args);

            case 'merchant':
              // Penyaringnya DISUNTIKKAN, bukan diperiksa sesudahnya.
              // Diperiksa sesudahnya, satu baris merchant lain sudah
              // terlanjur dibaca — dan untuk query agregat, sudah
              // terlanjur ikut dijumlahkan.
              args.where = {
                ...args.where,
                resto_id: { in: sesi.restoIdsDenganPeran(aturan.peran) },
              };
              return query(args);

            case 'sendiri':
              args.where = { ...args.where, [aturan.kolom]: sesi.email };
              return query(args);

            case 'superadmin':
              throw new Error('Hanya KaataGo Admin.');
          }
        },
      },
    },
  });
}
```

Yang penting di sini bukan kodenya, melainkan dua sifatnya:

- **Tertutup secara bawaan.** Tabel yang belum didaftarkan ditolak. Ini
  satu-satunya cara mengembalikan arah gagal RLS.
- **Penyaring disuntikkan, bukan diperiksa sesudahnya.** Memeriksa hasil
  berarti barisnya sudah terbaca — dan untuk `count`, `sum`, atau
  laporan, angkanya sudah terlanjur bercampur.

### Lubang yang pasti terlewat: `$queryRaw`

63 fungsi Postgres-mu dipanggil lewat SQL mentah. **Extension di atas
tidak mencegatnya.** Prisma meneruskan SQL mentah apa adanya.

Jadi tiap fungsi harus memeriksa sendiri, dan satu-satunya cara yang
tidak bisa dilupakan adalah membuatnya tidak bisa dipanggil tanpa
identitas:

```ts
// Tidak ada pemanggilan $queryRaw di luar berkas ini.
export async function panggilRpc(
  sesi: Sesi, nama: string, restoId: string, args: unknown[]) {
  if (!sesi.bolehDiMerchant(restoId, PERAN_RPC[nama])) {
    throw new Error(`${sesi.email} tidak berhak memanggil ${nama}.`);
  }
  return prisma.$queryRawUnsafe(`select * from ${nama}($1, …)`, restoId, ...args);
}
```

`PERAN_RPC` diisi dari `grant execute` yang sekarang ada di
`supabase/perbaikan_hak_fungsi.sql` — jangan ditebak, salin.

### Penjaga yang menolak tabel tanpa aturan

Ditulis sekarang, bukan nanti. Tanpa ini, tabel ke-52 yang ditambahkan
enam bulan lagi akan lolos tanpa aturan — dan yang menambahkannya tidak
punya cara tahu ada daftar yang harus diisi.

```ts
test('setiap model punya aturan akses', () => {
  const model = Prisma.dmmf.datamodel.models.map((m) => m.name);
  const tanpaAturan = model.filter((m) => !ATURAN[tabelDari(m)]);
  expect(tanpaAturan).toEqual([]);
});
```

---

## Bagian 2 — Yang tidak ikut pindah

| Hilang | Dipakai untuk | Penggantinya |
|---|---|---|
| RLS | Seluruh pemisahan antar-merchant | Bagian 1 |
| GoTrue | Login Google, sesi | Verifikasi ID token Google di server, terbitkan JWT sendiri |
| Realtime | 19 stream | WebSocket/SSE sendiri, atau polling |
| Storage | 7 pemakaian | S3 atau sejenisnya |
| `pg_net` | Pemicu push, pencairan voucher | Panggil dari backend; pemicunya dibuang |
| `pg_cron` | 1 pekerjaan terjadwal | Cron di backend |
| Edge Function | 6, termasuk `publish-release` | Endpoint biasa |

Dua yang paling mudah diremehkan:

**19 stream itu bukan hiasan.** Pending Payment, antrean dapur, dan
kotak masuk bergantung padanya. Diganti polling, jedanya terasa di meja
kasir saat antrean panjang — dan itu justru saat ia paling dibutuhkan.

**Push notification akan mati diam-diam.** Pemicunya tetap jalan,
panggilannya tidak pernah terkirim, tidak ada galat di mana pun.

---

## Bagian 3 — Urutan kerjanya

### 1. Skema

Pasang skemanya di Prisma Postgres pakai **`supabase/DDL-AIVEN.sql`**.
Berkas itu memang dibuat untuk Postgres tanpa lapisan Supabase: RLS,
fungsi, dan pemicunya sudah dibuang — dan di jalur ini RLS memang tidak
dipakai.

```bash
psql "$PRISMA_URL" -f supabase/DDL-AIVEN.sql
```

### 2. Bangkitkan `schema.prisma`

```bash
npx prisma db pull
npx prisma generate
```

51 model tidak perlu diketik. Periksa hasilnya: relasi yang tidak punya
foreign key tidak akan terdeteksi, dan Prisma menamainya sendiri untuk
kolom yang namanya tidak biasa.

### 3. Fungsi dan pemicu

Prisma Migrate mengelola tabel, bukan fungsi. 163 fungsimu masuk sebagai
migrasi SQL mentah:

```bash
npx prisma migrate dev --create-only --name fungsi_kaatago
# lalu tempel isi fungsinya ke berkas migrasi yang baru dibuat
```

Buang yang memakai `auth.jwt()` — fungsi itu milik Supabase. Ganti
parameternya jadi identitas yang dioper backend.

### 4. Backend, berurutan

1. **Auth** — verifikasi ID token Google, terbitkan JWT sendiri
2. **Sesi** — dari JWT, baca peran dan merchant orangnya (sekali, lalu simpan di cache)
3. **Otorisasi** — Bagian 1, berikut penjaganya
4. **Endpoint** — baru setelah ketiganya berdiri

Urutannya bukan selera. Endpoint yang ditulis sebelum otorisasinya ada
akan ditulis tanpa memikirkannya, dan menambahkannya belakangan berarti
memeriksa ratusan berkas satu per satu.

### 5. Flutter

54 berkas menyentuh `Supabase.instance`. Jangan ganti satu-satu di
tempat — buat lapisan tipis (`ApiClient`) dengan bentuk yang sama
dengan yang dipakai repositori sekarang, lalu ganti isinya. Repositori
di `lib/db/` sudah memisahkan ini dengan rapi; itu yang membuat
penggantiannya mungkin dilakukan bertahap.

---

## Bagian 4 — Sebelum dianggap selesai

- [ ] **Masuk sebagai karyawan merchant A, pastikan data merchant B tidak terbaca** — untuk tiap tabel, bukan sampel. Ini yang paling mudah terlewat dan paling mahal kalau salah
- [ ] Tabel tanpa aturan ditolak, bukan dibiarkan terbuka
- [ ] 63 RPC menolak pemanggil yang tidak berhak
- [ ] Angka laporan sama persis dengan di Supabase untuk rentang yang sama
- [ ] Layar yang memakai stream ikut berubah tanpa pindah menu
- [ ] Push notification — akan mati sampai `pg_net` diganti

---

## Perkiraan jujur

Ini pekerjaan **berminggu-minggu**, bukan berhari-hari, dan bagian
terbesarnya bukan yang terlihat besar. Memindahkan 51 tabel itu
mekanis. Yang memakan waktu: memindahkan 315 kebijakan jadi tabel
aturan tanpa ada yang terlewat, lalu membuktikan tidak ada yang
terlewat.

Kalau yang mendorong perpindahan ini biaya, self-host Supabase di VPS
dengan Postgres murah jauh lebih kecil ongkosnya dan hampir tidak
menyentuh aplikasi. Kalau yang dicari kendali penuh atas backend dan
tipe yang aman di sisi server, Prisma masuk akal — asal Bagian 1
dikerjakan lebih dulu, bukan belakangan.

Tidak satu pun perintah di dokumen ini pernah dijalankan. Ia dirakit
dari membaca skema dan kebijakan yang ada di repo ini.
