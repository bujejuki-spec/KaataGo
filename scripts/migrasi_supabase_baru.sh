#!/usr/bin/env bash
#
# KaataGo — pindah ke proyek Supabase baru, membawa master saja.
#
# Yang IKUT: struktur lengkap (tabel, RLS, fungsi, pemicu, view),
# bucket storage, dan segelintir baris yang bukan milik merchant mana
# pun. Yang TIDAK ikut: seluruh data merchant — pesanan, produk, foto,
# karyawan, pelanggan, absensi, jurnal, tagihan.
#
# Pakai:
#   export SUMBER='postgresql://postgres.LAMA:SANDI@...pooler.supabase.com:5432/postgres'
#   export TUJUAN='postgresql://postgres.BARU:SANDI@...pooler.supabase.com:5432/postgres'
#
#   scripts/migrasi_supabase_baru.sh periksa      # prasyarat saja, tidak menulis
#   scripts/migrasi_supabase_baru.sh ambil        # salin ke berkas, tidak menulis
#   scripts/migrasi_supabase_baru.sh pulihkan     # MENULIS ke proyek baru
#   scripts/migrasi_supabase_baru.sh tautkan      # sambungkan pengguna ke uid barunya
#   scripts/migrasi_supabase_baru.sh bandingkan   # hitung barisnya di kedua sisi
#
# ── Kenapa skemanya di-dump, bukan dijalankan dari supabase/*.sql ────
#
# Ada 233 berkas migrasi; JALANKAN-INI.sql cuma memuat 121 yang
# tertunda, dan bagian pertamanya sudah `alter table employees` — ia
# MENGANDAIKAN tabelnya sudah ada. Untuk proyek kosong itu tidak cukup.
#
# Lebih buruk: `_default_gl_accounts()` dinyatakan ulang di TIGA
# berkas, dan yang berlaku adalah yang terakhir dijalankan. Menjalankan
# ulang berkas-berkas itu di atas skema yang sudah benar bisa
# MEMUNDURKAN definisinya ke versi lama yang menjatuhkan empat akun —
# tanpa galat, tanpa tanda, sampai ada resto baru yang lahir dengan
# bagan akun yang kurang.
#
# pg_dump membaca keadaan AKHIR yang sebenarnya. Ia tidak bisa salah
# urutan karena tidak ada urutan yang perlu ditebak.
#
# ── Kenapa bucket diambil barisnya, bukan dijalankan berkasnya ───────
#
# Alasan yang sama. Keempat berkas yang membuat bucket juga memuat
# `create or replace function`, jadi menjalankannya untuk mendapatkan
# bucket berarti ikut menimpa fungsi yang sudah benar.

set -euo pipefail

AKAR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
KELUARAN="$AKAR/migrasi-supabase-baru"

# Pengguna yang disisakan. Satu-satunya yang bisa masuk sesudah pindah.
PENGGUNA='kaatago.app@gmail.com'

# ── Tabel global yang dibawa UTUH ────────────────────────────────────
#
# Tidak satu pun punya resto_id: isinya keputusan tentang KaataGo
# sendiri, bukan tentang merchant.
#
#   setelan_platform    setelan KaataGo.
#   bank_accounts       rekening perusahaan.
#   voucher_payout_config, push_config   konfigurasi.
TABEL_GLOBAL=(
  setelan_platform
  bank_accounts
  voucher_payout_config
  push_config
)

# ── Tabel yang dibawa HANYA milik resto platform ─────────────────────
#
# Baris `is_platform = true` bukan merchant: itu pembukuan KaataGo
# sendiri, dan employees.resto_id NOT NULL merujuk ke restaurants —
# jadi tanpa baris ini, pengguna yang disisakan pun tidak bisa berdiri.
#
# Yang ikut cuma yang bersifat master: bagan akunnya dan rekeningnya.
# Jurnal, transaksi, dan tagihannya TIDAK — itu riwayat, dan riwayat
# bukan master.
TABEL_PLATFORM=(
  gl_accounts
  expense_gl_accounts
  resto_bank_accounts
  settings
)

log()  { printf '\n\033[1;34m▸ %s\033[0m\n' "$*"; }
ok()   { printf '  \033[1;32m✓\033[0m %s\n' "$*"; }
warn() { printf '  \033[1;33m!\033[0m %s\n' "$*"; }
fail() { printf '\n\033[1;31m✗ %s\033[0m\n' "$*" >&2; exit 1; }

