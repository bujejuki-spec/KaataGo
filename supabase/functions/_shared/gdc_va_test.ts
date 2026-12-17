// Tes pembentuk permintaan Virtual Account GDCPay.
//
//   node supabase/functions/_shared/gdc_va_test.ts

import {
  KODE_BANK, nominalSnap, rupiahDariSnap, kedaluwarsaDari,
  badanCreateVa, nomorVaDari,
} from "./gdc_va.ts";

let lolos = 0;
const gagal: string[] = [];
function uji(nama: string, syarat: boolean, catatan = "") {
  if (syarat) { lolos++; return; }
  gagal.push(`${nama}${catatan ? ` — ${catatan}` : ""}`);
}

// ── Nominal ──────────────────────────────────────────────────────────

uji("rupiah bulat jadi dua desimal", nominalSnap(25000) === "25000.00", nominalSnap(25000));
uji("nol pun tetap dua desimal", nominalSnap(0) === "0.00");
uji("nominal besar tidak jadi notasi ilmiah",
  nominalSnap(1234567890) === "1234567890.00", nominalSnap(1234567890));

let tolakMinus = false;
try { nominalSnap(-1); } catch { tolakMinus = true; }
uji("nominal minus ditolak", tolakMinus);

// Dua desimal dari request, enam desimal dari callback, satu angka.
uji("callback enam desimal terbaca", rupiahDariSnap("25000.000000") === 25000);
uji("request dua desimal terbaca", rupiahDariSnap("25000.00") === 25000);
uji("pecahan sen dibulatkan, bukan dipotong", rupiahDariSnap("24999.60") === 25000);
uji("bolak-balik utuh", rupiahDariSnap(nominalSnap(173500)) === 173500);

// ── Kedaluwarsa ──────────────────────────────────────────────────────

const kini = new Date("2026-12-18T10:00:00+07:00");
const akhir = kedaluwarsaDari("2026-12-31", kini);
uji("kedaluwarsa jatuh di akhir hari jatuh tempo",
  akhir.toISOString() === new Date("2026-12-31T23:59:59+07:00").toISOString(),
  akhir.toISOString());

// Tagihan telat tetap harus bisa dibayar — VA tidak boleh lahir mati.
const telat = kedaluwarsaDari("2026-12-01", kini);
uji("tagihan lewat jatuh tempo tetap dapat VA hidup", telat > kini);
uji("tagihan telat diberi tenggang sehari penuh",
  telat.getTime() === kini.getTime() + 86400000, telat.toISOString());

let tolakTanggal = false;
try { kedaluwarsaDari("bukan-tanggal", kini); } catch { tolakTanggal = true; }
uji("due_date tidak terbaca ditolak", tolakTanggal);

// ── Badan request ────────────────────────────────────────────────────

const tagihan = { id: "a1b2c3d4-aaaa-bbbb-cccc-ddddeeeeffff", amount: 173500, due_date: "2026-12-31" };
const badan = badanCreateVa({
  tagihan, bank: "bca", namaResto: "Warung Mangga",
  nomorRekeningPartner: "000216849516", trxId: "trx-1", sekarang: kini,
});

uji("bank huruf kecil tetap dikenali",
  (badan.additionalInfo as Record<string, string>).bankCode === "014");
uji("nominal diambil dari tagihan, bukan dari pemanggil",
  (badan.totalAmount as Record<string, string>).value === "173500.00");
uji("closed amount, bukan open",
  badan.virtualAccountTrxType === "C");
uji("nama VA dipangkas supaya tidak melewati batas",
  String(badan.virtualAccountName).length <= 60);

let tolakBank = false;
try {
  badanCreateVa({ tagihan, bank: "JAGO", namaResto: "x", nomorRekeningPartner: "1", trxId: "t" });
} catch (e) { tolakBank = String(e).includes("JAGO"); }
uji("bank tak dikenal ditolak dan disebut namanya", tolakBank);

uji("lima bank yang didaftarkan GDC punya kode",
  ["BCA", "MANDIRI", "BRI", "CIMB", "PERMATA"].every((b) => KODE_BANK[b]));

// BNI dan BSI ditawarkan aplikasi untuk jalur Midtrans, dan GDC tidak
// mendaftarkannya. Ditolak di sini, bukan dibiarkan gagal di GDC.
for (const bank of ["BNI", "BSI"]) {
  uji(`${bank} tidak diam-diam dianggap didukung GDC`, !KODE_BANK[bank]);
  let ditolak = false;
  try {
    badanCreateVa({ tagihan, bank, namaResto: "x", nomorRekeningPartner: "1", trxId: "t" });
  } catch { ditolak = true; }
  uji(`${bank} ditolak saat membentuk permintaan`, ditolak);
}

uji("kode banknya dari daftar GDC, bukan tebakan",
  KODE_BANK.BRI === "002" && KODE_BANK.MANDIRI === "008" &&
  KODE_BANK.PERMATA === "013" && KODE_BANK.BCA === "014" &&
  KODE_BANK.CIMB === "022");

// ── Membaca jawaban ──────────────────────────────────────────────────

const { nomor, trxId } = nomorVaDari({
  virtualAccountData: { virtualAccountNo: "19008271507", trxId: "trx-1" },
});
uji("nomor VA terbaca", nomor === "19008271507" && trxId === "trx-1");

for (const [nama, buruk] of [
  ["jawaban kosong", {}],
  ["virtualAccountData kosong", { virtualAccountData: {} }],
  ["null", null],
] as const) {
  let ditolak = false;
  try { nomorVaDari(buruk); } catch { ditolak = true; }
  uji(`jawaban cacat ditolak: ${nama}`, ditolak);
}

console.log(`\n  ${lolos} lolos, ${gagal.length} gagal`);
for (const g of gagal) console.log(`  ✗ ${g}`);
if (gagal.length > 0 && typeof process !== "undefined") process.exitCode = 1;
