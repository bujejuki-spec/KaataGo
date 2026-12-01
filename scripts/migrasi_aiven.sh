#!/usr/bin/env bash
#
# KaataGo — memindahkan skema dan data dari Supabase ke PostgreSQL Aiven.
#
# Dipakai bersama docs/MIGRASI-AIVEN.md. Skrip ini mengerjakan bagian
# databasenya saja; menyalakan stack Supabase ada di dokumen itu.
#
# Dibuat sebagai skrip, bukan daftar perintah untuk disalin: urutan dan
# benderanya yang menentukan berhasil-tidaknya, dan satu bendera yang
# terlewat saat menyalin gagalnya tidak langsung terlihat — ia terlihat
# berminggu-minggu kemudian sebagai angka laporan yang tidak cocok.
#
# Pakai:
#   export SUMBER='postgresql://postgres.xxx:SANDI@...pooler.supabase.com:5432/postgres'
#   export TUJUAN='postgres://avnadmin:SANDI@...aivencloud.com:PORT/defaultdb?sslmode=require'
#
#   scripts/migrasi_aiven.sh periksa      # prasyarat dan sambungan saja
#   scripts/migrasi_aiven.sh ambil        # salin dari Supabase ke berkas
#   scripts/migrasi_aiven.sh pulihkan     # tulis berkas itu ke Aiven
#   scripts/migrasi_aiven.sh bandingkan   # hitung barisnya di kedua sisi
#
# Dipecah empat, bukan satu perintah: langkah `ambil` tidak menyentuh
# apa pun dan bisa diulang kapan saja, sementara `pulihkan` menulis.
# Digabung, satu kegagalan di tengah memaksa mengulang semuanya — dan
# yang paling lama justru bagian yang tidak bermasalah.

set -euo pipefail

AKAR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
KELUARAN="$AKAR/migrasi-aiven"

# Tabel yang ikut dipindahkan datanya. Skema `public` saja — `auth`,
# `storage`, dan `realtime` milik stack Supabase, dan ia memasang
# tabelnya sendiri saat pertama jalan.
SKEMA_DATA="public"

log()  { printf '\n\033[1;34m▸ %s\033[0m\n' "$*"; }
ok()   { printf '  \033[1;32m✓\033[0m %s\n' "$*"; }
fail() { printf '\n\033[1;31m✗ %s\033[0m\n' "$*" >&2; exit 1; }

# Kredensial dibaca dari berkas, bukan diketik di terminal.
#
# Diketik, ia tertinggal di riwayat shell; dioper lewat argumen, ia
# terlihat di daftar proses mesin ini. Berkasnya dibaca, tidak pernah
# dicetak.
BERKAS_KREDENSIAL="${BERKAS_KREDENSIAL:-$HOME/.config/kaatago/aiven.env}"

muat_kredensial() {
  if [[ -z "${SUMBER:-}" || -z "${TUJUAN:-}" ]] && [[ -f "$BERKAS_KREDENSIAL" ]]; then
    # shellcheck disable=SC1090
    set -a; source "$BERKAS_KREDENSIAL"; set +a
  fi
}

perlu_env() {
  muat_kredensial
  [[ -n "${SUMBER:-}" ]] || fail "SUMBER belum disetel.

  export SUMBER='postgresql://postgres.xxx:SANDI@…pooler.supabase.com:5432/postgres'

Ambil dari Dashboard Supabase → Connect. Pakai Session pooler kalau
jaringanmu tidak punya IPv6.

Atau taruh keduanya di $BERKAS_KREDENSIAL:

  mkdir -p ~/.config/kaatago
  cat > ~/.config/kaatago/aiven.env <<'EOF'
  SUMBER='postgresql://…'
  TUJUAN='postgres://…'
  EOF
  chmod 600 ~/.config/kaatago/aiven.env"
  [[ -n "${TUJUAN:-}" ]] || fail "TUJUAN belum disetel.

  export TUJUAN='postgres://avnadmin:SANDI@…aivencloud.com:PORT/defaultdb?sslmode=require'

Ambil dari konsol Aiven → Service URI."
}

