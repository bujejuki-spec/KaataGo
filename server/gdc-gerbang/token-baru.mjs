// Menerbitkan token untuk satu aplikasi.
//
// Dijalankan DI VPS:
//   node token-baru.mjs kaatago
//
// Tokennya dicetak SEKALI, lalu hanya sidiknya yang disimpan. Tidak ada
// cara membacanya lagi dari token.json — itu memang maksudnya. Kalau
// hilang, terbitkan yang baru; yang lama berhenti berlaku begitu
// barisnya diganti.

import { randomBytes, createHash } from "node:crypto";
import { readFileSync, writeFileSync, existsSync } from "node:fs";

const BERKAS = process.env.TOKEN_FILE || "/opt/gdc-gerbang/token.json";
const nama = (process.argv[2] ?? "").trim();

if (!/^[a-z0-9-]{3,32}$/.test(nama)) {
  console.error("Sebutkan nama aplikasi: huruf kecil, angka, strip. Contoh: kaatago");
  process.exit(1);
}

const token = randomBytes(32).toString("base64url");
const sidik = createHash("sha256").update(token).digest("hex");

const daftar = existsSync(BERKAS)
  ? JSON.parse(readFileSync(BERKAS, "utf8"))
  : {};

// Token lama aplikasi ini dibuang: satu aplikasi satu token, supaya
// mencabut berarti benar-benar mencabut.
for (const [s, n] of Object.entries(daftar)) if (n === nama) delete daftar[s];
daftar[sidik] = nama;

writeFileSync(BERKAS, JSON.stringify(daftar, null, 2) + "\n", { mode: 0o600 });

console.log(`
Token untuk ${nama} — disalin sekarang, tidak bisa dibaca lagi:

  ${token}

Setel di aplikasinya, lalu muat ulang gerbang:

  systemctl reload-or-restart gdc-gerbang
`);
