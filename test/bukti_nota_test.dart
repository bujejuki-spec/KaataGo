import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Bukti pengeluaran: dikecilkan saat disimpan, dan terlihat sesudahnya.
///
/// Dua kekeliruan yang pernah hidup berdampingan di sini, dan keduanya
/// tidak pernah menimbulkan galat:
///
///   1. Dialog pengeluaran memanggil `base64Encode` MENTAH — satu-satunya
///      jalur unggah di aplikasi ini yang melewatkan [GambarUnggah].
///      Foto kamera masuk apa adanya, membengkak sepertiga lagi karena
///      base64, lalu ikut terbawa tiap kali daftar pengeluaran dibaca.
///
///   2. Layar Pengeluaran tidak pernah menampilkan notanya. Ia terlihat
///      di dialog sebelum disimpan, lalu lenyap begitu tersimpan —
///      tersimpan rapi di basis data, dan tidak bisa dilihat siapa pun
///      tanpa membuka layar lain.
void main() {
  String isi(String path) => File(path).readAsStringSync();

  test('nota dikecilkan dulu, tidak di-encode mentah', () {
    final d = isi('lib/widgets/dialog_pengeluaran.dart');

    expect(d, contains('GambarUnggah.siapkan'),
        reason: 'notanya harus lewat GambarUnggah seperti unggahan lain');

    // `base64Encode(_nota` adalah bentuk persis yang dulu salah.
    expect(d.contains('base64Encode(_nota'), isFalse,
        reason: 'foto mentah di-encode tanpa dikecilkan');
  });

  test('tidak ada lagi gambar yang di-encode tanpa dikecilkan', () {
    // Bug ini sudah muncul di dua belas tempat: nota pengeluaran,
    // banner promo, banner voucher, foto tiket dan chat support, foto
    // ulasan, bukti transfer, bukti tagihan, nota finance, logo
    // merchant di dua layar, dan gambar pengumuman.
    //
    // Tidak satu pun menimbulkan galat. Yang terjadi cuma foto kamera
    // masuk apa adanya, membengkak sepertiga lagi karena base64, lalu
    // diunduh ulang oleh setiap orang yang membuka layar yang
    // memuatnya.
    //
    // Yang membedakannya dari pengkodean base64 yang sah: ini bekerja
    // atas BYTE GAMBAR. `base64Encode` untuk hal lain tetap boleh,
    // selama berkasnya tidak mengambil gambar dari kamera atau galeri.
    final nakal = <String>[];
    for (final f in Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))
        .where((f) => !f.path.endsWith('gambar_unggah.dart'))) {
      final d = isi(f.path);
      if (!d.contains('base64Encode(')) continue;
      final ambilGambar = d.contains('ImagePicker') ||
          d.contains('readAsBytes') ||
          d.contains('pickImage') ||
          d.contains('Base64');
      if (ambilGambar) nakal.add(f.path);
    }
    expect(nakal, isEmpty,
        reason: 'base64Encode atas byte gambar tanpa GambarUnggah: $nakal');
  });

  test('layar Pengeluaran menampilkan buktinya', () {
    final d = isi('lib/screens/pengeluaran_screen.dart');
    expect(d, contains('receiptBase64'),
        reason: 'daftar pengeluaran tidak menyentuh buktinya sama sekali');
    expect(d, contains('BuktiNotaThumb'),
        reason: 'buktinya tersimpan tapi tidak pernah tergambar');
  });

  test('kedua layar pengeluaran berbagi satu penampil', () {
    // Dua salinan berarti yang satu bisa diperbaiki sementara yang lain
    // tertinggal, dan tidak ada yang menyadarinya sampai seseorang
    // membandingkan dua layar.
    //
    // Dibatasi pada dua layar ini dengan sengaja. Bukti tagihan
    // langganan dan banner promo juga menggambar base64, tapi keduanya
    // urusan lain dengan tuntutan sendiri — menyeret mereka ke sini
    // membuat penjaga ini menuduh kode yang tidak bersangkutan.
    for (final path in const [
      'lib/screens/pengeluaran_screen.dart',
      'lib/screens/finance_balance_screen.dart',
    ]) {
      final d = isi(path);
      expect(d.contains('InteractiveViewer'), isFalse,
          reason: '$path menggambar penampilnya sendiri, '
              'bukan memakai bukti_nota.dart');
      expect(d, contains('bukti_nota.dart'),
          reason: '$path tidak memakai penampil bersama');
    }
  });
}
