#!/usr/bin/env bash
# Bangun konsol web dengan konfigurasi dari lingkungan atau .env.
#
# Pakai ini, jangan `flutter build web` langsung — tanpa define-nya
# aplikasinya memakai nilai bawaan di SupabaseConfig, yang berarti
# proyek Supabase yang tertulis di kode, bukan yang Anda maksud.
set -euo pipefail

cd "$(dirname "$0")/.."

defines=$(./tool/dart_define.sh)
echo "Membangun dengan: $defines"
# shellcheck disable=SC2086
exec flutter build web --release $defines "$@"
