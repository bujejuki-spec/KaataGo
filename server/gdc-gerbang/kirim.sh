#!/usr/bin/env bash
#
# Mengirim gerbang ke VPS.
#
#   ./kirim.sh root@203.0.113.9
#
# Modul tanda tangan (gdc.ts, gdc_va.ts) TIDAK disalin ke repo ini,
# melainkan diambil langsung dari supabase/functions/_shared saat
# dikirim. Dua salinan yang bisa berbeda adalah persis cara tanda
# tangan mulai ditolak tanpa ada yang tahu sebabnya — GDC menjawab 401
# tanpa menyebut bagian mana yang meleset.

set -euo pipefail

TUJUAN="${1:-}"
[[ -n "$TUJUAN" ]] || { echo "Pakai: ./kirim.sh root@<ip-vps>"; exit 1; }

DI_SINI="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BERSAMA="$DI_SINI/../../supabase/functions/_shared"

for b in gdc.ts gdc_va.ts; do
  [[ -f "$BERSAMA/$b" ]] || { echo "Tidak menemukan $BERSAMA/$b"; exit 1; }
done

SIAP="$(mktemp -d)"
trap 'rm -rf "$SIAP"' EXIT

mkdir -p "$SIAP/bersama"
cp "$DI_SINI/gerbang.mjs" "$DI_SINI/token-baru.mjs" "$DI_SINI/pasang.sh" "$SIAP/"
cp "$BERSAMA/gdc.ts" "$BERSAMA/gdc_va.ts" "$SIAP/bersama/"

# Private key TIDAK ikut: ia disalin sendiri, sekali, oleh yang
# memasang. Skrip yang menyentuh kunci akan menyentuhnya setiap kali
# dijalankan, dan riwayat shell menyimpan setiap kali.
scp -r "$SIAP"/* "$TUJUAN:~/"

echo
echo "Terkirim. Lanjutkan di VPS:"
echo "  ssh $TUJUAN 'bash pasang.sh <nama-host>'"
