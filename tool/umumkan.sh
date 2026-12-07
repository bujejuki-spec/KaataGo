#!/usr/bin/env bash
# KaataGo — terbitkan pengumuman pembaruan.
#
#   ./tool/umumkan.sh 3.24.1
#
# Membaca rilis/<versi>.md sebagai ISI pengumuman. Judulnya dibakukan:
# "Pembaruan KaataGo <versi> sudah tersedia".
#
# ── Kenapa terpisah dari rilis.sh ───────────────────────────────────
#
# Rilis bisa dibatalkan; pengumuman tidak. Aset di GitHub bisa diganti
# dalam satu menit, tapi notifikasi yang sudah mendarat di layar orang
# tetap di sana — menyuruh mereka memasang versi yang baru saja
# ditarik. Yang tersisa cuma pengumuman kedua yang menjelaskan yang
# pertama.
#
# Jadi urutannya disengaja: rilis dulu, pasang di satu HP, pastikan
# jalan, baru umumkan.
#
# Tidak ada konfirmasi yang diminta — itu permintaan pemiliknya, 7 Des
# 2026. Konsekuensinya: penjaga otomatis di bawah adalah SATU-SATUNYA
# yang berdiri di antara perintah ini dan notifikasi di layar orang.
# Memanggil skrip ini berarti menerbitkan. Jangan dijalankan untuk
# "melihat naskahnya dulu" — untuk itu: cat rilis/<versi>.md
#
# ── Kenapa lewat supabase db query, bukan REST ──────────────────────
#
# Menulis ke app_announcements butuh kewenangan superadmin. Memakai
# REST berarti menaruh service_role key di suatu tempat yang dibaca
# skrip — kunci yang melewati SELURUH kebijakan RLS, demi satu insert.
#
# `supabase db query --linked` memakai sesi CLI yang sudah masuk. Tidak
# ada kunci baru yang perlu disimpan di mana pun.
set -euo pipefail

cd "$(dirname "$0")/.."

merah() { printf '\033[31m%s\033[0m\n' "$*" >&2; }
hijau() { printf '\033[32m%s\033[0m\n' "$*"; }

VERSI="${1:-}"
if [ -z "$VERSI" ]; then
  merah "Pakai: ./tool/umumkan.sh <versi>   (contoh: 3.24.1)"
  exit 1
fi

NASKAH="rilis/${VERSI}.md"
if [ ! -f "$NASKAH" ]; then
  merah "$NASKAH tidak ada."
  merah "Tulis dulu naskahnya; judulnya dibuat otomatis dari versinya."
  exit 1
fi

# Judulnya DIBAKU, bukan diambil dari baris pertama naskahnya.
#
# Baris pertama naskah dulu jadi judul pengumuman, dan hasilnya judul
# seperti "Pembaruan 3.24.4 — saldo non-tunai yang hilang, dan kartu QR
# yang tidak lagi polos": terpotong di tengah di kotak masuk, di
# notifikasi, dan di daftar pengumuman. Yang terbaca merchant cuma
# separuh kalimat yang berhenti tanpa sebab.
#
# Satu bentuk untuk semua rilis, dan versinya ikut yang benar-benar
# dirilis. Baris pertama naskah tetap dipakai — sebagai pembuka
# isinya, bukan dibuang: di situ biasanya tertulis pokok pembaruannya.
JUDUL="Pembaruan KaataGo ${VERSI} sudah tersedia"
ISI=$(sed '/./,$!d' "$NASKAH")

if [ -z "${ISI// }" ]; then
  merah "Isinya kosong di $NASKAH."
  exit 1
fi

# Satu-satunya cara dollar-quote di bawah bisa bocor.
case "$JUDUL$ISI" in
  *'$jdl$'*|*'$isi$'*)
    merah "Teksnya memuat \$jdl\$ atau \$isi\$ — ganti penandanya dulu."
    exit 1 ;;
esac

