import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import '../utils/pesan_galat.dart';

/// Notifikasi KaataGo: banner di layar HP lengkap dengan nada dering
/// sendiri, seperti pesan masuk yang lain.
///
/// Nada deringnya dibuat khusus (`res/raw/kaata_notif.wav`) — tiga nada
/// naik D5–A5–D6 bertimbre marimba. Nada bawaan Android terdengar sama
/// dengan puluhan aplikasi lain di HP yang sama, jadi tidak ada yang
/// menoleh; yang ini cukup berbeda untuk dikenali tanpa harus melihat
/// layar, tapi tidak seperti bel error yang bikin panik.
///
/// Catatan penting: ini notifikasi *lokal*. Ia muncul selama aplikasinya
/// masih hidup — di depan layar maupun baru saja dilatarbelakangkan.
/// Kalau aplikasinya benar-benar ditutup, Android menghentikan koneksi
/// realtime-nya dan tidak ada yang bisa memicu notifikasi. Untuk itu
/// perlu push notification (FCM) dengan server pengirim — pekerjaan
/// tersendiri yang belum ada di sini.
class NotificationService {
  NotificationService._();
  static final instance = NotificationService._();

  final _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;

  /// Dipisah per jenis supaya pemakainya bisa mematikan salah satunya
  /// lewat setelan Android tanpa ikut mematikan yang lain — dapur mungkin
  /// ingin bunyi terus, sementara kasir cukup yang pesanannya sendiri.
  /// Versi channel.
  ///
  /// Android MENGUNCI suara dan tingkat kepentingan sebuah channel pada
  /// saat ia pertama kali dibuat. Memperbaikinya lewat kode tidak pernah
  /// menyentuh channel yang sudah telanjur terpasang di HP seseorang —
  /// dan itulah sebabnya notifikasi tetap senyap meski setelan di berkas
  /// ini sudah benar sejak lama.
  ///
  /// Satu-satunya jalan membuat channel BARU dengan id yang berbeda.
  /// Naikkan angka ini setiap kali suara atau tingkat kepentingannya
  /// berubah, dan pindahkan id lamanya ke [_idUsang] supaya tidak
  /// menumpuk jadi daftar panjang di Setelan HP pemakainya.
  static const _versi = 'v3';

  /// Channel disebut dengan NAMA, bukan diambil lewat indeks.
  ///
  /// Dulu daftarnya diakses `_channels[0]`..`_channels[3]`, dan
  /// pengumuman mengambil indeks 3 — yang ternyata channel unduhan.
  /// Pengumuman merchant selama ini keluar lewat kanal "Unduhan
  /// Pembaruan": siapa pun yang membisukan notifikasi progres unduhan
  /// ikut membisukan pengumuman, tanpa pernah tahu. Tidak ada galat,
  /// tidak ada yang mengeluh — cuma kabar yang tidak sampai.
  static const _statusPesanan = (
    id: 'kaata_order_status_$_versi',
    name: 'Status Pesanan',
    description: 'Pemberitahuan saat pesanan mulai dimasak atau siap',
    berbunyi: true,
  );
  static const _pesananBaru = (
    id: 'kaata_new_order_$_versi',
    name: 'Pesanan Baru',
    description: 'Pemberitahuan untuk dapur saat ada pesanan masuk',
    berbunyi: true,
  );
  static const _hasilPengajuan = (
    id: 'kaata_fund_review_$_versi',
    name: 'Hasil Pengajuan',
    description: 'Setoran tunai & top up petty cash yang sudah diputus Finance',
    berbunyi: true,
  );

  /// Satu-satunya yang sengaja senyap.
  ///
  /// Ia menemani unduhan yang sedang berjalan dan diperbarui tiap kali
  /// persentasenya naik. Dulu perulangan di [init] memberi suara ke
  /// SEMUA channel termasuk yang ini — dan di Android 8+ setelan channel
  /// yang menang, bukan setelan per notifikasi. Jadi `playSound: false`
  /// di [showDownloadProgress] tidak pernah berlaku, dan unduhan
  /// berbunyi tiap satu persen: cara tercepat membuat orang mematikan
  /// notifikasi KaataGo seluruhnya.
  static const _unduhan = (
    id: 'kaata_download_$_versi',
    name: 'Unduhan Pembaruan',
    description: 'Kemajuan unduhan versi baru aplikasi',
    berbunyi: false,
  );
  static const _pengumuman = (
    id: 'kaata_announcement_$_versi',
    name: 'Pengumuman',
    description: 'Kabar dari merchant dan pemberitahuan versi baru aplikasi',
    berbunyi: true,
  );

