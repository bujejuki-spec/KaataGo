// Tes lapisan tanda tangan GDCPay.
//
// Ditulis sebagai skrip biasa, bukan Deno.test, supaya BISA DIJALANKAN
// oleh node maupun deno:
//
//   node supabase/functions/_shared/gdc_test.ts
//   deno run --allow-none supabase/functions/_shared/gdc_test.ts
//
// Alasannya praktis: mesin ini tidak punya deno, dan kode kripto yang
// belum pernah dieksekusi sama saja dengan tebakan. Lebih baik tes yang
// jalan di satu mesin hari ini daripada tes yang rapi tapi tidak pernah
// dijalankan siapa pun.
//
// Nilai acuannya dihitung dengan `node:crypto` — implementasi yang
// BERBEDA dari Web Crypto yang dipakai modulnya. Kalau keduanya
// sepakat, itu bukan karena kesalahan yang sama diulang dua kali.

import { createHmac, createHash, generateKeyPairSync, createVerify } from "node:crypto";
import {
  stempelWaktuWib,
  idEksternal,
  badanJson,
  tandaTanganToken,
  rangkaiStringToSign,
  tandaTanganTransaksi,
} from "./gdc.ts";

let lolos = 0;
const gagal: string[] = [];

function uji(nama: string, syarat: boolean, catatan = "") {
  if (syarat) { lolos++; return; }
  gagal.push(`${nama}${catatan ? ` — ${catatan}` : ""}`);
}

// ── Stempel waktu ────────────────────────────────────────────────────

const stempel = stempelWaktuWib(new Date(Date.UTC(2026, 11, 18, 3, 30, 5)));
uji("stempel memakai offset +07:00, bukan Z",
  stempel === "2026-12-18T10:30:05+07:00", `dapat ${stempel}`);
uji("stempel tidak pernah berakhiran Z",
  !stempelWaktuWib().endsWith("Z"));

// Tengah malam WIB jatuh di tanggal SEBELUMNYA menurut UTC. Kalau
// konversinya dikerjakan dengan getHours() lokal, mesin yang zonanya
// bukan WIB akan menghasilkan tanggal yang meleset sehari.
const lewatTengahMalam = stempelWaktuWib(new Date(Date.UTC(2026, 11, 18, 17, 30, 0)));
uji("tengah malam WIB tidak menggeser tanggal",
  lewatTengahMalam === "2026-12-19T00:30:00+07:00", `dapat ${lewatTengahMalam}`);

// ── X-EXTERNAL-ID ────────────────────────────────────────────────────

const id1 = idEksternal(), id2 = idEksternal();
uji("external id tanpa tanda hubung", !id1.includes("-"));
uji("external id tidak berulang", id1 !== id2);

// ── payloadEncoded ───────────────────────────────────────────────────

const badan = badanJson({ originalReferenceNo: "111222333" });
uji("badan JSON dipadatkan tanpa spasi", !/\s/.test(badan), badan);

const sts = await rangkaiStringToSign("POST", "/v1.0/x", "ey.tok", badan, stempel);
const hashAcuan = createHash("sha256").update(badan).digest("hex");
uji("payloadEncoded = hex(sha256(badan)) huruf kecil",
  sts.split(":")[3] === hashAcuan, `dapat ${sts.split(":")[3]}`);

// Ini jebakan utamanya: badan KOSONG menghasilkan payloadEncoded string
// kosong, BUKAN sha256 dari string kosong.
const stsKosong = await rangkaiStringToSign("GET", "/v1.0/y", "ey.tok", "", stempel);
uji("badan kosong -> payloadEncoded kosong",
  stsKosong.split(":")[3] === "", `dapat "${stsKosong.split(":")[3]}"`);
uji("badan kosong BUKAN sha256('')",
  !stsKosong.includes(createHash("sha256").update("").digest("hex")));

uji("urutan dan pemisah stringToSign",
  sts === `POST:/v1.0/x:ey.tok:${hashAcuan}:${stempel}`, sts);

// ── HMAC-SHA512 ──────────────────────────────────────────────────────

const rahasia = "client-secret-palsu-untuk-tes";
const ttd = await tandaTanganTransaksi(sts, rahasia);
const ttdAcuan = createHmac("sha512", rahasia).update(sts).digest("base64");
uji("HMAC-SHA512 cocok dengan node:crypto", ttd === ttdAcuan,
  `web=${ttd.slice(0, 16)}… node=${ttdAcuan.slice(0, 16)}…`);

const ttdLain = await tandaTanganTransaksi(sts, rahasia + "x");
uji("secret berbeda -> tanda tangan berbeda", ttd !== ttdLain);

// ── SHA256withRSA untuk access token ─────────────────────────────────

const { privateKey, publicKey } = generateKeyPairSync("rsa", { modulusLength: 2048 });
const pem = privateKey.export({ type: "pkcs8", format: "pem" }) as string;

const ttdToken = await tandaTanganToken("CLIENT-KEY-PALSU", stempel, pem);
const sah = createVerify("RSA-SHA256")
  .update(`CLIENT-KEY-PALSU|${stempel}`)
  .verify(publicKey, Buffer.from(ttdToken, "base64"));
uji("tanda tangan token sah menurut public key pasangannya", sah);

const sahSalahPesan = createVerify("RSA-SHA256")
  .update(`CLIENT-KEY-LAIN|${stempel}`)
  .verify(publicKey, Buffer.from(ttdToken, "base64"));
uji("pesan diubah -> verifikasi gagal", !sahSalahPesan);

// Pemisahnya pipa, bukan titik dua seperti stringToSign transaksional.
const sahPemisahKeliru = createVerify("RSA-SHA256")
  .update(`CLIENT-KEY-PALSU:${stempel}`)
  .verify(publicKey, Buffer.from(ttdToken, "base64"));
uji("pemisah token adalah pipa, bukan titik dua", !sahPemisahKeliru);

let pemKosongDitolak = false;
try { await tandaTanganToken("k", stempel, "   "); } catch { pemKosongDitolak = true; }
uji("PEM kosong ditolak dengan galat yang jelas", pemKosongDitolak);

// ── Hasil ────────────────────────────────────────────────────────────

console.log(`\n  ${lolos} lolos, ${gagal.length} gagal`);
for (const g of gagal) console.log(`  ✗ ${g}`);
if (gagal.length > 0) { if (typeof process !== "undefined") process.exitCode = 1; }