perlu_env() {
  [[ -n "${SUMBER:-}" ]] || fail "SUMBER belum disetel."
  [[ -n "${TUJUAN:-}" ]] || fail "TUJUAN belum disetel."
  [[ "$SUMBER" != "$TUJUAN" ]] || fail "SUMBER dan TUJUAN sama. Berhenti."
}

# Kolom sebuah tabel, dikutip dan urut — dipakai di kedua sisi supaya
# urutan kolom yang berbeda tidak diam-diam menaruh nilai di kolom
# yang salah.
#
# Kolom BENTUKAN dilewati. Ia dihitung sendiri oleh Postgres dan tidak
# bisa ditulisi; satu saja yang ikut disebut membuat seluruh \copy
# gagal. KaataGo punya dua — app_announcements.has_image dan
# billing_invoices.has_proof — dan akan bertambah.
kolom_dari() {
  psql "$1" -tAc "
    select string_agg(quote_ident(column_name), ', ' order by ordinal_position)
      from information_schema.columns
     where table_schema='public' and table_name='$2'
       and is_generated = 'NEVER'
       and identity_generation is null"
}

# ── periksa ──────────────────────────────────────────────────────────
cmd_periksa() {
  perlu_env
  log "Prasyarat"
  for c in pg_dump psql; do
    command -v "$c" >/dev/null || fail "$c tidak ada di PATH."
    ok "$c $("$c" --version | awk '{print $NF}')"
  done

  log "Sambungan"
  # Sandinya tidak pernah dicetak: psql membaca URI-nya dari argumen.
  psql "$SUMBER" -tAc 'select 1' >/dev/null 2>&1 \
    || fail "SUMBER tidak bisa disambungi. Proyeknya sedang di-pause?"
  ok "SUMBER menyahut"
  psql "$TUJUAN" -tAc 'select 1' >/dev/null 2>&1 \
    || fail "TUJUAN tidak bisa disambungi."
  ok "TUJUAN menyahut"

  log "Isi SUMBER"
  local n
  n=$(psql "$SUMBER" -tAc "select count(*) from information_schema.tables
        where table_schema='public' and table_type='BASE TABLE'")
  ok "$n tabel"
  n=$(psql "$SUMBER" -tAc "select count(*) from restaurants where is_platform")
  [[ "$n" == "1" ]] || warn "baris platform ada $n, diharapkan 1"
  [[ "$n" == "1" ]] && ok "baris platform ketemu"
  n=$(psql "$SUMBER" -tAc "select count(*) from employees where lower(email)='$PENGGUNA'")
  [[ "$n" == "1" ]] || warn "baris employees untuk $PENGGUNA ada $n, diharapkan 1"
  [[ "$n" == "1" ]] && ok "$PENGGUNA ketemu di employees"

  log "Isi TUJUAN"
  n=$(psql "$TUJUAN" -tAc "select count(*) from information_schema.tables
        where table_schema='public' and table_type='BASE TABLE'")
  if [[ "$n" != "0" ]]; then
    warn "TUJUAN sudah punya $n tabel di public."
    warn "Skrip ini mengandaikan proyek yang masih kosong."
  else
    ok "public masih kosong"
  fi
}

# ── ambil ────────────────────────────────────────────────────────────
#
# Tidak menyentuh apa pun. Boleh diulang kapan saja.
cmd_ambil() {
  perlu_env
  mkdir -p "$KELUARAN"

  log "Skema public"
  # --no-owner dan --no-privileges: pemilik objek di proyek lama adalah
  # peran yang id-nya berbeda di proyek baru.
  pg_dump "$SUMBER" \
    --schema-only --no-owner --no-privileges --schema=public \
    -f "$KELUARAN/skema.sql"
  ok "$(wc -l < "$KELUARAN/skema.sql" | tr -d ' ') baris → skema.sql"

  log "Bucket storage"
  # Barisnya saja, bukan berkas migrasinya — lihat catatan di kepala.
  pg_dump "$SUMBER" \
    --data-only --no-owner --no-privileges \
    --table=storage.buckets --column-inserts \
    -f "$KELUARAN/bucket.sql"
  ok "$(grep -c '^INSERT' "$KELUARAN/bucket.sql" || true) bucket → bucket.sql"

  log "Kebijakan storage.objects"
  psql "$SUMBER" -tAc "
    select string_agg(
      format('create policy %I on storage.objects for %s to %s using (%s)%s;',
             policyname, cmd, array_to_string(roles, ', '),
             coalesce(qual, 'true'),
             case when with_check is null then ''
                  else ' with check (' || with_check || ')' end),
      E'\n')
      from pg_policies
     where schemaname='storage' and tablename='objects'" \
    > "$KELUARAN/storage_policy.sql"
  ok "$(grep -c 'create policy' "$KELUARAN/storage_policy.sql" || true) kebijakan"

  log "Data master"
  : > "$KELUARAN/muat_data.sh"
  local t kolom n
  for t in "${TABEL_GLOBAL[@]}"; do
    kolom=$(kolom_dari "$SUMBER" "$t") || true
    [[ -n "$kolom" ]] || { warn "$t tidak ada di SUMBER, dilewati"; continue; }
    psql "$SUMBER" -q -c \
      "\copy (select $kolom from public.$t) to '$KELUARAN/$t.csv' with (format csv)"
    n=$(wc -l < "$KELUARAN/$t.csv" | tr -d ' ')
    printf '%s\t%s\n' "$t" "$kolom" >> "$KELUARAN/muat_data.sh"
    ok "$t — $n baris"
  done

  # Baris platform lebih dulu: yang lain merujuk padanya.
  kolom=$(kolom_dari "$SUMBER" restaurants)
  psql "$SUMBER" -q -c \
    "\copy (select $kolom from public.restaurants where is_platform) to '$KELUARAN/restaurants.csv' with (format csv)"
  printf '%s\t%s\n' restaurants "$kolom" >> "$KELUARAN/muat_data.sh"
  ok "restaurants — $(wc -l < "$KELUARAN/restaurants.csv" | tr -d ' ') baris (platform saja)"

  for t in "${TABEL_PLATFORM[@]}"; do
    kolom=$(kolom_dari "$SUMBER" "$t") || true
    [[ -n "$kolom" ]] || { warn "$t tidak ada di SUMBER, dilewati"; continue; }
    psql "$SUMBER" -q -c \
      "\copy (select $kolom from public.$t where resto_id in (select id from restaurants where is_platform)) to '$KELUARAN/$t.csv' with (format csv)"
    printf '%s\t%s\n' "$t" "$kolom" >> "$KELUARAN/muat_data.sh"
    ok "$t — $(wc -l < "$KELUARAN/$t.csv" | tr -d ' ') baris (platform saja)"
  done

  # Pengguna yang disisakan.
  kolom=$(kolom_dari "$SUMBER" employees)
  psql "$SUMBER" -q -c \
    "\copy (select $kolom from public.employees where lower(email)='$PENGGUNA') to '$KELUARAN/employees.csv' with (format csv)"
  printf '%s\t%s\n' employees "$kolom" >> "$KELUARAN/muat_data.sh"
  ok "employees — $(wc -l < "$KELUARAN/employees.csv" | tr -d ' ') baris ($PENGGUNA saja)"

  log "Selesai mengambil. Periksa isinya sebelum 'pulihkan'."
  printf '  Terutama: apakah ada baris yang membawa rahasia\n'
  printf '  (kunci gateway, token push) yang tidak seharusnya ikut.\n'
  printf '  Berkasnya di: %s\n' "$KELUARAN"
}

# ── pulihkan ─────────────────────────────────────────────────────────
#
# SATU-SATUNYA langkah yang menulis.
cmd_pulihkan() {
  perlu_env
  [[ -f "$KELUARAN/skema.sql" ]] || fail "Jalankan 'ambil' dulu."

  log "Skema"
  # Tanpa --single-transaction: sebagian pernyataan Supabase (extension,
  # grant ke peran bawaan) bisa gagal tanpa merusak apa pun, dan satu
  # galat yang membatalkan seluruh skema memaksa mengulang semuanya.
  psql "$TUJUAN" -v ON_ERROR_STOP=0 -f "$KELUARAN/skema.sql" \
    > "$KELUARAN/pulihkan-skema.log" 2>&1 || true
  local galat
  # psql menulis galatnya sebagai "psql:berkas.sql:123: ERROR: ...",
  # tidak pernah diawali ERROR di kolom pertama. Pola '^ERROR' lama
  # karena itu SELALU menghasilkan nol, dan setiap pemulihan melapor
  # bersih apa pun yang terjadi — termasuk pemicu push yang gagal
  # dibuat dan baru ketahuan dari 'bandingkan'.
  galat=$(grep -cE '(^|: )ERROR:' "$KELUARAN/pulihkan-skema.log" || true)

  # "already exists" wajar: beberapa objek sudah ada sebelum skemanya
  # dijalankan. Selain itu tidak, dan yang selain itu yang dicetak.
  local serius
  serius=$(grep -E '(^|: )ERROR:' "$KELUARAN/pulihkan-skema.log" \
    | grep -v 'already exists' || true)

  if [[ -z "$serius" ]]; then
    ok "skema dijalankan — $galat galat, semuanya 'already exists'"
  else
    warn "skema dijalankan — $galat galat, $(printf '%s\n' "$serius" | wc -l | tr -d ' ') di antaranya BUKAN 'already exists':"
    printf '%s\n' "$serius" | sed 's/^/      /'
  fi
  [[ "$galat" == "0" ]] || warn "Baca lognya. Galat 'already exists' aman; selain itu tidak."

  log "Bucket storage"
  psql "$TUJUAN" -v ON_ERROR_STOP=0 -f "$KELUARAN/bucket.sql" >/dev/null 2>&1 || true
  ok "$(psql "$TUJUAN" -tAc 'select count(*) from storage.buckets') bucket di TUJUAN"

  if [[ -s "$KELUARAN/storage_policy.sql" ]]; then
    psql "$TUJUAN" -v ON_ERROR_STOP=0 -f "$KELUARAN/storage_policy.sql" >/dev/null 2>&1 || true
    ok "kebijakan storage dipasang"
  fi

  log "Data master"
  local t kolom
  while IFS=$'\t' read -r t kolom; do
    [[ -n "$t" ]] || continue
    [[ -f "$KELUARAN/$t.csv" ]] || continue

    # gl_accounts dan expense_gl_accounts DIGABUNG, tidak ditimpa.
    #
    # Ada pemicu insert di restaurants yang menyemai bagan akun dari
    # _default_gl_accounts(). Barisnya sudah ada sebelum CSV-nya sempat
    # dimuat, dan \copy menyerah di baris pertama — 20 akun bawaan
    # menang atas 24 akun proyek lama, empat akun suntingan hilang
    # tanpa ada yang menyebutkannya.
    #
    # Pemicunya TIDAK ditahan, meski itu menyelesaikan tabrakannya.
    # Pemicu yang sama juga melahirkan resto_billing, resto_slug dan
    # level_groups, dan ketiganya tidak ada di daftar salin — menahan
    # pemicunya akan membuat semuanya tidak pernah lahir. Itu menukar
    # satu lubang diam dengan lubang diam yang lain.
    #
    # Jadi barisnya dimasukkan lewat tabel sementara: yang baru
    # ditambahkan, yang sudah disemai disesuaikan isinya ke nilai
    # proyek lama.
    if [[ "$t" == "gl_accounts" || "$t" == "expense_gl_accounts" ]]; then
      local kunci isi
      if [[ "$t" == "gl_accounts" ]]; then
        kunci='(resto_id, payment_method)'
        isi='gl_code = excluded.gl_code, gl_name = excluded.gl_name'
      else
        kunci='(resto_id, gl_code)'
        isi='gl_name = excluded.gl_name'
      fi
      cat > "$KELUARAN/_gabung.sql" <<SQL
begin;
create temp table _m (like public.$t) on commit drop;
\copy _m ($kolom) from '$KELUARAN/$t.csv' with (format csv)
insert into public.$t ($kolom) select $kolom from _m
on conflict $kunci do update set $isi;
commit;
SQL
      if psql "$TUJUAN" -q -v ON_ERROR_STOP=1 -f "$KELUARAN/_gabung.sql" 2>&1; then
        ok "$t digabung"
      else
        warn "$t GAGAL digabung"
      fi
      rm -f "$KELUARAN/_gabung.sql"
      continue
    fi

    psql "$TUJUAN" -q -c \
      "\copy public.$t ($kolom) from '$KELUARAN/$t.csv' with (format csv)" \
      && ok "$t dimuat" || warn "$t GAGAL dimuat"
  done < "$KELUARAN/muat_data.sh"

  log "Selesai menulis."
  printf '  Berikutnya: buat %s di dashboard proyek baru\n' "$PENGGUNA"
  printf '  (Authentication → Users → Add user), lalu jalankan "tautkan".\n'
}

# ── tautkan ──────────────────────────────────────────────────────────
#
# auth.users TIDAK ikut pindah: sandinya ter-hash dengan kunci proyek
# lama, dan menyalin hash-nya ke proyek lain tidak membuatnya bisa
# dipakai masuk. Akunnya dibuat ulang di dashboard.
#
# Tidak ada yang perlu disambungkan: `employees` dikenali dari EMAIL,
# bukan dari uid auth. Jadi langkah ini MEMERIKSA, bukan menulis —
# memastikan keduanya benar-benar bertemu di email yang sama sebelum
# kamu menutup proyek lama.
cmd_tautkan() {
  perlu_env
  log "Memeriksa $PENGGUNA di proyek baru"

  local n
  n=$(psql "$TUJUAN" -tAc \
    "select count(*) from auth.users where lower(email)='$PENGGUNA'")
  if [[ "$n" == "1" ]]; then
    ok "ada di auth.users"
  else
    fail "belum ada di auth.users. Buat dulu: Authentication → Users → Add user."
  fi

  n=$(psql "$TUJUAN" -tAc \
    "select count(*) from employees where lower(email)='$PENGGUNA'")
  [[ "$n" == "1" ]] || fail "baris employees-nya tidak ada. Jalankan 'pulihkan' dulu."
  ok "ada di employees"

  log "Barisnya"
  psql "$TUJUAN" -tAc \
    "select 'peran: ' || role || ', aktif: ' || active
       from employees where lower(email)='$PENGGUNA'"

  n=$(psql "$TUJUAN" -tAc "select count(*) from employees")
  [[ "$n" == "1" ]] && ok "employees berisi 1 baris — hanya dia" \
                    || warn "employees berisi $n baris, diharapkan 1"
}

# ── bandingkan ───────────────────────────────────────────────────────
cmd_bandingkan() {
  perlu_env
  log "Struktur"
  printf '  %-28s %8s %8s\n' '' SUMBER TUJUAN
  local a b
  for apa in \
    "tabel:select count(*) from information_schema.tables where table_schema='public' and table_type='BASE TABLE'" \
    "fungsi:select count(*) from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public'" \
    "kebijakan RLS:select count(*) from pg_policies where schemaname='public'" \
    "pemicu:select count(*) from information_schema.triggers where trigger_schema='public'" \
    "bucket:select count(*) from storage.buckets"
  do
    a=$(psql "$SUMBER" -tAc "${apa#*:}" 2>/dev/null || echo '?')
    b=$(psql "$TUJUAN" -tAc "${apa#*:}" 2>/dev/null || echo '?')
    printf '  %-28s %8s %8s %s\n' "${apa%%:*}" "$a" "$b" \
      "$([[ "$a" == "$b" ]] && echo '' || echo '←beda')"
  done

  log "Baris per tabel di TUJUAN"
  printf '  Yang BUKAN master harus 0.\n\n'
  psql "$TUJUAN" -tAc "
    select table_name from information_schema.tables
     where table_schema='public' and table_type='BASE TABLE'
     order by table_name" | while read -r t; do
    [[ -n "$t" ]] || continue
    b=$(psql "$TUJUAN" -tAc "select count(*) from public.\"$t\"" 2>/dev/null || echo '?')
    [[ "$b" == "0" ]] || printf '  %-34s %s\n' "$t" "$b"
  done
}

case "${1:-}" in
  periksa)    cmd_periksa ;;
  ambil)      shift; cmd_ambil "$@" ;;
  pulihkan)   cmd_pulihkan ;;
  tautkan)    cmd_tautkan ;;
  bandingkan) cmd_bandingkan ;;
  *) sed -n '2,40p' "$0" | sed 's/^# \{0,1\}//'; exit 1 ;;
esac
