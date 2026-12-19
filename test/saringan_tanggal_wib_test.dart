import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_app/utils/id_time.dart';
import 'package:pos_app/widgets/saringan_periode.dart';

/// Saringan rentang tanggal menyaring HARI, bukan instan.
///
/// Yang masuk ke [dalamPeriode] adalah hasil `toWib()`: waktu yang sudah
/// digeser +7 jam tapi masih berlabel UTC. Dulu batasnya dibangun
/// sebagai waktu lokal dan dibandingkan dengan isBefore — yang
/// membandingkan instan — sehingga jendelanya meleset tujuh jam.
void main() {
  DateTime utc(String s) => DateTime.parse('${s}Z');
  DateTimeRange sehari(DateTime d) => DateTimeRange(start: d, end: d);

  group('saringan tanggal WIB', () {
    test('pesanan larut malam WIB masuk di tanggalnya sendiri', () {
      // 19 Des 22:40 WIB = 19 Des 15:40 UTC.
      final waktu = utc('2026-12-19 15:40:00').toWib();
      expect(waktu.day, 19, reason: 'toWib menggeser ke tanggal WIB');

      expect(dalamPeriode(waktu, sehari(DateTime(2026, 12, 19))), isTrue,
          reason: 'saringan 19 Des harus memuatnya');
    });

    test('dan TIDAK ikut tersaring di hari berikutnya', () {
      final waktu = utc('2026-12-19 15:40:00').toWib();
      expect(dalamPeriode(waktu, sehari(DateTime(2026, 12, 20))), isFalse,
          reason: 'saringan 20 Des tidak boleh menyeret 19 Des');
    });

    test('pesanan dini hari WIB milik tanggal barunya', () {
      // 20 Des 01:53 WIB = 19 Des 18:53 UTC — tanggal UTC-nya masih 19.
      final waktu = utc('2026-12-19 18:53:00').toWib();
      expect(waktu.day, 20);

      expect(dalamPeriode(waktu, sehari(DateTime(2026, 12, 20))), isTrue);
      expect(dalamPeriode(waktu, sehari(DateTime(2026, 12, 19))), isFalse);
    });

    test('batas rentang ikut terhitung di kedua ujungnya', () {
      final awal = utc('2026-12-19 15:40:00').toWib();
      final akhir = utc('2026-12-21 15:40:00').toWib();
      final rentang = DateTimeRange(
          start: DateTime(2026, 12, 19), end: DateTime(2026, 12, 21));

      expect(dalamPeriode(awal, rentang), isTrue);
      expect(dalamPeriode(akhir, rentang), isTrue);
    });

    test('tanpa periode, semuanya lolos', () {
      expect(dalamPeriode(DateTime.now(), null), isTrue);
    });
  });
}
