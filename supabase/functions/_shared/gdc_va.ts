// KaataGo — bentuk permintaan Virtual Account GDCPay.
//
// Murni: tidak menyentuh jaringan maupun database, supaya bisa diuji
// tanpa kredensial. Yang berjaringan ada di create-billing-va-gdc.

/// Kode bank untuk `additionalInfo.bankCode`.
///
/// Diambil dari daftar "Available banks" di dokumen GDC, BUKAN ditebak:
///
///   002 BRI · 008 Mandiri · 013 Permata · 014 BCA · 022 CIMB Niaga
///
/// BNI dan BSI SENGAJA TIDAK ADA. Aplikasi menawarkan keduanya untuk
/// jalur Midtrans, dan GDC tidak mendaftarkannya. Memasukkannya dengan
/// kode BI yang "seharusnya benar" berarti VA-nya gagal terbit di depan
/// orang resto yang sedang mau membayar tagihan — dan gagal di sana
/// jauh lebih mahal daripada pilihan yang tidak muncul sejak awal.
///
/// Kalau GDC nanti menyatakan keduanya didukung, tambahkan di sini
/// BESERTA kode dari jawaban `Get List Bank` mereka, bukan dari kode BI
/// yang kebetulan cocok untuk lima yang lain.
export const KODE_BANK: Record<string, string> = {
  BRI: "002",
  MANDIRI: "008",
  PERMATA: "013",
  BCA: "014",
  CIMB: "022",
};

export interface Tagihan {
  id: string;
  amount: number;
  due_date: string;
}

/// Nominal rupiah bulat jadi string SNAP dua desimal.
///
/// SNAP menuntut `"25000.00"`, bukan `25000`. KaataGo menyimpan rupiah
/// sebagai integer, jadi konversinya di satu tempat saja — dan
/// `toFixed(2)` dipakai, bukan penggabungan string, supaya 25000 tidak
/// pernah keluar sebagai "25000.0".
export function nominalSnap(rupiah: number): string {
  if (!Number.isFinite(rupiah) || rupiah < 0) {
    throw new Error(`Nominal tagihan tidak masuk akal: ${rupiah}`);
  }
  return rupiah.toFixed(2);
}

/// Membaca nominal SNAP kembali jadi rupiah bulat.
///
/// Callback GDC menulis nominal dengan ENAM desimal (`"25000.000000"`)
/// sementara request memakai dua (`"25000.00"`). Keduanya harus terbaca
/// jadi angka yang sama, dan pembulatannya eksplisit supaya pecahan
/// sen tidak pernah menyelinap jadi selisih satu rupiah.
export function rupiahDariSnap(nilai: string): number {
  const n = Number(nilai);
  if (!Number.isFinite(n)) throw new Error(`Nominal GDC tidak terbaca: ${nilai}`);
  return Math.round(n);
}

/// Waktu kedaluwarsa VA.
///
/// Dipatok ke akhir hari jatuh tempo tagihan, bukan "sekian jam dari
/// sekarang": VA yang mati sebelum jatuh temponya membuat orang resto
/// harus meminta nomor baru untuk tagihan yang belum telat, dan nomor
/// baru berarti satu lagi nomor yang beredar untuk tagihan yang sama.
export function kedaluwarsaDari(dueDate: string, sekarang: Date = new Date()): Date {
  const akhirHari = new Date(`${dueDate}T23:59:59+07:00`);
  if (Number.isNaN(akhirHari.getTime())) {
    throw new Error(`due_date tagihan tidak terbaca: ${dueDate}`);
  }
  // Tagihan yang sudah lewat jatuh tempo tetap harus bisa dibayar.
  // Tanpa penjaga ini, VA-nya lahir sudah kedaluwarsa dan GDC menolak.
  const minimal = new Date(sekarang.getTime() + 24 * 60 * 60 * 1000);
  return akhirHari > minimal ? akhirHari : minimal;
}

/// Isi body `transfer-va/create-va`.
///
/// Nominalnya datang dari `tagihan`, yang dibaca server dari database —
/// BUKAN dari aplikasi. Nominal kiriman aplikasi bisa diubah siapa pun
/// yang ingin melunasi tagihan sejuta rupiah dengan seribu. Penjaga ini
/// diwarisi apa adanya dari versi Midtrans-nya.
export function badanCreateVa(opsi: {
  tagihan: Tagihan;
  bank: string;
  namaResto: string;
  nomorRekeningPartner: string;
  trxId: string;
  sekarang?: Date;
}): Record<string, unknown> {
  const bank = opsi.bank.toUpperCase();
  const kode = KODE_BANK[bank];
  if (!kode) {
    throw new Error(
      `bank ${bank} belum didukung — pilih ${Object.keys(KODE_BANK).join(", ")}`,
    );
  }
  return {
    virtualAccountName: opsi.namaResto.slice(0, 60),
    trxId: opsi.trxId,
    // "C" = closed amount: nominalnya terkunci, pembayar tidak bisa
    // mengetik jumlah lain. Tagihan harus dibayar persis, jadi open
    // amount tidak pernah benar di sini.
    //
    // BELUM DIPASTIKAN ke GDC: dokumennya menyebut virtualAccountTrxType
    // wajib tapi tidak mendaftar nilai yang sah. "C" adalah nilai baku
    // SNAP untuk closed amount.
    virtualAccountTrxType: "C",
    expiredDate: kedaluwarsaDari(opsi.tagihan.due_date, opsi.sekarang).toISOString(),
    totalAmount: { value: nominalSnap(opsi.tagihan.amount), currency: "IDR" },
    additionalInfo: {
      accountNumber: opsi.nomorRekeningPartner,
      bankCode: kode,
      remarks: `Tagihan KaataGo ${opsi.tagihan.id.slice(0, 8)}`,
    },
  };
}

/// Mengambil nomor VA dari jawaban GDC.
///
/// Dipisah supaya bentuk jawaban yang tidak terduga ketahuan sebagai
/// galat yang menyebut apa yang hilang, bukan sebagai `undefined` yang
/// tersimpan ke kolom va_number dan baru ketahuan saat ada orang resto
/// menatap layar berisi nomor kosong.
export function nomorVaDari(jawaban: unknown): { nomor: string; trxId: string } {
  const data = (jawaban as { virtualAccountData?: Record<string, string> })
    ?.virtualAccountData;
  const nomor = data?.virtualAccountNo;
  if (!nomor) throw new Error("GDC tidak mengembalikan virtualAccountNo");
  return { nomor, trxId: data?.trxId ?? "" };
}
