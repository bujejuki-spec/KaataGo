#!/usr/bin/env bash
#
# KaataGo — rilis sekali jalan.
#
#   0. analyze + seluruh tes — rilis berhenti kalau ada yang merah
#      (darurat: LEWATI_TES=1 scripts/release.sh)
#   1. build APK release
#   2. salin ke folder "KaataGo Realase/" dengan nama bernomor versi
#   3. unggah sebagai aset GitHub Release di repo landing page
#   4. hapus rilis lama supaya cuma yang terbaru yang tersisa
#   5. tulis ulang nomor versi & ukuran di landing page, lalu push
#
# Aset rilis sengaja TIDAK di-commit ke Git. Git menyimpan setiap versi
# file selamanya, jadi APK 78 MB yang "dihapus" di commit berikutnya
# tetap tinggal di riwayat — sepuluh rilis berarti repo 780 MB yang harus
# diunduh siapa pun yang clone. GitHub Release menyimpan asetnya di luar
# riwayat, dan URL "releases/latest/download/KaataGo.apk" selalu menunjuk
# ke yang terbaru sehingga link di landing page tidak pernah perlu ganti.
#
# Butuh sebuah GitHub Personal Access Token berizin `repo`, dibaca dari
# (urut prioritas):
#   - variabel lingkungan GITHUB_TOKEN
#   - berkas ~/.config/kaatago/release-token
#
# Pakai:
#   scripts/release.sh              rilis versi yang tertulis di pubspec
#   scripts/release.sh --dry-run    jalankan semuanya kecuali unggah & push
#   scripts/release.sh --ulang      timpa rilis yang versinya sudah terbit
#   LEWATI_TES=1 scripts/release.sh   lewati analyze & tes (darurat saja)

set -euo pipefail

APP_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# Repo yang BENAR-BENAR disajikan ke pengunjung.
#
# Sampai rilis 3.25.0 baris ini menunjuk "KaataGo Web" — repo
# KaataGo-LandingPage. Repo itu rapi dan selalu terbaru, dan tidak ada
# satu pun pengunjung yang pernah melihatnya: Vercel menyajikan
# bujejuki-spec.github.io, folder landing-page/.
#
# Jadi empat rilis berturut-turut memperbarui halaman yang tidak
# pernah dibuka siapa pun, sementara halaman yang sungguhan dibuka
# orang tertinggal di 3.24.0 dengan tombol unduh yang menunjuk rilis
# yang sudah dihapus.
#
# Tidak ada yang gagal saat itu terjadi. Skripnya melaporkan berhasil,
# commit-nya terbit, dan halamannya memang berubah — cuma bukan
# halaman yang itu. Kegagalan yang melapor sukses adalah kegagalan
# yang bertahan paling lama.
#
# Aset APK-nya TETAP di KaataGo-LandingPage; yang pindah cuma
# halamannya.
WEB_DIR="$(cd "$APP_DIR/.." && pwd)/KaataGo Landing"
WEB_PAGE="$WEB_DIR/landing-page"
RELEASE_DIR="$APP_DIR/KaataGo Realase"
REPO="bujejuki-spec/KaataGo-LandingPage"

DRY_RUN=false
[[ "${1:-}" == "--dry-run" ]] && DRY_RUN=true

log()  { printf '\n\033[1;34m▸ %s\033[0m\n' "$*"; }
fail() { printf '\n\033[1;31m✗ %s\033[0m\n' "$*" >&2; exit 1; }

# ── Prasyarat ────────────────────────────────────────────────────────
[[ -d "$WEB_DIR" ]] || fail "Repo landing page tidak ditemukan di: $WEB_DIR"
[[ -d "$WEB_PAGE" ]] || fail "Folder halaman tidak ditemukan di: $WEB_PAGE"
command -v python3 >/dev/null || fail "python3 tidak tersedia."

TOKEN="${GITHUB_TOKEN:-}"
if [[ -z "$TOKEN" && -f "$HOME/.config/kaatago/release-token" ]]; then
  TOKEN="$(tr -d '[:space:]' < "$HOME/.config/kaatago/release-token")"
fi
if [[ -z "$TOKEN" && "$DRY_RUN" == false ]]; then
  fail "Token GitHub belum ada.

Buat sekali di https://github.com/settings/tokens (klasik, centang scope 'repo'),
lalu simpan:

  mkdir -p ~/.config/kaatago
  printf '%s' 'TOKEN_KAMU' > ~/.config/kaatago/release-token
  chmod 600 ~/.config/kaatago/release-token"
