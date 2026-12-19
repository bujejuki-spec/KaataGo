/// Metode pembayaran yang dikenal aplikasi ini.
///
/// Satu tempat, dipakai kasir, layar pelanggan, pemetaan GL, dan struk.
/// Sebelumnya daftarnya ditulis ulang di tiap layar sebagai literal
/// `'cash'`, `'qris'`, `'transfer'` — dan tiap penambahan metode berarti
/// mencarinya satu per satu, dengan yang terlewat muncul sebagai metode
/// yang bisa dipilih tapi tidak pernah terjurnal.
enum MetodeBayar {
  /// Uangnya masuk laci kasir.
  tunai('cash', 'Tunai'),

  /// QRIS lewat penyedia pembayaran. Uangnya menginap di sana dulu,
  /// dicairkan menyusul dikurangi biayanya.
  ///
  /// Kodenya tetap `qris` — nilai itu tersebar di ribuan baris pesanan,
  /// jurnal, dan pencairan. Yang berubah cuma namanya, sejak QRIS Statis
  /// ada dan keduanya perlu dibedakan saat dibaca orang.
  qrisDinamis('qris', 'QRIS Dinamis'),

  /// QR cetak milik merchant sendiri. Uangnya mendarat langsung di
  /// rekening merchant tanpa melewati penyedia pembayaran — jadi tidak
  /// pernah muncul di pencairan gateway, dan akun GL-nya terpisah.
  qrisStatis('qris_static', 'QRIS Statis'),

  /// Transfer bank manual.
  transfer('transfer', 'Transfer');

  final String kode;
  final String label;

  const MetodeBayar(this.kode, this.label);

  /// Kode lama yang masih tersimpan di baris-baris pesanan terdahulu.
  ///
  /// Dulu yang disimpan label tampilannya, bukan kodenya. Dibiarkan
  /// tidak dikenal, satu hari bisa menampilkan "QRIS" dan "QRIS
  /// Dinamis" sebagai dua metode berbeda untuk uang yang sama — dan
  /// yang lebih buruk, menggolongkannya ke kantong saldo yang berbeda.
  static const _warisan = {
    'tunai': MetodeBayar.tunai,
    'qris statis': MetodeBayar.qrisStatis,
    'qris dinamis': MetodeBayar.qrisDinamis,
  };

  /// Besar-kecil hurufnya diabaikan: 'QRIS' dan 'qris' satu metode.
  static MetodeBayar? dariKode(String? kode) {
    if (kode == null) return null;
    final rapi = kode.trim().toLowerCase();
    for (final m in MetodeBayar.values) {
      if (m.kode == rapi) return m;
    }
    return _warisan[rapi];
  }

  /// Label yang layak dibaca orang, termasuk untuk kode lama yang tidak
  /// dikenal lagi. Struk lama tidak boleh berubah jadi kosong hanya
  /// karena kodenya sudah tidak dipakai.
  static String labelDari(String? kode) =>
      dariKode(kode)?.label ?? (kode ?? '-');

  /// Kedua rupa QRIS. Dipakai layar yang memperlakukan keduanya sama —
  /// misalnya menghitung pemasukan non-tunai.
  bool get adalahQris =>
      this == MetodeBayar.qrisDinamis || this == MetodeBayar.qrisStatis;
}

/// Metode yang ditawarkan sebuah merchant, berikut QR statisnya.
class MetodeBayarMerchant {
  final bool tunai;
  final bool qrisDinamis;
  final bool qrisStatis;
  final bool transfer;

  /// Tautan gambar QR statis di Storage. Null berarti belum diunggah —
  /// dan selama null, [qrisStatis] tidak boleh menyala.
  final String? qrisStatisUrl;

  /// QR statis sebagai base64 — cara yang dipakai sekarang.
  final String? qrisStatisBase64;

  /// Isi payload QR-nya, hasil pemindaian saat diunggah.
  final String? qrisStatisPayload;

  const MetodeBayarMerchant({
    this.tunai = true,
    this.qrisDinamis = false,
    this.qrisStatis = false,
    this.transfer = true,
    this.qrisStatisUrl,
    this.qrisStatisBase64,
    this.qrisStatisPayload,
  });

