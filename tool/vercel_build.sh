#!/usr/bin/env bash
# Bangun konsol web di Vercel.
#
# ── Kenapa Flutter dipasang di sini ─────────────────────────────────
#
# Vercel tidak punya runtime Flutter. Tidak ada pilihan selain
# mengunduh SDK-nya tiap build; yang bisa dikurangi hanya besarnya —
# karena itu --depth 1 pada satu tag, bukan seluruh riwayat.
#
# ── Versinya dipatok ────────────────────────────────────────────────
#
# Sama dengan yang dipakai di mesin lokal dan di GitHub Actions. Versi
# Flutter yang berbeda menghasilkan galat yang tidak pernah terlihat
# saat dibangun di tempat lain.
set -euo pipefail

VERSI_FLUTTER=3.24.5

if [ ! -d "$HOME/flutter" ]; then
  git clone -q --depth 1 -b "$VERSI_FLUTTER" \
    https://github.com/flutter/flutter.git "$HOME/flutter"
fi
export PATH="$HOME/flutter/bin:$PATH"

flutter --version
flutter pub get

# Pekerja sqflite untuk web tidak ikut ke git — dibangkitkan ulang di
# sini supaya isinya sesuai versi paketnya.
dart run sqflite_common_ffi_web:setup

# Nilainya dari Environment Variables proyek Vercel. Berkas .env tidak
# ada di sini, dan dart_define.sh memang mendahulukan lingkungan.
#
# Kalau ketiganya belum disetel di Vercel, build TETAP berhasil dengan
# nilai bawaan di SupabaseConfig. Itu disengaja, tapi berarti halaman
# yang tayang bisa menunjuk proyek yang bukan Anda maksud — karena itu
# defines-nya dicetak ke log, supaya terbaca di sana apa yang terpakai.
defines=$(./tool/dart_define.sh)
echo "Membangun dengan: $defines"

# shellcheck disable=SC2086
flutter build web --release $defines
