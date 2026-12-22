// KaataGo — klien HTTP GDCPay: token B2B dan panggilan transaksional.
//
// Dipisahkan dari gdc.ts dengan sengaja. gdc.ts murni dan bisa diuji
// node; berkas INI membaca Deno.env dan menyentuh jaringan, jadi tidak
// bisa. Batasnya dijaga supaya bagian yang paling mudah salah tetap
// berada di sisi yang bisa dibuktikan.

import {
  stempelWaktuWib, idEksternal, badanJson,
  tandaTanganToken, rangkaiStringToSign, tandaTanganTransaksi,
} from "./gdc.ts";

const JALUR_TOKEN = "/snap/v1.0/access-token/b2b";

export function wajib(nama: string): string {
  const v = Deno.env.get(nama);
  if (!v) throw new Error(`Secret ${nama} belum diset`);
  return v;
}

/// Alamat GDC yang sah. Diulang di sini meski gdc_config sudah punya
/// CHECK yang sama.
///
/// Bukan karena CHECK-nya kurang, tapi karena berkas SQL-nya bisa saja
/// belum dijalankan di proyek ini — dan penjaga yang hanya hidup di
/// satu lapisan akan hilang persis pada proyek yang lupa dipasangi.
///
/// Yang dicegah: Base URL yang bisa disunting dari layar berarti akun
/// super admin yang bocor bisa mengarahkan panggilan pembayaran ke
/// server penyerang yang menjawab "token oke, VA terbit" sambil
/// mencatat setiap nominal dan nomor tagihan yang lewat.
const ALAMAT_SAH = /^https:\/\/[a-z0-9.-]+\.gdc\.co\.id$/;

/// Alamat yang BENAR-BENAR dihubungi, dan header titipan untuk proxy.
///
/// GDC mewajibkan IP pemanggil masuk whitelist mereka. Edge Function
/// Supabase tidak punya IP keluar yang tetap — panggilannya keluar dari
/// kolam IP yang bisa berubah kapan saja. Whitelist yang diisi dari
/// pengamatan sehari akan mati sendiri suatu hari, dan gejalanya cuma
/// 401 atau timeout: jenis kegagalan yang paling sulit dilacak.
///
/// Jadi kalau GDC_PROXY_URL diset, panggilannya dibelokkan ke proxy
/// ber-IP tetap milik kita (lihat server/gdc-proxy/). Jalurnya tidak
/// berubah sedikit pun — tanda tangan SNAP ikut menghitung jalur, dan
/// satu karakter geser berarti 401 tanpa keterangan.
///
/// baseUrl TETAP dipakai sebagai tujuan sebenarnya, dititipkan lewat
/// X-Proxy-Target. Satu proxy karena itu melayani sandbox dan produksi
/// sekaligus: yang menentukan tetap gdc_config, bukan setelan di VPS
/// yang gampang ketinggalan saat pindah ke produksi.
export function alamatKeluar(
  konfig: KonfigGdc,
  jalur: string,
): { url: string; header: Record<string, string> } {
  const proxy = Deno.env.get("GDC_PROXY_URL");
  if (!proxy) return { url: `${konfig.baseUrl}${jalur}`, header: {} };

  return {
    url: `${proxy.replace(/\/+$/, "")}${jalur}`,
    header: {
      "X-Proxy-Target": konfig.baseUrl,
      "X-Proxy-Secret": wajib("GDC_PROXY_SECRET"),
    },
  };
}

export interface KonfigGdc {
  baseUrl: string;
  clientKey: string;
  partnerId: string;
  channelId: string;
}

/// Konfigurasi dari tabel gdc_config, disimpan sebentar per isolate.
///
/// 60 detik, bukan selamanya: memindahkan sandbox ke produksi dari
/// layar admin harus berlaku tanpa menunggu isolate-nya mati, tapi juga
/// tidak perlu satu query tambahan di setiap panggilan.
let konfigTersimpan: { nilai: KonfigGdc; habis: number } | null = null;

