// KaataGo — gerbang GDCPay: satu IP tetap, satu pemegang kunci.
//
// Tiga aplikasi memanggil gerbang ini; gerbang yang memanggil GDC.
// Dua alasan, dan keduanya berdiri sendiri:
//
//   1. GDC mewajibkan IP pemanggil masuk whitelist (maksimal 3). Edge
//      Function Supabase tidak punya IP keluar yang tetap. Dengan satu
//      gerbang, yang didaftarkan satu IP dan dua slotnya jadi cadangan.
//
//   2. Kunci GDC tinggal di SATU tempat. Kalau tiap aplikasi
//      menandatangani sendiri, private key pembayaran tersalin tiga
//      kali — dan tiga tempat yang bisa bocor untuk satu kunci.
//
// Yang TIDAK ada di sini: basis data. Gerbang tidak tahu tagihan mana
// yang sah; ia menerima nominal dari pemanggil apa adanya. Penjagaan
// nominal tetap tugas masing-masing aplikasi, yang membacanya dari
// tabelnya sendiri dan bukan dari ponsel. Gerbang tidak bisa dan tidak
// berpura-pura bisa memaksakan itu.
//
// Penandatanganannya memakai ulang bersama/gdc.ts — modul yang sama
// yang dipakai Edge Function, dan yang sudah punya tesnya sendiri.
// Tanda tangan adalah bagian yang paling mudah salah dan paling sulit
// didiagnosis: GDC menjawab 401 tanpa menyebut bagian mana yang
// meleset. Jadi ia tidak boleh punya dua salinan yang bisa berbeda.

import { createServer } from "node:http";
import { createHash, timingSafeEqual } from "node:crypto";
import { readFileSync } from "node:fs";

import {
  stempelWaktuWib,
  idEksternal,
  badanJson,
  tandaTanganToken,
  rangkaiStringToSign,
  tandaTanganTransaksi,
} from "./bersama/gdc.ts";
import { badanCreateVa, nomorVaDari, KODE_BANK } from "./bersama/gdc_va.ts";

const PORT = Number(process.env.PORT || 8787);
const JALUR_TOKEN = "/snap/v1.0/access-token/b2b";
const JALUR_VA = "/snap/v1.0/transfer-va/create-va";
const JALUR_STATUS = "/snap/v1.0/transfer-va/status";

const ALAMAT_SAH = /^https:\/\/[a-z0-9.-]+\.gdc\.co\.id$/;

function wajib(nama) {
  const v = process.env[nama];
  if (!v) {
    console.error(`${nama} belum diset di /opt/gdc-gerbang/env`);
    process.exit(1);
  }
  return v;
}

const KONFIG = {
  baseUrl: wajib("GDC_BASE_URL"),
  clientKey: wajib("GDC_CLIENT_KEY"),
  clientSecret: wajib("GDC_CLIENT_SECRET"),
  partnerId: wajib("GDC_PARTNER_ID"),
  channelId: wajib("GDC_CHANNEL_ID"),
  nomorRekening: wajib("GDC_ACCOUNT_NUMBER"),
  privateKeyPem: readFileSync(wajib("GDC_PRIVATE_KEY_FILE"), "utf8"),
};

if (!ALAMAT_SAH.test(KONFIG.baseUrl)) {
  console.error(`GDC_BASE_URL ditolak: ${KONFIG.baseUrl} bukan domain gdc.co.id.`);
  process.exit(1);
}

const MODE_UJI = KONFIG.baseUrl.includes("sandbox");

/// Token aplikasi disimpan sebagai sidik SHA-256, bukan apa adanya.
///
/// Berkas yang terbaca orang karena satu salah ketik `chmod` tidak lalu
/// memberi mereka tiga token yang bisa langsung dipakai.
const TOKEN = JSON.parse(
  readFileSync(process.env.TOKEN_FILE || "/opt/gdc-gerbang/token.json", "utf8"),
);

function aplikasiDari(header) {
  const dibawa = String(header.authorization ?? "");
  const token = dibawa.startsWith("Bearer ") ? dibawa.slice(7) : "";
  if (!token) return null;
  const sidik = createHash("sha256").update(token).digest("hex");

  // Dibandingkan satu per satu dengan timingSafeEqual, bukan lewat
  // pencarian objek: waktu pencarian objek bergantung isinya.
  const ini = Buffer.from(sidik, "hex");
  for (const [tersimpan, nama] of Object.entries(TOKEN)) {
    const itu = Buffer.from(tersimpan, "hex");
    if (itu.length === ini.length && timingSafeEqual(itu, ini)) return nama;
  }
  return null;
}

// ── Token B2B GDC ────────────────────────────────────────────────────
//
// Diminta ulang 60 detik SEBELUM kedaluwarsa, bukan tepat saat habis:
// token yang mati di tengah perjalanan request hanya terlihat sebagai
// 401 yang tidak menjelaskan apa pun.
let tokenTersimpan = null;

