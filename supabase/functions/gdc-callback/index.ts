// KaataGo — menerima callback Virtual Account dari GDCPay.
//
// URL-nya didaftarkan di dashboard partner GDC. Fungsinya HANYA untuk
// tagihan resto; callback QRIS tidak ditangani karena QRIS pelanggan
// belum dipakai.
//
// Deploy:
//   supabase functions deploy gdc-callback --no-verify-jwt \
//     --project-ref ftqamhvrdwikocnamwpg
//
// --no-verify-jwt WAJIB: yang memanggil ini GDC, bukan pengguna yang
// login. Tanpa itu setiap callback dijawab 401 dan tidak satu pun
// pembayaran pernah tercatat.
//
// ── Callback adalah PEMICU, bukan sumber kebenaran ───────────────────
//
// Fungsi ini tidak pernah menandai lunas berdasarkan isi callback. Saat
// callback masuk, ia MENANYAKAN BALIK ke GDC lewat transfer-va/status,
// dan jawaban GDC itulah yang menentukan.
//
// Dua alasan, dan keduanya berdiri sendiri:
//
// 1. Dokumen GDC tidak menyebutkan kunci mana yang mereka pakai untuk
//    menandatangani callback, jadi tanda tangannya belum bisa
//    diverifikasi. Dengan pola ini pertanyaan itu tidak perlu dijawab
//    dulu — orang yang menebak URL ini dan mengirim "sudah lunas" tidak
//    akan dipercaya.
//
// 2. Callback VA TIDAK membawa field status sama sekali. Menanyakan
//    balik memang satu-satunya cara tahu statusnya.
//
// Biayanya satu panggilan API per pembayaran. Imbalannya endpoint yang
// tidak bisa dipalsukan sekalipun URL-nya bocor.

import { createClient } from "https://esm.sh/@supabase/supabase-js@2.45.4";
import { panggilGdc, konfigGdc } from "../_shared/gdc_klien.ts";
import { bacaCallbackVa, vaIdUntuk } from "../_shared/gdc_callback.ts";

const admin = createClient(
  Deno.env.get("SUPABASE_URL")!,
  Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
);

const JALUR_STATUS = "/snap/v1.0/transfer-va/status";

/// Mencatat apa yang datang dan apa jawaban kami.
///
/// Dicatat SEBELUM diproses dan diperbarui sesudahnya, supaya callback
/// yang membuat fungsi ini mati di tengah jalan tetap meninggalkan
/// jejak. Yang tidak tercatat tidak bisa ditelusuri, dan uang yang
/// masuk tanpa jejak adalah uang yang hilang.
async function catat(
  muatan: unknown,
  trxId: string,
  status: number,
  catatan: string,
) {
  const { error } = await admin.from("gdc_callback_log").insert({
    trx_id: trxId || null,
    muatan: muatan ?? null,
    http_status: status,
    catatan,
  });

  // Kegagalan mencatat TIDAK dibiarkan senyap, tapi juga tidak
  // dilempar.
  //
  // Tidak dilempar: callback yang gagal dicatat tetap harus diproses.
  // Membatalkan pelunasan karena baris lognya tidak masuk berarti
  // menukar satu masalah pencatatan dengan satu tagihan yang tidak
  // pernah lunas — dan GDC akan mengulang callback-nya, yang berarti
  // pengulangan yang gagal dengan cara yang sama.
  //
  // Tidak senyap: seluruh guna berkas ini bertumpu pada jejaknya. Kalau
  // kebijakan RLS, nama kolom, atau kuotanya berubah, satu-satunya cara
  // mengetahuinya adalah baris ini. Tanpa ia, log yang berhenti terisi
  // terbaca sama persis seperti "tidak ada callback yang masuk".
  if (error) {
    console.error(
      `GAGAL mencatat ke gdc_callback_log: ${error.message} — ` +
        `trx=${trxId || "(kosong)"} status=${status} catatan=${catatan}`,
    );
  }
}

function jawab(catatan: string, status: number): Response {
  return new Response(JSON.stringify({ catatan }), {
    status,
    headers: { "Content-Type": "application/json" },
  });
}

