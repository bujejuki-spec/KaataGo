// KaataGo — lapisan tanda tangan GDCPay (standar SNAP Bank Indonesia).
//
// Berdiri sendiri dan TIDAK menyentuh jaringan maupun Deno.env, supaya
// bisa dijalankan apa adanya oleh `node --experimental-strip-types`.
// Itu bukan kerapian kosong: tanda tangan adalah bagian yang paling
// mudah salah dan paling sulit didiagnosis — GDC menjawab 401 tanpa
// memberi tahu bagian mana yang meleset — jadi ia harus bisa diuji
// tanpa kredensial, tanpa Docker, dan tanpa server siapa pun.
//
// ── DUA algoritma, DUA kunci ─────────────────────────────────────────
//
// Inilah yang paling sering menjatuhkan integrasi SNAP:
//
//   Ambil access token : SHA256withRSA("<clientKey>|<timestamp>")
//                        kuncinya PRIVATE KEY RSA
//   Panggilan lainnya  : HMAC-SHA512(stringToSign, clientSecret)
//                        kuncinya CLIENT SECRET
//
// Keduanya sama-sama masuk ke header `X-Signature`, sama-sama base64,
// dan sama-sama menolak dengan 401 kalau tertukar. Tidak ada pesan
// galat yang membedakannya.

/// Kredensial GDC. Dibawa sebagai argumen, bukan dibaca dari env di
/// dalam modul ini, supaya tesnya tidak perlu menyetel apa pun.
export interface KonfigGdc {
  baseUrl: string;
  clientKey: string;
  clientSecret: string;
  privateKeyPem: string;
  partnerId: string;
  channelId: string;
}

/// Stempel waktu format SNAP: ISO 8601 BESERTA offset zona.
///
/// Diuji langsung ke sandbox GDC, 18 Desember 2026:
///
///   +07:00          diterima
///   Z               diterima juga
///   tanpa offset    400 "Invalid Field Format X-Timestamp"
///   stempel kemarin 400 "Bad Request"
///
/// Jadi yang diperiksa adalah ADANYA offset, bukan bentuknya — `Z`
/// terhitung offset yang sah. Catatan sebelumnya di sini menyatakan
/// `Z` ditolak; itu keliru dan sudah dicabut.
///
/// +07:00 tetap dipakai karena seluruh KaataGo berjalan di WIB dan
/// stempel yang terbaca sebagai waktu setempat lebih mudah dicocokkan
/// dengan baris log saat menelusuri satu pembayaran.
///
/// Yang justru perlu diwaspadai: stempelnya diperiksa KESEGARANNYA.
/// Jam server yang meleset jauh mendapat "Bad Request" yang tidak
/// menyebut waktu sama sekali — galat yang bisa memberangkatkan
/// penelusuran ke arah tanda tangan selama berjam-jam.
export function stempelWaktuWib(waktu: Date = new Date()): string {
  const wib = new Date(waktu.getTime() + 7 * 60 * 60 * 1000);
  const p = (n: number, lebar = 2) => String(n).padStart(lebar, "0");
  return (
    `${wib.getUTCFullYear()}-${p(wib.getUTCMonth() + 1)}-${p(wib.getUTCDate())}` +
    `T${p(wib.getUTCHours())}:${p(wib.getUTCMinutes())}:${p(wib.getUTCSeconds())}` +
    `+07:00`
  );
}

/// X-EXTERNAL-ID: penanda unik tiap request.
///
/// SNAP memakainya sebagai kunci idempotensi — mengirim ulang dengan ID
/// yang sama dianggap permintaan yang sama, bukan transaksi kedua. Itu
/// yang mencegah satu tagihan tertagih dua kali kalau jaringannya
/// putus setelah request terkirim tapi sebelum jawabannya sampai.
export function idEksternal(): string {
  return crypto.randomUUID().replace(/-/g, "");
}