  factory MetodeBayarMerchant.fromMap(Map<String, dynamic> map) =>
      MetodeBayarMerchant(
        // Baris lama tidak punya kolomnya sama sekali. Yang tidak ada
        // dianggap menyala — merchant yang sudah berjualan tidak boleh
        // kehilangan metode bayarnya hanya karena aplikasinya diperbarui.
        tunai: map['allow_cash'] as bool? ?? true,
        // KECUALI QRIS Dinamis: bawaannya MATI.
        //
        // Ia satu-satunya metode yang tidak bisa dipakai begitu saja —
        // merchant perlu penyedia pembayaran dulu. Menyalakannya secara
        // bawaan berarti menawarkan ke pelanggan sesuatu yang belum
        // tentu bisa dilayani, dan yang menanggung malunya kasir di
        // depan antrean.
        qrisDinamis: map['allow_qris'] as bool? ?? false,
        qrisStatis: map['allow_qris_static'] as bool? ?? false,
        transfer: map['allow_transfer'] as bool? ?? true,
        qrisStatisUrl: map['qris_static_url'] as String?,
        qrisStatisBase64: map['qris_static_base64'] as String?,
        qrisStatisPayload: map['qris_static_payload'] as String?,
      );

  Map<String, dynamic> toMap() => {
        'allow_cash': tunai,
        'allow_qris': qrisDinamis,
        'allow_qris_static': qrisStatis,
        'allow_transfer': transfer,
        'qris_static_url': qrisStatisUrl,
        'qris_static_base64': qrisStatisBase64,
        'qris_static_payload': qrisStatisPayload,
      };

  /// Ada QR statisnya, lewat cara mana pun ia tersimpan.
  ///
  /// Dua bentuk sekaligus: base64 untuk yang dipasang sejak gambar
  /// pindah ke basis data, dan jalur Storage untuk merchant yang
  /// memasangnya sebelum itu dan tidak pernah menggantinya.
  bool get adaQrStatis =>
      (qrisStatisBase64?.isNotEmpty ?? false) ||
      (qrisStatisUrl?.isNotEmpty ?? false);

  /// QRIS Dinamis sedang TIDAK ditawarkan.
  ///
  /// Penyedianya dulu Xendit, dan akun Xendit-nya sudah tidak dipakai.
  /// Penggantinya di GDCPay — QRIS MPM Generate — belum dibuat, dan
  /// sengaja belum: lihat catatan di payment_gateway_service.dart.
  ///
  /// Digantung sakelar, BUKAN dihapus. Pola yang sama dengan kolom ID
  /// Akun Xendit di Info Merchant; lihat kolom_xendit_tersembunyi_test.
  /// Yang dibuang harus ditulis ulang dari nol nanti, padahal layar,
  /// aliran, dan pencatatan strukunya sudah benar.
  ///
  /// Diperiksa di dalam [aktif], bukan di tiap layar: sebagian merchant
  /// sudah menyalakan `allow_qris` di basis data, dan menyembunyikan
  /// saklarnya saja akan meninggalkan pilihan yang masih muncul di
  /// kasir mereka — menunjuk ke penyedia yang sudah tidak ada.
  static const bool qrisDinamisDitawarkan = false;

  bool aktif(MetodeBayar m) => switch (m) {
        MetodeBayar.tunai => tunai,
        MetodeBayar.qrisDinamis =>
          qrisDinamis && MetodeBayarMerchant.qrisDinamisDitawarkan,
        MetodeBayar.qrisStatis => qrisStatis && adaQrStatis,
        MetodeBayar.transfer => transfer,
      };

  List<MetodeBayar> get yangAktif => [
        for (final m in MetodeBayar.values)
          if (aktif(m)) m
      ];

  MetodeBayarMerchant copyWith({
    bool? tunai,
    bool? qrisDinamis,
    bool? qrisStatis,
    bool? transfer,
    String? qrisStatisUrl,
    String? qrisStatisBase64,
    String? qrisStatisPayload,
    bool hapusQrisStatis = false,
  }) =>
      MetodeBayarMerchant(
        tunai: tunai ?? this.tunai,
        qrisDinamis: qrisDinamis ?? this.qrisDinamis,
        // QR-nya dibuang berarti metodenya ikut mati. Menyisakan
        // saklarnya menyala tanpa gambar membuat pelanggan memilih
        // metode yang layarnya kosong.
        qrisStatis: hapusQrisStatis ? false : (qrisStatis ?? this.qrisStatis),
        transfer: transfer ?? this.transfer,
        qrisStatisUrl:
            hapusQrisStatis ? null : (qrisStatisUrl ?? this.qrisStatisUrl),
        qrisStatisBase64: hapusQrisStatis
            ? null
            : (qrisStatisBase64 ?? this.qrisStatisBase64),
        qrisStatisPayload: hapusQrisStatis
            ? null
            : (qrisStatisPayload ?? this.qrisStatisPayload),
      );
}