# ── periksa ──────────────────────────────────────────────────────────
cmd_periksa() {
  log "Prasyarat"
  for c in pg_dump psql; do
    command -v "$c" >/dev/null || fail "$c belum ada.

  brew install libpq && brew link --force libpq"
    ok "$c $("$c" --version | awk '{print $NF}')"
  done

  perlu_env

  log "Sambungan"
  # Sandinya tidak pernah dicetak: psql membaca URI-nya dari argumen,
  # dan yang ditampilkan hanya jawabannya.
  local v
  v=$(psql "$SUMBER" -tAc 'select version()' 2>&1) \
    || fail "Supabase tidak bisa disambung: $v"
  ok "Supabase — ${v:0:40}…"

  v=$(psql "$TUJUAN" -tAc 'select version()' 2>&1) \
    || fail "Aiven tidak bisa disambung: $v"
  ok "Aiven — ${v:0:40}…"

  log "Ekstensi di Aiven"
  for e in pgcrypto pg_cron; do
    if psql "$TUJUAN" -tAc \
      "select 1 from pg_extension where extname='$e'" | grep -q 1; then
      ok "$e aktif"
    else
      printf '  \033[1;33m!\033[0m %s belum aktif — aktifkan dari konsol Aiven\n' "$e"
    fi
  done

  # pg_net memang tidak ada di Aiven. Disebut di sini supaya tidak
  # ditemukan sebagai kejutan setelah pemulihan berjalan separuh.
  printf '  \033[1;33m!\033[0m pg_net TIDAK tersedia di Aiven — pemicu push\n'
  printf '    notification tidak akan terpasang. Lihat docs/MIGRASI-AIVEN.md.\n'

  log "Isi database sumber"
  psql "$SUMBER" -tAc "
    select count(*) || ' tabel di public'
      from information_schema.tables
     where table_schema='public' and table_type='BASE TABLE'"
}

# ── ambil ────────────────────────────────────────────────────────────
cmd_ambil() {
  perlu_env
  mkdir -p "$KELUARAN"

  log "Mengambil skema"
  # --no-owner dan --no-privileges: pemilik objek di Supabase adalah
  # peran yang tidak ada di Aiven, dan mempertahankannya membuat tiap
  # pernyataan gagal dengan "role does not exist".
  pg_dump "$SUMBER" \
    --schema-only --no-owner --no-privileges \
    --schema="$SKEMA_DATA" \
    -f "$KELUARAN/skema.sql"
  ok "$(wc -l < "$KELUARAN/skema.sql" | tr -d ' ') baris → migrasi-aiven/skema.sql"

  if [[ "${1:-}" == "--tanpa-data" ]]; then
    log "Data dilewati (--tanpa-data)"
    return
  fi

  log "Mengambil data"
  # --column-inserts, bukan COPY: lebih lambat, tapi bertahan terhadap
  # perbedaan urutan kolom antara kedua sisi. Data KaataGo masih kecil,
  # jadi lambatnya tidak terasa — sementara satu kolom yang bergeser
  # diam-diam menaruh nilai di kolom yang salah.
  pg_dump "$SUMBER" \
    --data-only --no-owner --no-privileges \
    --schema="$SKEMA_DATA" --column-inserts \
    -f "$KELUARAN/data.sql"
  ok "$(wc -l < "$KELUARAN/data.sql" | tr -d ' ') baris → migrasi-aiven/data.sql"

  log "Selesai. Periksa dulu isinya sebelum 'pulihkan'."
  printf '  Terutama: apakah ada baris yang membawa rahasia\n'
  printf '  (kunci gateway, token) yang tidak seharusnya ikut pindah.\n'
}

