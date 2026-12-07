#!/usr/bin/env bash
# KaataGo — rilis APK, dari tes sampai tautan unduh di landing page.
#
#   ./tool/rilis.sh            rilis versi yang tertulis di pubspec
#   ./tool/rilis.sh 3.25.0     naikkan versi dulu, lalu rilis
#
# ── Kenapa satu skrip ───────────────────────────────────────────────
#
# Rilisnya tujuh langkah yang harus berurutan, dan dua di antaranya
# merusak kalau tertukar:
#
#   - mengumumkan pembaruan sebelum APK-nya terunggah membuat setiap
#     orang mengunduh 109 MB untuk memasang versi yang sudah mereka
#     punya. Pengumuman yang sudah terbit tidak bisa ditarik.
#   - mengosongkan kolom gambar lama sebelum APK baru beredar membuat
#     QRIS, logo, dan bukti setoran hilang dari layar orang yang belum
#     memperbarui.
#
# Skrip ini mengerjakan yang bisa diotomatiskan dan BERHENTI di depan
# dua langkah itu — keduanya keputusan, bukan perintah.
set -euo pipefail

cd "$(dirname "$0")/.."

REPO_RILIS=bujejuki-spec/KaataGo-LandingPage
TOKEN_FILE="$HOME/.config/kaatago/release-token"

merah()  { printf '\033[31m%s\033[0m\n' "$*" >&2; }
hijau()  { printf '\033[32m%s\033[0m\n' "$*"; }
langkah(){ printf '\n\033[1m── %s\033[0m\n' "$*"; }

