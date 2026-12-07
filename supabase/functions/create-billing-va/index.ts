// KaataGo — membuat Virtual Account untuk tagihan langganan resto.
//
// Penyedianya MIDTRANS. Sebelumnya Xendit; lihat catatan "Kenapa
// pindah" di bawah.
//
// Dipanggil aplikasi resto sambil menyebut nomor tagihannya saja.
// Nominalnya **tidak** ikut dikirim: fungsi ini membacanya sendiri dari
// tabel tagihan. Nominal yang datang dari aplikasi bisa diubah siapa pun
// yang ingin melunasi tagihan sejuta rupiah dengan seribu.
//
// Deploy:
//   supabase functions deploy create-billing-va --project-ref rqxuwcylaackdoojjycv
//
// Secret yang dibutuhkan:
//   MIDTRANS_SERVER_KEY   Server Key dari Dashboard Midtrans
//
// ── Kenapa pindah dari Xendit, dan apa yang TIDAK ikut pindah ────────
//
// Yang pindah ke Midtrans hanya tagihan langganan — satu-satunya aliran
// uang yang tujuannya memang rekening KaataGo sendiri.
//
// QRIS pelanggan TETAP di Xendit (`create-qris`), dan itu bukan
// kemalasan: di sana tiap resto punya sub-akun Xendit, dan header
// `for-user-id` yang menentukan uangnya cair ke rekening resto yang
// mana. Midtrans tidak punya model sub-akun yang sama bentuknya.
// Memindahkannya berarti merombak ke mana uang pelanggan mendarat —
// pekerjaan yang sama sekali berbeda, dengan risiko yang sama sekali
// berbeda.
//
// ── Bedanya VA Midtrans dari VA Xendit ───────────────────────────────
//
// VA Xendit dibuat sebagai "rekening" yang berdiri sendiri, lalu
// dikunci ke satu nominal lewat is_closed + expected_amount, dan
// dimatikan setelah sekali pakai lewat is_single_use.
//
// VA Midtrans lahir dari sebuah transaksi: nominalnya melekat pada
// transaksi itu sejak awal, dan nomornya tidak hidup di luar
// transaksinya. Jadi ketiga penjaga di atas tidak perlu diminta — ia
// memang sudah begitu. Yang perlu diurus justru hal lain: `order_id`
// harus unik, dan satu tagihan bisa minta VA lebih dari sekali.

import { createClient } from "https://esm.sh/@supabase/supabase-js@2.45.4";

const admin = createClient(
  Deno.env.get("SUPABASE_URL")!,
  Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
);

/// Bank yang nomornya bisa ditampilkan sebagai satu nomor VA biasa.
const BANK_VA = ["BCA", "BNI", "BRI", "CIMB", "PERMATA", "BSI"];

/// Mandiri bukan VA di Midtrans, melainkan Bill Payment: yang diberikan
/// kepada pembayar BUKAN satu nomor rekening, tapi kode perusahaan
/// (biller) dan kode bayar. Menampilkan salah satunya saja membuat
/// transfernya pasti gagal, jadi keduanya dikembalikan.
const BANK_TAGIHAN = ["MANDIRI"];

const BANK_TERSEDIA = [...BANK_VA, ...BANK_TAGIHAN];

interface InvoiceRow {
  id: string;
  resto_id: string;
  amount: number;
  status: string;
  due_date: string;
  va_bank: string | null;
  va_number: string | null;
  va_id: string | null;
  va_expires_at: string | null;
}