  static const _channels = [
    _statusPesanan,
    _pesananBaru,
    _hasilPengajuan,
    _unduhan,
    _pengumuman,
  ];

  /// Channel dari versi sebelumnya, dibuang saat aplikasi dibuka.
  ///
  /// Tanpa ini pemakainya melihat dua "Pesanan Baru" di Setelan HP —
  /// satu yang lama dan bisu, satu yang baru — dan tidak ada cara
  /// menebak mana yang sedang dipakai.
  static const _idUsang = [
    // Tanpa versi — dari sebelum id-nya diberi nomor.
    'kaata_order_status',
    'kaata_new_order',
    'kaata_fund_review',
    'kaata_download',
    'kaata_announcement',
    // v2. Dinaikkan ke v3 pada 18 Des 2026: notifikasi pengumuman
    // 3.28.0 sampai ke HP dan berbunyi, tapi dengan nada bawaan
    // Android, bukan kaata_notif.
    //
    // Sisi server dan sisi build sudah diperiksa semua dan benar —
    // id channel cocok di kedua sisi, kaata_notif.wav ikut ke APK
    // rilis (keep.xml bekerja), formatnya sah, dan channel-nya memang
    // dibuat dengan `sound: _sound`. Yang tersisa cuma channel yang
    // sudah telanjur terpasang di HP memegang nada bawaan, dan itu
    // tidak bisa disentuh kode — persis yang diperingatkan catatan
    // [_versi] di atas.
    'kaata_order_status_v2',
    'kaata_new_order_v2',
    'kaata_fund_review_v2',
    'kaata_download_v2',
    'kaata_announcement_v2',
  ];

  static const _sound = RawResourceAndroidNotificationSound('kaata_notif');

  /// Turun jadi false kalau perangkat menolak nada dering khususnya.
  bool _customSoundWorks = true;

  /// Dicatat saat penyiapan gagal, supaya layar tes bisa menyebut
  /// sebabnya alih-alih diam.
  String? initError;

  Future<void> init() async {
    if (_ready) return;
    // Tidak ada notifikasi sistem di web — plugin-nya pun tidak punya
    // implementasinya. Dimatikan di sini supaya pemanggilnya tidak perlu
    // memeriksa satu per satu.
    if (kIsWeb) {
      _ready = true;
      return;
    }

    // 'ic_notification', bukan '@mipmap/ic_launcher'. Plugin mencari
    // ikonnya dengan getIdentifier(name, "drawable", package) — hanya di
    // folder drawable, dan tanpa memahami awalan '@mipmap/'. Nama yang
    // tidak ketemu menghasilkan id 0, Android menolak notifikasi tanpa
    // ikon kecil yang sah, dan kegagalannya tidak terlihat di mana pun
    // kecuali log. Itulah sebabnya notifikasi sebelumnya diam total.
    await _plugin.initialize(
      const InitializationSettings(
        android: AndroidInitializationSettings('ic_notification'),
        iOS: DarwinInitializationSettings(),
      ),
      onDidReceiveNotificationResponse: (response) {
        final handler = onNotificationTap;
        if (handler != null) handler(response.payload);
      },
    );

    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();

    // Channel dibuat lebih dulu: di Android 8+ suara dan tingkat
    // kepentingan melekat pada channel-nya, bukan pada tiap notifikasi.
    // Setelah channel terbentuk, keduanya tidak bisa diubah lagi dari
    // kode — pemakainya yang berkuasa lewat Setelan.
    for (final c in _channels) {
      try {
        await android?.createNotificationChannel(
          AndroidNotificationChannel(
            c.id,
            c.name,
            description: c.description,
            // Yang menemani unduhan tidak ikut berbunyi, dan di Android
            // 8+ hanya di sinilah hal itu bisa ditentukan.
            importance: c.berbunyi ? Importance.high : Importance.low,
            sound: c.berbunyi ? _sound : null,
            playSound: c.berbunyi,
            enableVibration: c.berbunyi,
          ),
        );
      } catch (e) {
        // Nada dering khusus yang tidak bisa dibaca perangkat tidak boleh
        // ikut menjatuhkan notifikasinya. Lebih baik berbunyi dengan nada
        // bawaan daripada tidak muncul sama sekali.
        debugPrint('[Notif] channel ${c.id} gagal dengan nada khusus: $e');
        initError = pesanGalat(e);
        _customSoundWorks = false;
        await android?.createNotificationChannel(
          AndroidNotificationChannel(
            c.id,
            c.name,
            description: c.description,
            importance: c.berbunyi ? Importance.high : Importance.low,
            playSound: c.berbunyi,
            enableVibration: c.berbunyi,
          ),
        );
      }
    }

    // Channel versi sebelumnya dibuang SESUDAH yang baru terbentuk.
    //
    // Urutannya disengaja: kalau pembuatannya gagal, yang lama masih
    // berdiri dan notifikasinya tetap sampai — bisu, tapi sampai.
    // Membuang lebih dulu berarti kegagalan membuat berarti tidak ada
    // notifikasi sama sekali.
    for (final id in _idUsang) {
      try {
        await android?.deleteNotificationChannel(id);
      } catch (_) {
        // Tidak ada yang perlu dilakukan: channel yang memang belum
        // pernah ada juga sampai ke sini, dan itu keadaan yang benar.
      }
    }

    _ready = true;
    initError = null;
  }

