// KaataGo — Virtual Account tagihan resto lewat GDCPay (standar SNAP).
//
// Pengganti create-billing-va yang memakai Midtrans. Keduanya sengaja
// hidup berdampingan dulu: tagihan adalah uang yang sedang berjalan,
// dan mematikan jalur yang terbukti sebelum penggantinya pernah
// menyentuh sandbox berarti mempertaruhkan penagihan pada kode yang
// belum pernah dijalankan.
//
// Jawabannya dibuat SAMA PERSIS bentuknya dengan versi Midtrans
// (bank, account_number, biller_code, amount, expires_at, reused,
// test_mode) supaya saat ditukar nanti, aplikasinya tidak ikut berubah
// — cukup satu nama fungsi di billing_repository.dart.
//
// Deploy:
//   supabase functions deploy create-billing-va-gdc \
//     --project-ref ftqamhvrdwikocnamwpg
//
// Secret yang dibutuhkan:
//   GDC_BASE_URL        https://neo-sandbox-api.gdc.co.id (sandbox)
//   GDC_CLIENT_KEY      Client Key dari GDC
//   GDC_CLIENT_SECRET   Client Secret — kunci HMAC panggilan transaksi
//   GDC_PRIVATE_KEY     Private key RSA PEM — kunci tanda tangan token
//   GDC_PARTNER_ID      Partner ID (UUID)
//   GDC_CHANNEL_ID      Channel ID
//   GDC_ACCOUNT_NUMBER  Nomor rekening partner KaataGo di GDC
//
// GDC_PRIVATE_KEY tidak pernah keluar dari sini. Sandbox GDC menyediakan
// /signature/token yang menandatangani kalau private key DIKIRIM ke
// mereka; itu wajar untuk coba-coba, tapi memakainya di produksi
// meniadakan seluruh guna kunci asimetris.

import { createClient } from "https://esm.sh/@supabase/supabase-js@2.45.4";
import {
  stempelWaktuWib, idEksternal, badanJson,
  tandaTanganToken, rangkaiStringToSign, tandaTanganTransaksi,
} from "../_shared/gdc.ts";
import { badanCreateVa, nomorVaDari, KODE_BANK } from "../_shared/gdc_va.ts";

const admin = createClient(
  Deno.env.get("SUPABASE_URL")!,
  Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
);

const JALUR_TOKEN = "/snap/v1.0/access-token/b2b";
const JALUR_VA = "/snap/v1.0/transfer-va/create-va";

/// Token B2B yang sedang berlaku, dipakai ulang selama isolate hidup.
///
/// Diminta ulang 60 detik SEBELUM kedaluwarsa, bukan tepat saat habis:
/// token yang kedaluwarsa di tengah perjalanan request hanya terlihat
/// sebagai 401 yang membingungkan.
let tokenTersimpan: { nilai: string; habis: number } | null = null;

async function tokenB2B(): Promise<string> {
  if (tokenTersimpan && Date.now() < tokenTersimpan.habis) {
    return tokenTersimpan.nilai;
  }
  const base = wajib("GDC_BASE_URL");
  const clientKey = wajib("GDC_CLIENT_KEY");
  const stempel = stempelWaktuWib();
  const ttd = await tandaTanganToken(clientKey, stempel, wajib("GDC_PRIVATE_KEY"));

  const badan = badanJson({ grantType: "client_credentials" });
  const res = await fetch(`${base}${JALUR_TOKEN}`, {
    method: "POST",
    headers: {
      "Content-Type": "application/json",
      "Client-Key": clientKey,
      "X-Timestamp": stempel,
      "X-Signature": ttd,
    },
    body: badan,
  });
  const jawaban = await res.json().catch(() => ({}));
  const token = jawaban?.accessToken;
  if (!res.ok || !token) {
    throw new Error(
      `GDC menolak permintaan token (${res.status}): ` +
        `${jawaban?.responseMessage ?? "tanpa keterangan"}`,
    );
  }
  const detik = Number(jawaban.expiresIn ?? 900);
  tokenTersimpan = {
    nilai: token,
    habis: Date.now() + Math.max(60, detik - 60) * 1000,
  };
  return token;
}