/// Memadatkan objek jadi JSON tanpa spasi, dan mengembalikan string
/// ITU JUGA untuk dikirim sebagai body.
///
/// Dokumen GDC memakai `json.Compact`, yang memadatkan byte asli tanpa
/// membentuk ulang JSON-nya. Meniru itu dengan
/// `JSON.stringify(JSON.parse(x))` berbahaya: angka JSON sejati seperti
/// `1.0` akan keluar jadi `1`, dan tanda tangannya langsung tidak cocok
/// dengan body yang dikirim.
///
/// Jalan keluarnya bukan meniru pemadatannya, melainkan meniadakan
/// pertanyaannya: body dibentuk SEKALI di sini, lalu string yang sama
/// persis dipakai untuk ditandatangani DAN dikirim. Tidak ada dua versi
/// yang bisa berbeda.
export function badanJson(objek: unknown): string {
  return JSON.stringify(objek);
}

function keBase64(buf: ArrayBuffer): string {
  const bytes = new Uint8Array(buf);
  let biner = "";
  for (const b of bytes) biner += String.fromCharCode(b);
  return btoa(biner);
}

function keHex(buf: ArrayBuffer): string {
  return [...new Uint8Array(buf)]
    .map((b) => b.toString(16).padStart(2, "0"))
    .join("");
}

/// Tanda tangan untuk MENGAMBIL access token B2B.
///
/// Asimetris: yang menandatangani private key RSA milikmu, yang
/// memeriksa public key yang sudah didaftarkan ke GDC.
export async function tandaTanganToken(
  clientKey: string,
  stempel: string,
  privateKeyPem: string,
): Promise<string> {
  const kunci = await importPkcs8(privateKeyPem);
  const pesan = new TextEncoder().encode(`${clientKey}|${stempel}`);
  const ttd = await crypto.subtle.sign(
    "RSASSA-PKCS1-v1_5",
    kunci,
    pesan,
  );
  return keBase64(ttd);
}

async function importPkcs8(pem: string): Promise<CryptoKey> {
  const badan = pem
    .replace(/-----BEGIN [^-]+-----/g, "")
    .replace(/-----END [^-]+-----/g, "")
    .replace(/\s+/g, "");
  if (!badan) throw new Error("Private key GDC kosong atau bukan PEM.");
  const biner = Uint8Array.from(atob(badan), (c) => c.charCodeAt(0));
  return await crypto.subtle.importKey(
    "pkcs8",
    biner,
    { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" },
    false,
    ["sign"],
  );
}

/// Merangkai `stringToSign` untuk panggilan selain access token.
///
/// Bentuknya: <method>:<path>:<tokenB2B>:<payloadEncoded>:<timestamp>
///
/// `badan` harus string yang BENAR-BENAR dikirim sebagai body. Body
/// kosong menghasilkan payloadEncoded string KOSONG — bukan sha256 dari
/// string kosong. Contoh Go-nya menjaga itu lewat `if len(byteBody) >
/// 0`, dan keliru di sini menghasilkan 401 yang tidak menyebutkan
/// sebabnya.
export async function rangkaiStringToSign(
  method: string,
  path: string,
  tokenB2B: string,
  badan: string,
  stempel: string,
): Promise<string> {
  let payloadEncoded = "";
  if (badan.length > 0) {
    const hash = await crypto.subtle.digest(
      "SHA-256",
      new TextEncoder().encode(badan),
    );
    payloadEncoded = keHex(hash).toLowerCase();
  }
  return [method, path, tokenB2B, payloadEncoded, stempel].join(":");
}

/// Tanda tangan untuk panggilan transaksional.
///
/// Simetris: HMAC-SHA512 dengan client secret sebagai kunci.
export async function tandaTanganTransaksi(
  stringToSign: string,
  clientSecret: string,
): Promise<string> {
  const kunci = await crypto.subtle.importKey(
    "raw",
    new TextEncoder().encode(clientSecret),
    { name: "HMAC", hash: "SHA-512" },
    false,
    ["sign"],
  );
  const ttd = await crypto.subtle.sign(
    "HMAC",
    kunci,
    new TextEncoder().encode(stringToSign),
  );
  return keBase64(ttd);
}
