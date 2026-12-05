import '../utils/tax_calculator.dart';

/// Pendapatan Biaya Layanan Aplikasi dari satu merchant, periode
/// berjalan.
///
/// "Berjalan" di sini sama persis dengan yang dilihat merchant di layar
/// Tagihan-nya: dari tanggal terbit terakhir sampai hari ini. Dua
/// perhitungan periode yang berbeda berarti angka di layar KaataGo
/// Admin tidak cocok dengan angka di layar merchantnya — dan yang akan
/// dipercaya adalah yang lebih besar.
class PendapatanLayanan {
  final String restoId;
  final String nama;
  final int billingDay;
  final DateTime mulai;
  final DateTime sampai;
  final TarifLayananAplikasi tarif;
  final bool aktif;

  /// Pesanan yang BERBIAYA, bukan seluruh pesanan.
  ///
  /// Pesanan yang tarifnya belum disetel tidak menghasilkan apa pun;
  /// memasukkannya membuat "50 pesanan, Rp 0" terbaca seperti kesalahan
  /// sistem, padahal itu memang merchant yang tarifnya belum disetel.
  final int pesanan;

  final int biaya;

  const PendapatanLayanan({
    required this.restoId,
    required this.nama,
    required this.billingDay,
    required this.mulai,
    required this.sampai,
    required this.tarif,
    required this.aktif,
    required this.pesanan,
    required this.biaya,
  });

  /// Rata-rata biaya per pesanan, untuk mencocokkan dengan tarifnya.
  ///
  /// Pada tarif rupiah tetap angka ini harus sama dengan tarifnya —
  /// kalau tidak, ada pesanan yang masuk dengan tarif lama, dan itu
  /// hal yang perlu dilihat, bukan disembunyikan.
  int get rataPerPesanan => pesanan == 0 ? 0 : (biaya / pesanan).round();

  factory PendapatanLayanan.fromMap(Map<String, dynamic> map) =>
      PendapatanLayanan(
        restoId: map['resto_id'].toString(),
        nama: (map['nama'] as String?)?.trim().isEmpty ?? true
            ? '(tanpa nama)'
            : map['nama'] as String,
        billingDay: (map['billing_day'] as num?)?.toInt() ?? 1,
        mulai: DateTime.parse(map['mulai'].toString()),
        sampai: DateTime.parse(map['sampai'].toString()),
        tarif: TarifLayananAplikasi.fromMap({
          'mode': map['app_fee_mode'],
          'flat': map['app_fee_flat'],
          'persen': map['app_fee_percent'],
          'penanggung': map['app_fee_bearer'],
          'bagian_pelanggan': map['app_fee_customer_percent'],
        }),
        aktif: map['aktif'] == true,
        pesanan: (map['pesanan'] as num?)?.toInt() ?? 0,
        biaya: (map['biaya'] as num?)?.toInt() ?? 0,
      );
}

/// Satu hari dari rincian sebuah merchant.
class BiayaHarian {
  final DateTime tanggal;
  final int pesanan;
  final int biaya;

  const BiayaHarian({
    required this.tanggal,
    required this.pesanan,
    required this.biaya,
  });

  factory BiayaHarian.fromMap(Map<String, dynamic> map) => BiayaHarian(
        tanggal: DateTime.parse(map['tanggal'].toString()),
        pesanan: (map['pesanan'] as num?)?.toInt() ?? 0,
        biaya: (map['biaya'] as num?)?.toInt() ?? 0,
      );
}