fi

VERSION="$(grep '^version:' "$APP_DIR/pubspec.yaml" | awk '{print $2}' | cut -d+ -f1)"
BUILD="$(grep '^version:' "$APP_DIR/pubspec.yaml" | awk '{print $2}' | cut -d+ -f2)"
[[ -n "$VERSION" ]] || fail "Tidak bisa membaca version dari pubspec.yaml"
TAG="v$VERSION"

log "Merilis KaataGo $VERSION (build $BUILD)"
$DRY_RUN && echo "  (dry run — tidak ada yang diunggah atau di-push)"

# ── 0. Versi ini sudah pernah terbit? ────────────────────────────────
#
# Menjalankan ulang rilis untuk versi yang sama bukan sekadar mubazir.
# Rilisnya dihapus lalu dibuat ulang — dan yang ikut hilang bersamanya
# angka unduhan yang belum sempat dipanen. Pengumumannya juga terkirim
# dua kali ke seluruh kotak masuk, dan yang menerimanya tidak punya cara
# tahu itu kabar yang sama.
#
# Kalau memang disengaja — build gagal separuh jalan, misalnya — lewati
# dengan --ulang.
if ! $DRY_RUN && [[ "${1:-}" != "--ulang" ]]; then
  SUDAH="$(curl -sS -o /dev/null -w '%{http_code}' \
    -H "Authorization: Bearer $TOKEN" \
    -H "Accept: application/vnd.github+json" \
    "https://api.github.com/repos/$REPO/releases/tags/$TAG" || echo 000)"
  if [[ "$SUDAH" == "200" ]]; then
    fail "Rilis $TAG sudah ada di GitHub.

Naikkan versinya di pubspec.yaml, atau — kalau memang mau menimpa yang
sudah ada — jalankan:

  scripts/release.sh --ulang"
  fi
fi

# ── 1. Tes ───────────────────────────────────────────────────────────
#
# Rilis 3.29.1 terbit membawa kebocoran galat mentah ke layar kasir:
# penjaganya SUDAH ada di test/, cuma tidak ada yang menjalankannya
# karena skrip ini langsung membangun APK. Tesnya baru dijalankan
# sesudah rilis, dan yang merah itu sudah terlanjur di tangan merchant.
#
# Jadi gerbangnya sekarang di sini, sebelum build. Rilis berhenti
# kalau analyze bergalat atau ada satu tes merah.
#
# LEWATI_TES=1 ada untuk keadaan darurat — perbaikan yang harus terbit
# sekarang juga sementara ada tes merah yang tidak berhubungan. Ia
# mencetak peringatan supaya tidak jadi kebiasaan diam-diam.
log "Analyze & tes"
export PATH="$HOME/development/flutter/bin:$PATH"
export JAVA_HOME="${JAVA_HOME:-$HOME/Library/Java/JavaVirtualMachines/jdk-17.0.13+11/Contents/Home}"

if [[ "${LEWATI_TES:-}" == "1" ]]; then
  printf '  \033[1;33m⚠ LEWATI_TES=1 — analyze & tes DILEWATI atas permintaan.\033[0m\n'
else
  ( cd "$APP_DIR" && flutter analyze lib test ) \
    || fail "flutter analyze bergalat — rilis dibatalkan."
  ( cd "$APP_DIR" && flutter test ) \
    || fail "Ada tes yang merah — rilis dibatalkan. Perbaiki dulu, atau LEWATI_TES=1 scripts/release.sh kalau memang darurat."
  echo "  analyze bersih, semua tes hijau"
fi

# ── 2. Build ─────────────────────────────────────────────────────────
log "Build APK release"
# Arsitekturnya disaring di android/app/build.gradle (abiFilters),
# bukan di sini: pustaka native pihak ketiga datang sebagai AAR dan
# hanya abiFilters yang membuangnya. Disetel di dua tempat, yang satu
# pasti ketinggalan.
# Konfigurasinya WAJIB datang dari .env, tidak boleh dari nilai bawaan
# di lib/supabase_config.dart.
#
# Nilai bawaan itu sengaja ada supaya `flutter run` jalan tanpa setelan
# apa pun — tapi ia juga cara proyek Supabase yang sudah ditinggalkan
# bertahan hidup di dalam APK. Sudah pernah terjadi: konsol web tayang
# berbulan-bulan menunjuk proyek lama, dan tidak ada yang sadar karena
# aplikasinya jalan normal, cuma menghadap database yang salah.
#
# Build RILIS karena itu menolak berjalan tanpa define lengkap. Yang
# lupa menyetel .env mendapat galat di sini, bukan APK yang diam-diam
# salah alamat di tangan merchant.
DEFINES=$("$APP_DIR/tool/dart_define.sh") || fail "Gagal membaca .env."
[[ -n "$DEFINES" ]] || fail ".env kosong atau tidak ada — rilis butuh konfigurasinya."

