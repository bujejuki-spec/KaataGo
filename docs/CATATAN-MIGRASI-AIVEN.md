# Catatan migrasi — Supabase → Aiven

Dibuat `scripts/migrasi_aiven.sh changelog` pada 2026-12-01 00:04 WIB.
Angkanya dihitung dari kedua database saat itu juga, bukan ditulis tangan.

## Ringkasan

| | Supabase | Aiven |
|---|---:|---:|
| Tabel di `public` | 61 | 61 |
| Fungsi di `public` | — | 165 |
| Kebijakan RLS | — | 126 |

## Baris per tabel

| Tabel | Supabase | Aiven | |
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
| `gl_journal_entries` | 397 | 397 | ✓ |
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

## Yang TIDAK ikut pindah

- **`pg_net`** — tidak ada di Aiven. Pemicu push notification dan
  pencairan voucher tidak berfungsi sampai panggilannya dipindahkan
  ke sisi aplikasi. Gagalnya diam: pemicunya jalan, panggilannya
  tidak pernah terkirim.
- **Akun pengguna (`auth.users`)** — sengaja tidak dipindahkan.
  Tidak ada kolom yang menunjuk ke sana, dan karyawan dikenali lewat
  email. Orang cukup login Google lagi.
- **Berkas Storage** — yang terbawa cuma metadatanya.
- **Edge Function** — `publish-release` harus di-deploy terpisah.

## Sesudah ini

1. Nyalakan stack Supabase (lihat `docs/MIGRASI-AIVEN.md` Langkah 3)
2. Terbitkan kunci: `scripts/kunci_stack_supabase.sh`
3. Ganti `url` dan `anonKey` di `lib/supabase_config.dart`
4. Daftarkan alamat callback baru di Google Cloud Console
5. Periksa RLS menahan: masuk sebagai karyawan merchant A,
   pastikan data merchant B tidak terbaca
