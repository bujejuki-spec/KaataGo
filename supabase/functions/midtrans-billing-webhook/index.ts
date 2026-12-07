// KaataGo — penerima kabar pembayaran tagihan langganan dari Midtrans.
//
// Inilah satu-satunya hal yang boleh menyatakan sebuah tagihan
// langganan lunas lewat Virtual Account. Tombol di aplikasi resto tidak,
// dan tidak akan pernah: apa pun yang bisa ditekan pihak yang belum
// membayar bukan bukti pembayaran.
//
// Deploy:
//   supabase functions deploy midtrans-billing-webhook \
//     --project-ref rqxuwcylaackdoojjycv --no-verify-jwt
//
// --no-verify-jwt wajib: pemanggilnya server Midtrans, yang tidak punya
// sesi pengguna. Yang menjaga pintunya adalah tanda tangan di bawah.
//
// Secret yang dibutuhkan:
//   MIDTRANS_SERVER_KEY   Server Key yang sama dengan create-billing-va
//
// Daftarkan URL ini di Dashboard Midtrans → Settings → Configuration →
// Payment Notification URL:
//   https://rqxuwcylaackdoojjycv.supabase.co/functions/v1/midtrans-billing-webhook
//
// ── Kenapa tidak ada token callback seperti Xendit ───────────────────
//
// Midtrans tidak memberi token rahasia untuk disamakan. Yang dikirimnya
// `signature_key`: SHA-512 dari order_id + status_code + gross_amount +
// Server Key. Karena Server Key hanya diketahui kami dan Midtrans,
// tanda tangan yang cocok membuktikan kabar ini memang dari mereka DAN
// isinya tidak diubah di jalan — yang satu token tetap tidak bisa
// membuktikan.
//
// Jadi nominalnya tidak perlu dipercaya mentah-mentah: ia ikut
// ditandatangani.

import { createClient } from "https://esm.sh/@supabase/supabase-js@2.45.4";

const admin = createClient(
  Deno.env.get("SUPABASE_URL")!,
  Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
);

Deno.serve(async (req) => {
  const secret = Deno.env.get("MIDTRANS_SERVER_KEY");
  if (!secret) {
    return new Response("MIDTRANS_SERVER_KEY belum diset", { status: 500 });
  }

  let payload: Record<string, unknown>;
  try {
    payload = await req.json();
  } catch {
    return new Response("badan permintaan bukan JSON", { status: 400 });
  }

  const orderId = String(payload.order_id ?? "");
  const statusCode = String(payload.status_code ?? "");
  const grossAmount = String(payload.gross_amount ?? "");
  const tandaTangan = String(payload.signature_key ?? "");

  // Tanda tangan diperiksa lebih dulu, sebelum apa pun dari badan
  // permintaannya dipakai. URL fungsi ini terbuka untuk umum — tanpa
  // pemeriksaan ini, siapa pun bisa mengarang kabar "sudah lunas" untuk
  // tagihan mana pun, dan membuka kunci resto yang belum membayar.
  const seharusnya = await sha512(
    `${orderId}${statusCode}${grossAmount}${secret}`,
  );
  if (!tandaTangan || !samaPanjangTetap(tandaTangan, seharusnya)) {
    return new Response("ditolak", { status: 401 });
  }

  // Nomor tagihannya dipotong di TITIK pertama. Permintaan VA kedua
  // untuk tagihan yang sama memakai order_id "INV-A1B2C3D4E5.2" —
  // lihat catatan order_id di create-billing-va.
  const titik = orderId.indexOf(".");
  const invoiceId = titik < 0 ? orderId : orderId.slice(0, titik);

  if (!invoiceId) {
    // Dijawab 200 supaya Midtrans berhenti mengulangnya. Kabar yang
    // tidak kita mengerti tidak akan jadi lebih dimengerti pada
    // percobaan kelima.
    return new Response("tidak ada order_id", { status: 200 });
  }

  const status = String(payload.transaction_status ?? "");
  const fraud = String(payload.fraud_status ?? "");

  // Hanya dua status yang berarti uangnya benar-benar ada.
  //
  // `pending` justru status NORMAL sesaat setelah VA dibuat — ia berarti
  // "menunggu dibayar", bukan "sedang diproses". Melunasinya di situ
  // berarti membuka kunci resto yang belum mentransfer sepeser pun.
  const lunas = (status === "settlement" || status === "capture") &&
    fraud !== "deny" && fraud !== "challenge";

  if (!lunas) {
    return new Response(`ok — diabaikan, status ${status || "(kosong)"}`, {
      status: 200,
    });
  }

  // Nominalnya dari gross_amount yang ikut ditandatangani, dan ia
  // datang sebagai teks berdesimal ("150000.00").
  const amount = Math.round(Number(grossAmount) || 0);
  const paymentId = String(payload.transaction_id ?? orderId);

  const { data: hasil, error } = await admin.rpc("settle_billing_va", {
    p_invoice_id: invoiceId,
    p_amount: amount,
    p_payment_id: paymentId,
    p_via: "midtrans_va",
  });

  if (error) {
    // 500 supaya Midtrans mengulanginya. Ini satu-satunya kegagalan yang
    // memang layak diulang: gangguan sesaat di sisi kami, sementara
    // uangnya sudah benar-benar masuk.
    return new Response(error.message, { status: 500 });
  }

  // Jawabannya ditulis apa adanya, bukan disatukan jadi "gagal".
  // Inilah catatan yang dibaca orang saat ada uang masuk yang tidak
  // jelas mendarat di mana, dan pesan yang menyamarkan sebabnya
  // memberangkatkan penelusuran ke arah yang salah.
  const pesan: Record<string, string> = {
    paid: "ok — tagihan lunas",
    already_paid: "ok — tagihan ini sudah lunas sebelumnya",
    not_found:
      `tagihan ${invoiceId} tidak ada — uangnya masuk, tagihannya tidak dikenali`,
    underpaid:
      `kurang bayar untuk ${invoiceId} — diterima ${amount}, tidak dilunasi`,
  };

  // Semuanya 200: tidak satu pun dari keadaan ini jadi lebih baik kalau
  // Midtrans mengulanginya.
  return new Response(
    pesan[String(hasil)] ?? `hasil tidak dikenali: ${hasil}`,
    { status: 200 },
  );
});

async function sha512(teks: string): Promise<string> {
  const buf = await crypto.subtle.digest(
    "SHA-512",
    new TextEncoder().encode(teks),
  );
  return [...new Uint8Array(buf)]
    .map((b) => b.toString(16).padStart(2, "0"))
    .join("");
}

/// Membandingkan dua teks tanpa berhenti lebih awal saat berbeda.
///
/// Perbandingan biasa berhenti di huruf pertama yang tidak cocok, dan
/// lamanya membocorkan berapa huruf depan yang sudah benar — cukup
/// untuk menebak tanda tangannya satu huruf demi satu huruf.
function samaPanjangTetap(a: string, b: string): boolean {
  if (a.length !== b.length) return false;
  let beda = 0;
  for (let i = 0; i < a.length; i++) {
    beda |= a.charCodeAt(i) ^ b.charCodeAt(i);
  }
  return beda === 0;
}