async function tokenB2B() {
  if (tokenTersimpan && Date.now() < tokenTersimpan.habis) {
    return tokenTersimpan.nilai;
  }
  const stempel = stempelWaktuWib();
  const ttd = await tandaTanganToken(KONFIG.clientKey, stempel, KONFIG.privateKeyPem);

  const res = await fetch(`${KONFIG.baseUrl}${JALUR_TOKEN}`, {
    method: "POST",
    headers: {
      "Content-Type": "application/json",
      "Client-Key": KONFIG.clientKey,
      "X-Timestamp": stempel,
      "X-Signature": ttd,
    },
    body: badanJson({ grantType: "client_credentials" }),
    signal: AbortSignal.timeout(20_000),
  });
  const jawaban = await res.json().catch(() => ({}));
  if (!res.ok || !jawaban?.accessToken) {
    throw new Error(
      `GDC menolak permintaan token (${res.status}): ` +
        `${jawaban?.responseMessage ?? "tanpa keterangan"}`,
    );
  }
  const detik = Number(jawaban.expiresIn ?? 900);
  tokenTersimpan = {
    nilai: jawaban.accessToken,
    habis: Date.now() + Math.max(60, detik - 60) * 1000,
  };
  return jawaban.accessToken;
}

async function panggilGdc(jalur, objek) {
  const token = await tokenB2B();
  const stempel = stempelWaktuWib();
  const badan = badanJson(objek);

  // Jalur yang DITANDATANGANI tanpa awalan /snap — sama persis dengan
  // yang dipakai Edge Function. Kalau nanti terbukti keliru, dua-duanya
  // ikut berubah karena keduanya memanggil modul yang sama.
  const jalurTtd = jalur.replace(/^\/snap/, "");
  const sts = await rangkaiStringToSign("POST", jalurTtd, token, badan, stempel);
  const ttd = await tandaTanganTransaksi(sts, KONFIG.clientSecret);

  const res = await fetch(`${KONFIG.baseUrl}${jalur}`, {
    method: "POST",
    headers: {
      "Content-Type": "application/json",
      "Authorization": `Bearer ${token}`,
      "X-PARTNER-ID": KONFIG.partnerId,
      "X-TIMESTAMP": stempel,
      "X-EXTERNAL-ID": idEksternal(),
      "X-SIGNATURE": ttd,
      "CHANNEL-ID": KONFIG.channelId,
    },
    body: badan,
    signal: AbortSignal.timeout(30_000),
  });
  const jawaban = await res.json().catch(() => ({}));
  if (!res.ok) {
    const e = new Error(
      `GDC menolak ${jalurTtd} (${res.status}): ` +
        `${jawaban?.responseMessage ?? "tanpa keterangan"}`,
    );
    e.kode = res.status;
    throw e;
  }
  return jawaban;
}

// ── Permintaan dari aplikasi ─────────────────────────────────────────

/// Nomor VA yang masih hidup dipakai ulang.
///
/// Tiap nomor baru untuk tagihan yang sama berarti satu lagi nomor
/// beredar yang sama-sama bisa dibayar, dan dua pembayaran untuk satu
/// tagihan adalah pengembalian dana — bukan sekadar catatan ganda.
///
/// Gerbang tidak punya basis data, jadi ingatannya ada di memori dan
/// hilang saat restart. Itu bukan lubang: yang hilang cuma penghematan
/// satu panggilan. GDC sendiri memulangkan nomor yang sama untuk trxId
/// yang sama, dan aplikasi pemanggil menyimpan nomornya di tabelnya.
const terbit = new Map();

function bersihkanIngatan() {
  const kini = Date.now();
  for (const [k, v] of terbit) if (v.habis < kini) terbit.delete(k);
}

async function buatVa(badan, idLuar) {
  const bank = String(badan.bank ?? "").toUpperCase();
  if (!KODE_BANK[bank]) {
    return [400, {
      error: `bank ${bank || "(kosong)"} belum didukung GDCPay`,
      pilihan: Object.keys(KODE_BANK),
    }];
  }

  const amount = Number(badan.amount);
  if (!Number.isInteger(amount) || amount <= 0) {
    return [400, { error: "amount harus bilangan bulat rupiah di atas nol" }];
  }

  const nama = String(badan.nama ?? "").trim();
  if (!nama) return [400, { error: "sebutkan nama" }];

  const dueDate = String(badan.due_date ?? "").trim();
  if (!/^\d{4}-\d{2}-\d{2}/.test(dueDate)) {
    return [400, { error: "due_date harus tanggal YYYY-MM-DD" }];
  }

  bersihkanIngatan();
  const ada = terbit.get(idLuar);
  if (ada) return [200, { ...ada.jawaban, reused: true }];

  const jawaban = await panggilGdc(JALUR_VA, badanCreateVa({
    tagihan: { id: idLuar, amount, due_date: dueDate },
    bank,
    namaResto: nama,
    nomorRekeningPartner: KONFIG.nomorRekening,
    trxId: idLuar,
  }));

  const { nomor, trxId } = nomorVaDari(jawaban);
  const kedaluwarsa = jawaban?.virtualAccountData?.expiredDate ?? null;

  const hasil = {
    bank,
    account_number: nomor,
    biller_code: null,
    amount,
    expires_at: kedaluwarsa,
    trx_id: trxId || idLuar,
    reused: false,
    test_mode: MODE_UJI,
  };

  terbit.set(idLuar, {
    jawaban: hasil,
    habis: kedaluwarsa ? new Date(kedaluwarsa).getTime() : Date.now() + 864e5,
  });
  return [200, hasil];
}

