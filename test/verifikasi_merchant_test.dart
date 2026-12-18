// Verifikasi merchant, lepas dari paket.
//
// Yang dijaga di sini satu hal yang sudah pernah terjadi: gerbang yang
// syaratnya tidak pernah bisa dipenuhi lagi. Paket dibuang, kolomnya
// berhenti diisi, dan SETIAP merchant — termasuk yang sudah disetel
// lengkap — tertahan di layar verifikasi selamanya.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pos_app/models/billing.dart';

void main() {
  group('Gerbangnya', () {
    test('merchant yang dicentang bisa masuk', () {
      const s = BillingState(diverifikasi: true);
      expect(s.belumDiverifikasi, isFalse);
    });

    test('merchant yang belum dicentang tertahan', () {
      const s = BillingState(diverifikasi: false);
      expect(s.belumDiverifikasi, isTrue);
    });

    test('tanpa baris resto_billing sama sekali: tertahan', () {
      // stateOf mengembalikan `tenang` saat RPC tidak memberi baris.
      // Merchant seperti itu belum pernah diperiksa siapa pun, dan
      // itulah keadaan yang paling harus tertahan.
      expect(BillingState.tenang.belumDiverifikasi, isTrue);
    });

    test('paket dan masa percobaan TIDAK lagi menentukan', () {
      // Inti perbaikannya. Dulu `paket == null && trialSampai == null`,
      // dan karena paket sudah dibuang syarat itu selalu benar.
      const dicentang = BillingState(diverifikasi: true);
      expect(dicentang.paket, isNull);
      expect(dicentang.trialSampai, isNull);
      expect(dicentang.belumDiverifikasi, isFalse,
          reason: 'paket kosong tidak boleh lagi menahan merchant');

      const berpaket = BillingState(paket: 'platinum', diverifikasi: false);
      expect(berpaket.belumDiverifikasi, isTrue,
          reason: 'punya paket tidak boleh lagi membebaskan merchant');
    });

    test('gerbangnya tidak menyebut paket lagi', () {
      final gate = File('lib/widgets/billing_gate.dart').readAsStringSync();
      final model = File('lib/models/billing.dart').readAsStringSync();
      final kode = model
          .split('\n')
          .where((b) =>
              !b.trimLeft().startsWith('//') && !b.trimLeft().startsWith('///'))
          .join('\n');
      expect(kode, contains('belumDiverifikasi => !diverifikasi'));
      expect(kode, isNot(contains('paket == null && trialSampai == null')));
      expect(gate, contains('_state.belumDiverifikasi'));
    });
  });

  group('Setelan di KaataGo Admin', () {
    test('bawaannya BELUM terverifikasi', () {
      // Yang mendaftar sendiri tidak boleh langsung masuk.
      expect(const RestoBilling(restoId: 'r1').diverifikasi, isFalse);
    });

    test('tersimpan dan terbaca kembali', () {
      const b = RestoBilling(restoId: 'r1', diverifikasi: true);
      expect(b.toMap()['diverifikasi'], isTrue);
      expect(RestoBilling.fromMap(b.toMap()).diverifikasi, isTrue);
      expect(b.copyWith(diverifikasi: false).diverifikasi, isFalse);
    });

    test('baris lama tanpa kolomnya dibaca sebagai belum terverifikasi', () {
      expect(
          RestoBilling.fromMap(const {'resto_id': 'r1'}).diverifikasi, isFalse);
    });

    test('centangnya ada di dialog setelan', () {
      final layar = File('lib/screens/super_admin_billing_screen.dart')
          .readAsStringSync();
      expect(layar, contains("'Terverifikasi'"));
      expect(layar, contains('diverifikasi: _diverifikasi'));
    });
  });

  group('SQL-nya', () {
    final sql = File('supabase/verifikasi_merchant.sql').readAsStringSync();

    test('kolomnya bawaannya false', () {
      expect(sql, contains('diverifikasi boolean not null default false'));
    });

    test('merchant yang sudah ada ikut ditandai terverifikasi', () {
      // Tanpa ini perbaikannya justru mengunci orang yang hari ini
      // sudah bisa masuk.
      expect(sql, contains('set diverifikasi = true'));
    });

    test('RPC mengembalikan kolomnya', () {
      expect(sql, contains('diverifikasi boolean)'));
      expect(sql, contains('coalesce(s.diverifikasi, false)'));
    });
  });
}