  /// Android 13+ mewajibkan izin ini; tanpa itu notifikasinya terkirim
  /// tapi tidak terlihat sama sekali. Ditolak bukan alasan untuk gagal —
  /// aplikasinya tetap jalan, hanya diam.
  Future<bool> requestPermission() async {
    await init();
    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    final granted = await android?.requestNotificationsPermission();
    return granted ?? true;
  }

  Future<void> showOrderStatus({
    required int id,
    required String title,
    required String body,
  }) =>
      _show(channel: _statusPesanan, id: id, title: title, body: body);

  Future<void> showNewOrder({
    required int id,
    required String title,
    required String body,
  }) =>
      _show(channel: _pesananBaru, id: id, title: title, body: body);

  /// Kabar bahwa setoran atau top up yang diajukan sudah diputus Finance.
  ///
  /// Kanalnya sendiri, bukan menumpang kanal pesanan: kasir yang memilih
  /// membisukan hiruk-pikuk pesanan tetap harus mendengar kabar soal
  /// uang yang dia pertanggungjawabkan.
  Future<void> showFundReview({
    required int id,
    required String title,
    required String body,
  }) =>
      _show(channel: _hasilPengajuan, id: id, title: title, body: body);

  /// Pengumuman — dari resto maupun dari sistem.
  Future<void> showAnnouncement({
    required int id,
    required String title,
    required String body,
    String? event,
    String? restoId,
  }) =>
      _show(
        channel: _pengumuman,
        id: id,
        title: title,
        body: body,
        // Diberi awalan supaya tidak tertukar dengan payload pemasang
        // APK, yang isinya jalur berkas. Satu kolom payload dipakai dua
        // hal, dan yang membedakannya harus terbaca — bukan ditebak
        // dari bentuk isinya.
        //
        // Sebagian tujuan butuh lebih dari nama kejadiannya: ajakan
        // menilai perlu tahu merchant mana. Ditempel sebagai kueri,
        // bentuk yang sudah dikenal semua orang dan gampang dibaca
        // manusia saat menelusuri log.
        payload: event == null
            ? null
            : 'event:$event${restoId == null ? '' : '?resto_id=$restoId'}',
      );

  /// Dipanggil saat notifikasi diketuk, dengan payload-nya.
  ///
  /// Dipasang [AppUpdater] supaya notifikasi "siap dipasang" bisa
  /// membuka layar pemasang — termasuk saat aplikasinya sedang tidak
  /// dibuka, yang justru keadaan paling sering untuk unduhan 83 MB.
  void Function(String? payload)? onNotificationTap;

  /// Id tetap untuk notifikasi unduhan.
  ///
  /// Tetap, bukan acak: tiap pembaruan angka persen harus menimpa
  /// notifikasi yang sama. Id baru tiap kali berarti seratus baris
  /// notifikasi untuk satu unduhan.
  static const _downloadId = 424242;

  /// Terpisah dari unduhan pembaruan supaya keduanya bisa berjalan
  /// bersamaan tanpa saling menimpa barisnya.
  static const _pindahFotoId = 424243;