# ── 0. Versi ────────────────────────────────────────────────────────
if [ $# -gt 0 ]; then
  BARU="$1"
  LAMA_PENUH=$(grep '^version:' pubspec.yaml | awk '{print $2}')
  BUILD=$(( ${LAMA_PENUH##*+} + 1 ))
  sed -i '' "s/^version: .*/version: ${BARU}+${BUILD}/" pubspec.yaml
  hijau "Versi dinaikkan: $LAMA_PENUH → ${BARU}+${BUILD}"
fi

PENUH=$(grep '^version:' pubspec.yaml | awk '{print $2}')
VERSI=${PENUH%%+*}
TAG="v${VERSI}"
BERKAS="KaataGo-${VERSI}.apk"

langkah "Rilis $PENUH  (tag $TAG)"

# ── 1. Pohon kerja harus bersih ────────────────────────────────────
# Rilis dari pohon yang kotor menghasilkan APK yang tidak sama dengan
# commit mana pun — dan setahun lagi tidak ada cara tahu isinya apa.
if [ -n "$(git status --porcelain --untracked-files=no | grep -v '^ M pubspec.yaml' || true)" ]; then
  merah "Ada perubahan yang belum di-commit. Commit dulu."
  git status --short
  exit 1
fi

# ── 2. Tes lengkap ─────────────────────────────────────────────────
# Lengkap, bukan terarah: ini rilis, dan yang tidak dijalankan di sini
# dijalankan oleh pengguna di ponselnya.
langkah "Tes lengkap"
flutter test

# ── 3. Build ───────────────────────────────────────────────────────
langkah "Build APK"
./tool/bangun_apk.sh
APK=build/app/outputs/flutter-apk/app-release.apk
[ -f "$APK" ] || { merah "APK tidak ditemukan di $APK"; exit 1; }

# Alamat QR ikut tertanam saat build. APK yang tidak memuatnya berarti
# .env tidak terbaca — dan itu baru ketahuan setelah terpasang di
# ponsel orang, saat QR yang dibuat menunjuk alamat lama.
ALAMAT=$(grep -E '^WEB_BASE_URL=' .env 2>/dev/null | cut -d= -f2- || true)
if [ -n "$ALAMAT" ]; then
  HOST=$(printf '%s' "$ALAMAT" | sed -E 's#https?://([^/]+).*#\1#')
  # `grep -c`, bukan `grep -q`. Yang kedua berhenti begitu ketemu,
  # `strings` mati kena SIGPIPE, dan `set -o pipefail` membaca matinya
  # `strings` sebagai pipeline GAGAL — padahal grep justru berhasil.
  # Jadi penjaganya menyala tepat saat alamatnya ada, dan rilis yang
  # benar ditolak.
  JEJAK=$(strings "$APK" | grep -cF "$HOST" || true)
  if [ "${JEJAK:-0}" -gt 0 ]; then
    hijau "Alamat QR terbawa: $HOST ($JEJAK kali)"
  else
    merah "APK tidak memuat $HOST — .env tidak terbaca saat build."
    exit 1
  fi
fi

cp "$APK" "build/app/outputs/flutter-apk/$BERKAS"
cp "$APK" "build/app/outputs/flutter-apk/KaataGo.apk"

# ── 4. Unggah ke GitHub Releases ───────────────────────────────────
#
# DUA nama, dan keduanya wajib:
#   KaataGo-<versi>.apk  → tombol Download di landing page, dipatok
#                          per versi supaya tautan lama tetap hidup
#   KaataGo.apk          → releases/latest/download/KaataGo.apk, yang
#                          dicari aplikasi yang sudah terpasang
#
# Yang kedua hilang = pembaruan dalam aplikasi mati untuk semua orang,
# tanpa galat di mana pun.
langkah "Unggah ke GitHub Releases"
if [ ! -r "$TOKEN_FILE" ]; then
  merah "Token tidak ada di $TOKEN_FILE."
  merah "Buat token dengan izin Contents: write pada $REPO_RILIS,"
  merah "simpan di berkas itu, lalu: chmod 600 $TOKEN_FILE"
  exit 1
fi

# Token dibaca ke variabel, tidak pernah ditulis ke argumen perintah:
# argumen terbaca siapa pun lewat `ps`.
TOKEN=$(tr -d '\r\n' < "$TOKEN_FILE")
API="https://api.github.com/repos/$REPO_RILIS"

minta() { curl -sS -H "Authorization: Bearer $TOKEN" \
               -H "Accept: application/vnd.github+json" "$@"; }

ID=$(minta "$API/releases/tags/$TAG" | python3 -c \
  "import json,sys;d=json.load(sys.stdin);print(d.get('id',''))" 2>/dev/null || true)

if [ -z "$ID" ]; then
  git tag -a "$TAG" -m "KaataGo $PENUH" 2>/dev/null || true
  git push origin "$TAG" 2>/dev/null || true
  ID=$(minta -X POST "$API/releases" \
        -d "{\"tag_name\":\"$TAG\",\"name\":\"KaataGo $VERSI\",\"draft\":false}" |
       python3 -c "import json,sys;print(json.load(sys.stdin)['id'])")
  hijau "Rilis $TAG dibuat."
else
  hijau "Rilis $TAG sudah ada, asetnya diganti."
fi

for nama in "$BERKAS" "KaataGo.apk"; do
  # Aset bernama sama harus dihapus dulu; GitHub menolak duplikat, dan
  # penolakannya tidak menggagalkan curl.
  lama=$(minta "$API/releases/$ID/assets" | python3 -c "
import json,sys
for a in json.load(sys.stdin):
    if a['name'] == '$nama':
        print(a['id'])
" || true)
  [ -n "$lama" ] && minta -X DELETE "$API/releases/assets/$lama" >/dev/null

  curl -sS --fail -X POST \
    -H "Authorization: Bearer $TOKEN" \
    -H "Content-Type: application/vnd.android.package-archive" \
    --data-binary "@build/app/outputs/flutter-apk/$nama" \
    "https://uploads.github.com/repos/$REPO_RILIS/releases/$ID/assets?name=$nama" \
    >/dev/null
  hijau "Terunggah: $nama"
done

# ── 5. Tautan unduh di landing page ────────────────────────────────
#
# Sesudah unggahan, bukan sebelum: tombol Download yang menunjuk rilis
# yang belum ada memberi 404 kepada calon merchant.
langkah "Perbarui tautan di landing page"
sed -i '' -E \
  "s#(var APK_URL = \")[^\"]*(\";)#\1https://github.com/$REPO_RILIS/releases/download/$TAG/$BERKAS\2#" \
  web/landing-page/index.html
grep -n 'var APK_URL' web/landing-page/index.html

cat <<PESAN

$(hijau "Rilis $PENUH selesai diunggah.")

Yang TIDAK dikerjakan skrip ini, karena keduanya keputusan:

  1. Terbitkan pengumuman pembaruan
     Tulis naskahnya di rilis/$VERSI.md — seluruhnya jadi isinya,
     judulnya dibuat otomatis dari versinya —
     lalu:  ./tool/umumkan.sh $VERSI
     Atau lewat Superadmin → Pengumuman → tab "Update Aplikasi".
     Baru sesudah ini, dan baru sesudah Anda memasang APK-nya di satu
     HP: notifikasi yang terkirim tidak bisa ditarik.

  2. Kosongkan kolom gambar lama
     Empat berkas supabase/*_kosongkan_kolom_lama.sql — dan hanya
     setelah orang benar-benar memasang $VERSI, bukan setelah
     diumumkan. Di situlah egressnya turun.

Jangan lupa commit perubahan pubspec dan landing page, lalu dorong ke
prod-deploy-setup supaya tombol Download-nya ikut terbit.
PESAN