# ── pulihkan ─────────────────────────────────────────────────────────
cmd_pulihkan() {
  perlu_env
  [[ -f "$KELUARAN/skema.sql" ]] || fail "Jalankan 'ambil' dulu."

  log "Peran dan skema yang diharapkan stack Supabase"
  if psql "$TUJUAN" -tAc \
    "select 1 from pg_roles where rolname='authenticator'" | grep -q 1; then
    ok "sudah ada"
  else
    fail "Peran belum dibuat.

Jalankan dulu, sebagai avnadmin:

  psql \"\$TUJUAN\" -f supabase/aiven_bootstrap_roles.sql

Ganti kata sandinya lebih dulu di blok PENGATURAN berkas itu, dan pakai
nilai yang sama di .env stack Supabase-nya."
  fi

  # Pernyataan yang pasti ditolak Aiven dikomentari dulu, ke SALINAN —
  # berkas dump aslinya tidak disentuh, supaya selalu bisa dibandingkan
  # dengan apa yang sebenarnya ada di Supabase.
  #
  # Yang dikomentari dicatat, bukan dibuang diam-diam: migrasi yang
  # "berhasil" setelah beberapa baris dilewati tanpa jejak adalah
  # migrasi yang tidak bisa dipercaya enam bulan lagi.
  log "Merapikan yang tidak berlaku di Aiven"
  python3 - "$KELUARAN/skema.sql" "$KELUARAN/skema-siap.sql" \
            "$KELUARAN/dilewati.txt" <<'RAPI'
import re, sys
masuk, keluar, catatan = sys.argv[1], sys.argv[2], sys.argv[3]

# Aiven sudah punya skema public, dan tidak memberi hak membuat
# ekstensi di luar yang disediakannya.
POLA = [
    (r'^CREATE SCHEMA public;$',        'skema public sudah ada di Aiven'),
    (r'^CREATE EXTENSION .*pg_net.*$',  'pg_net tidak tersedia di Aiven'),
    (r'^COMMENT ON EXTENSION .*$',      'butuh hak pemilik ekstensi'),
    (r'^ALTER .* OWNER TO "?supabase_\w+"?;$', 'peran Supabase tidak ada di Aiven'),
    # Pemicu Database Webhook: memanggil Edge Function lewat skema
    # supabase_functions, yang hanya ada di Supabase. Inilah jalur push
    # notification — ia TIDAK akan berfungsi di Aiven sampai
    # panggilannya dipindahkan ke sisi aplikasi.
    (r'.*supabase_functions\.', 'skema supabase_functions hanya ada di Supabase'),
]

hasil, dilewati = [], []
for i, baris in enumerate(open(masuk), 1):
    polos = baris.rstrip('\n')
    alasan = next((a for p, a in POLA if re.match(p, polos)), None)
    if alasan:
        dilewati.append(f'{i}: {polos}   # {alasan}')
        hasil.append('-- [dilewati migrasi] ' + polos + '\n')
    else:
        hasil.append(baris)

open(keluar, 'w').writelines(hasil)
open(catatan, 'w').write('\n'.join(dilewati) + ('\n' if dilewati else ''))
print(f'  {len(dilewati)} baris dilewati → migrasi-aiven/dilewati.txt')
RAPI

  log "Memulihkan skema"
  psql "$TUJUAN" --single-transaction --variable ON_ERROR_STOP=1 \
    -f "$KELUARAN/skema-siap.sql" \
    || fail "Skema gagal dipulihkan.

Galat yang paling sering: ALTER ... OWNER TO \"supabase_admin\".
Komentari baris-baris itu di migrasi-aiven/skema.sql lalu ulangi."
  ok "skema terpasang"

  if [[ ! -f "$KELUARAN/data.sql" ]]; then
    log "Tidak ada data.sql — berhenti di skema saja"
    return
  fi

  log "Memulihkan data"
  # session_replication_role = replica mematikan pemicu selama
  # pemulihan. Tanpa itu, tiap baris pesanan yang masuk memicu
  # jurnalnya lagi, notifikasinya lagi, dan pengurangan stoknya lagi —
  # data yang sudah benar jadi terhitung dua kali, dan tidak ada galat
  # yang memberitahukannya.
  psql "$TUJUAN" --single-transaction --variable ON_ERROR_STOP=1 \
    --command 'SET session_replication_role = replica' \
    -f "$KELUARAN/data.sql" \
    || fail "Data gagal dipulihkan."
  ok "data terpasang"

  log "Jangan lupa: bandingkan"
  printf '  scripts/migrasi_aiven.sh bandingkan\n'
}

