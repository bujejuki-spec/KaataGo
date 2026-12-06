#!/usr/bin/env bash
# Membaca .env dan mencetaknya sebagai argumen --dart-define.
#
# Dipanggil skrip bangun_web.sh dan bangun_apk.sh; tidak dipakai
# sendiri. Kalau .env tidak ada, tidak mencetak apa-apa — dan itu
# disengaja: SupabaseConfig punya nilai bawaan, jadi build tanpa .env
# tetap menghasilkan aplikasi yang jalan.
#
# Variabel lingkungan yang SUDAH ada menang atas isi .env. Itu yang
# membuat Vercel dan GitHub Actions bekerja tanpa berkas .env sama
# sekali: keduanya menyetel lingkungannya sendiri.
set -euo pipefail

cd "$(dirname "$0")/.."

kunci=(SUPABASE_URL SUPABASE_PUBLISHABLE_KEY GOOGLE_WEB_CLIENT_ID WEB_BASE_URL)

for k in "${kunci[@]}"; do
  nilai="${!k:-}"
  if [ -z "$nilai" ] && [ -f .env ]; then
    # Dibaca baris per baris, bukan di-`source`: berkas .env yang
    # berisi backtick atau $(...) akan DIJALANKAN kalau di-source, dan
    # itu berkas yang disunting dengan tangan.
    nilai=$(grep -E "^${k}=" .env | tail -1 | cut -d= -f2- || true)
  fi
  # `if`, bukan `[ … ] && …`. Bentuk yang kedua mewariskan status
  # keluarnya ke skrip: kunci TERAKHIR yang kosong membuat skrip ini
  # keluar dengan status 1, dan pemanggilnya ikut gagal. Di mesin yang
  # punya .env lengkap itu tidak pernah terlihat — yang menemukannya
  # build di CI, tempat .env memang tidak ada.
  if [ -n "$nilai" ]; then
    printf -- '--dart-define=%s=%s ' "$k" "$nilai"
  fi
done

# Tidak mencetak apa pun bukan kegagalan: SupabaseConfig punya nilai
# bawaan, jadi build tanpa satu pun kunci tetap menghasilkan aplikasi
# yang jalan.
exit 0
