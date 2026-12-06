#!/usr/bin/env bash
# Bangun APK rilis dengan konfigurasi dari lingkungan atau .env.
set -euo pipefail

cd "$(dirname "$0")/.."

defines=$(./tool/dart_define.sh)
echo "Membangun dengan: $defines"
# shellcheck disable=SC2086
exec flutter build apk --release $defines "$@"