Deno.serve(async (req) => {
  try {
    const { invoice_id, bank, simulate } = await req.json();

    if (!invoice_id) return json({ error: "sebutkan invoice_id" }, 400);

    if (simulate === true) return await simulasiBayar(String(invoice_id));

    const bankCode = String(bank ?? "BCA").toUpperCase();
    if (!BANK_TERSEDIA.includes(bankCode)) {
      return json({ error: `bank ${bankCode} tidak tersedia` }, 400);
    }

    const { data: inv, error } = await admin
      .from("billing_invoices")
      .select(
        "id, resto_id, amount, status, due_date, va_bank, va_number, va_id, va_expires_at",
      )
      .eq("id", invoice_id)
      .maybeSingle<InvoiceRow>();

    if (error) return json({ error: error.message }, 500);
    if (!inv) return json({ error: "tagihan tidak ditemukan" }, 404);
    if (inv.status === "paid" || inv.status === "waived") {
      return json({ error: "tagihan ini sudah lunas" }, 409);
    }

    const secret = Deno.env.get("MIDTRANS_SERVER_KEY");
    if (!secret) return json({ error: "MIDTRANS_SERVER_KEY belum diset" }, 500);

    // Mode uji ditentukan server, bukan aplikasi.
    //
    // Aplikasi tidak punya cara mengetahuinya sendiri, dan menitipkannya
    // ke penanda saat build berarti mengandalkan seseorang ingat
    // mematikannya sebelum rilis — yang selalu gagal tepat pada rilis
    // yang paling sibuk. Dengan cara ini, mengganti kunci ke produksi
    // sudah cukup untuk melenyapkan seluruh perkakas ujinya.
    const testMode = secret.startsWith("SB-Mid-server-");

    // VA yang masih hidup dan banknya sama dipakai ulang.
    //
    // Resto yang menutup layarnya lalu kembali akan memanggil fungsi ini
    // lagi. Kalau tiap panggilan membuat VA baru, satu tagihan punya
    // beberapa nomor sekaligus — dan yang sudah dicatat di aplikasi bank
    // resto adalah nomor lama, yang diam-diam berhenti berlaku.
    if (
      inv.va_number &&
      inv.va_bank === bankCode &&
      inv.va_expires_at &&
      new Date(inv.va_expires_at) > new Date()
    ) {
      return json({
        bank: inv.va_bank,
        account_number: inv.va_number,
        biller_code: billerDari(inv.va_id),
        amount: inv.amount,
        expires_at: inv.va_expires_at,
        reused: true,
        test_mode: testMode,
      });
    }

    // Berlaku sampai seminggu sesudah jatuh tempo. VA yang mati tepat di
    // tanggal jatuh tempo menutup pintu justru pada hari orang paling
    // mungkin membayarnya.
    const kedaluwarsa = new Date(inv.due_date);
    kedaluwarsa.setDate(kedaluwarsa.getDate() + 7);
    kedaluwarsa.setHours(23, 59, 59, 0);

    // Midtrans menerima masa berlaku sebagai LAMA, bukan sebagai saat.
    // Dibulatkan ke menit, dan tidak pernah kurang dari satu: tagihan
    // yang sudah lewat seminggu dari jatuh tempo masih harus bisa
    // dibayar, bukan ditolak sistemnya sendiri.
    const menit = Math.max(
      1,
      Math.ceil((kedaluwarsa.getTime() - Date.now()) / 60000),
    );

    // order_id harus unik di seluruh akun Midtrans, selamanya.
    //
    // Satu tagihan bisa minta VA lebih dari sekali — bank diganti, atau
    // yang lama kedaluwarsa. Memakai nomor tagihan apa adanya membuat
    // permintaan kedua ditolak "order_id has already been taken", dan
    // yang terbaca resto adalah tombol yang rusak.
    //
    // Nomor percobaan dipisah TITIK. Nomor tagihannya sendiri memakai
    // setrip (INV-A1B2C3D4E5), jadi setrip tidak bisa dipakai memisah:
    // webhook-nya tidak akan tahu mana batas nomor tagihannya.
    const percobaan = (() => {
      const lama = (inv.va_id ?? "").replace(/^SB:/, "");
      const titik = lama.indexOf(".");
      if (titik < 0) return lama ? 2 : 1;
      return (parseInt(lama.slice(titik + 1), 10) || 1) + 1;
    })();
    const orderId = percobaan === 1 ? inv.id : `${inv.id}.${percobaan}`;

    const { data: resto } = await admin
      .from("restaurants")
      .select("name")
      .eq("id", inv.resto_id)
      .maybeSingle();

    const namaResto = String(resto?.name ?? "RESTO").toUpperCase().slice(0, 30);

    const isTagihan = BANK_TAGIHAN.includes(bankCode);
    const body: Record<string, unknown> = {
      transaction_details: {
        order_id: orderId,
        // Midtrans menuntut bilangan bulat untuk IDR. Nominal tagihan
        // memang sudah rupiah bulat, tapi dibulatkan di sini juga supaya
        // satu desimal yang menyelinap tidak jadi penolakan yang
        // sebabnya tidak terbaca di mana pun.
        gross_amount: Math.round(inv.amount),
      },
      custom_expiry: { expiry_duration: menit, unit: "minute" },
    };

    if (isTagihan) {
      body.payment_type = "echannel";
      body.echannel = {
        bill_info1: "Tagihan KaataGo",
        bill_info2: namaResto,
      };
    } else {
      body.payment_type = "bank_transfer";
      body.bank_transfer = { bank: bankCode.toLowerCase() };
    }

    const res = await fetch(`${baseUrl(testMode)}/v2/charge`, {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        Accept: "application/json",
        Authorization: `Basic ${btoa(`${secret}:`)}`,
      },
      body: JSON.stringify(body),
    });

    const hasil = await res.json();

    // Midtrans menjawab 200/201 untuk yang berhasil, dan menaruh
    // kegagalannya di status_code DI DALAM badan jawaban — bukan hanya
    // di status HTTP-nya. Memeriksa res.ok saja meloloskan penolakan
    // yang terbungkus 200.
    const kode = String(hasil?.status_code ?? "");
    if (!res.ok || !(kode === "200" || kode === "201")) {
      return json({
        error: hasil?.status_message ?? "Midtrans menolak permintaan",
        detail: hasil,
      }, 502);
    }

    const nomor = nomorDari(hasil, bankCode);
    if (!nomor) {
      return json({
        error: "Midtrans tidak mengembalikan nomor VA",
        detail: hasil,
      }, 502);
    }

    await admin
      .from("billing_invoices")
      .update({
        va_bank: bankCode,
        va_number: nomor,
        // order_id disimpan, bukan transaction_id: inilah yang dikirim
        // balik webhook-nya, dan inilah yang dipakai menghitung nomor
        // percobaan berikutnya.
        //
        // Awalan SB: menandai nomor sandbox. Aplikasi tidak punya cara
        // lain mengetahuinya setelah layarnya dimuat ulang — jawaban
        // test_mode hanya hidup selama satu panggilan — dan nomor
        // sandbox yang kehilangan penandanya terlihat persis seperti
        // nomor sungguhan.
        va_id: (testMode ? "SB:" : "") +
          (hasil.biller_code ? `${orderId}|${hasil.biller_code}` : orderId),
        va_expires_at: kedaluwarsa.toISOString(),
      })
      .eq("id", inv.id);

    return json({
      bank: bankCode,
      account_number: nomor,
      biller_code: hasil.biller_code ?? null,
      amount: inv.amount,
      expires_at: kedaluwarsa.toISOString(),
      reused: false,
      test_mode: testMode,
    });
  } catch (e) {
    return json({ error: e instanceof Error ? e.message : String(e) }, 500);
  }
});

