// KaataGo — jalur GDCPay di dalam create-billing-va.
//
// Dipanggil hanya kalau resto_billing.penyedia_tagihan = 'gdc'.
// Jalur Midtrans tetap di index.ts, tidak disentuh.
//
// Keduanya WAJIB menjawab dengan bentuk yang sama persis — bank,
// account_number, biller_code, amount, expires_at, reused, test_mode —
// karena aplikasi tidak tahu dan tidak boleh perlu tahu penyedia mana
// yang menerbitkan nomornya.

import { idEksternal } from "./gdc.ts";
import { panggilGdc, wajib, konfigGdc, modeUjiDari } from "./gdc_klien.ts";
import { badanCreateVa, nomorVaDari, KODE_BANK } from "./gdc_va.ts";

const JALUR_VA = "/snap/v1.0/transfer-va/create-va";

export interface TagihanVa {
  id: string;
  resto_id: string;
  amount: number;
  due_date: string;
  va_bank: string | null;
  va_number: string | null;
  va_expires_at: string | null;
}

/// Bank yang didukung GDC. Dipakai layar admin untuk memperingatkan
/// sebelum memindahkan resto, bukan sesudah tagihannya gagal.
export const BANK_GDC = Object.keys(KODE_BANK);

export async function jalurGdc(
  // deno-lint-ignore no-explicit-any
  admin: any,
  inv: TagihanVa,
  bankCode: string,
): Promise<Record<string, unknown>> {
  const konfig = await konfigGdc(admin);

  if (!KODE_BANK[bankCode]) {
    throw new Error(
      `bank ${bankCode} belum didukung GDCPay — pilih ${BANK_GDC.join(", ")}`,
    );
  }

  // Nomor yang masih hidup dipakai ulang. Tiap nomor baru untuk tagihan
  // yang sama berarti satu lagi nomor beredar yang sama-sama bisa
  // dibayar, dan dua pembayaran untuk satu tagihan adalah pengembalian
  // dana — bukan sekadar catatan ganda.
  if (
    inv.va_number && inv.va_bank === bankCode && inv.va_expires_at &&
    new Date(inv.va_expires_at) > new Date()
  ) {
    return {
      bank: inv.va_bank,
      account_number: inv.va_number,
      biller_code: null,
      amount: inv.amount,
      expires_at: inv.va_expires_at,
      reused: true,
      test_mode: modeUjiDari(konfig),
    };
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

  const jawaban = await panggilGdc(konfig, JALUR_VA, badan);
  const { nomor, trxId: trxBalik } = nomorVaDari(jawaban);
  const kedaluwarsa = String(badan.expiredDate);

  await admin.from("billing_invoices").update({
    va_bank: bankCode,
    va_number: nomor,
    // Awalan GDC: selama Midtrans dan GDCPay hidup berdampingan, kedua
    // jalur menulis ke kolom yang sama. Tanpa awalan ini, trxId GDC bisa
    // tercocokkan dengan order_id Midtrans oleh webhook yang keliru —
    // dan yang lunas jadi tagihan orang lain.
    va_id: `GDC:${trxBalik || trxId}`,
    va_expires_at: kedaluwarsa,
  }).eq("id", inv.id);

  return {
    bank: bankCode,
    account_number: nomor,
    biller_code: null,
    amount: inv.amount,
    expires_at: kedaluwarsa,
    reused: false,
    test_mode: modeUjiDari(konfig),
  };
}
