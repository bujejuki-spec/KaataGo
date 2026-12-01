#!/usr/bin/env bash
#
# KaataGo — menerbitkan kunci untuk stack Supabase yang di-self-host.
#
# Stack Supabase memakai tiga nilai yang HARUS saling cocok secara
# kriptografis: JWT_SECRET, ANON_KEY, dan SERVICE_ROLE_KEY. Dua yang
# terakhir adalah JWT yang ditandatangani dengan yang pertama.
#
# Berkas .env.example bawaannya berisi nilai contoh yang dipublikasikan
# di dokumentasi Supabase — artinya siapa pun bisa menerbitkan token
# sebagai siapa pun di instalasimu. Memakainya apa adanya sama dengan
# tidak memasang kunci sama sekali.
#
# Pakai:
#   scripts/kunci_stack_supabase.sh
#
# Keluarannya ditempel ke .env stack-nya, dan ANON_KEY-nya ke
# lib/supabase_config.dart.

set -euo pipefail

command -v node >/dev/null || {
  echo "node belum ada — dipakai untuk menandatangani JWT-nya." >&2
  exit 1
}

# 40 byte acak, base64url. Panjang ini bukan selera: HS256 memakai
# kuncinya apa adanya, dan kunci pendek bisa ditebak dengan mencoba.
RAHASIA=$(node -e "console.log(require('crypto').randomBytes(40).toString('base64url'))")

# Berlaku sepuluh tahun. Token ini bukan sesi orang — ia penanda peran
# yang tertanam di APK dan di konfigurasi server. Masa berlaku pendek
# berarti seluruh merchant kehilangan akses serentak pada hari token
# itu kedaluwarsa, tanpa ada yang mengingatnya.
node -e "
const c = require('crypto');
const rahasia = process.argv[1];
const b64 = (o) => Buffer.from(JSON.stringify(o)).toString('base64url');
const terbit = (peran) => {
  const now = Math.floor(Date.now() / 1000);
  const head = b64({ alg: 'HS256', typ: 'JWT' });
  const body = b64({ role: peran, iss: 'supabase', iat: now,
                     exp: now + 60 * 60 * 24 * 365 * 10 });
  const sig = c.createHmac('sha256', rahasia)
               .update(head + '.' + body).digest('base64url');
  return head + '.' + body + '.' + sig;
};

console.log('# ── Tempel ke .env stack Supabase ──────────────────────');
console.log('JWT_SECRET=' + rahasia);
console.log('ANON_KEY=' + terbit('anon'));
console.log('SERVICE_ROLE_KEY=' + terbit('service_role'));
console.log('DASHBOARD_PASSWORD=' + c.randomBytes(18).toString('base64url'));
console.log('SECRET_KEY_BASE=' + c.randomBytes(48).toString('hex'));
console.log('VAULT_ENC_KEY=' + c.randomBytes(16).toString('hex'));
console.log();
console.log('# ── Tempel ANON_KEY di atas ke lib/supabase_config.dart ─');
console.log('# static const anonKey = \'<ANON_KEY>\';');
" "$RAHASIA"

cat <<'CATATAN'

# ── Yang harus diingat ─────────────────────────────────────────────────
#
# SERVICE_ROLE_KEY melewati seluruh RLS. Ia hanya boleh ada di server —
# tidak pernah di APK, tidak pernah di repo, tidak pernah di berkas yang
# dikirim ke siapa pun.
#
# ANON_KEY memang ikut terkompilasi ke dalam APK, dan itu baik-baik
# saja: yang menahan orang membaca data merchant lain bukan kunci ini,
# melainkan RLS. Pastikan RLS-nya memang terpasang di Aiven — tanpa itu,
# kunci yang ada di tiap APK jadi kunci ke seluruh database.
#
# Simpan JWT_SECRET. Kehilangannya berarti seluruh token yang beredar
# tidak bisa diverifikasi lagi, dan satu-satunya jalan keluar adalah
# menerbitkan ulang semuanya lalu merilis APK baru.
CATATAN
