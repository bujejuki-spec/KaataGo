# Gerbang GDCPay

Tiga aplikasi memanggil gerbang ini; gerbang yang memanggil GDC.

**Kenapa ada:**

1. GDC mewajibkan IP pemanggil masuk whitelist, maksimal 3. Edge Function
   Supabase tidak punya IP keluar yang tetap. Dengan satu gerbang, yang
   didaftarkan satu IP dan dua slotnya tersisa sebagai cadangan.
2. Kunci GDC tinggal di satu tempat. Kalau tiap aplikasi menandatangani
   sendiri, private key pembayaran tersalin tiga kali.

**Yang TIDAK ada di gerbang:** basis data. Gerbang tidak tahu tagihan mana
yang sah; ia menerima `amount` dari pemanggil apa adanya. Penjagaan nominal
tetap tugas masing-masing aplikasi, yang membacanya dari tabelnya sendiri
dan bukan dari ponsel. **Aplikasi memanggil gerbang dari servernya, tidak
pernah dari HP.**

## Memanggilnya

```
POST https://gdc.namamu.cloud/va/buat
Authorization: Bearer <token aplikasi>
X-External-Id: INV-Periode-Desember-2026-c07e

{"bank":"BCA","amount":25000,"nama":"Kopi Mamen","due_date":"2026-12-29"}
```

```json
{"bank":"BCA","account_number":"8277081234567890","biller_code":null,
 "amount":25000,"expires_at":"2026-12-24T00:00:00.000Z",
 "trx_id":"INV-Periode-Desember-2026-c07e","reused":false,"test_mode":true}
```

Bank yang didukung GDC: BRI, MANDIRI, PERMATA, BCA, CIMB. **BNI dan BSI
tidak ada** — aplikasi menawarkan keduanya untuk jalur Midtrans, GDC tidak
mendaftarkannya.

Status: `POST /va/status` dengan `{"trx_id":"..."}` atau cukup header
`X-External-Id` yang sama.

## Memasang

```
./kirim.sh root@<ip-vps>
ssh root@<ip-vps> 'bash pasang.sh gdc.namamu.cloud'
```

Lalu di VPS: salin private key, isi `/opt/gdc-gerbang/env`, terbitkan token
tiap aplikasi dengan `node token-baru.mjs <nama>`, jalankan
`systemctl start gdc-gerbang`. Langkah lengkapnya dicetak `pasang.sh`.

Modul tanda tangan diambil dari `supabase/functions/_shared` saat dikirim,
tidak disalin ke folder ini. Satu salinan yang bisa berbeda dari aslinya
adalah persis cara tanda tangan mulai ditolak tanpa ada yang tahu sebabnya.

## Token

Dicetak sekali, lalu hanya sidik SHA-256-nya yang disimpan di
`token.json`. Tidak bisa dibaca lagi — itu memang maksudnya. Satu aplikasi
satu token: menerbitkan yang baru membatalkan yang lama, jadi mencabut
berarti benar-benar mencabut.

## Memeriksa

```
curl https://<host>/sehat
journalctl -u gdc-gerbang -n 50
```

Catatannya memuat nama aplikasi, jalur, id tagihan, dan kode hasil — tidak
pernah isi permintaan, karena di dalamnya ada nominal dan nomor VA.
