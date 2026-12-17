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

export function modeUji(): boolean {
  return wajib("GDC_BASE_URL").includes("sandbox");
}

/// Token B2B yang sedang berlaku, dipakai ulang selama isolate hidup.
///
/// Diminta ulang 60 detik SEBELUM kedaluwarsa, bukan tepat saat habis:
/// token yang mati di tengah perjalanan request hanya terlihat sebagai
/// 401 yang tidak menjelaskan apa pun.
let tersimpan: { nilai: string; habis: number } | null = null;

export async function tokenB2B(): Promise<string> {
  if (tersimpan && Date.now() < tersimpan.habis) return tersimpan.nilai;

  const clientKey = wajib("GDC_CLIENT_KEY");
  const stempel = stempelWaktuWib();
  const ttd = await tandaTanganToken(clientKey, stempel, wajib("GDC_PRIVATE_KEY"));

  const res = await fetch(`${wajib("GDC_BASE_URL")}${JALUR_TOKEN}`, {
    method: "POST",
    headers: {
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
  jalur: string,
  objek: Record<string, unknown>,
): Promise<Record<string, unknown>> {
  const token = await tokenB2B();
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

  const res = await fetch(`${wajib("GDC_BASE_URL")}${jalur}`, {
    method: "POST",
    headers: {
      "Content-Type": "application/json",
      "Authorization": `Bearer ${token}`,
      "X-PARTNER-ID": wajib("GDC_PARTNER_ID"),
      "X-TIMESTAMP": stempel,
      "X-EXTERNAL-ID": idEksternal(),
      "X-SIGNATURE": ttd,
      "CHANNEL-ID": wajib("GDC_CHANNEL_ID"),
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