for kunci in SUPABASE_URL SUPABASE_PUBLISHABLE_KEY GOOGLE_WEB_CLIENT_ID WEB_BASE_URL; do
  [[ "$DEFINES" == *"--dart-define=$kunci="* ]] || fail "$kunci tidak ada di .env."
done

printf '  Supabase: %s\n' \
  "$(printf '%s' "$DEFINES" | sed -n 's|.*--dart-define=SUPABASE_URL=https://\([a-z]*\)\..*|\1|p')"

# shellcheck disable=SC2086
( cd "$APP_DIR" && flutter build apk --release $DEFINES )

BUILT="$APP_DIR/build/app/outputs/flutter-apk/app-release.apk"
[[ -f "$BUILT" ]] || fail "APK hasil build tidak ditemukan."

mkdir -p "$RELEASE_DIR"
LOCAL_COPY="$RELEASE_DIR/KaataGo-Release-$VERSION.apk"
cp "$BUILT" "$LOCAL_COPY"

SIZE_MB="$(( $(stat -f%z "$BUILT") / 1048576 ))"
log "APK siap — ${SIZE_MB} MB → $LOCAL_COPY"

# ── 3. Rilis GitHub ──────────────────────────────────────────────────
if $DRY_RUN; then
  log "Lewati unggah rilis (dry run)"
else
  log "Menerbitkan rilis $TAG"
  GITHUB_TOKEN="$TOKEN" python3 "$APP_DIR/scripts/github_release.py" \
    "$REPO" "$TAG" "KaataGo $VERSION" \
    "Build $BUILD · ${SIZE_MB} MB · Android 6.0 ke atas" \
    "$BUILT" "$WEB_PAGE/downloads.json"
fi

# ── 4. Landing page ──────────────────────────────────────────────────
log "Menyesuaikan nomor versi di landing page"
python3 - "$WEB_PAGE/index.html" "$VERSION" "$SIZE_MB" "$REPO" "$TAG" <<'PY'
import re, sys
path, version, size, repo, tag = sys.argv[1:6]
html = open(path).read()

# Penanda yang hilang berarti halamannya akan diam-diam terus menampilkan
# versi lama — lebih baik gagal keras daripada merilis halaman yang
# berbohong soal versinya. Diperiksa keberadaannya, bukan perubahannya:
# merilis ulang versi yang sama sah-sah saja dan tidak boleh dianggap
# galat.
for marker in ('<code id="app-version">', '<span id="app-size">', 'var APK_URL'):
    if marker not in html:
        sys.exit(f'Penanda {marker} tidak ditemukan di index.html')

html = re.sub(r'(<code id="app-version">)[^<]*(</code>)', rf'\g<1>{version}\g<2>', html)
html = re.sub(r'(<span id="app-size">)[^<]*(</span>)', rf'\g<1>± {size} MB\g<2>', html)

# Tautannya TANPA nomor versi, dan itu disengaja.
#
# Dulu ia menunjuk KaataGo-{version}.apk di tag rilisnya. Nama berkas
# yang mendarat di HP orang jadi bisa dibedakan — tapi harganya baru
# ketahuan belakangan: tautan itu mati begitu rilisnya dihapus, dan
# halaman yang sudah tersimpan di cache HP orang TIDAK ikut diperbarui
# saat halaman barunya terbit.
#
# Jadi orang yang membuka halaman ini minggu lalu, lalu menekan Unduh
# hari ini, mendapat 404 dari GitHub. Dia tidak tahu halamannya basi;
# yang dia tahu aplikasinya tidak bisa diunduh.
#
# releases/latest/download/KaataGo.apk selalu menunjuk rilis terbaru,
# apa pun isi cache-nya dan berapa pun rilis lama yang sudah dihapus.
# Aset bernomor versi tetap diunggah untuk yang mau memilih sendiri.
#
# Nomor versinya tetap tampil di halaman — yang hilang cuma nomor di
# nama berkasnya, dan berkas yang bisa diunduh mengalahkan nama yang
# rapi pada berkas yang tidak ada.
apk = f'https://github.com/{repo}/releases/latest/download/KaataGo.apk'
html = re.sub(r'(var APK_URL = ")[^"]*(")', rf'\g<1>{apk}\g<2>', html)