Deno.serve(async (req) => {
  if (req.method !== "POST") return jawab("hanya POST", 405);

  let muatan: unknown = null;
  try {
    muatan = await req.json();
  } catch {
    await catat(null, "", 400, "badan bukan JSON");
    return jawab("badan bukan JSON", 400);
  }

  const dibaca = bacaCallbackVa(muatan);
  if (!dibaca.ok) {
    await catat(muatan, "", 400, `tidak terbaca: ${dibaca.alasan}`);
    return jawab(dibaca.alasan, 400);
  }
  const { trxId, virtualAccountNo, paymentRequestId } = dibaca.isi;

  try {
    const { data: inv } = await admin
      .from("billing_invoices")
      .select("id, amount, status")
      .eq("va_id", vaIdUntuk(trxId))
      .maybeSingle();

    if (!inv) {
      // 200, bukan 404: mengulanginya tidak akan membuat tagihan yang
      // tidak dikenal jadi dikenal. Yang perlu terjadi di sini manusia
      // membaca log, bukan GDC mencoba lagi.
      await catat(muatan, trxId, 200,
        `tagihan untuk trxId ${trxId} tidak dikenali — uangnya masuk, tagihannya tidak ketemu`);
      return jawab("tagihan tidak dikenali", 200);
    }

    // ── Menanyakan balik ke GDC ──────────────────────────────────────
    //
    // inquiryRequestId ikut dikirim kosong: callback tidak membawanya,
    // sementara dokumen status VA menyebutnya wajib.
    //
    // BELUM DIPASTIKAN ke GDC. Kalau endpoint ini menolak karena itu,
    // inilah yang harus ditanyakan — dan JANGAN diakali dengan
    // mempercayai isi callback sebagai gantinya.
    const konfig = await konfigGdc(admin);
    const status = await panggilGdc(konfig, JALUR_STATUS, {
      virtualAccountNo,
      paymentRequestId,
      inquiryRequestId: "",
    });

    const data = (status.virtualAccountData ?? {}) as Record<string, unknown>;
    const bendera = String(data.paymentFlagStatus ?? "");
    const alasan = String(data.paymentFlagReason ?? "");

    // "00" = sukses menurut SNAP. Apa pun selain itu TIDAK melunasi.
    if (bendera !== "00") {
      await catat(muatan, trxId, 200,
        `GDC menyatakan belum lunas: paymentFlagStatus=${bendera} ${alasan}`);
      return jawab("belum lunas menurut GDC", 200);
    }

    // Nominal diambil dari jawaban GDC, BUKAN dari callback: callback
    // boleh saja datang dari siapa pun, jawaban GDC tidak.
    const nilai = (data.paidAmount as Record<string, unknown> | undefined)?.value ??
      (data.totalAmount as Record<string, unknown> | undefined)?.value;
    const rupiah = Math.round(Number(nilai) || 0);

    // Lunas atau tidaknya diputuskan database, atomik dan idempoten.
    const { data: hasil, error } = await admin.rpc("settle_billing_va", {
      p_invoice_id: inv.id,
      p_amount: rupiah,
      p_payment_id: `GDC:${trxId}`,
      p_via: "gdc_va",
    });

    if (error) {
      // 500 supaya GDC mengulanginya. Ini satu-satunya kegagalan yang
      // memang layak diulang: gangguan sesaat di sisi kami, sementara
      // uangnya sudah benar-benar masuk.
      await catat(muatan, trxId, 500, `settle gagal: ${error.message}`);
      return jawab(error.message, 500);
    }

    const pesan: Record<string, string> = {
      paid: "ok — tagihan lunas",
      already_paid: "ok — tagihan ini sudah lunas sebelumnya",
      not_found: `tagihan ${inv.id} tidak ada saat dilunasi`,
      underpaid: `kurang bayar untuk ${inv.id} — diterima ${rupiah}, tidak dilunasi`,
    };
    const catatanAkhir = pesan[String(hasil)] ?? `hasil tidak dikenali: ${hasil}`;
    await catat(muatan, trxId, 200, catatanAkhir);
    return jawab(catatanAkhir, 200);
  } catch (e) {
    const pesan = e instanceof Error ? e.message : String(e);
    await catat(muatan, trxId, 500, `galat: ${pesan}`);
    return jawab(pesan, 500);
  }
});
