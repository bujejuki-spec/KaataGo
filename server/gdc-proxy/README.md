# Proxy GDCPay — IP tetap untuk panggilan ke GDC

GDC mewajibkan IP pemanggil masuk whitelist mereka (maksimal 3).
Edge Function Supabase **tidak punya IP keluar yang tetap**: panggilannya
keluar dari kolam IP milik Supabase yang bisa berubah kapan saja. Whitelist
yang diisi dari pengamatan sehari akan mati sendiri suatu hari nanti, dan
gejalanya cuma 401 atau timeout — jenis kegagalan yang paling sulit dilacak.

VPS kecil ini satu-satunya alasan keberadaannya: **punya IP yang tidak
berubah**, dan itulah yang didaftarkan ke GDC.

## Yang TIDAK ada di VPS ini

Private key, client secret, dan token **tidak pernah** sampai ke sini.
Semuanya tetap di Edge Function; yang lewat sudah berupa permintaan
jadi, lengkap dengan tanda tangannya. Kalau VPS ini jatuh ke tangan
orang, yang didapat hanyalah kemampuan meneruskan — bukan kemampuan
menandatangani.

Proxy-nya sengaja bodoh: tidak menyunting jalur, tidak menyentuh badan.
Tanda tangan SNAP ikut menghitung keduanya, dan satu byte bergeser
berarti 401 tanpa keterangan.

## Pemasangan

1. Sewa VPS termurah (Hetzner CX22, DigitalOcean, Vultr — semuanya cukup;
   proxy ini nyaris tidak makan apa-apa). Ubuntu 22.04 atau 24.04.
2. Salin dua berkas ke VPS:

   ```
   scp proxy.mjs pasang.sh root@<ip-vps>:~
   ```

3. Jalankan di VPS, sebutkan nama hostnya:

   ```
   ssh root@<ip-vps> 'bash pasang.sh <ip-vps>.sslip.io'
   ```

   `sslip.io` menerjemahkan IP menjadi nama domain, jadi tidak perlu
   membeli domain hanya untuk ini. Kalau punya domain sendiri, pakai
   subdomain yang sudah menunjuk ke VPS.

4. Skrip itu mencetak dua perintah `supabase secrets set` di akhir —
   jalankan **di laptop**, bukan di VPS.

5. Daftarkan IP VPS-nya di GDCPay → Integrasi → Whitelist IP.

## Memeriksa

```
curl https://<host>/sehat          # → ok
systemctl status gdc-proxy         # di VPS
journalctl -u gdc-proxy -n 50      # di VPS
```

Catatan yang dicetak tidak pernah memuat isi permintaan: di dalamnya ada
nomor tagihan, nominal, dan nomor VA.

## Mematikannya lagi

Hapus secret `GDC_PROXY_URL` di Supabase. Tanpa secret itu Edge Function
kembali memanggil GDC langsung — tidak ada kode yang perlu diubah.
