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
//   MIDTRANS_SERVER_KEY        Server Key, sama dengan create-billing-va
//   MIDTRANS_SIGNATURE_SECRET  Signature Secret Key dari Dashboard
//                              Midtrans -- Settings -> Akses Key.
//                              INILAH yang menandatangani notifikasi;
//                              Server Key hanya membuka Core API.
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

/// Mencatat satu kiriman, apa pun hasilnya.
///
/// Dipanggil SEBELUM tanda tangannya diperiksa, dan itu seluruh
/// gunanya. Webhook yang tidak mendarat punya dua sebab yang
/// penanganannya berlawanan: Midtrans tidak memanggil (URL-nya salah
/// atau belum terdaftar), atau Midtrans memanggil dan kami menolaknya
/// (tanda tangan tidak cocok). Keduanya terlihat sama dari sisi
/// tagihan -- statusnya tidak berubah -- dan menebaknya berarti
/// memperbaiki yang bukan sebabnya.
///
/// Tidak ada baris sama sekali berarti Midtrans memang tidak memanggil.
///
/// Gagalnya DITELAN. Pencatatan yang menjatuhkan webhook akan membuat
/// pembayaran gagal dilunasi gara-gara catatannya sendiri -- persis
/// kerusakan yang alat ini ada untuk menemukannya.
async function catat(
  orderId: string,
  status: string,
  fraud: string,
  httpStatus: number,
  catatan: string,
) {
  try {
    await admin.from("midtrans_webhook_log").insert({
      order_id: orderId || null,
      transaction_status: status || null,
      fraud_status: fraud || null,
      http_status: httpStatus,
      catatan,
    });
  } catch (_) {
    // Tabelnya belum dibuat, atau gangguan sesaat. Diamkan.
  }
}

/// Menjawab Midtrans sambil mencatat jawabannya.
async function jawab(
  teks: string,
  status: number,
  orderId: string,
  trxStatus: string,
  fraud: string,
) {
  await catat(orderId, trxStatus, fraud, status, teks.slice(0, 500));
  return new Response(teks, { status });
}