# Versinya harus cocok dengan yang benar-benar dirilis. Pengumuman
# yang menyebut versi yang tidak ada membuat orang mencari pembaruan
# yang tidak akan pernah muncul.
PUBSPEC=$(grep '^version:' pubspec.yaml | awk '{print $2}')
if [ "${PUBSPEC%%+*}" != "$VERSI" ]; then
  merah "pubspec menyebut ${PUBSPEC%%+*}, tapi Anda mengumumkan $VERSI."
  exit 1
fi

# Dan APK-nya harus benar-benar sudah ada di sana. Ini penjaga yang
# paling berguna di seluruh skrip: mengumumkan sebelum mengunggah
# membuat setiap orang mengunduh 109 MB untuk memasang versi yang
# sudah mereka punya.
URL="https://github.com/bujejuki-spec/KaataGo-LandingPage/releases/download/v${VERSI}/KaataGo-${VERSI}.apk"
KODE=$(curl -sIL -o /dev/null -w '%{http_code}' "$URL")
if [ "$KODE" != "200" ]; then
  merah "APK v$VERSI belum ada di GitHub Releases (HTTP $KODE)."
  merah "Jalankan ./tool/rilis.sh dulu."
  exit 1
fi
hijau "APK v$VERSI ada di GitHub Releases."

echo
echo "────────────────────────────────────────────────────────────"
printf '\033[1m%s\033[0m\n\n' "$JUDUL"
echo "$ISI"
echo "────────────────────────────────────────────────────────────"

# Berapa perangkat yang akan menerima notifikasinya. Angka ini yang
# membuat konfirmasinya berarti: "terbitkan?" tanpa angka adalah
# pertanyaan yang selalu dijawab ya.
echo
echo "Menghitung penerima..."
HITUNG=$(mktemp -t kaatago-hitung)
trap 'rm -f "$HITUNG" "${TMP:-}"' EXIT
echo "select count(*) as perangkat_aktif from device_tokens;" > "$HITUNG"
supabase db query --linked -f "$HITUNG" ||
  echo "(gagal menghitung — lanjut saja, angkanya cuma keterangan)"

echo
echo "Menerbitkan..."

# Disusun sebagai berkas, bukan --query sebaris: isinya teks bebas
# berisi petik dan baris baru, dan merangkainya ke satu baris perintah
# adalah cara paling mudah mengirim pengumuman yang terpotong di
# tengah kalimat.
TMP=$(mktemp -t kaatago-umumkan)

# Judul dan isinya dibungkus dollar-quote, bukan petik tunggal yang
# di-escape. Teks pengumuman ditulis manusia: di dalamnya ada apostrof,
# baris baru, dan tanda kutip. Satu petik yang lolos bukan membuat
# perintahnya gagal — itu akan menyenangkan — tapi memotong isinya di
# tengah kalimat dan tetap mengirimkannya.
{
  printf "insert into app_announcements\n"
  printf "  (title, body, category, version, download_url, audience, created_by)\n"
  printf "values (\n"
  printf "  \$jdl\$%s\$jdl\$,\n" "$JUDUL"
  printf "  \$isi\$%s\$isi\$,\n" "$ISI"
  printf "  'update',\n"
  printf "  '%s',\n" "$VERSI"
  printf "  '%s',\n" "$URL"
  printf "  'all',\n"
  printf "  'skrip umumkan.sh'\n"
  printf ");\n"
  printf "select id, title, version, created_at from app_announcements\n"
  printf " order by created_at desc limit 1;\n"
} > "$TMP"

supabase db query --linked -f "$TMP"

hijau "Pengumuman $VERSI terbit."
echo
echo "Yang tersisa, dan hanya setelah orang benar-benar MEMASANG $VERSI"
echo "— bukan setelah diumumkan:"
echo
echo "  supabase/qris_statis_kosongkan_kolom_lama.sql"
echo "  supabase/logo_resto_kosongkan_kolom_lama.sql"
echo "  supabase/bukti_bayar_kosongkan_kolom_lama.sql"
echo "  supabase/bukti_setoran_kosongkan_kolom_lama.sql"
