// QR statis: tersimpan, lalu hilang saat layarnya dimuat ulang.
//
// Yang dijaga: gambarnya dicari walau baris settings-nya tidak ada.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final repo = File('lib/db/metode_bayar_repository.dart').readAsStringSync();

  test('baris settings kosong tidak menghentikan pencarian gambar', () {
    // Dulu `if (rows.isEmpty) return const MetodeBayarMerchant();` —
    // berhenti sebelum sempat melihat tabel gambarnya. Padahal QR
    // statis sudah pindah ke tabelnya sendiri: ia bisa ada di sana
    // sementara baris settings-nya belum pernah tertulis. Keduanya
    // ditulis terpisah dan yang satu bisa gagal sendiri.
    final baca = repo.substring(
      repo.indexOf('Future<MetodeBayarMerchant> baca('),
      repo.indexOf('_lengkapiGambar(restoId',
              repo.indexOf('Future<MetodeBayarMerchant> baca(')) +
          40,
    );
    expect(baca, isNot(contains('return const MetodeBayarMerchant();')),
        reason: 'Berhenti sebelum melihat tabel gambarnya — QR yang baru '
            'diunggah akan lenyap saat layarnya dimuat ulang.');
    expect(baca, contains('_lengkapiGambar('));
  });

  test('QR dikecilkan, tapi tidak di bawah ambang pindai', () {
    final i = repo.indexOf('String siapkanQr(');
    final baris = repo.substring(i, i + 160);
    final sisi = RegExp(r'sisiMaks: (\d+)').firstMatch(baris);
    final mutu = RegExp(r'mutu: (\d+)').firstMatch(baris);
    expect(sisi, isNotNull);
    expect(mutu, isNotNull);

    final px = int.parse(sisi!.group(1)!);
    // Kotak-kotak kecil QR adalah DATANYA. Di bawah 400 px ia mulai
    // gagal dipindai, dan yang menerima akibatnya pelanggan yang
    // berdiri di depan kasir dengan kamera yang tidak mau mengunci.
    expect(px, greaterThanOrEqualTo(600),
        reason: 'Terlalu kecil untuk QR yang padat modulnya.');
    expect(px, lessThanOrEqualTo(1000), reason: 'Tidak jadi dikecilkan.');
    expect(int.parse(mutu!.group(1)!), inInclusiveRange(80, 90));
  });
}