Deno.serve(async (req) => {
  const secret = Deno.env.get("MIDTRANS_SERVER_KEY");
  if (!secret) {
    return new Response("MIDTRANS_SERVER_KEY belum diset", { status: 500 });
  }

  let payload: Record<string, unknown>;
  try {
    payload = await req.json();
  } catch {
    await catat("", "", "", 400, "badan permintaan bukan JSON");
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
  //
  // Diperiksa terhadap beberapa bentuk masukan, bukan satu. Semuanya
  // tetap menuntut Server Key -- jadi yang mana pun yang cocok sudah
  // membuktikan kabar ini dari Midtrans -- dan perbedaannya hanya pada
  // bentuk nominal dan kunci yang kami kira dipakai menandatangani:
  //
  //   baku        gross_amount apa adanya ("150000.00")
  //   ga-bulat    tanpa desimal ("150000")
  //   ga-desimal  dipaksa dua desimal
  //   kunci-rapi  kuncinya dibuang spasi/baris baru di ujung
  //
  // Satu bentuk saja berarti satu salah sangka tentang bentuk nominal
  // berakhir menolak SEMUA pembayaran, yang tidak bisa dibedakan dari
  // kunci yang salah tanpa menebak. Nama bentuk yang cocok ikut
  // dicatat, supaya yang dipakai sebenarnya terbaca, bukan diduga.
  // Midtrans menandatangani dengan Signature Secret Key, BUKAN Server
  // Key.
  //
  // Dua kunci yang berbeda, dan keduanya sah: Server Key yang membuka
  // Core API -- charge dan status kami selalu berhasil dengannya --
  // dan Signature Secret Key yang menandatangani notifikasi. Dashboard
  // menaruhnya di halaman yang sama, berjajar, dengan nama yang
  // berbeda satu kata.
  //
  // Selama ini kami memeriksa tanda tangan dengan Server Key, dan
  // kecocokannya mustahil sejak baris pertama. Yang menutupinya adalah
  // bahwa Server Key-nya BENAR untuk hal lain: tiap pemeriksaan ulang
  // menyimpulkan kuncinya sah, lalu mencari sebabnya di tempat lain.
  //
  // Keduanya dicoba, bukan ditukar. Akun lama menandatangani dengan
  // Server Key, dan menukarnya akan mematahkan akun yang selama ini
  // justru tidak bermasalah.
  const tandaSecret = Deno.env.get("MIDTRANS_SIGNATURE_SECRET") ?? "";
  const rapi = secret.trim();
  const gaBulat = grossAmount.replace(/\.0+$/, "");
  const gaDesimal = gaBulat.includes(".") ? gaBulat : `${gaBulat}.00`;
  const calon: Array<[string, string]> = [
    // Signature Secret lebih dulu: ia yang benar untuk akun yang
    // punya. Yang tidak punya melewatinya tanpa biaya.
    ...(tandaSecret
      ? [
        [
          "signature-secret",
          `${orderId}${statusCode}${grossAmount}${tandaSecret.trim()}`,
        ] as [string, string],
        [
          "signature-secret+ga-bulat",
          `${orderId}${statusCode}${gaBulat}${tandaSecret.trim()}`,
        ] as [string, string],
      ]
      : []),
    ["baku", `${orderId}${statusCode}${grossAmount}${secret}`],
    ["ga-bulat", `${orderId}${statusCode}${gaBulat}${secret}`],
    ["ga-desimal", `${orderId}${statusCode}${gaDesimal}${secret}`],
    ["kunci-rapi", `${orderId}${statusCode}${grossAmount}${rapi}`],
    ["kunci-rapi+ga-bulat", `${orderId}${statusCode}${gaBulat}${rapi}`],
  ];
  let bentukCocok = "";
  let seharusnya = "";
  for (const [nama, masukan] of calon) {
    const hasilHitung = await sha512(masukan);
    if (!seharusnya) seharusnya = hasilHitung;
    if (tandaTangan && samaPanjangTetap(tandaTangan, hasilHitung)) {
      bentukCocok = nama;
      break;
    }
  }
  if (!bentukCocok) {
    // Dicatat lengkap dengan sebabnya yang dibedakan: tanpa tanda
    // tangan sama sekali berarti bukan Midtrans yang memanggil; tanda
    // tangan yang ada tapi tidak cocok berarti Server Key di sini bukan
    // yang dipakai menandatanganinya. Dua perbaikan yang berbeda.
    // Masukan hitungannya ikut dicatat, dan itu satu-satunya cara
    // membedakan dua sebab yang sama-sama berakhir 401:
    //
    //   masukannya salah  -> status_code atau gross_amount tidak
    //                        seperti yang kami kira bentuknya
    //   kuncinya salah    -> masukannya benar, hasilnya tetap beda
    //
    // Yang TIDAK dicatat: tanda tangannya, dan kuncinya. Yang dicatat
    // dari kunci hanya panjangnya dan apakah ia berspasi di ujung --
    // cukup untuk menemukan kunci yang tersalin bersama baris baru,
    // yang adalah sebab paling sering, dan tidak cukup untuk apa pun
    // yang lain.
    const bersih = secret.trim().length === secret.length;
    // Sidik jari kuncinya, bukan kuncinya.
    //
    // Masukannya sudah terbukti baku dan hasilnya tetap tidak cocok,
    // jadi yang tersisa hanya satu: kunci di sini bukan kunci yang
    // menandatangani. Membuktikannya butuh membandingkan dengan kunci
    // di Dashboard -- dan kunci itu tidak boleh melewati sini.
    //
    // Sepuluh huruf pertama SHA-256-nya cukup: siapa pun yang punya
    // kunci Dashboard bisa menghitungnya sendiri dan membandingkan,
    // sementara sepuluh huruf itu sendiri tidak mengembalikan kunci.
    const sidik = (await sha256(secret)).slice(0, 10);
    return await jawab(
      (tandaTangan ? "ditolak - tanda tangan tidak cocok" : "ditolak - tanpa tanda tangan") +
        ` | sc=${statusCode} ga=${grossAmount}` +
        ` | terima=${tandaTangan.length} hitung=${seharusnya.length}` +
        ` | kunci=${secret.length}${bersih ? "" : " BERSPASI"}` +
        ` | tanda-secret=${tandaSecret ? tandaSecret.length : "BELUM DISET"}` +
        ` | sandbox=${secret.startsWith("SB-Mid-server-")}` +
        ` | bentuk dicoba=${calon.length} tidak ada yang cocok` +
        ` | sidik kunci=${sidik}` +
        // Dua belas huruf depan masing-masing, bukan keduanya utuh.
        //
        // Inilah satu-satunya hal yang belum pernah kami lihat, dan
        // satu-satunya yang bisa memastikan: dengan ini Server Key di
        // Dashboard bisa diuji DI MESIN SENDIRI -- hitung SHA-512 dari
        // order_id + status_code + gross_amount + kunci, lihat apakah
        // dua belas huruf depannya sama dengan yang `terima` ini.
        //
        // Cocok  -> kuncinya benar, yang salah hitungan kami.
        // Beda   -> kunci di Supabase bukan kunci penandatangannya.
        //
        // Dua belas huruf dari 128 tidak cukup untuk memalsukan apa
        // pun: yang dituntut pemeriksaan di atas tetap 128 huruf yang
        // benar, dan tiap kiriman punya tanda tangannya sendiri.
        ` | terima=${tandaTangan.slice(0, 12)}` +
        ` | hitung=${seharusnya.slice(0, 12)}` +
        // merchant_id, dan daftar nama kolom yang dikirim.
        //
        // Kuncinya sudah terbukti sama dengan yang di Dashboard, dan
        // penelusuran rumus di luar fungsi ini tidak menemukan satu
        // pun susunan masukan yang menghasilkan tanda tangannya. Dua
        // hal itu bersama-sama hanya mungkin kalau yang
        // menandatangani bukan merchant yang kami kira.
        //
        // merchant_id menjawabnya langsung. Daftar kolomnya ikut,
        // karena asumsi berikutnya yang patut dicurigai adalah bahwa
        // kiriman ini berbentuk seperti yang kami kira.
        ` | merchant=${String(payload.merchant_id ?? "(tidak ada)")}` +
        ` | kolom=${Object.keys(payload).sort().join(",")}`,
      401,
      orderId,
      String(payload.transaction_status ?? ""),
      String(payload.fraud_status ?? ""),
    );
  }

  // Nomor tagihannya dipotong di TITIK pertama. Permintaan VA kedua
  // untuk tagihan yang sama memakai order_id "INV-A1B2C3D4E5.2" —
  // lihat catatan order_id di create-billing-va.
  //
  // Lalu akhiran stempel waktu dari Payment Link dibuang.
  //
  // Payment Link TIDAK memakai order_id yang kita kirim apa adanya: ia
  // menambahkan "-<stempel waktu>" pada tiap percobaan bayar, sehingga
  // yang kembali lewat webhook berbentuk
  // "INV-Periode-Desember-2026-c07e-1798038923137". Memotong di titik
  // saja meloloskan akhiran itu utuh, tagihannya tidak dikenali, dan
  // yang tercatat adalah "uangnya masuk, tagihannya tidak dikenali" —
  // untuk pembayaran yang sebenarnya benar sepenuhnya.
  //
  // Minimal delapan angka, dan harus seluruhnya angka. Nomor tagihan
  // sendiri berakhir empat aksara heksadesimal dari UUID resto, jadi
  // tidak mungkin ikut terpotong oleh aturan ini.
  const titik = orderId.indexOf(".");
  const dipotong = titik < 0 ? orderId : orderId.slice(0, titik);
  const invoiceId = dipotong.replace(/-[0-9]{8,}$/, "");

  if (!invoiceId) {
    // Dijawab 200 supaya Midtrans berhenti mengulangnya. Kabar yang
    // tidak kita mengerti tidak akan jadi lebih dimengerti pada
    // percobaan kelima.
    return await jawab("tidak ada order_id", 200, orderId, "", "");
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
    return await jawab(
      `ok — diabaikan, status ${status || "(kosong)"}`,
      200,
      orderId,
      status,
      fraud,
    );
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
    return await jawab(error.message, 500, orderId, status, fraud);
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
  return await jawab(
    `${pesan[String(hasil)] ?? `hasil tidak dikenali: ${hasil}`} | bentuk=${bentukCocok}`,
    200,
    orderId,
    status,
    fraud,
  );
});

/// Sidik jari pendek sebuah rahasia, untuk dicocokkan tanpa dikirim.
async function sha256(teks: string): Promise<string> {
  const buf = await crypto.subtle.digest(
    "SHA-256",
    new TextEncoder().encode(teks),
  );
  return [...new Uint8Array(buf)]
    .map((b) => b.toString(16).padStart(2, "0"))
    .join("");
}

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