# ── bandingkan ───────────────────────────────────────────────────────
cmd_bandingkan() {
  perlu_env
  log "Jumlah baris per tabel"

  local q="
    select table_name
      from information_schema.tables
     where table_schema='public' and table_type='BASE TABLE'
     order by table_name"

  local beda=0
  while read -r t; do
    [[ -n "$t" ]] || continue
    local a b
    a=$(psql "$SUMBER" -tAc "select count(*) from public.\"$t\"" 2>/dev/null || echo '?')
    b=$(psql "$TUJUAN" -tAc "select count(*) from public.\"$t\"" 2>/dev/null || echo '?')
    if [[ "$a" == "$b" ]]; then
      [[ "$a" == "0" ]] || ok "$(printf '%-28s %s' "$t" "$a")"
    else
      printf '  \033[1;31m✗\033[0m %-28s Supabase %s · Aiven %s\n' "$t" "$a" "$b"
      beda=$((beda + 1))
    fi
  done < <(psql "$SUMBER" -tAc "$q")

  if [[ "$beda" -eq 0 ]]; then
    log "Semua tabel cocok."
  else
    fail "$beda tabel tidak cocok. Jangan alihkan aplikasinya dulu."
  fi
}

# ── changelog ────────────────────────────────────────────────────────
#
# Dicatat dari hasil ukur, bukan dari ingatan. Catatan migrasi yang
# ditulis belakangan selalu menjadi versi yang paling enak dibaca, bukan
# versi yang terjadi — dan yang membacanya enam bulan lagi memerlukan
# yang kedua.
cmd_changelog() {
  perlu_env
  local keluar="$AKAR/docs/CATATAN-MIGRASI-AIVEN.md"
  local waktu; waktu=$(date '+%Y-%m-%d %H:%M %Z')

  local tabel_sumber tabel_tujuan baris_sumber baris_tujuan fungsi_tujuan policy_tujuan
  tabel_sumber=$(psql "$SUMBER" -tAc "select count(*) from information_schema.tables where table_schema='public' and table_type='BASE TABLE'")
  tabel_tujuan=$(psql "$TUJUAN" -tAc "select count(*) from information_schema.tables where table_schema='public' and table_type='BASE TABLE'")
  fungsi_tujuan=$(psql "$TUJUAN" -tAc "select count(*) from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public'")
  policy_tujuan=$(psql "$TUJUAN" -tAc "select count(*) from pg_policies where schemaname='public'")

  {
    printf '# Catatan migrasi — Supabase → Aiven\n\n'
    printf 'Dibuat `scripts/migrasi_aiven.sh changelog` pada %s.\n' "$waktu"
    printf 'Angkanya dihitung dari kedua database saat itu juga, bukan ditulis tangan.\n\n'
    printf '## Ringkasan\n\n'
    printf '| | Supabase | Aiven |\n|---|---:|---:|\n'
    printf '| Tabel di `public` | %s | %s |\n' "$tabel_sumber" "$tabel_tujuan"
    printf '| Fungsi di `public` | — | %s |\n' "$fungsi_tujuan"
    printf '| Kebijakan RLS | — | %s |\n\n' "$policy_tujuan"
    printf '## Baris per tabel\n\n'
    printf '| Tabel | Supabase | Aiven | |\n|---|---:|---:|---|\n'
  } > "$keluar"

  local beda=0
  while read -r t; do
    [[ -n "$t" ]] || continue
    baris_sumber=$(psql "$SUMBER" -tAc "select count(*) from public.\"$t\"" 2>/dev/null || echo '?')
    baris_tujuan=$(psql "$TUJUAN" -tAc "select count(*) from public.\"$t\"" 2>/dev/null || echo '?')
    [[ "$baris_sumber" == "0" && "$baris_tujuan" == "0" ]] && continue
    if [[ "$baris_sumber" == "$baris_tujuan" ]]; then
      printf '| `%s` | %s | %s | ✓ |\n' "$t" "$baris_sumber" "$baris_tujuan" >> "$keluar"
    else
      printf '| `%s` | %s | %s | **beda** |\n' "$t" "$baris_sumber" "$baris_tujuan" >> "$keluar"
      beda=$((beda + 1))
    fi
  done < <(psql "$SUMBER" -tAc "select table_name from information_schema.tables where table_schema='public' and table_type='BASE TABLE' order by table_name")

  {
    printf '\n'
    if [[ "$beda" -eq 0 ]]; then
      printf 'Seluruh tabel cocok.\n\n'
    else
      printf '**%s tabel tidak cocok.** Jangan alihkan aplikasinya sebelum ini nol.\n\n' "$beda"
    fi
    printf '## Yang TIDAK ikut pindah\n\n'
    printf -- '- **`pg_net`** — tidak ada di Aiven. Pemicu push notification dan\n'
    printf -- '  pencairan voucher tidak berfungsi sampai panggilannya dipindahkan\n'
    printf -- '  ke sisi aplikasi. Gagalnya diam: pemicunya jalan, panggilannya\n'
    printf -- '  tidak pernah terkirim.\n'
    printf -- '- **Akun pengguna (`auth.users`)** — sengaja tidak dipindahkan.\n'
    printf -- '  Tidak ada kolom yang menunjuk ke sana, dan karyawan dikenali lewat\n'
    printf -- '  email. Orang cukup login Google lagi.\n'
    printf -- '- **Berkas Storage** — yang terbawa cuma metadatanya.\n'
    printf -- '- **Edge Function** — `publish-release` harus di-deploy terpisah.\n\n'
    printf '## Sesudah ini\n\n'
    printf -- '1. Nyalakan stack Supabase (lihat `docs/MIGRASI-AIVEN.md` Langkah 3)\n'
    printf -- '2. Terbitkan kunci: `scripts/kunci_stack_supabase.sh`\n'
    printf -- '3. Ganti `url` dan `anonKey` di `lib/supabase_config.dart`\n'
    printf -- '4. Daftarkan alamat callback baru di Google Cloud Console\n'
    printf -- '5. Periksa RLS menahan: masuk sebagai karyawan merchant A,\n'
    printf -- '   pastikan data merchant B tidak terbaca\n'
  } >> "$keluar"

  log "Catatan ditulis"
  printf '  %s\n' "docs/CATATAN-MIGRASI-AIVEN.md"
  [[ "$beda" -eq 0 ]] || fail "$beda tabel tidak cocok."
}

case "${1:-}" in
  periksa)    cmd_periksa ;;
  ambil)      shift; cmd_ambil "$@" ;;
  pulihkan)   cmd_pulihkan ;;
  bandingkan) cmd_bandingkan ;;
  changelog)  cmd_changelog ;;
  *)
    cat <<'HELP'
KaataGo — migrasi database ke Aiven.

  scripts/migrasi_aiven.sh periksa                prasyarat dan sambungan
  scripts/migrasi_aiven.sh ambil [--tanpa-data]   salin dari Supabase
  scripts/migrasi_aiven.sh pulihkan               tulis ke Aiven
  scripts/migrasi_aiven.sh bandingkan             hitung baris kedua sisi
  scripts/migrasi_aiven.sh changelog              tulis catatan migrasinya

Perlu SUMBER dan TUJUAN sebagai variabel lingkungan. Lihat
docs/MIGRASI-AIVEN.md untuk langkah selengkapnya, termasuk menyalakan
stack Supabase-nya.
HELP
    exit 1 ;;
esac