  /// Baris kemajuan unduhan di bar notifikasi.
  ///
  /// Ada karena unduhan 83 MB bukan sesuatu yang ditunggui orang sambil
  /// menatap layar. Dia akan mengunci HP-nya atau pindah aplikasi, dan
  /// sejak itu penanda di dalam aplikasi tidak lagi terlihat oleh
  /// siapa pun.
  ///
  /// [percent] null berarti panjang berkasnya tidak diberitahukan
  /// server — batangnya berjalan tanpa ujung, dan itu jujur.
  Future<void> showDownloadProgress(int? percent) async {
    await init();
    try {
      await _plugin.show(
        _downloadId,
        'Mengunduh pembaruan KaataGo',
        percent == null ? 'Sedang berjalan…' : '$percent%',
        NotificationDetails(
          android: AndroidNotificationDetails(
            _unduhan.id,
            _unduhan.name,
            channelDescription: 'Kemajuan unduhan versi baru aplikasi',
            icon: 'ic_notification',
            // Tanpa suara dan tanpa getar: ini kabar yang menemani,
            // bukan yang memanggil. Berbunyi tiap satu persen adalah
            // cara tercepat membuat orang mematikan notifikasinya.
            importance: Importance.low,
            priority: Priority.low,
            playSound: false,
            enableVibration: false,
            onlyAlertOnce: true,
            // Tidak bisa disapu hilang selagi berjalan — kalau bisa,
            // orangnya kehilangan satu-satunya jendela ke unduhan yang
            // masih jalan.
            ongoing: true,
            autoCancel: false,
            showProgress: true,
            maxProgress: 100,
            progress: percent ?? 0,
            indeterminate: percent == null,
          ),
        ),
      );
    } catch (_) {
      // Notifikasi tidak pernah cukup penting untuk menjatuhkan
      // unduhannya sendiri.
    }
  }

  /// Berkasnya sudah turun dan tinggal dipasang.
  ///
  /// Berbunyi dan bisa diketuk — kebalikan dari baris kemajuannya.
  /// Inilah satu-satunya jalan yang tersisa kalau orangnya sedang
  /// membuka aplikasi lain: Android tidak mengizinkan aplikasi latar
  /// membuka layar sendiri, tapi notifikasi yang diketuk boleh.
  Future<void> showDownloadReady(String filePath) async {
    await init();
    try {
      await _plugin.show(
        _downloadId,
        'Pembaruan siap dipasang',
        'Ketuk untuk memasang versi terbaru KaataGo',
        NotificationDetails(
          android: AndroidNotificationDetails(
            _unduhan.id,
            _unduhan.name,
            icon: 'ic_notification',
            importance: Importance.high,
            priority: Priority.high,
            sound: _customSoundWorks ? _sound : null,
            ongoing: false,
            autoCancel: true,
          ),
          iOS: const DarwinNotificationDetails(),
        ),
        payload: filePath,
      );
    } catch (_) {
      // Diabaikan — pemasangnya tetap bisa dibuka dari dalam aplikasi.
    }
  }

  /// Kemajuan pemindahan foto menu ke Storage.
  ///
  /// Bentuknya sengaja sama dengan unduhan pembaruan: pekerjaannya juga
  /// panjang, juga berjalan sambil orangnya mengerjakan hal lain, dan
  /// juga tidak punya layar sendiri untuk ditunggui. Yang membedakan
  /// cuma isinya.
  Future<void> showPindahFotoProgress(int selesai, int total) async {
    await init();
    try {
      final persen = total == 0 ? 0 : ((selesai * 100) / total).round();
      await _plugin.show(
        _pindahFotoId,
        'Memindahkan foto menu',
        '$selesai dari $total',
        NotificationDetails(
          android: AndroidNotificationDetails(
            'kaata_pindah_foto',
            'Pemindahan Foto Menu',
            channelDescription: 'Kemajuan pemindahan foto menu ke penyimpanan',
            icon: 'ic_notification',
            // Menemani, bukan memanggil — sama seperti baris unduhan.
            importance: Importance.low,
            priority: Priority.low,
            playSound: false,
            enableVibration: false,
            onlyAlertOnce: true,
            ongoing: true,
            autoCancel: false,
            showProgress: true,
            maxProgress: 100,
            progress: persen,
          ),
        ),
      );
    } catch (_) {
      // Notifikasi tidak pernah cukup penting untuk menjatuhkan
      // pemindahannya sendiri.
    }
  }

