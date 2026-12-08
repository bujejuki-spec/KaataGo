import 'package:flutter_test/flutter_test.dart';
import 'package:pos_app/models/billing.dart';

/// Tanggal terbit tagihan berikutnya.
///
/// Dua aturan yang menentukan hasilnya, dan keduanya pernah salah:
///
/// 1. Tanggal tagih yang jatuh TEPAT hari ini sudah lewat untuk
///    periode ini — tagihannya sudah terbit, atau sedang terbit.
/// 2. Tanggal yang melebihi umur bulannya jatuh di hari terakhir.
void main() {
  final desember9 = DateTime(2026, 12, 9);

  group('contoh yang diminta pemiliknya', () {
    test('tanggal tagih 9, hari ini 9 Desember → 9 Januari 2027', () {
      // Bukan hari ini: tagihan hari ini sudah terbit.
      expect(tanggalTerbitBerikutnya(9, desember9), DateTime(2027, 1, 9));
    });

    test('tanggal tagih 10, hari ini 9 Desember → 10 Desember 2026', () {
      // Belum lewat, jadi masih di bulan ini.
      expect(tanggalTerbitBerikutnya(10, desember9), DateTime(2026, 12, 10));
    });

    test('tanggal tagih 8, hari ini 9 Desember → 8 Januari 2027', () {
      expect(tanggalTerbitBerikutnya(8, desember9), DateTime(2027, 1, 8));
    });
  });

  group('tanggal yang tidak ada di setiap bulan', () {
    test('tanggal 31 di bulan April jadi 30 April', () {
      expect(tanggalTerbitBerikutnya(31, DateTime(2026, 4, 1)),
          DateTime(2026, 4, 30));
    });

    test('tanggal 31 di Februari biasa jadi 28', () {
      expect(tanggalTerbitBerikutnya(31, DateTime(2026, 2, 1)),
          DateTime(2026, 2, 28));
    });

    test('tanggal 31 di Februari kabisat jadi 29', () {
      expect(tanggalTerbitBerikutnya(31, DateTime(2028, 2, 1)),
          DateTime(2028, 2, 29));
    });

    test('tanggal 29 di Februari biasa jadi 28, bukan gagal', () {
      expect(tanggalTerbitBerikutnya(29, DateTime(2026, 2, 1)),
          DateTime(2026, 2, 28));
    });

    test('tanggal tagih 31 pada 30 April tidak mundur ke April lagi', () {
      // 30 April adalah tanggal terbitnya bulan itu; sesudahnya yang
      // berlaku 31 Mei.
      expect(tanggalTerbitBerikutnya(31, DateTime(2026, 4, 30)),
          DateTime(2026, 5, 31));
    });
  });

  group('jam tidak ikut menentukan', () {
    test('pukul berapa pun di hari yang sama memberi hasil yang sama', () {
      final pagi = DateTime(2026, 12, 9, 0, 1);
      final malam = DateTime(2026, 12, 9, 23, 59);
      expect(
          tanggalTerbitBerikutnya(9, pagi), tanggalTerbitBerikutnya(9, malam));
    });
  });

  group('setelan sekali pakai di model', () {
    test('tersimpan dan terbaca', () {
      const asal = RestoBilling(restoId: 'r1');
      final geser =
          asal.copyWith(tanggalTerbitBerikutnya: DateTime(2027, 1, 20));
      expect(geser.toMap()['next_due_override'], '2027-01-20');
      expect(RestoBilling.fromMap(geser.toMap()).tanggalTerbitBerikutnya,
          DateTime(2027, 1, 20));
    });

    test('bisa dikosongkan lagi', () {
      // `?? this.x` tidak punya cara membedakan "tidak disebut" dari
      // "dikosongkan" — tanpa penanda terpisah, setelan sekali pakai
      // tidak akan pernah bisa dibatalkan.
      final geser = const RestoBilling(restoId: 'r1')
          .copyWith(tanggalTerbitBerikutnya: DateTime(2027, 1, 20));
      final kembali = geser.copyWith(hapusTanggalTerbitBerikutnya: true);
      expect(kembali.tanggalTerbitBerikutnya, isNull);
      expect(kembali.toMap()['next_due_override'], isNull);
    });
  });
}
