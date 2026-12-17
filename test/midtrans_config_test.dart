// Setelan Midtrans di KaataGo Admin.
//
// Yang dijaga di sini terutama satu hal: Server Key tidak pernah lewat
// sini. Ia kunci penagihan, bukan penanda — yang memegangnya bisa
// menagih dan membatalkan atas nama KaataGo.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pos_app/db/midtrans_config_repository.dart';

void main() {
  group('Server Key tidak pernah lewat sini', () {
    test('model tidak punya medan apa pun untuk kunci', () {
      final sumber =
          File('lib/db/midtrans_config_repository.dart').readAsStringSync();
      final kode = sumber
          .split('\n')
          .where((b) =>
              !b.trimLeft().startsWith('//') && !b.trimLeft().startsWith('///'))
          .join('\n');
      for (final terlarang in [
        'serverKey',
        'server_key',
        'clientKey',
        'client_key',
      ]) {
        expect(kode, isNot(contains(terlarang)),
            reason: '$terlarang tidak boleh tersimpan di tabel maupun '
                'terbaca aplikasi — tempatnya Supabase Secrets.');
      }
    });

    test('tabelnya pun tidak punya kolomnya', () {
      final sql = File('supabase/midtrans_config.sql').readAsStringSync();
      final kode = sql
          .split('\n')
          .where((b) => !b.trimLeft().startsWith('--'))
          .join('\n');
      expect(kode, isNot(contains('server_key')));
      expect(kode, isNot(contains('base_url')));
    });

    test('mode tidak bisa disetel terpisah dari kuncinya', () {
      // Mode yang bisa disetel sendiri berarti kunci produksi yang
      // berjalan dalam "mode sandbox", atau sebaliknya. Diturunkan dari
      // awalan Server Key, satu-satunya sumber yang tidak bisa
      // berselisih dengan dirinya sendiri.
      final sql = File('supabase/midtrans_config.sql').readAsStringSync();
      final kode = sql
          .split('\n')
          .where((b) => !b.trimLeft().startsWith('--'))
          .join('\n');
      expect(kode, isNot(contains('sandbox')));
      expect(kode, isNot(contains('test_mode')));

      final fn = File('supabase/functions/create-billing-va/index.ts')
          .readAsStringSync();
      expect(fn, contains('secret.startsWith("SB-Mid-server-")'));
    });
  });

  group('Daftar bank', () {
    test('bawaannya ketujuh bank yang didukung Midtrans', () {
      expect(const KonfigMidtrans().bankAktif.length, 7);
      expect(KonfigMidtrans.semuaBank.keys.toSet(),
          const KonfigMidtrans().bankAktif);
    });

    test('Mandiri ikut, dan namanya menyebut Bill Payment', () {
      // Yang diberikan ke pembayar bukan nomor rekening melainkan kode
      // biller dan kode bayar. Yang menyetel perlu tahu bedanya.
      expect(KonfigMidtrans.semuaBank['MANDIRI'], contains('Bill Payment'));
    });

    test('daftar kosong ditolak sebelum menyentuh server', () {
      expect(
        () => MidtransConfigRepository()
            .simpan(const KonfigMidtrans(bankAktif: {})),
        throwsArgumentError,
      );
    });

    test('tersimpan dan terbaca kembali utuh', () {
      const k = KonfigMidtrans(bankAktif: {'BCA', 'BRI'});
      expect(
          KonfigMidtrans.fromMap(const {
            'bank_aktif': ['BCA', 'BRI']
          }).bankAktif,
          k.bankAktif);
    });

    test('baris tanpa kolomnya dibaca sebagai semua aktif', () {
      // Aplikasi yang diperbarui lebih dulu daripada SQL-nya tidak boleh
      // menghentikan penagihan.
      expect(KonfigMidtrans.fromMap(const {}).bankAktif.length, 7);
    });
  });

  group('Penjaga di luar aplikasi', () {
    final sql = File('supabase/midtrans_config.sql').readAsStringSync();
    final kode =
        sql.split('\n').where((b) => !b.trimLeft().startsWith('--')).join('\n');

    test('server menolak bank yang dimatikan', () {
      // Tanpa ini setelannya cuma hiasan — dan alasan orang mematikan
      // sebuah bank biasanya justru karena bank itu sedang bermasalah.
      final fn = File('supabase/functions/create-billing-va/index.ts')
          .readAsStringSync();
      expect(fn, contains('midtrans_config'));
      expect(fn, contains('!bankAktif.includes(bankCode)'));
    });

    test('tidak terbaca pemegang anon key', () {
      expect(kode, isNot(contains('using (true)')));
      expect(kode, contains('is_super_admin()'));
    });

    test('database menolak daftar kosong dan bank asing', () {
      expect(kode, contains('midtrans_config_bank_tidak_kosong'));
      // cardinality, bukan array_length: array_length(x, 1) berbunyi
      // NULL untuk array kosong, dan CHECK yang NULL dianggap lolos.
      expect(kode, contains('cardinality(bank_aktif) >= 1'));
      expect(kode, isNot(contains('array_length(bank_aktif')));
      expect(kode, contains('midtrans_config_bank_sah'));
    });

    test('hanya boleh satu baris', () {
      expect(kode, contains('midtrans_config_satu_baris'));
    });
  });
}
