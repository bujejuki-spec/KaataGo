// KaataGo — proxy ber-IP tetap untuk GDCPay.
//
// GDC mewajibkan IP pemanggil masuk whitelist mereka. Edge Function
// Supabase tidak punya IP keluar yang tetap, jadi panggilan ke GDC
// dibelokkan lewat VPS kecil ini: IP-nya satu, milik kita, dan itulah
// yang didaftarkan ke GDC.
//
// Yang DITERUSKAN apa adanya: jalur, badan, dan header SNAP. Tanda
// tangan SNAP ikut menghitung jalur dan badan — satu byte bergeser
// berarti 401 tanpa keterangan. Jadi berkas ini sengaja bodoh: ia
// tidak menandatangani, tidak menyunting, tidak memahami isinya.
//
// Yang TIDAK pernah ada di sini: private key, client secret, token.
// Kalau VPS ini jatuh ke tangan orang, yang didapat cuma kemampuan
// meneruskan — bukan kemampuan menandatangani.
//
// Jalankan: node proxy.mjs   (butuh Node 18+, tanpa dependensi)
//   PORT            port lokal, bawaan 8787
//   PROXY_SECRET    wajib — harus sama dengan secret GDC_PROXY_SECRET
//                   di Supabase

import { createServer } from "node:http";

const PORT = Number(process.env.PORT || 8787);
const SECRET = process.env.PROXY_SECRET;

if (!SECRET || SECRET.length < 32) {
  console.error("PROXY_SECRET belum diset, atau kurang dari 32 karakter.");
  process.exit(1);
}

// Hanya GDC. Tanpa ini, siapa pun yang tahu secretnya punya proxy
// terbuka yang lalu lintasnya keluar dari IP kita — dan IP itulah yang
// terdaftar di jaringan sebuah penyedia pembayaran.
const TUJUAN_SAH = /^https:\/\/[a-z0-9.-]+\.gdc\.co\.id$/;

/// Perbandingan yang waktunya tidak bergantung isi.
///
/// Perbandingan biasa berhenti di karakter pertama yang beda, dan
/// selisih waktunya cukup untuk menebak secret satu karakter sekaligus.
function samaAman(a, b) {
  if (typeof a !== "string" || typeof b !== "string") return false;
  if (a.length !== b.length) return false;
  let beda = 0;
  for (let i = 0; i < a.length; i++) beda |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return beda === 0;
}

function tolak(res, kode, pesan) {
  res.writeHead(kode, { "Content-Type": "application/json" });
  res.end(JSON.stringify({ error: pesan }));
}

const server = createServer(async (req, res) => {
  // Untuk pemeriksaan hidup-mati dari luar, tanpa membocorkan apa pun.
  if (req.method === "GET" && req.url === "/sehat") {
    res.writeHead(200, { "Content-Type": "text/plain" });
    return res.end("ok\n");
  }

  if (req.method !== "POST") return tolak(res, 405, "hanya POST");

  if (!samaAman(req.headers["x-proxy-secret"] ?? "", SECRET)) {
    return tolak(res, 403, "secret salah");
  }

  const tujuan = String(req.headers["x-proxy-target"] ?? "");
  if (!TUJUAN_SAH.test(tujuan)) {
    return tolak(res, 400, "X-Proxy-Target bukan alamat gdc.co.id");
  }

  const potongan = [];
  for await (const p of req) potongan.push(p);
  const badan = Buffer.concat(potongan);

  // Header titipan proxy dibuang; sisanya diteruskan utuh.
  const header = {};
  for (const [k, v] of Object.entries(req.headers)) {
    const n = k.toLowerCase();
    if (n.startsWith("x-proxy-")) continue;
    if (["host", "connection", "content-length"].includes(n)) continue;
    if (typeof v === "string") header[k] = v;
  }

  const batal = AbortSignal.timeout(30_000);
  try {
    const jawab = await fetch(`${tujuan}${req.url}`, {
      method: "POST",
      headers: header,
      body: badan,
      signal: batal,
    });
    const isi = Buffer.from(await jawab.arrayBuffer());
    res.writeHead(jawab.status, {
      "Content-Type": jawab.headers.get("content-type") ?? "application/json",
    });
    res.end(isi);
  } catch (e) {
    // Isi badan tidak pernah dicatat: di dalamnya ada nomor tagihan,
    // nominal, dan nomor VA.
    console.error(`gagal meneruskan ${req.url}: ${e?.name ?? "galat"}`);
    tolak(res, 502, "gagal menghubungi GDC");
  }
});

server.listen(PORT, "127.0.0.1", () => {
  console.log(`proxy GDC siap di 127.0.0.1:${PORT}`);
});
