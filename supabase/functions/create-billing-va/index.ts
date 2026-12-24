// KaataGo — membuat Virtual Account untuk tagihan langganan resto.
//
// Penyedianya DUA, dipilih per merchant lewat
// resto_billing.penyedia_tagihan: 'midtrans' (bawaan, di berkas ini) atau
// 'gdc' (GDCPay, di _shared/gdc_va_jalur.ts). Tepat satu, tidak pernah
// dua — kolomnya satu, jadi keadaan "dua-duanya" tidak bisa
// diungkapkan.
//
// Sebelum Midtrans: Xendit; lihat catatan "Kenapa pindah" di bawah.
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
import { jalurGdc } from "../_shared/gdc_va_jalur.ts";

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
  payment_url: string | null;
  period_start: string | null;
  period_end: string | null;
}

Deno.serve(async (req) => {
  try {
    const { invoice_id, bank, simulate, check } = await req.json();

    if (!invoice_id) return json({ error: "sebutkan invoice_id" }, 400);

    // Dua jalan yang tidak membuat VA baru. Keduanya butuh kuncinya,
    // jadi kuncinya dibaca sebelum bercabang.
    if (simulate === true || check === true) {
      const kunci = Deno.env.get("MIDTRANS_SERVER_KEY");
      if (!kunci) return json({ error: "MIDTRANS_SERVER_KEY belum diset" }, 500);
      return simulate === true
        ? await simulasiBayar(String(invoice_id), kunci)
        : await periksaStatus(String(invoice_id), kunci);
    }

    const bankCode = String(bank ?? "BCA").toUpperCase();
    if (!BANK_TERSEDIA.includes(bankCode)) {
      return json({ error: `bank ${bankCode} tidak tersedia` }, 400);
    }

    // Bank yang dimatikan dari KaataGo Admin ditolak di sini juga.
    //
    // Tanpa ini setelannya cuma hiasan: layar merchant memang tidak
    // menawarkannya, tapi yang memanggil fungsi ini belum tentu layar
    // itu. Dan alasan orang mematikan sebuah bank biasanya justru
    // karena bank itu sedang bermasalah — permintaan yang tetap lewat
    // akan menerbitkan nomor VA yang tidak bisa dibayar.
    //
    // Tabelnya mungkin belum dipasang di proyek ini. Null dibaca
    // sebagai "semua aktif": menolak seluruh permintaan VA karena satu
    // berkas SQL belum dijalankan adalah penagihan yang berhenti total.
    const { data: cfgMidtrans } = await admin
      .from("midtrans_config")
      .select("bank_aktif, jalur")
      .maybeSingle<{ bank_aktif: string[] | null; jalur: string | null }>();

    // Akun yang Core API-nya belum dibuka menerbitkan tautan, bukan
    // nomor VA. Bank tidak lagi relevan di jalur itu: halaman Midtrans
    // yang menawarkan pilihannya kepada pembayar, bukan kita.
    const jalurLink = cfgMidtrans?.jalur === "payment_link";

    const bankAktif = cfgMidtrans?.bank_aktif;
    if (!jalurLink && bankAktif && !bankAktif.includes(bankCode)) {
      return json({
        error: `bank ${bankCode} sedang dimatikan`,
        pesan: "Bank ini sedang tidak dilayani. Pilih bank lain, atau " +
          "nyalakan lagi lewat Setelan Midtrans di KaataGo Admin.",
      }, 409);
    }

    const { data: inv, error } = await admin
      .from("billing_invoices")
      .select(
        "id, resto_id, amount, status, due_date, va_bank, va_number, va_id, va_expires_at, payment_url, period_start, period_end",
      )
      .eq("id", invoice_id)
      .maybeSingle<InvoiceRow>();

    if (error) return json({ error: error.message }, 500);
    if (!inv) return json({ error: "tagihan tidak ditemukan" }, 404);
    if (inv.status === "paid" || inv.status === "waived") {
      return json({ error: "tagihan ini sudah lunas" }, 409);
    }

    // Nominal terkecil yang boleh lewat VA.
    //
    // Biaya kliring yang dipungut penyedia pembayaran nyaris tidak
    // bergerak mengikuti nominalnya: menagih Rp 4.000 lewat VA berarti
    // sebagian besar uangnya habis di ongkos memindahkannya.
    //
    // Dijaga DI SINI, bukan cuma di aplikasi. Aplikasi menyembunyikan
    // tombolnya, dan itu untuk merchant -- tapi yang memanggil fungsi
    // ini belum tentu aplikasi, dan penjagaan yang cuma ada di layar
    // bukan penjagaan.
    //
    // Angkanya kembar dengan BillingInvoice.minimalVa, dan keduanya
    // dijaga tetap sama oleh batas_va_test.dart.
    if (inv.amount < MINIMAL_VA) {
      return json({
        error: "nominal terlalu kecil untuk Virtual Account",
        pesan: `Virtual Account mulai dari Rp ${
          MINIMAL_VA.toLocaleString("id-ID")
        }. Tagihan sekecil ini dibayar lewat transfer manual.`,
        minimal: MINIMAL_VA,
      }, 422);
    }

    // ── Penyedia mana, ditentukan SERVER per merchant ────────────────
    //
    // Dibaca dari resto_billing.penyedia_tagihan, bukan diterima dari
    // aplikasi. Penyedia pembayaran menentukan ke rekening siapa uang
    // tagihan mendarat; membiarkan pemanggil memilihnya berarti
    // membiarkan siapa pun mengalihkan jalur uang.
    //
    // Kolomnya NOT NULL DEFAULT 'midtrans' dengan CHECK dua nilai, jadi
    // tidak ada resto yang bisa berada di antara keduanya maupun di
    // dua-duanya sekaligus. Yang di sini cuma membacanya.
    const { data: restoPenyedia } = await admin
      .from("resto_billing")
      .select("penyedia_tagihan, cara_tagih")
      .eq("resto_id", inv.resto_id)
      .maybeSingle<{ penyedia_tagihan: string; cara_tagih: string[] | null }>();

    // Merchant yang tidak diizinkan VA tidak boleh mendapatkannya,
    // sekalipun yang meminta bukan aplikasi.
    //
    // Layar merchant memang sudah menyembunyikan tombolnya, tapi
    // penjagaan yang cuma ada di layar bukan penjagaan — alasan yang
    // sama dengan penjaga nominal minimum di atas.
    //
    // Null dibaca sebagai boleh: kolomnya mungkin belum dipasang di
    // proyek ini, dan menolak seluruh permintaan VA karena satu berkas
    // SQL belum dijalankan adalah penagihan yang berhenti total.
    const caraTagih = restoPenyedia?.cara_tagih;
    if (caraTagih && !caraTagih.includes("va")) {
      return json({
        error: "Virtual Account tidak diaktifkan untuk merchant ini",
        pesan: "Tagihan merchant ini dibayar lewat transfer. Ubah Cara " +
          "Penagihan di KaataGo Admin kalau VA memang diinginkan.",
      }, 409);
    }

    if (restoPenyedia?.penyedia_tagihan === "gdc") {
      try {
        return json(await jalurGdc(admin, inv, bankCode));
      } catch (e) {
        return json({ error: e instanceof Error ? e.message : String(e) }, 502);
      }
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

    // Tautan yang masih berlaku dipakai ulang.
    //
    // Alasannya sama dengan nomor VA di bawah: resto yang menutup
    // layarnya lalu kembali tidak boleh mendapat tautan baru, karena
    // tautan lama yang sudah terlanjur disimpan atau diteruskan akan
    // diam-diam berhenti berlaku.
    //
    // Tapi "masih berlaku" menurut KITA tidak cukup. Tautan bisa
    // DIHAPUS dari dasbor Midtrans, dan kolom kita tidak ikut berubah:
    // yang tersimpan tetap alamat yang sudah 404, dan tiap permintaan
    // berikutnya memulangkan alamat mati itu lagi sampai kedaluwarsa
    // menurut kolom kita -- berminggu-minggu kemudian. Tombol "Buat
    // Ulang Tautan" pun tidak menolong, karena ia lewat sini juga.
    // Jadi ditanyakan dulu ke Midtrans.
    if (
      jalurLink &&
      inv.payment_url &&
      inv.va_expires_at &&
      new Date(inv.va_expires_at) > new Date()
    ) {
      const orderLama = orderIdDari(inv.va_id);
      const hilang = orderLama
        ? await tautanHilang(orderLama, secret, testMode)
        : false;
      if (!hilang) {
        return json({
          jalur: "payment_link",
          payment_url: inv.payment_url,
          amount: inv.amount,
          expires_at: inv.va_expires_at,
          reused: true,
          test_mode: testMode,
        });
      }
      // Hilang: jatuh ke penerbitan di bawah. Nomor percobaannya naik
      // sendiri, jadi order_id-nya baru dan tidak ditolak "already
      // been taken".
    }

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
      .select("name, phone, email")
      .eq("id", inv.resto_id)
      .maybeSingle();

    // Dua bentuk, dan sengaja berbeda. Layar VA bank menampilkan nama
    // merchant huruf besar dan pendek; judul halaman pembayaran dibaca
    // manusia, jadi pakai nama resto apa adanya.
    const namaAsli = String(resto?.name ?? "Resto").trim();
    const namaResto = namaAsli.toUpperCase().slice(0, 30);

    if (jalurLink) {
      // Tautan pembayaran hidup SATU JAM, bukan sampai sepekan sesudah
      // jatuh tempo seperti VA.
      //
      // Alasannya berbeda dari VA. Nomor VA dicatat resto di aplikasi
      // banknya dan dibayar kapan saja; tautan dibuka, dibayar, selesai
      // -- dan tautan yang menganggur berhari-hari justru berbahaya:
      // alamatnya bisa diteruskan, dan tiap alamat hidup yang beredar
      // adalah satu cara lagi membayar tagihan yang salah.
      //
      // Satu jam aman karena menerbitkan ulang sekarang cuma satu
      // ketukan: tombolnya kembali jadi "Bayar Sekarang" sendiri begitu
      // lewat, dan tautan yang hilang dari Midtrans pun sudah bisa
      // dideteksi. Dulu, sebelum keduanya ada, masa berlaku pendek
      // berarti tagihan yang terkunci.
      const menitTautan = 60;
      const kedaluwarsaTautan = new Date(Date.now() + menitTautan * 60000);
      return await terbitkanTautan(
        inv,
        orderId,
        menitTautan,
        kedaluwarsaTautan,
        namaResto,
        namaAsli,
        secret,
        testMode,
        {
          telepon: resto?.phone ? String(resto.phone) : null,
          email: resto?.email ? String(resto.email) : null,
        },
      );
    }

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

/// Menerbitkan tautan pembayaran, untuk akun yang Core API-nya tertutup.
///
/// Bedanya dengan VA bukan cuma bentuk nomornya. Di sini Midtrans yang
/// menawarkan pilihan metode kepada pembayar, jadi tidak ada bank yang
/// perlu kita tentukan, dan tidak ada nomor yang perlu diketik ulang di
/// aplikasi bank -- yang dipegang merchant adalah sebuah alamat.
///
/// Webhook-nya TIDAK berbeda. Notifikasi lunas datang dengan order_id
/// dan tanda tangan yang sama persis seperti jalur VA, jadi seluruh
/// pencatatan pembayaran di sisi kita tidak perlu tahu lewat mana
/// uangnya masuk.
/// "2026-12-19" -> "19 Des 2026". Dipakai di custom field yang dibaca
/// orang di layar aplikasi banknya, bukan oleh mesin.
function tanggalPendek(iso: string | null): string {
  if (!iso) return "";
  const [t, b, h] = iso.slice(0, 10).split("-");
  const bulan = [
    "Jan", "Feb", "Mar", "Apr", "Mei", "Jun",
    "Jul", "Agu", "Sep", "Okt", "Nov", "Des",
  ];
  const nb = bulan[Number(b) - 1];
  if (!nb || !h || !t) return "";
  return `${Number(h)} ${nb} ${t}`;
}

/// Rentang periode tagihan, seringkas mungkin.
function periodeRingkas(mulai: string | null, akhir: string | null): string {
  const a = tanggalPendek(mulai);
  const b = tanggalPendek(akhir);
  if (!a && !b) return "";
  if (!b || a === b) return a;
  if (!a) return b;
  return `${a} - ${b}`;
}

/// Apakah tautan ini sudah TIDAK ADA di Midtrans?
///
/// Hanya 404 yang dihitung hilang. Galat jaringan, 5xx, atau kunci
/// yang ditolak sengaja dijawab "masih ada": salah menebak hilang
/// berarti menerbitkan tautan kedua untuk tagihan yang sama, dan
/// alamat lama yang terlanjur diteruskan ke orang lain diam-diam
/// berhenti berlaku. Salah menebak ada cuma berarti satu tombol perlu
/// ditekan lagi.
async function tautanHilang(
  orderId: string,
  secret: string,
  testMode: boolean,
): Promise<boolean> {
  try {
    const res = await fetch(
      `${baseUrl(testMode)}/v1/payment-links/${encodeURIComponent(orderId)}`,
      {
        headers: {
          Accept: "application/json",
          Authorization: `Basic ${btoa(`${secret}:`)}`,
        },
      },
    );
    return res.status === 404;
  } catch (_) {
    return false;
  }
}

/// Judul halaman pembayaran: "KaataGo - Kopi Mamen".
///
/// DOKUMEN MIDTRANS MENULIS String(255). API-NYA MENOLAK DI 40:
/// "title length must be less than or equal to 40 characters long".
/// Jadi nama yang kepanjangan dipotong di sini, bukan dibiarkan dan
/// ditolak seluruhnya.
///
/// Tanpa periode: yang perlu dijawab judul cuma "dari siapa tagihan
/// ini". Nomor tagihan dan periodenya sudah terbaca di tempat lain --
/// item_details, custom_field2, dan custom_field3.
function judulTautan(nama: string): string {
  const AWALAN = "KaataGo - ";
  const BATAS = 40;

  const ruang = BATAS - AWALAN.length;
  const bersih = nama.trim().replace(/\s+/g, " ");
  const dipakai = bersih.length <= ruang
    ? bersih
    : bersih.slice(0, Math.max(1, ruang - 1)).trimEnd() + "\u2026";

  // Penjaga terakhir. Hitungan di atas sudah menjamin muat, tapi
  // yang dijaga di sini bukan hitungan hari ini -- melainkan orang
  // yang besok mengubah AWALAN atau menambah sesuatu ke judul dan
  // lupa bahwa batasnya 40. Tanpa baris ini, kekeliruan itu muncul
  // sebagai SETIAP tagihan gagal diterbitkan, bukan sebagai judul
  // yang kependekan.
  return `${AWALAN}${dipakai}`.slice(0, BATAS);
}

async function terbitkanTautan(
  inv: InvoiceRow,
  orderId: string,
  menit: number,
  kedaluwarsa: Date,
  namaResto: string,
  namaAsli: string,
  secret: string,
  testMode: boolean,
  kontak: { telepon: string | null; email: string | null },
) {
  // usage_limit 1: satu tautan untuk satu pembayaran. Tanpa batas ini
  // satu alamat yang terlanjur diteruskan bisa dibayar dua kali, dan
  // yang kedua tidak punya tagihan untuk dicocokkan.
  const body = {
    transaction_details: {
      order_id: orderId,
      gross_amount: Math.round(inv.amount),
    },
    usage_limit: 1,
    expiry: { duration: menit, unit: "minutes" },
    item_details: [
      {
        id: inv.id,
        name: `Tagihan KaataGo ${namaResto}`.slice(0, 50),
        price: Math.round(inv.amount),
        quantity: 1,
      },
    ],
    // Tiga kolom yang ditampilkan aplikasi bank di layar konfirmasi.
    //
    // Tanpa ini yang terbaca pembayar cuma tiga setrip: ia melihat
    // nominal dan nama PT, tanpa satu pun petunjuk tagihan MANA yang
    // sedang dibayar. Resto yang punya dua tagihan terbuka tidak punya
    // cara membedakannya, dan yang salah bayar baru ketahuan di sisi
    // kita.
    //
    // LABELNYA diatur terpisah di dasbor Midtrans (Pengaturan Umum →
    // Pengaturan Custom Field), terpisah per Environment, dan tidak
    // bisa diatur lewat API. Nilai di sini tetap terkirim walau
    // labelnya kosong -- hanya tampil tanpa keterangan.
    // Judul yang terbaca begitu halaman pembayaran terbuka.
    //
    // Tanpa ini yang dilihat pemilik resto cuma "PT Zero State Tech" --
    // nama PT yang mungkin tidak dikenalnya, sama persis untuk setiap
    // merchant. Tagihan yang tidak dikenali adalah tagihan yang tidak
    // dibayar, atau dilaporkan sebagai penipuan.
    // Dibaca pembayar paling pertama, sebelum memilih metode apa pun.
    // Tanpa ini yang terbaca cuma nominal dan "PT Zero State Tech" --
    // nama PT yang sama untuk setiap merchant.
    title: judulTautan(namaAsli),
    // Nama pembayar, yang ikut terbaca di aplikasi bank saat inquiry.
    //
    // Belum pernah kita kirim, jadi barisnya kosong di Livin. Yang
    // dipakai nama RESTO, bukan nama orangnya: yang membayar tagihan
    // ini merchant, dan nama resto itulah yang dikenali kedua pihak.
    //
    // Telepon dan email ikut kalau restonya punya -- selain mengisi
    // inquiry, keduanya membuat formulir nama/telepon/email di halaman
    // Midtrans tidak perlu diisi ulang pembayar.
    customer_details: {
      first_name: namaResto.slice(0, 20),
      ...(kontak.telepon ? { phone: kontak.telepon.slice(0, 19) } : {}),
      ...(kontak.email ? { email: kontak.email.slice(0, 45) } : {}),
      notes: `Biaya layanan aplikasi KaataGo - ${inv.id}`.slice(0, 255),
    },
    custom_field1: namaResto.slice(0, 255),
    custom_field2: inv.id.slice(0, 255),
    custom_field3: periodeRingkas(inv.period_start, inv.period_end)
      .slice(0, 255),
  };

  const res = await fetch(`${baseUrl(testMode)}/v1/payment-links`, {
    method: "POST",
    headers: {
      "Content-Type": "application/json",
      Accept: "application/json",
      Authorization: `Basic ${btoa(`${secret}:`)}`,
    },
    body: JSON.stringify(body),
  });

  const hasil = await res.json();
  const tautan = hasil?.payment_url;
  if (!res.ok || typeof tautan !== "string" || !tautan) {
    // Alasannya WAJIB masuk log. Tanpa ini yang terlihat cuma "502" di
    // daftar log dan "gagal membuat pembayaran" di layar resto -- dua
    // kalimat yang sama-sama tidak menyebutkan apa yang salah, dan
    // satu-satunya pihak yang tahu (Midtrans) sudah memberitahu kita.
    console.error(
      `terbitkanTautan DITOLAK | order=${orderId} | http=${res.status} | ` +
        JSON.stringify(hasil),
    );
    return json({
      error: hasil?.error_messages?.join(", ") ??
        hasil?.status_message ??
        "Midtrans menolak permintaan tautan",
      detail: hasil,
    }, 502);
  }

  await admin
    .from("billing_invoices")
    .update({
      payment_url: tautan,
      // order_id disimpan dengan cara yang sama seperti jalur VA:
      // inilah yang dikirim balik webhook-nya, dan inilah yang dipakai
      // menghitung nomor percobaan berikutnya.
      va_id: (testMode ? "SB:" : "") + orderId,
      va_expires_at: kedaluwarsa.toISOString(),
    })
    .eq("id", inv.id);

  return json({
    jalur: "payment_link",
    payment_url: tautan,
    amount: inv.amount,
    expires_at: kedaluwarsa.toISOString(),
    reused: false,
    test_mode: testMode,
  });
}

/// Menanyakan keadaan sebuah tautan pembayaran.
///
/// Payment Link menyimpan tiap percobaan bayar sebagai `purchases`,
/// masing-masing dengan `payment_status`-nya sendiri. Satu saja yang
/// settlement sudah berarti tagihannya terbayar: tautan kita dibatasi
/// `usage_limit: 1`, jadi tidak ada percobaan kedua yang sah.
async function periksaTautan(
  inv: { id: string; amount: number; va_id: string | null },
  orderId: string,
  secret: string,
  testMode: boolean,
) {
  const res = await fetch(
    `${baseUrl(testMode)}/v1/payment-links/${encodeURIComponent(orderId)}`,
    {
      headers: {
        Accept: "application/json",
        Authorization: `Basic ${btoa(`${secret}:`)}`,
      },
    },
  );
  // Tautannya sudah tidak ada di Midtrans -- biasanya dihapus dari
  // dasbor.
  //
  // Dibedakan dari "ada tapi belum dibayar", dan itu bukan kerewelan:
  // tanpa cabang ini `purchases` cuma kosong, dan yang terbaca
  // "Belum ada percobaan pembayaran pada tautan ini" -- kalimat yang
  // terdengar yakin sementara yang sebenarnya terjadi adalah kita
  // kehilangan tempat bertanya.
  //
  // payment_url dikosongkan supaya layarnya berhenti menawarkan
  // membuka alamat yang sudah mati, dan tombolnya kembali jadi "Bayar
  // Sekarang". va_id DIBIARKAN: nomor percobaan dihitung darinya, dan
  // tautan berikutnya butuh order_id yang belum terpakai.
  if (res.status === 404) {
    await admin
      .from("billing_invoices")
      .update({ payment_url: null })
      .eq("id", inv.id);
    return json({
      settled: false,
      tautan_hilang: true,
      order_id: orderId,
      pesan: "Tautan pembayarannya sudah tidak ada di Midtrans. " +
        "Tekan Bayar Sekarang untuk membuat yang baru.",
    });
  }

  const hasil = await res.json();

  // Payment Link mengeja keadaannya HURUF BESAR ("SETTLEMENT"),
  // sementara Core API memakai huruf kecil ("settlement"). Dua
  // endpoint di satu penyedia, dua ejaan -- dan yang membandingkan
  // apa adanya akan melaporkan "belum dibayar" untuk uang yang sudah
  // masuk.
  const daftar = Array.isArray(hasil?.purchases) ? hasil.purchases : [];
  const lunas = daftar.find((p: Record<string, unknown>) => {
    const st = String(p?.payment_status ?? "").toLowerCase();
    return st === "settlement" || st === "capture";
  });

  if (!lunas) {
    return json({
      settled: false,
      transaction_status:
        String(daftar[0]?.payment_status ?? "").toLowerCase() || null,
      order_id: orderId,
      pesan: daftar.length === 0
        ? "Belum ada percobaan pembayaran pada tautan ini."
        : "Midtrans belum menerima pembayarannya.",
    });
  }

  const { error: galat } = await admin.rpc("settle_billing_va", {
    p_invoice_id: inv.id,
    p_amount: Math.round(Number(lunas?.gross_amount ?? inv.amount)),
    p_payment_id: String(lunas?.order_id ?? orderId),
    // Sengaja "midtrans_va", bukan nilai tersendiri untuk tautan.
    //
    // Webhook-nya menulis "midtrans_va" apa pun jalurnya, dan satu
    // pembayaran yang sama bisa dicatat oleh webhook ATAU oleh tombol
    // cek status -- mana yang lebih dulu. Label yang berbeda menurut
    // siapa yang kebetulan menang adalah laporan yang tidak bisa
    // dijumlahkan.
    p_via: "midtrans_va",
  });

  if (galat) return json({ settled: false, error: galat.message }, 500);
  return json({ settled: true, order_id: orderId, via: "midtrans_va" });
}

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

/// Nomor pesanan di Midtrans untuk sebuah tagihan.
///
/// Tersimpan di `va_id` bersama dua hal lain: awalan "SB:" penanda
/// sandbox, dan "|kode_biller" untuk Mandiri. Keduanya dilepas di sini,
/// di satu tempat — melepasnya di tiap pemanggil adalah cara ketiga
/// penulisan yang suatu saat lupa salah satunya.
function orderIdDari(vaId: string | null): string | null {
  if (!vaId) return null;
  const tanpaSb = vaId.replace(/^SB:/, "");
  const garis = tanpaSb.indexOf("|");
  return (garis < 0 ? tanpaSb : tanpaSb.slice(0, garis)) || null;
}

/// Menanyakan keadaan sebuah pembayaran kepada Midtrans, lalu melunasi
/// tagihannya kalau Midtrans bilang sudah dibayar.
///
/// ── Kenapa ini ada, padahal sudah ada webhook ──────────────────
///
/// Webhook adalah satu kiriman HTTP yang bisa hilang: fungsinya sedang
/// dingin, jaringannya tersendat, atau URL-nya belum terdaftar di
/// dashboard. Kalau itu satu-satunya jalan, uang yang sudah masuk
/// meninggalkan tagihan yang abadi "belum dibayar" — dan restonya
/// terkunci karena kiriman yang tidak pernah tiba.
///
/// Ini TIDAK melunasi atas permintaan siapa pun. Yang melunasi tetap
/// jawaban Midtrans sendiri, diambil dari API mereka, dengan syarat
/// yang sama persis dengan yang dipakai webhook-nya. Bedanya cuma siapa
/// yang memulai percakapan.
///
/// Aman dipanggil di produksi, dan di produksi memang di situlah
/// gunanya.
async function periksaStatus(invoiceId: string, secret: string) {
  const testMode = secret.startsWith("SB-Mid-server-");

  const { data: inv } = await admin
    .from("billing_invoices")
    .select("id, amount, status, va_id, payment_url")
    .eq("id", invoiceId)
    .maybeSingle<
      {
        id: string;
        amount: number;
        status: string;
        va_id: string | null;
        payment_url: string | null;
      }
    >();

  if (!inv) return json({ error: "tagihan tidak ditemukan" }, 404);
  if (inv.status === "paid" || inv.status === "waived") {
    return json({ settled: true, already: true, status: inv.status });
  }

  const orderId = orderIdDari(inv.va_id);
  if (!orderId) return json({ error: "belum ada Virtual Account" }, 409);

  // Jalur tautan ditanyakan ke endpoint yang lain.
  //
  // Payment Link menambahkan "-<stempel waktu>" pada order_id tiap
  // percobaan bayar, dan kita tidak pernah melihat akhiran itu -- ia
  // lahir di sisi Midtrans. Jadi /v2/<order_id>/status selalu
  // memulangkan kosong untuk tautan, dan tombolnya akan berbohong
  // dengan rapi: "Midtrans menyebut keadaannya" tanpa keadaan apa pun.
  if (inv.payment_url) {
    return await periksaTautan(inv, orderId, secret, testMode);
  }

  const res = await fetch(
    `${baseUrl(testMode)}/v2/${encodeURIComponent(orderId)}/status`,
    {
      headers: {
        Accept: "application/json",
        Authorization: `Basic ${btoa(`${secret}:`)}`,
      },
    },
  );
  const hasil = await res.json();

  const status = String(hasil?.transaction_status ?? "");
  const fraud = String(hasil?.fraud_status ?? "");

  // Syarat yang SAMA dengan webhook-nya, dan harus tetap sama.
  //
  // 'pending' di Midtrans berarti menunggu dibayar, bukan sedang
  // diproses. Memperlakukannya sebagai lunas berarti setiap VA yang
  // baru dibuat langsung dianggap terbayar.
  const lunas = (status === "settlement" || status === "capture") &&
    fraud !== "deny" && fraud !== "challenge";

  if (!lunas) {
    return json({
      settled: false,
      transaction_status: status || null,
      fraud_status: fraud || null,
      order_id: orderId,
      pesan: status === "pending"
        ? "Midtrans belum menerima pembayarannya."
        : `Midtrans menyebut keadaannya "${status}".`,
    });
  }

  const { error: galat } = await admin.rpc("settle_billing_va", {
    p_invoice_id: inv.id,
    p_amount: Math.round(Number(hasil?.gross_amount ?? inv.amount)),
    p_payment_id: String(hasil?.transaction_id ?? orderId),
    p_via: "midtrans_va",
  });

  if (galat) return json({ error: galat.message, detail: hasil }, 500);

  return json({
    settled: true,
    transaction_status: status,
    order_id: orderId,
    amount: Math.round(Number(hasil?.gross_amount ?? inv.amount)),
  });
}

/// Simulasi pembayaran untuk mode uji — ditekan dari sini, bukan di
/// peramban.
///
/// ── Kenapa ia menyusuri formulir, bukan memanggil endpoint ────────
///
/// Midtrans tidak punya API "bayar saja" seperti Xendit. Yang ada
/// halaman simulator sandbox, dan bayarnya dua langkah: inquiry
/// mengubah nomor VA menjadi sejumlah kolom tersembunyi, payment
/// mengirim kolom-kolom itu kembali.
///
/// Jadi yang dilakukan di sini adalah menyusuri formulirnya: ambil
/// halaman banknya, temukan formulirnya, isi satu kolom nomor VA,
/// kirim; dari jawabannya temukan formulir berikutnya dan kirim apa
/// adanya. Nama kolomnya TIDAK ditulis di sini — dibaca dari halamannya.
///
/// Itu disengaja: kolom BCA bernama `va_number`, kolom bank lain
/// `vaNumber`, dan langkah keduanya membawa lima kolom yang namanya
/// berbeda lagi. Menuliskannya satu per satu berarti daftar yang diam
/// -diam basi ketika Midtrans mengganti satu nama, dan gejalanya adalah
/// tombol yang bilang berhasil tanpa membayar apa pun.
///
/// Gagalnya dijawab 200, bukan 502, dan itu disengaja.
///
/// Ia bukan galat server: yang terjadi adalah simulatornya tidak bisa
/// ditekan dari sini, dan yang dibutuhkan orangnya satu alamat untuk
/// membukanya sendiri — jawabannya memuat alamat itu. Dijawab 502,
/// supabase-js melemparkannya sebagai FunctionException, lalu seluruh
/// isinya hilang di balik satu kalimat "terjadi gangguan sesaat", dan
/// dialog "Bayar di simulator Midtrans" yang sudah ada di layar tidak
/// pernah terbuka.
///
/// Yang tetap dijawab galat: kunci produksi (403), tagihan tidak ada
/// (404), tagihan sudah lunas atau belum punya VA (409). Ketiganya
/// memang tidak punya langkah lanjutan.
///
/// Rapuh? Ya — ini halaman, bukan antarmuka yang dijanjikan. Tapi
/// akibat kerapuhannya kecil: yang melunasi tagihan bukan jawaban
/// halaman ini, melainkan [periksaStatus], yang menanyakannya kepada
/// Midtrans. Kalau simulatornya berubah, yang gagal cuma tombolnya, dan
/// alamat simulatornya tetap dikembalikan supaya bisa dikerjakan tangan.
async function simulasiBayar(invoiceId: string, secret: string) {
  if (!secret.startsWith("SB-Mid-server-")) {
    return json({ error: "Simulasi hanya tersedia di mode uji" }, 403);
  }

  const { data: inv } = await admin
    .from("billing_invoices")
    .select("id, amount, va_bank, va_number, va_id, status")
    .eq("id", invoiceId)
    .maybeSingle<
      {
        id: string;
        amount: number;
        va_bank: string | null;
        va_number: string | null;
        va_id: string | null;
        status: string;
      }
    >();

  if (!inv) return json({ error: "tagihan tidak ditemukan" }, 404);
  if (!inv.va_number) return json({ error: "belum ada Virtual Account" }, 409);
  if (inv.status === "paid" || inv.status === "waived") {
    return json({ error: "tagihan ini sudah lunas" }, 409);
  }

  const bank = String(inv.va_bank ?? "BCA").toUpperCase();
  const halaman = HALAMAN_SIMULATOR[bank];
  if (!halaman) {
    return json({
      simulated: false,
      manual: true,
      simulator_url: SIMULATOR,
      pesan: `Simulator untuk ${bank} belum dikenali. Buka simulatornya.`,
    }, 501);
  }

  try {
    await susuriSimulator(halaman, inv.va_number, billerDari(inv.va_id));
  } catch (e) {
    // Halaman simulatornya gagal DIBACA, belum tentu gagal DIBAYAR.
    //
    // Kalimat keberhasilan di halaman itu milik Midtrans dan pernah
    // berubah tanpa kabar: pembayarannya mendarat, kata-katanya tidak
    // lagi kami kenali, dan kami melaporkan gagal untuk uang yang
    // sudah masuk -- laporan paling menyesatkan yang bisa kami beri.
    //
    // Jadi sebelum menyerah, Midtrans ditanya. Ia yang menentukan
    // lunas, bukan halaman simulatornya.
    const lanjut = await periksaStatus(invoiceId, secret);
    try {
      if ((await lanjut.clone().json())?.settled === true) return lanjut;
    } catch (_) {
      // Jawabannya bukan JSON. Lanjut ke jalur manual di bawah.
    }
    return json({
      simulated: false,
      manual: true,
      bank,
      account_number: inv.va_number,
      // Mandiri tidak bisa dibayar tanpa ini, dan jalur manual inilah
      // satu-satunya tempat angkanya dibutuhkan orang.
      biller_code: billerDari(inv.va_id),
      amount: inv.amount,
      simulator_url: SIMULATOR + halaman,
      pesan: "Simulatornya tidak bisa ditekan dari sini: " +
        (e instanceof Error ? e.message : String(e)) +
        ". Buka alamatnya dan bayar di sana.",
    });
  }

  // Midtrans-lah yang menentukan lunas, bukan halaman simulatornya.
  //
  // Webhook-nya juga akan datang, dan melunasi dua kali tidak
  // menggandakan apa pun: `settle_billing_va` menolak tagihan yang
  // statusnya sudah paid.
  return await periksaStatus(invoiceId, secret);
}

/// Nominal terkecil yang boleh ditagih lewat Virtual Account.
const MINIMAL_VA = 20000;

const SIMULATOR = "https://simulator.sandbox.midtrans.com";

/// Halaman simulator per bank.
///
/// Hanya ALAMATnya yang ditulis di sini. Isi formulirnya dibaca dari
/// halamannya sendiri — lihat [susuriSimulator].
const HALAMAN_SIMULATOR: Record<string, string> = {
  BCA: "/bca/va/index",
  BNI: "/bni/va/index",
  BRI: "/openapi/va/index?bank=bri",
  PERMATA: "/openapi/va/index?bank=permata",
  CIMB: "/openapi/va/index?bank=cimb",
  BSI: "/openapi/va/index?bank=bsi",
  MANDIRI: "/openapi/va/index?bank=mandiri",
};

/// Dua langkah formulir simulator: inquiry, lalu payment.
async function susuriSimulator(
  halaman: string,
  nomor: string,
  biller: string | null,
) {
  const index = await ambilTeks(SIMULATOR + halaman);
  const f1 = formulirPertama(index);
  if (!f1) throw new Error("formulir inquiry tidak ditemukan");

  // Kolom yang kita isi sendiri: yang bertipe text. Namanya berbeda
  // antar bank, jadi yang dicari tipenya, bukan namanya.
  const kolomTeks = f1.inputs.filter((i) => i.type === "text" && i.name);
  if (kolomTeks.length === 0) {
    throw new Error("kolom nomor VA tidak ditemukan");
  }

  // Mandiri minta DUA angka, bukan satu.
  //
  // Mandiri Bill Payment tidak punya nomor VA: ia dikenali oleh
  // sepasang angka, kode biller (perusahaan) dan bill key. Halaman
  // simulatornya menyediakan dua kolom untuk itu, dan menyusun kolom
  // `vaNumber` tersembunyi dari keduanya lewat JavaScript -- yang
  // tidak jalan di sini, jadi kami yang menyusunnya.
  //
  // Dulu kami mengisi kolom text PERTAMA saja, dengan bill key. Di
  // bank lain kolom itu memang satu-satunya; di Mandiri ia kolom kode
  // biller, jadi bill key masuk ke tempat kode biller dan kode biller
  // tidak terisi sama sekali. Jawaban Midtrans atas pasangan yang
  // mustahil itu: "tidak mengenali nomor VA ini" -- benar, dan
  // menuding ke arah yang salah.
  const namaBiller = kolomTeks.find((i) => /biller/i.test(i.name!))?.name;
  const namaKunci = kolomTeks.find((i) => /billkey/i.test(i.name!))?.name;
  const berpasangan = namaBiller != null && namaKunci != null;

  if (berpasangan && !biller) {
    throw new Error(
      "kode biller Mandiri tidak tersimpan untuk tagihan ini",
    );
  }

  const isi1 = new URLSearchParams();
  for (const i of f1.inputs) {
    if (!i.name || i.type === "submit") continue;
    if (berpasangan) {
      if (i.name === namaBiller) isi1.set(i.name, biller!);
      else if (i.name === namaKunci) isi1.set(i.name, nomor);
      // Yang disusun JavaScript halamannya, disusun di sini.
      else if (/vanumber|va_number/i.test(i.name)) {
        isi1.set(i.name, `${biller!}${nomor}`);
      } else isi1.set(i.name, i.value);
    } else {
      isi1.set(i.name, i.name === kolomTeks[0].name ? nomor : i.value);
    }
  }

  const inquiry = await ambilTeks(gabungUrl(f1.action, halaman), isi1);
  const f2 = formulirPertama(inquiry);
  if (!f2) {
    // Halaman inquiry tanpa formulir berarti nomornya tidak dikenali
    // Midtrans — VA yang kedaluwarsa, atau salah bank.
    throw new Error("Midtrans tidak mengenali nomor VA ini");
  }

  const isi2 = new URLSearchParams();
  for (const i of f2.inputs) {
    if (!i.name || i.type === "submit") continue;
    isi2.set(i.name, i.value);
  }

  const bayar = await ambilTeks(gabungUrl(f2.action, halaman), isi2);
  if (!/payment is successful/i.test(bayar)) {
    throw new Error("simulatornya menjawab bukan berhasil");
  }
}

async function ambilTeks(url: string, body?: URLSearchParams) {
  const res = await fetch(url, {
    method: body ? "POST" : "GET",
    headers: body
      ? { "Content-Type": "application/x-www-form-urlencoded" }
      : undefined,
    body: body?.toString(),
  });
  if (!res.ok) throw new Error(`${url} menjawab ${res.status}`);
  return await res.text();
}

interface Kolom {
  name: string;
  type: string;
  value: string;
}

/// Formulir pertama di sebuah halaman, beserta kolom-kolomnya.
///
/// Diurai dengan regex, bukan pengurai HTML: Deno tidak punya DOM
/// bawaan, dan menarik pengurai sebagai dependensi untuk tiga atribut
/// adalah harga yang tidak sebanding. Yang diurai halaman formulir
/// sederhana milik satu pihak, bukan HTML sembarangan.
function formulirPertama(
  html: string,
): { action: string; inputs: Kolom[] } | null {
  const f = html.match(/<form\b[^>]*>([\s\S]*?)<\/form>/i);
  if (!f) return null;
  const action = f[0].match(/\baction\s*=\s*["']([^"']*)["']/i)?.[1] ?? "";
  const inputs: Kolom[] = [];
  for (const m of f[1].matchAll(/<input\b[^>]*>/gi)) {
    const tag = m[0];
    inputs.push({
      name: tag.match(/\bname\s*=\s*["']([^"']*)["']/i)?.[1] ?? "",
      type: (tag.match(/\btype\s*=\s*["']([^"']*)["']/i)?.[1] ?? "text")
        .toLowerCase(),
      value: tag.match(/\bvalue\s*=\s*["']([^"']*)["']/i)?.[1] ?? "",
    });
  }
  return { action, inputs };
}

/// Alamat tujuan formulir, yang bisa mutlak, berawalan garis, atau
/// relatif terhadap halamannya — "payment" di /bca/va/index berarti
/// /bca/va/payment.
function gabungUrl(action: string, halaman: string): string {
  if (!action) return SIMULATOR + halaman;
  if (/^https?:\/\//i.test(action)) return action;
  if (action.startsWith("/")) return SIMULATOR + action;
  const jalur = halaman.split("?")[0];
  return SIMULATOR + jalur.slice(0, jalur.lastIndexOf("/") + 1) + action;
}

function json(body: unknown, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json" },
  });
}