async function statusVa(badan, idLuar) {
  const trxId = String(badan.trx_id ?? idLuar ?? "").trim();
  if (!trxId) return [400, { error: "sebutkan trx_id atau X-External-Id" }];

  const jawaban = await panggilGdc(JALUR_STATUS, {
    trxId,
    additionalInfo: { accountNumber: KONFIG.nomorRekening },
  });
  return [200, { trx_id: trxId, gdc: jawaban, test_mode: MODE_UJI }];
}

// ── HTTP ─────────────────────────────────────────────────────────────

/// Jatah per aplikasi, bukan satu jatah bersama: satu aplikasi yang
/// mengamuk tidak boleh menghabiskan jatah dua aplikasi lain.
const lajuPerAplikasi = new Map();

function jawab(res, kode, objek) {
  const isi = JSON.stringify(objek);
  res.writeHead(kode, {
    "Content-Type": "application/json",
    "Content-Length": Buffer.byteLength(isi),
  });
  res.end(isi);
}

const server = createServer(async (req, res) => {
  if (req.method === "GET" && req.url === "/sehat") {
    res.writeHead(200, { "Content-Type": "text/plain" });
    return res.end("ok\n");
  }
  if (req.method !== "POST") return jawab(res, 405, { error: "hanya POST" });

  const aplikasi = aplikasiDari(req.headers);
  if (!aplikasi) return jawab(res, 401, { error: "token tidak dikenal" });

  const idLuar = String(req.headers["x-external-id"] ?? "").trim();
  if (!/^[A-Za-z0-9._:-]{6,64}$/.test(idLuar)) {
    return jawab(res, 400, {
      error: "X-External-Id wajib: 6–64 huruf, angka, titik, titik dua, strip",
    });
  }

  // Dipisah per aplikasi supaya satu aplikasi yang mengamuk tidak
  // menghabiskan jatah dua aplikasi lain.
  const kunciLaju = `${aplikasi}`;
  const kini = Date.now();
  const laju = lajuPerAplikasi.get(kunciLaju) ?? { jumlah: 0, mulai: kini };
  if (kini - laju.mulai > 60_000) { laju.jumlah = 0; laju.mulai = kini; }
  laju.jumlah += 1;
  lajuPerAplikasi.set(kunciLaju, laju);
  if (laju.jumlah > 60) {
    return jawab(res, 429, { error: "terlalu banyak permintaan semenit ini" });
  }

  let badan = {};
  try {
    const potongan = [];
    let ukuran = 0;
    for await (const p of req) {
      ukuran += p.length;
      if (ukuran > 64 * 1024) return jawab(res, 413, { error: "badan terlalu besar" });
      potongan.push(p);
    }
    badan = potongan.length ? JSON.parse(Buffer.concat(potongan).toString()) : {};
  } catch {
    return jawab(res, 400, { error: "badan bukan JSON yang sah" });
  }

  try {
    const [kode, hasil] = req.url === "/va/buat"
      ? await buatVa(badan, idLuar)
      : req.url === "/va/status"
      ? await statusVa(badan, idLuar)
      : [404, { error: "jalur tidak dikenal" }];

    // Yang dicatat cuma siapa, apa, dan hasilnya. Badan permintaan
    // memuat nominal dan nomor VA, jadi ia tidak pernah masuk catatan.
    console.log(`${aplikasi} ${req.url} ${idLuar} → ${kode}`);
    jawab(res, kode, hasil);
  } catch (e) {
    console.error(`${aplikasi} ${req.url} ${idLuar} → gagal: ${e?.message ?? e}`);
    jawab(res, e?.kode === 401 ? 502 : 502, {
      error: String(e?.message ?? "gagal menghubungi GDC"),
    });
  }
});

server.listen(PORT, "127.0.0.1", () => {
  console.log(
    `gerbang GDC siap di 127.0.0.1:${PORT} — ` +
      `${MODE_UJI ? "SANDBOX" : "PRODUKSI"}, ${Object.keys(TOKEN).length} aplikasi terdaftar`,
  );
});
