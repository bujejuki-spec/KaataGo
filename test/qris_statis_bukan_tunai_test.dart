import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pos_app/models/metode_bayar.dart';
import 'package:pos_app/widgets/daftar_riwayat_pesanan.dart';

/// QRIS Statis bukan uang di laci.
///
/// Kejadiannya di Kopi Maman: Rp 2.085.247 dari 11 pesanan QRIS Statis
/// masuk ke saldo TUNAI, dan saldo non-tunainya nol. Sebabnya satu
/// baris: `labelMetodeDari` punya daftar metodenya sendiri yang cuma
/// mengenal 'qris' dan 'transfer', dengan `default` mengembalikan
/// 'Tunai' — jadi setiap metode yang ditambahkan sesudahnya diam-diam
/// jadi tunai.
///
/// Ini bukan soal tampilan. Saldo tunai dipakai layar Pengeluaran
/// sebagai batas belanja, jadi angka yang kelebihan dua juta
/// mengizinkan merchant membelanjakan uang yang tidak ada di lacinya.
void main() {
  group('metodenya dibaca dari satu daftar', () {
    test('qris_static bukan Tunai', () {
      expect(labelMetodeDari('qris_static'), 'QRIS Statis');
      expect(MetodeBayar.dariKode('qris_static'), MetodeBayar.qrisStatis);
      expect(MetodeBayar.dariKode('qris_static') == MetodeBayar.tunai, isFalse);
    });

    test('hanya cash yang tunai', () {
      expect(MetodeBayar.dariKode('cash'), MetodeBayar.tunai);
      for (final kode in const ['qris', 'qris_static', 'transfer']) {
        expect(MetodeBayar.dariKode(kode), isNot(MetodeBayar.tunai),
            reason: '$kode tidak boleh terbaca tunai');
      }
    });

    test('metode yang tidak dikenal tidak diam-diam jadi tunai', () {
      // Inilah bentuk galatnya, bukan 'qris_static' itu sendiri:
      // metode BERIKUTNYA yang ditambahkan juga tidak boleh jatuh ke
      // tunai tanpa ada yang menyadarinya.
      expect(MetodeBayar.dariKode('metode_yang_belum_ada'), isNull);
      expect(labelMetodeDari('metode_yang_belum_ada'), 'metode_yang_belum_ada');
    });

    test('besar-kecil huruf dan kode lama dibaca sebagai satu metode', () {
      // Baris terdahulu menyimpan label tampilannya, bukan kodenya.
      expect(MetodeBayar.dariKode('QRIS'), MetodeBayar.qrisDinamis);
      expect(MetodeBayar.dariKode('Tunai'), MetodeBayar.tunai);
      expect(MetodeBayar.dariKode('Transfer'), MetodeBayar.transfer);
    });

    test('belum dibayar tetap punya namanya sendiri', () {
      expect(labelMetodeDari(null), 'Belum dibayar');
    });
  });

  group('penjaga di kode', () {
    final saldo = File('lib/utils/saldo_merchant.dart').readAsStringSync();
    final label =
        File('lib/widgets/daftar_riwayat_pesanan.dart').readAsStringSync();

    test('saldo digolongkan dari kodenya, bukan dari teks labelnya', () {
      // Menggolongkan uang berdasarkan string yang ditampilkan berarti
      // mengubah tulisan di layar bisa memindahkan uang antar kantong.
      expect(saldo,
          contains('MetodeBayar.dariKode(p.kunci) == MetodeBayar.tunai'));
      expect(saldo, isNot(contains("label == 'Tunai'")));
    });

    test('tidak ada lagi daftar metode kedua', () {
      expect(label, contains('MetodeBayar.labelDari(metode)'));
      expect(label, isNot(contains("return 'Tunai';")));
    });
  });
}
