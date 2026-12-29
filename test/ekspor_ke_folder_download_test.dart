import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

/// Laporan yang diekspor ditaruh langsung di folder Download.
///
/// Dulu setiap ekspor membuka lembar bagikan, karena Android sejak
/// versi 10 melarang menulis ke folder umum dengan path biasa.
/// Larangannya nyata, kesimpulannya yang keliru: MediaStore
/// menyediakan jalannya TANPA izin penyimpanan sama sekali.
///
/// Yang dijaga di sini bukan hasil tulisannya — itu milik Android dan
/// tidak ada di mesin tes — melainkan sambungannya: nama saluran yang
/// sama di dua sisi, jalan mundur yang tetap ada, dan kabar ke orangnya
/// saat berkasnya tersimpan diam-diam.
void main() {
  final io = File('lib/utils/simpan_bagikan_io.dart').readAsStringSync();
  final web = File('lib/utils/simpan_bagikan_web.dart').readAsStringSync();
  final serah = File('lib/utils/serah_berkas.dart').readAsStringSync();
  final kotlin = File(
    'android/app/src/main/kotlin/com/gamskahfi/pos_app/SimpanUnduhan.kt',
  ).readAsStringSync();
  final activity = File(
    'android/app/src/main/kotlin/com/gamskahfi/pos_app/MainActivity.kt',
  ).readAsStringSync();

  group('saluran yang sama di dua sisi', () {
    test('nama saluran dan metodenya cocok', () {
      expect(io, contains("MethodChannel('kaatago/simpan')"));
      expect(activity, contains('"kaatago/simpan"'));
      expect(io, contains("invokeMethod<String>('keUnduhan'"));
      expect(activity, contains('"keUnduhan"'));
    });

    test('ketiga argumennya dikirim dan dibaca dengan nama yang sama', () {
      for (final kunci in ['isi', 'nama', 'tipe']) {
        expect(io, contains("'$kunci':"), reason: 'dikirim Dart');
        expect(activity, contains('"$kunci"'), reason: 'dibaca Kotlin');
      }
    });
  });

  group('jalan mundur tetap ada', () {
    test('kegagalan sistem tidak membatalkan ekspor', () {
      // Berkasnya sudah jadi dan orangnya sudah menunggu.
      expect(io, contains('on PlatformException'));
      expect(io, contains('Share.shareXFiles'));
    });

    test('mesin tanpa MainActivity-nya tidak bergalat', () {
      expect(io, contains('on MissingPluginException'));
    });

    test('selain Android tetap lewat lembar bagikan', () {
      expect(io, contains('Platform.isAndroid'));
    });
  });

  group('yang ditulis Android', () {
    test('lewat MediaStore, bukan path biasa, sejak Android 10', () {
      expect(kotlin, contains('MediaStore.Downloads'));
      expect(kotlin, contains('Build.VERSION_CODES.Q'));
    });

    test('baris setengah jadi dihapus, bukan ditinggalkan', () {
      // IS_PENDING yang tertinggal tidak pernah terlihat di aplikasi
      // Berkas dan tidak pernah hilang sendiri.
      expect(kotlin, contains('IS_PENDING'));
      expect(kotlin, contains('resolver.delete(uri, null, null)'));
    });

    test('jalur Android 9 tidak menimpa berkas yang sudah ada', () {
      expect(kotlin, contains('while (berkas.exists())'));
    });

    test('nama yang dipulangkan datang dari sistem', () {
      // Android menambahkan "(1)" sendiri; nama permintaan akan
      // menyuruh orangnya mencari berkas yang tidak ada.
      expect(kotlin, contains('DISPLAY_NAME'));
      expect(kotlin, contains('kursor.getString(0)'));
    });
  });

  group('orangnya diberi tahu', () {
    test('tersimpan diam-diam selalu dikabari', () {
      expect(serah, contains("'Tersimpan di Download/\$tersimpan'"));
    });

    test('yang sudah terlihat sendiri tidak dikabari dua kali', () {
      // Lembar bagikan dan unduhan peramban menceritakan dirinya.
      expect(io, contains('return null;'));
      expect(web, contains('return null;'));
      expect(serah, contains('if (tersimpan == null'));
    });

    test('kelima layar ekspor memakai pembantu yang mengabari', () {
      for (final layar in const [
        'finance_report_screen',
        'merchant_report_screen',
        'pengeluaran_screen',
        'finance_journal_screen',
        'finance_income_screen',
      ]) {
        final t = File('lib/screens/$layar.dart').readAsStringSync();
        expect(t, contains('serahkanBerkasLaluKabari'), reason: layar);
        expect(t, isNot(contains('await serahkanBerkas(')), reason: layar);
      }
    });
  });
}
