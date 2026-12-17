// Tes pembaca callback VA GDCPay.
//
//   node supabase/functions/_shared/gdc_callback_test.ts

import { bacaCallbackVa, vaIdUntuk } from "./gdc_callback.ts";

let lolos = 0;
const gagal: string[] = [];
function uji(nama: string, syarat: boolean, catatan = "") {
  if (syarat) { lolos++; return; }
  gagal.push(`${nama}${catatan ? ` — ${catatan}` : ""}`);
}

// Contoh dari dokumen GDC, bentuk apa adanya.
const asli = {
  partnerServiceId: "19008",
  customerNo: "271507",
  virtualAccountNo: "19008271507",
  virtualAccountName: "Warung Mangga",
  trxId: "3f2b9c1e4a7d",
  paymentRequestId: "pr-001",
  sourceBankCode: "014",
  paidAmount: { value: "25000.000000", currency: "IDR" },
  totalAmount: { value: "25000.000000", currency: "IDR" },
  trxDateTime: "2026-12-18T10:30:00+07:00",
  referenceNo: "ref-001",
  additionalInfo: { paymentDate: "2026-12-18T10:30:00+07:00", paymentMethod: "vabca" },
};

const hasil = bacaCallbackVa(asli);
uji("callback VA sungguhan terbaca", hasil.ok);
if (hasil.ok) {
  uji("trxId terbaca", hasil.isi.trxId === "3f2b9c1e4a7d");
  uji("enam desimal jadi rupiah bulat", hasil.isi.dibayarRupiah === 25000,
    String(hasil.isi.dibayarRupiah));
  uji("paymentRequestId terbaca", hasil.isi.paymentRequestId === "pr-001");
}

// Dua desimal juga harus terbaca sama.
const duaDesimal = bacaCallbackVa({ ...asli, paidAmount: { value: "25000.00" } });
uji("dua desimal terbaca sama",
  duaDesimal.ok && duaDesimal.isi.dibayarRupiah === 25000);

// ── Muatan cacat: ditolak dengan ALASAN, bukan dilempar ──────────────

for (const [nama, buruk, kata] of [
  ["null", null, "objek"],
  ["string", "lunas", "objek"],
  ["kosong", {}, "bukan callback VA"],
  ["tanpa trxId", { virtualAccountNo: "190082", paidAmount: { value: "1.00" } }, "trxId"],
  ["tanpa paidAmount", { trxId: "t", virtualAccountNo: "v" }, "paidAmount"],
  ["nominal omong kosong", { trxId: "t", virtualAccountNo: "v", paidAmount: { value: "banyak" } }, "tidak terbaca"],
] as const) {
  const r = bacaCallbackVa(buruk);
  uji(`cacat ditolak: ${nama}`, !r.ok && r.alasan.includes(kata),
    r.ok ? "malah diterima" : r.alasan);
}

// Callback QRIS tidak boleh menyamar jadi callback VA.
const qris = bacaCallbackVa({
  originalPartnerReferenceNo: "bd37f8d5", originalReferenceNo: "2dc7d3c1",
  latestTransactionStatus: "00", paidAmount: { value: "25000.000000" },
});
uji("callback QRIS tidak diterima sebagai VA", !qris.ok);

// ── va_id ────────────────────────────────────────────────────────────

uji("va_id berawalan GDC", vaIdUntuk("abc") === "GDC:abc");
uji("awalan memisahkan dari jalur Midtrans", !vaIdUntuk("abc").startsWith("SB:"));

console.log(`\n  ${lolos} lolos, ${gagal.length} gagal`);
for (const g of gagal) console.log(`  ✗ ${g}`);
if (gagal.length > 0 && typeof process !== "undefined") process.exitCode = 1;