function baseUrl(testMode: boolean) {
  return testMode
    ? "https://api.sandbox.midtrans.com"
    : "https://api.midtrans.com";
}

/// Nomor yang diberikan kepada pembayar.
///
/// Midtrans menaruhnya di tiga tempat berbeda menurut banknya, dan yang
/// salah tempat terbaca sebagai "tidak ada nomor" — bukan sebagai
/// galat.
function nomorDari(hasil: Record<string, any>, bank: string): string | null {
  if (bank === "PERMATA") return hasil.permata_va_number ?? null;
  if (bank === "MANDIRI") return hasil.bill_key ?? null;
  const daftar = hasil.va_numbers;
  if (Array.isArray(daftar) && daftar.length > 0) {
    return daftar[0]?.va_number ?? null;
  }
  return null;
}

/// Kode perusahaan Mandiri, kalau tersimpan bersama order_id-nya.
function billerDari(vaId: string | null): string | null {
  if (!vaId) return null;
  const garis = vaId.indexOf("|");
  return garis < 0 ? null : vaId.slice(garis + 1);
}

/// Simulasi pembayaran untuk mode uji.
///
/// Midtrans tidak menyediakan endpoint "bayar saja" seperti Xendit.
/// Yang ada halaman simulator di sandbox mereka, yang harus dibuka
/// orang — tidak bisa dipanggil dari sini.
///
/// Jadi yang dikembalikan adalah ALAMAT simulatornya, bukan pembayaran
/// yang sudah terjadi. Melunasinya langsung dari sini akan berarti satu
/// jalan di dalam kode kami sendiri yang bisa menyatakan tagihan lunas
/// tanpa uang — persis hal yang webhook-nya ada untuk mencegah.
async function simulasiBayar(invoiceId: string) {
  const secret = Deno.env.get("MIDTRANS_SERVER_KEY");
  if (!secret) return json({ error: "MIDTRANS_SERVER_KEY belum diset" }, 500);
  if (!secret.startsWith("SB-Mid-server-")) {
    return json({ error: "Simulasi hanya tersedia di mode uji" }, 403);
  }

  const { data: inv } = await admin
    .from("billing_invoices")
    .select("id, amount, va_bank, va_number, status")
    .eq("id", invoiceId)
    .maybeSingle<
      {
        id: string;
        amount: number;
        va_bank: string | null;
        va_number: string | null;
        status: string;
      }
    >();

  if (!inv) return json({ error: "tagihan tidak ditemukan" }, 404);
  if (!inv.va_number) return json({ error: "belum ada Virtual Account" }, 409);
  if (inv.status === "paid" || inv.status === "waived") {
    return json({ error: "tagihan ini sudah lunas" }, 409);
  }

  return json({
    simulated: false,
    manual: true,
    bank: inv.va_bank,
    account_number: inv.va_number,
    amount: inv.amount,
    simulator_url: "https://simulator.sandbox.midtrans.com/",
    pesan:
      "Midtrans tidak bisa disuruh membayar dari sini. Buka simulatornya, " +
      "pilih banknya, masukkan nomor VA di atas, lalu bayar di sana.",
  });
}

function json(body: unknown, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json" },
  });
}
