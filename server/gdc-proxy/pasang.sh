#!/usr/bin/env bash
#
# Memasang proxy GDC di VPS Ubuntu 22.04/24.04 yang masih kosong.
#
# Dijalankan DI VPS sebagai root:
#   bash pasang.sh <nama-host>
#
# <nama-host> adalah nama domain yang menunjuk ke VPS ini. Kalau belum
# punya domain, pakai sslip.io yang menerjemahkan IP jadi nama:
#   bash pasang.sh 203.0.113.9.sslip.io
#
# TLS-nya diurus Caddy lewat Let's Encrypt. HTTPS bukan hiasan di sini:
# yang lewat adalah header Authorization dan tanda tangan SNAP.

set -euo pipefail

HOST="${1:-}"
[[ -n "$HOST" ]] || { echo "Sebutkan nama host. Contoh: bash pasang.sh 203.0.113.9.sslip.io"; exit 1; }

command -v apt-get >/dev/null || { echo "Skrip ini untuk Ubuntu/Debian."; exit 1; }
[[ $EUID -eq 0 ]] || { echo "Jalankan sebagai root."; exit 1; }

echo "▸ Paket dasar"
apt-get update -qq
apt-get install -y -qq curl ca-certificates debian-keyring debian-archive-keyring apt-transport-https ufw

echo "▸ Node.js 20"
if ! command -v node >/dev/null; then
  curl -fsSL https://deb.nodesource.com/setup_20.x | bash - >/dev/null
  apt-get install -y -qq nodejs
fi
node --version

echo "▸ Caddy"
if ! command -v caddy >/dev/null; then
  curl -1sLf https://dl.cloudsmith.io/public/caddy/stable/gpg.key \
    | gpg --dearmor -o /usr/share/keyrings/caddy-stable-archive-keyring.gpg
  curl -1sLf https://dl.cloudsmith.io/public/caddy/stable/debian.deb.txt \
    > /etc/apt/sources.list.d/caddy-stable.list
  apt-get update -qq
  apt-get install -y -qq caddy
fi

echo "▸ Pengguna & berkas"
id gdcproxy >/dev/null 2>&1 || useradd --system --no-create-home --shell /usr/sbin/nologin gdcproxy
install -d -o gdcproxy -g gdcproxy -m 750 /opt/gdc-proxy
install -o gdcproxy -g gdcproxy -m 640 proxy.mjs /opt/gdc-proxy/proxy.mjs

# Secret dibuat DI SINI, di mesin yang memakainya. Tidak pernah lewat
# papan ketik orang, tidak pernah lewat riwayat shell.
if [[ ! -f /opt/gdc-proxy/env ]]; then
  umask 077
  printf 'PROXY_SECRET=%s\n' "$(openssl rand -hex 32)" > /opt/gdc-proxy/env
  chown gdcproxy:gdcproxy /opt/gdc-proxy/env
  chmod 600 /opt/gdc-proxy/env
  BARU=true
else
  BARU=false
fi

cat > /etc/systemd/system/gdc-proxy.service <<UNIT
[Unit]
Description=KaataGo — proxy GDCPay
After=network-online.target

[Service]
User=gdcproxy
EnvironmentFile=/opt/gdc-proxy/env
ExecStart=/usr/bin/node /opt/gdc-proxy/proxy.mjs
Restart=always
RestartSec=2
NoNewPrivileges=true
PrivateTmp=true
ProtectSystem=strict
ProtectHome=true

[Install]
WantedBy=multi-user.target
UNIT

cat > /etc/caddy/Caddyfile <<CADDY
${HOST} {
	reverse_proxy 127.0.0.1:8787
}
CADDY

echo "▸ Firewall"
ufw allow 22/tcp  >/dev/null
ufw allow 80/tcp  >/dev/null
ufw allow 443/tcp >/dev/null
ufw --force enable >/dev/null

systemctl daemon-reload
systemctl enable --now gdc-proxy >/dev/null
systemctl restart caddy

sleep 3
echo
if curl -fsS "https://${HOST}/sehat" >/dev/null 2>&1; then
  echo "✓ Proxy hidup di https://${HOST}"
else
  echo "✗ https://${HOST}/sehat belum menjawab — cek: journalctl -u caddy -n 30"
fi

echo
echo "IP yang didaftarkan ke GDC:"
curl -fsS https://api.ipify.org || echo "(gagal membaca IP keluar)"
echo
if $BARU; then
  echo
  echo "Secretnya ada di /opt/gdc-proxy/env — setel yang sama di Supabase:"
  echo
  echo "  supabase secrets set GDC_PROXY_SECRET=\"\$(sudo sed -n 's/^PROXY_SECRET=//p' /opt/gdc-proxy/env)\" --project-ref ftqamhvrdwikocnamwpg"
  echo "  supabase secrets set GDC_PROXY_URL=\"https://${HOST}\" --project-ref ftqamhvrdwikocnamwpg"
fi