/// Satu panggilan transaksional, lengkap dengan keenam header wajibnya.
async function panggilGdc(
  jalur: string,
  objek: Record<string, unknown>,
): Promise<unknown> {
  const base = wajib("GDC_BASE_URL");
  const token = await tokenB2B();
  const stempel = stempelWaktuWib();
  const badan = badanJson(objek);

  // Jalur yang ditandatangani TANPA awalan /snap — contoh dokumennya
  // memakai /v1.0/..., sementara URL yang dipanggil /snap/v1.0/...
  //
  // BELUM DIPASTIKAN ke GDC: kalau tanda tangannya ditolak padahal
  // algoritmanya benar, inilah tersangka pertama. Tes di _shared
  // membuktikan HMAC-nya benar, jadi yang tersisa cuma isi stringnya.
  const jalurTtd = jalur.replace(/^\/snap/, "");
  const sts = await rangkaiStringToSign("POST", jalurTtd, token, badan, stempel);
  const ttd = await tandaTanganTransaksi(sts, wajib("GDC_CLIENT_SECRET"));

  const res = await fetch(`${base}${jalur}`, {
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
  return jawaban;
}

function wajib(nama: string): string {
  const v = Deno.env.get(nama);
  if (!v) throw new Error(`Secret ${nama} belum diset`);
  return v;
}

function json(isi: unknown, status = 200): Response {
  return new Response(JSON.stringify(isi), {
    status,
    headers: { "Content-Type": "application/json" },
  });
}

Deno.serve(async (req) => {
  try {
    const { invoice_id, bank } = await req.json().catch(() => ({}));
    if (!invoice_id) return json({ error: "sebutkan invoice_id" }, 400);

    const bankCode = String(bank ?? "").toUpperCase();
    if (!KODE_BANK[bankCode]) {
      return json({
        error: `bank ${bankCode || "(kosong)"} belum didukung — pilih ` +
          Object.keys(KODE_BANK).join(", "),
      }, 400);
    }

    // Nominalnya dibaca DI SINI, dari database — bukan diterima dari
    // aplikasi. Penjaga yang sama persis dengan versi Midtrans-nya, dan
    // alasannya sama: nominal kiriman aplikasi bisa diubah siapa pun
    // yang ingin melunasi tagihan sejuta rupiah dengan seribu.
    const { data: inv, error } = await admin
      .from("billing_invoices")
      .select("id, resto_id, amount, status, due_date, va_bank, va_number, va_expires_at")
      .eq("id", invoice_id)
      .maybeSingle();

    if (error) return json({ error: error.message }, 500);
    if (!inv) return json({ error: "tagihan tidak ditemukan" }, 404);
    if (inv.status === "paid") return json({ error: "tagihan ini sudah lunas" }, 409);

    // Nomor yang masih hidup dipakai ulang. Tiap nomor baru untuk
    // tagihan yang sama berarti satu lagi nomor beredar yang sama-sama
    // bisa dibayar — dan dua pembayaran untuk satu tagihan adalah
    // pengembalian dana, bukan sekadar catatan ganda.
    if (
      inv.va_number && inv.va_bank === bankCode && inv.va_expires_at &&
      new Date(inv.va_expires_at) > new Date()
    ) {
      return json({
        bank: inv.va_bank,
        account_number: inv.va_number,
        biller_code: null,
        amount: inv.amount,
        expires_at: inv.va_expires_at,
        reused: true,
        test_mode: wajib("GDC_BASE_URL").includes("sandbox"),
      });
    }

    const { data: resto } = await admin
      .from("restaurants").select("name").eq("id", inv.resto_id).maybeSingle();

    const trxId = idEksternal();
    const badan = badanCreateVa({
      tagihan: { id: inv.id, amount: inv.amount, due_date: inv.due_date },
      bank: bankCode,
      namaResto: resto?.name ?? "Merchant KaataGo",
      nomorRekeningPartner: wajib("GDC_ACCOUNT_NUMBER"),
      trxId,
    });

    const jawaban = await panggilGdc(JALUR_VA, badan);
    const { nomor, trxId: trxBalik } = nomorVaDari(jawaban);
    const kedaluwarsa = String(badan.expiredDate);

    await admin.from("billing_invoices").update({
      va_bank: bankCode,
      va_number: nomor,
      // trxId disimpan, karena inilah yang dikirim balik callback-nya
      // dan satu-satunya cara mencocokkan pembayaran dengan tagihan.
      // Awalan GDC: menandai jalur mana yang menerbitkannya, supaya
      // nomor Midtrans lama dan nomor GDC tidak pernah tertukar saat
      // keduanya masih hidup berdampingan.
      va_id: `GDC:${trxBalik || trxId}`,
      va_expires_at: kedaluwarsa,
    }).eq("id", inv.id);

    return json({
      bank: bankCode,
      account_number: nomor,
      biller_code: null,
      amount: inv.amount,
      expires_at: kedaluwarsa,
      reused: false,
      test_mode: wajib("GDC_BASE_URL").includes("sandbox"),
    });
  } catch (e) {
    return json({ error: e instanceof Error ? e.message : String(e) }, 500);
  }
});
