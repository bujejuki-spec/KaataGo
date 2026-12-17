// KaataGo — membaca callback Virtual Account dari GDCPay.
//
// Murni: tidak menyentuh jaringan maupun database. Yang berjaringan ada
// di gdc-callback/index.ts.
//
// HANYA VA. Callback QRIS sengaja tidak ditangani: QRIS pelanggan
// belum dipakai, dan penanganan yang ditulis untuk fitur yang belum
// tentu jadi adalah kode yang tidak pernah diuji sungguhan tapi
// terlihat seperti sudah siap.
//
// ── Kenapa isinya tidak dipercaya ────────────────────────────────────
//
// Dokumen GDC mendaftar header Authorization dan X-Signature pada
// callback, tapi TIDAK menyebutkan kunci mana yang mereka pakai untuk
// menandatanganinya. Tanpa itu, endpoint ini tidak punya cara
// membedakan callback asli dari orang yang menebak URL-nya lalu
// mengirim "sudah lunas".
//
// Jadi callback diperlakukan sebagai PEMICU, bukan sumber kebenaran:
// yang menentukan lunas atau tidak adalah jawaban GDC saat ditanya
// balik. Dengan begitu pertanyaan "bagaimana memverifikasi tanda
// tangannya" jadi tidak perlu dijawab dulu — URL yang bocor pun tidak
// bisa dipakai memalsukan pembayaran.
//
// Dan untuk VA ini bukan cuma soal keamanan: callback VA TIDAK membawa
// field status sama sekali — beda dari callback QRIS yang punya
// latestTransactionStatus. Menanyakan balik memang satu-satunya cara
// tahu statusnya.

export interface CallbackVa {
  trxId: string;
  virtualAccountNo: string;
  paymentRequestId: string;
  referenceNo: string;
  dibayarRupiah: number;
}

/// Membaca callback VA, atau menjelaskan kenapa tidak bisa dibaca.
///
/// Mengembalikan galat sebagai nilai, bukan melempar: setiap callback
/// yang masuk harus tercatat di log apa pun bentuknya — termasuk yang
/// cacat, karena justru itu yang perlu dilihat saat ada pembayaran
/// yang hilang.
export function bacaCallbackVa(
  muatan: unknown,
): { ok: true; isi: CallbackVa } | { ok: false; alasan: string } {
  if (!muatan || typeof muatan !== "object") {
    return { ok: false, alasan: "muatan bukan objek" };
  }
  const m = muatan as Record<string, unknown>;

  const trxId = teks(m.trxId);
  const va = teks(m.virtualAccountNo);
  if (!trxId && !va) {
    return { ok: false, alasan: "bukan callback VA: trxId dan virtualAccountNo tidak ada" };
  }
  if (!trxId) return { ok: false, alasan: "trxId tidak ada" };

  const nilai = (m.paidAmount as Record<string, unknown> | undefined)?.value;
  if (nilai === undefined) return { ok: false, alasan: "paidAmount.value tidak ada" };
  const dibayar = Number(nilai);
  if (!Number.isFinite(dibayar)) {
    return { ok: false, alasan: `paidAmount.value tidak terbaca: ${String(nilai)}` };
  }

  return {
    ok: true,
    isi: {
      trxId,
      virtualAccountNo: va,
      paymentRequestId: teks(m.paymentRequestId),
      referenceNo: teks(m.referenceNo),
      // Callback menulis nominal dengan enam desimal ("25000.000000"),
      // request dengan dua. Keduanya harus jadi angka yang sama.
      dibayarRupiah: Math.round(dibayar),
    },
  };
}

function teks(v: unknown): string {
  return typeof v === "string" ? v : v === undefined || v === null ? "" : String(v);
}

/// Mencocokkan nomor tagihan dari va_id yang kita simpan sendiri.
///
/// create-billing-va-gdc menyimpan `GDC:<trxId>`. Awalannya penting:
/// selama Midtrans dan GDC hidup berdampingan, kedua jalur menulis ke
/// kolom yang sama, dan trxId GDC tidak boleh pernah tercocokkan
/// dengan order_id Midtrans.
export function vaIdUntuk(trxId: string): string {
  return `GDC:${trxId}`;
}

// Nominal TIDAK diputuskan di sini.
//
// Database sudah punya settle_billing_va(invoice, amount, payment_id,
// via) yang menjawab paid / already_paid / not_found / underpaid, dan
// webhook Midtrans memakainya. Ia atomik dan sekaligus idempoten —
// callback yang datang dua kali tidak melunasi dua kali.
//
// Menulis ulang aturan "berapa yang dianggap cukup" di sisi edge
// function berarti dua tempat memutuskan hal yang sama, dan yang satu
// pasti ketinggalan saat yang lain berubah.
