#!/usr/bin/env bash
#
# Memasang gerbang GDC di VPS Ubuntu 22.04/24.04 yang masih kosong.
#
# Dijalankan DI VPS sebagai root:
#   bash pasang.sh <nama-host>
#
# <nama-host> adalah nama domain yang sudah menunjuk ke VPS ini.
# Belum punya domain? sslip.io menerjemahkan IP jadi nama:
#   bash pasang.sh 203.0.113.9.sslip.io
#
# TLS-nya diurus Caddy lewat Let's Encrypt. HTTPS bukan hiasan di sini:
# yang lewat adalah token aplikasi dan nominal tagihan.

set -euo pipefail

HOST="${1:-}"
[[ -n "$HOST" ]] || { echo "Sebutkan nama host. Contoh: bash pasang.sh 203.0.113.9.sslip.io"; exit 1; }

command -v apt-get >/dev/null || { echo "Skrip ini untuk Ubuntu/Debian."; exit 1; }
[[ $EUID -eq 0 ]] || { echo "Jalankan sebagai root."; exit 1; }

for berkas in gerbang.mjs token-baru.mjs bersama/gdc.ts bersama/gdc_va.ts; do
  [[ -f "$berkas" ]] || { echo "Berkas $berkas tidak ikut tersalin ke VPS."; exit 1; }
done

echo "▸ Paket dasar"
apt-get update -qq
apt-get install -y -qq curl ca-certificates debian-keyring debian-archive-keyring apt-transport-https ufw

# Node 24, bukan 20: gerbang mengimpor bersama/gdc.ts apa adanya, dan
# pelepasan tipe TypeScript baru jalan tanpa flag sejak Node 22.18.
# Modul tanda tangan sengaja TIDAK disalin ulang jadi JavaScript —
# satu salinan yang bisa berbeda dari aslinya adalah persis cara
# tanda tangan mulai menolak tanpa ada yang tahu sebabnya.
echo "▸ Node.js 24"
if ! command -v node >/dev/null || [[ "$(node -p 'process.versions.node.split(".")[0]')" -lt 22 ]]; then
  curl -fsSL https://deb.nodesource.com/setup_24.x | bash - >/dev/null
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
id gdcgerbang >/dev/null 2>&1 || useradd --system --no-create-home --shell /usr/sbin/nologin gdcgerbang
install -d -o gdcgerbang -g gdcgerbang -m 750 /opt/gdc-gerbang
install -d -o gdcgerbang -g gdcgerbang -m 750 /opt/gdc-gerbang/bersama
install -o gdcgerbang -g gdcgerbang -m 640 gerbang.mjs      /opt/gdc-gerbang/gerbang.mjs
install -o gdcgerbang -g gdcgerbang -m 640 token-baru.mjs   /opt/gdc-gerbang/token-baru.mjs
install -o gdcgerbang -g gdcgerbang -m 640 bersama/gdc.ts    /opt/gdc-gerbang/bersama/gdc.ts
install -o gdcgerbang -g gdcgerbang -m 640 bersama/gdc_va.ts /opt/gdc-gerbang/bersama/gdc_va.ts

[[ -f /opt/gdc-gerbang/token.json ]] || {
  umask 077
  echo '{}' > /opt/gdc-gerbang/token.json
  chown gdcgerbang:gdcgerbang /opt/gdc-gerbang/token.json
}

# Kredensial GDC diisi TANGAN, bukan oleh skrip ini. Private key dan
# client secret tidak boleh lewat skrip yang riwayatnya tersimpan.
if [[ ! -f /opt/gdc-gerbang/env ]]; then
  umask 077
  cat > /opt/gdc-gerbang/env <<'ENVISI'
GDC_BASE_URL=https://neo-sandbox-api.gdc.co.id
GDC_CLIENT_KEY=
GDC_CLIENT_SECRET=
GDC_PARTNER_ID=
GDC_CHANNEL_ID=
GDC_ACCOUNT_NUMBER=
GDC_PRIVATE_KEY_FILE=/opt/gdc-gerbang/gdc-private.pem
ENVISI
  chown gdcgerbang:gdcgerbang /opt/gdc-gerbang/env
  chmod 600 /opt/gdc-gerbang/env
  KOSONG=true
else
  KOSONG=false
fi

cat > /etc/systemd/system/gdc-gerbang.service <<UNIT
[Unit]
Description=KaataGo — gerbang GDCPay
After=network-online.target

[Service]
User=gdcgerbang
WorkingDirectory=/opt/gdc-gerbang
EnvironmentFile=/opt/gdc-gerbang/env
ExecStart=/usr/bin/node /opt/gdc-gerbang/gerbang.mjs
Restart=always
RestartSec=2
NoNewPrivileges=true
PrivateTmp=true
ProtectSystem=strict
ProtectHome=true
ReadWritePaths=/opt/gdc-gerbang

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
systemctl enable gdc-gerbang >/dev/null
systemctl restart caddy

echo
echo "IP yang didaftarkan ke whitelist GDC:"
curl -fsS https://api.ipify.org || echo "(gagal membaca IP keluar)"
echo; echo

if $KOSONG; then
  cat <<AKHIR
Gerbangnya BELUM dijalankan — kredensial GDC masih kosong. Lanjutkan:

  1. Salin private key dari laptop:
       scp ~/.config/kaatago/gdc/gdc-private.pem root@<ip>:/opt/gdc-gerbang/gdc-private.pem
       chown gdcgerbang:gdcgerbang /opt/gdc-gerbang/gdc-private.pem
       chmod 600 /opt/gdc-gerbang/gdc-private.pem

  2. Isi kredensial dari GDC:
       nano /opt/gdc-gerbang/env

  3. Terbitkan token untuk tiap aplikasi (dicetak sekali saja):
       cd /opt/gdc-gerbang && node token-baru.mjs kaatago

  4. Jalankan:
       systemctl start gdc-gerbang
       curl https://${HOST}/sehat
AKHIR
else
  systemctl restart gdc-gerbang
  sleep 2
  if curl -fsS "https://${HOST}/sehat" >/dev/null 2>&1; then
    echo "✓ Gerbang hidup di https://${HOST}"
  else
    echo "✗ https://${HOST}/sehat belum menjawab — cek: journalctl -u gdc-gerbang -n 30"
  fi
fi