// deno-lint-ignore no-explicit-any
export async function konfigGdc(admin: any): Promise<KonfigGdc> {
  if (konfigTersimpan && Date.now() < konfigTersimpan.habis) {
    return konfigTersimpan.nilai;
  }

  const { data } = await admin
    .from("gdc_config")
    .select("base_url, client_key, partner_id, channel_id")
    .eq("id", true)
    .maybeSingle();

  // Env dipakai sebagai cadangan, bukan sebagai yang utama: tabelnya
  // yang disunting orang, dan env hanya menolong kalau SQL-nya belum
  // sempat dijalankan.
  const nilai: KonfigGdc = {
    baseUrl: data?.base_url || Deno.env.get("GDC_BASE_URL") || "",
    clientKey: data?.client_key || Deno.env.get("GDC_CLIENT_KEY") || "",
    partnerId: data?.partner_id || Deno.env.get("GDC_PARTNER_ID") || "",
    channelId: data?.channel_id || Deno.env.get("GDC_CHANNEL_ID") || "",
  };

  for (const [nama, isi] of Object.entries(nilai)) {
    if (!isi) {
      throw new Error(
        `Konfigurasi GDC belum lengkap: ${nama} kosong. ` +
          `Isi di KaataGo Admin → Setelan GDCPay.`,
      );
    }
  }
  if (!ALAMAT_SAH.test(nilai.baseUrl)) {
    throw new Error(
      `Alamat GDC ditolak: ${nilai.baseUrl} bukan domain gdc.co.id.`,
    );
  }

  konfigTersimpan = { nilai, habis: Date.now() + 60_000 };
  return nilai;
}

export function modeUjiDari(konfig: KonfigGdc): boolean {
  return konfig.baseUrl.includes("sandbox");
}

/// Token B2B yang sedang berlaku, dipakai ulang selama isolate hidup.
///
/// Diminta ulang 60 detik SEBELUM kedaluwarsa, bukan tepat saat habis:
/// token yang mati di tengah perjalanan request hanya terlihat sebagai
/// 401 yang tidak menjelaskan apa pun.
let tersimpan: { nilai: string; habis: number } | null = null;

export async function tokenB2B(konfig: KonfigGdc): Promise<string> {
  if (tersimpan && Date.now() < tersimpan.habis) return tersimpan.nilai;

  const clientKey = konfig.clientKey;
  const stempel = stempelWaktuWib();
  const ttd = await tandaTanganToken(clientKey, stempel, wajib("GDC_PRIVATE_KEY"));

  const keluar = alamatKeluar(konfig, JALUR_TOKEN);
  const res = await fetch(keluar.url, {
    method: "POST",
    headers: {
      ...keluar.header,
      "Content-Type": "application/json",
      "Client-Key": clientKey,
      "X-Timestamp": stempel,
      "X-Signature": ttd,
    },
    body: badanJson({ grantType: "client_credentials" }),
  });
  const jawaban = await res.json().catch(() => ({}));
  if (!res.ok || !jawaban?.accessToken) {
    throw new Error(
      `GDC menolak permintaan token (${res.status}): ` +
        `${jawaban?.responseMessage ?? "tanpa keterangan"}`,
    );
  }
  const detik = Number(jawaban.expiresIn ?? 900);
  tersimpan = {
    nilai: jawaban.accessToken,
    habis: Date.now() + Math.max(60, detik - 60) * 1000,
  };
  return jawaban.accessToken;
}

/// Satu panggilan transaksional, lengkap dengan keenam header wajibnya.
export async function panggilGdc(
  konfig: KonfigGdc,
  jalur: string,
  objek: Record<string, unknown>,
): Promise<Record<string, unknown>> {
  const token = await tokenB2B(konfig);
  const stempel = stempelWaktuWib();
  const badan = badanJson(objek);

  // Jalur yang DITANDATANGANI tanpa awalan /snap — contoh dokumennya
  // memakai /v1.0/..., sementara URL yang dipanggil /snap/v1.0/...
  //
  // BELUM DIPASTIKAN ke GDC. Kalau tanda tangannya ditolak padahal
  // algoritmanya benar, inilah tersangka pertama: tes di gdc_test.ts
  // sudah membuktikan HMAC-nya sendiri cocok dengan node:crypto, jadi
  // yang tersisa cuma isi stringnya.
  const jalurTtd = jalur.replace(/^\/snap/, "");
  const sts = await rangkaiStringToSign("POST", jalurTtd, token, badan, stempel);
  const ttd = await tandaTanganTransaksi(sts, wajib("GDC_CLIENT_SECRET"));

  const keluar = alamatKeluar(konfig, jalur);
  const res = await fetch(keluar.url, {
    method: "POST",
    headers: {
      ...keluar.header,
      "Content-Type": "application/json",
      "Authorization": `Bearer ${token}`,
      "X-PARTNER-ID": konfig.partnerId,
      "X-TIMESTAMP": stempel,
      "X-EXTERNAL-ID": idEksternal(),
      "X-SIGNATURE": ttd,
      "CHANNEL-ID": konfig.channelId,
    },
    body: badan,
  });
  const jawaban = await res.json().catch(() => ({}));
  if (!res.ok) {
    throw new Error(
      `GDC menolak ${jalurTtd} (${res.status}): ` +
        `${jawaban?.responseMessage ?? "tanpa keterangan"}`,
    );
  }
  return jawaban as Record<string, unknown>;
}