  /// Pemindahannya selesai. Berbunyi sekali, lalu bisa disapu hilang.
  Future<void> showPindahFotoSelesai(int berhasil, int gagal) async {
    await init();
    try {
      await _plugin.show(
        _pindahFotoId,
        gagal == 0 ? 'Foto menu selesai dipindahkan' : 'Sebagian foto gagal',
        gagal == 0
            ? '$berhasil foto sudah ada di penyimpanan'
            : '$berhasil berhasil, $gagal gagal — buka Kelola Produk',
        const NotificationDetails(
          android: AndroidNotificationDetails(
            'kaata_pindah_foto',
            'Pemindahan Foto Menu',
            icon: 'ic_notification',
            importance: Importance.defaultImportance,
            priority: Priority.defaultPriority,
            ongoing: false,
            autoCancel: true,
          ),
          iOS: DarwinNotificationDetails(),
        ),
      );
    } catch (_) {
      // Diabaikan — hasilnya juga sudah ditulis di layarnya.
    }
  }

  Future<void> cancelDownloadNotification() async {
    try {
      await _plugin.cancel(_downloadId);
    } catch (_) {
      // Tidak ada yang perlu diselamatkan dari gagal menghapus
      // notifikasi.
    }
  }

  Future<void> _show({
    required ({
      String id,
      String name,
      String description,
      bool berbunyi
    }) channel,
    required int id,
    required String title,
    required String body,
    String? payload,
  }) async {
    await init();
    try {
      await _plugin.show(
        id,
        title,
        body,
        NotificationDetails(
          android: AndroidNotificationDetails(
            channel.id,
            channel.name,
            channelDescription: channel.description,
            importance: Importance.high,
            priority: Priority.high,
            icon: 'ic_notification',
            sound: _customSoundWorks ? _sound : null,
            // Isi pesan bisa lebih panjang dari satu baris — tanpa ini
            // Android memotongnya diam-diam.
            styleInformation: BigTextStyleInformation(body),
            ticker: title,
          ),
          iOS: const DarwinNotificationDetails(sound: 'kaata_notif.wav'),
        ),
        payload: payload,
      );
      lastError = null;
    } catch (e) {
      // Notifikasi tidak pernah cukup penting untuk menjatuhkan alur yang
      // sedang berjalan — pesanannya sendiri sudah tersimpan. Tapi
      // penyebabnya disimpan, supaya layar Tes Notifikasi bisa
      // menyebutkannya alih-alih membiarkan orang menebak.
      lastError = pesanGalat(e);
      debugPrint('[Notif] gagal menampilkan: $e');
    }
  }

  /// Alasan kegagalan terakhir, atau null kalau yang terakhir berhasil.
  String? lastError;

  /// Mengirim satu notifikasi contoh dan melaporkan hasilnya.
  ///
  /// Notifikasi gagal secara diam-diam karena banyak sebab di luar
  /// aplikasi — izin ditolak, channel dibisukan pemakainya, mode fokus.
  /// Tanpa cara mengujinya, "notifikasi tidak jalan" tidak bisa
  /// dibedakan dari "belum ada pesanan baru".
  Future<String> sendTest() async {
    try {
      await init();
    } catch (e) {
      return 'Sistem notifikasi gagal disiapkan: ${pesanGalat(e)}';
    }

    bool granted;
    try {
      granted = await requestPermission();
    } catch (e) {
      return 'Gagal meminta izin notifikasi: ${pesanGalat(e)}';
    }

    if (!granted) {
      return 'Izin notifikasi belum diberikan. Aktifkan lewat Setelan HP > '
          'Aplikasi > KaataGo > Notifikasi.';
    }

    lastError = null;
    await showNewOrder(
      id: 999999,
      title: 'Tes Notifikasi KaataGo',
      body: 'Kalau kamu melihat dan mendengar ini, notifikasi sudah aktif.',
    );

    if (lastError != null) return 'Gagal menampilkan notifikasi: $lastError';
    if (!_customSoundWorks) {
      return 'Notifikasi terkirim, tapi memakai nada bawaan HP — nada khas '
          'KaataGo ditolak perangkat ini.';
    }
    return 'Notifikasi terkirim. Cek layar HP kamu — kalau tidak muncul, '
        'periksa Setelan HP > Aplikasi > KaataGo > Notifikasi.';
  }
}
