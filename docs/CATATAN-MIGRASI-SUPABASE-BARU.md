# Catatan migrasi — Supabase lama → Supabase baru

Dibuat `scripts/migrasi_aiven.sh changelog` pada 2026-12-01 09:28 WIB.
Angkanya dihitung dari kedua database saat itu juga, bukan ditulis tangan.

## Ringkasan

| | Proyek lama | Proyek baru |
|---|---:|---:|
| Tabel di `public` | 61 | 61 |
| Fungsi di `public` | — | 166 |
| Kebijakan RLS | — | 126 |

## Baris per tabel

| Tabel | Lama | Baru | |
|---|---:|---:|---|
| `app_announcements` | 117 | 117 | ✓ |
| `applied_migrations` | 1 | 1 | ✓ |
| `attendance` | 2 | 2 | ✓ |
| `bank_accounts` | 5 | 5 | ✓ |
| `billing_discounts` | 4 | 4 | ✓ |
| `billing_invoices` | 13 | 13 | ✓ |
| `cash_deposits` | 5 | 5 | ✓ |
| `cash_variances` | 4 | 4 | ✓ |
| `cashier_shifts` | 12 | 12 | ✓ |
| `categories` | 18 | 18 | ✓ |
| `customer_displays` | 2 | 2 | ✓ |
| `customers` | 10 | 10 | ✓ |
| `daily_settlements` | 1 | 1 | ✓ |
| `device_tokens` | 10 | 10 | ✓ |
| `discounts` | 3 | 3 | ✓ |
| `employee_face_resets` | 3 | 3 | ✓ |
| `employee_faces` | 2 | 2 | ✓ |
| `employee_payroll` | 1 | 1 | ✓ |
| `employees` | 27 | 27 | ✓ |
| `expense_gl_accounts` | 103 | 103 | ✓ |
| `expenses` | 1 | 1 | ✓ |
| `gl_accounts` | 344 | 344 | ✓ |
| `gl_journal_entries` | 398 | 398 | ✓ |
| `inbox_states` | 1368 | 1368 | ✓ |
| `level_groups` | 86 | 86 | ✓ |
| `mail_requests` | 1 | 1 | ✓ |
| `menu_access` | 590 | 590 | ✓ |
| `merchant_reviews` | 1 | 1 | ✓ |
| `order_counters` | 24 | 24 | ✓ |
| `orders` | 95 | 95 | ✓ |
| `paket_langganan` | 2 | 2 | ✓ |
| `paket_menu_access` | 18 | 18 | ✓ |
| `payment_charges` | 24 | 24 | ✓ |
| `payroll_settings` | 2 | 2 | ✓ |
| `petty_cash_entries` | 3 | 3 | ✓ |
| `product_photos` | 4 | 4 | ✓ |
| `product_reviews` | 12 | 12 | ✓ |
| `products` | 47 | 47 | ✓ |
| `promo_banners` | 4 | 4 | ✓ |
| `push_config` | 1 | 1 | ✓ |
| `push_outbox` | 383 | 383 | ✓ |
| `restaurants` | 17 | 17 | ✓ |
| `resto_bank_accounts` | 4 | 4 | ✓ |
| `resto_billing` | 17 | 17 | ✓ |
| `resto_payment_accounts` | 1 | 1 | ✓ |
| `review_prompts` | 3 | 3 | ✓ |
| `sessions` | 260 | 260 | ✓ |
| `setelan_platform` | 2 | 2 | ✓ |
| `settings` | 3 | 3 | ✓ |
| `subscription_requests` | 4 | 4 | ✓ |
| `support_messages` | 59 | 59 | ✓ |
| `support_tickets` | 11 | 11 | ✓ |
| `voucher_claims` | 1 | 1 | ✓ |
| `voucher_payout_config` | 1 | 1 | ✓ |
| `vouchers` | 3 | 3 | ✓ |

Seluruh tabel cocok.

## Yang ikut pindah, di luar tabel

- **55 berkas Storage** di 4 bucket — `menu-foto` (36), `absensi` (18),
  `qris-statis` (1), `bukti-bayar` (0). Bucket dibuat ulang dengan
  setelan publik/privat yang sama.
- **41 URL ditulis ulang** dari ref proyek lama ke yang baru:
  `products.photo_url` (36), `settings.qris_static_url` (2),
  `push_config.function_url` (1), `attendance.masuk_foto_url` dan
  `.pulang_foto_url` (masing-masing 1).

  Dicari lewat katalog kolom, bukan daftar yang ditulis tangan — dan
  itu menangkap satu kolom yang tidak ada di perkiraan awal.

## Yang TIDAK ikut pindah

- **Akun pengguna (`auth.users`)** — sengaja. Tidak ada kolom yang
  menunjuk ke sana, dan karyawan dikenali lewat email. Orang cukup
  login Google lagi.
- **Pemicu `push_outbox_send`** — memanggil Edge Function lewat skema
  `supabase_functions`, yang baru ada setelah Database Webhooks
  diaktifkan di proyek baru. Harus dibuat ulang dengan ref baru.
- **Edge Function** `send-push` dan `publish-release` — harus
  di-deploy ke proyek baru.

## Catatan: data bergeser selama migrasi

Saat dibandingkan, `gl_journal_entries` selisih satu baris — dibuat
pekerjaan terjadwal `pg_cron` jam 22:00 UTC, **sesudah** dump diambil.
Barisnya sudah disalin.

Itu bukan kesalahan migrasi, melainkan sifatnya: **proyek lama masih
hidup dan masih menulis.** Jadi sebelum aplikasinya dialihkan, perlu
satu sinkronisasi akhir — dan sesudahnya, periksa apakah masih ada
pesanan yang mendarat di proyek lama dari APK yang belum diperbarui.

## Sesudah ini

1. Nyalakan stack Supabase (lihat `docs/MIGRASI-AIVEN.md` Langkah 3)
2. Terbitkan kunci: `scripts/kunci_stack_supabase.sh`
3. Ganti `url` dan `anonKey` di `lib/supabase_config.dart`
4. Daftarkan alamat callback baru di Google Cloud Console
5. Periksa RLS menahan: masuk sebagai karyawan merchant A,
   pastikan data merchant B tidak terbaca