open(path, 'w').write(html)
print(f'  versi → {version}, ukuran → ± {size} MB')
print('  tautan unduh → releases/latest/download/KaataGo.apk')
PY

if $DRY_RUN; then
  log "Lewati commit & push landing page (dry run)"
else
  if git -C "$WEB_DIR" diff --quiet -- landing-page; then
    log "Landing page sudah sesuai — tidak ada yang perlu di-commit"
  else
    log "Commit & push landing page"
    # HANYA folder halamannya. Akar repo ini berisi build konsol
    # Flutter yang diterbitkan alur lain; `add -A` akan menyeretnya
    # ikut masuk ke commit rilis tanpa ada yang memintanya.
    git -C "$WEB_DIR" add -A landing-page
    git -C "$WEB_DIR" commit -q -m "Rilis KaataGo $VERSION

Nomor versi dan ukuran unduhan mengikuti build $BUILD. APK-nya ada di
GitHub Release $TAG; link unduh di halaman ini menunjuk ke
releases/latest/download sehingga tidak perlu ikut berubah."
    git -C "$WEB_DIR" push -q origin main
  fi
fi

# ── 5. Pengumuman di kotak masuk ─────────────────────────────────────
#
# Diumumkan dari sini, bukan diketik ulang lewat akun Super Admin.
# Dua langkah terpisah yang harus diingat berurutan berarti suatu saat
# yang kedua terlewat — dan pembaruan yang tidak diumumkan sama saja
# dengan pembaruan yang tidak pernah dirilis.
#
# Kuncinya bukan service role key. Yang dititipkan ke laptop ini hanya
# kunci bersama yang kemampuannya persis satu: menerbitkan pengumuman
# versi. Kalau laptopnya bocor, yang bisa dilakukan orang paling jauh
# mengumumkan versi palsu.
#
# Proyek lama (rqxuwcylaackdoojjycv) SUDAH DIHAPUS — domainnya NXDOMAIN,
# dan rilis 3.28.0 mengumumkan ke sana lalu menjawab "tidak ada jawaban".
# Dulu alamat ini memang sengaja menunjuk ke sana karena APK merchant
# yang beredar membaca kotak masuk dari proyek lama. Alasan itu gugur
# bersama proyeknya: APK lama tidak punya apa pun untuk dibaca lagi,
# jadi satu-satunya jalan bagi merchant adalah memasang APK baru.
ANNOUNCE_FN="https://ftqamhvrdwikocnamwpg.supabase.co/functions/v1/publish-release"
ANNOUNCE_SECRET_FILE="$HOME/.config/kaatago/release-hook-secret"

log "Mengumumkan ke kotak masuk"
if $DRY_RUN; then
  printf '  (dry-run) dilewati\n'
elif [[ ! -f "$ANNOUNCE_SECRET_FILE" ]]; then
  # Bukan kegagalan rilis. APK-nya sudah terbit dan bisa diunduh; yang
  # belum cuma kabarnya, dan itu masih bisa dikirim manual.
  printf '  dilewati — %s belum ada\n' "$ANNOUNCE_SECRET_FILE"
else
  # Catatan rilisnya diambil dari docs/CATATAN-RILIS.md, bagian yang
  # judulnya sama dengan versi ini. Versi tanpa bagiannya tetap terbit —
  # pengumumannya memakai kalimat umum, dan itu lebih baik daripada
  # menahan rilis karena catatannya belum sempat ditulis.
  ANNOUNCE_BODY=$(python3 "$APP_DIR/scripts/catatan_rilis.py" \
    "$APP_DIR/docs/CATATAN-RILIS.md" "$VERSION")

  ANNOUNCE_RESULT=$(curl -s -X POST "$ANNOUNCE_FN" \
    -H "Content-Type: application/json" \
    -H "x-kaata-release-secret: $(cat "$ANNOUNCE_SECRET_FILE")" \
    -d "$ANNOUNCE_BODY" || true)
  printf '  %s\n' "${ANNOUNCE_RESULT:-tidak ada jawaban}"
fi

log "Selesai — KaataGo $VERSION"
