import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pos_app/db/setelan_platform_repository.dart';

/// Nomor WhatsApp KaataGo Admin bisa diganti tanpa merilis versi baru.
///
/// Ditulis mati di kode, menggantinya berarti menunggu tiap merchant
/// memperbarui aplikasinya — sementara pesan dari aplikasi lama terus
/// mendarat di nomor yang sudah tidak dibaca siapa pun.
void main() {
  group('bentuk nomornya', () {
    test('08… dan +62… diperbaiki, bukan ditolak', () {
      // Dua cara paling lazim orang menuliskan nomornya. Menolaknya
      // cuma memaksa orang menebak bentuk yang benar.
      expect(SetelanPlatformRepository.rapikanNomor('081316090867'),
          '6281316090867');
      expect(SetelanPlatformRepository.rapikanNomor('+62 813-1609-0867'),
          '6281316090867');
      expect(SetelanPlatformRepository.rapikanNomor('0813 1609 0867'),
          '6281316090867');
    });

    test('yang tidak masuk akal ditolak', () {
      expect(SetelanPlatformRepository.nomorSah('62812'), isFalse);
      expect(SetelanPlatformRepository.nomorSah('12345678901'), isFalse);
      expect(SetelanPlatformRepository.nomorSah(''), isFalse);
      expect(SetelanPlatformRepository.nomorSah('6281316090867'), isTrue);
    });
  });

  test('tombol chat membaca setelannya, bukan konstanta', () {
    final faq = File('lib/screens/faq_screen.dart').readAsStringSync();
    expect(faq, contains('await SetelanPlatformRepository().nomorWhatsApp()'));
    expect(faq, contains(r'https://wa.me/$nomor?text=$teks'));
  });

  test('layarnya ada di aplikasi DAN di konsol web', () {
    // Ada di aplikasi sejak awal tapi tidak pernah di konsol web —
    // KaataGo Admin yang bekerja dari laptop tidak punya cara
    // mengubahnya sama sekali.
    final hub =
        File('lib/screens/super_admin_home_screen.dart').readAsStringSync();
    expect(hub, contains("title: 'Tautan & Kontak KaataGo'"));
    final web = File('lib/screens/web_menu.dart').readAsStringSync();
    expect(web, contains("judul: 'Tautan & Kontak KaataGo'"));
    expect(web, contains('layar: TautanSitusScreen.new'));
  });

  test('kuncinya bukan tautan_, jadi batasan https tidak mengenainya', () {
    // Batasan di basis data hanya berlaku untuk kunci berawalan
    // `tautan_`. Nomor WhatsApp yang disimpan dengan kunci semacam itu
    // akan ditolak sebagai bukan-https.
    final repo =
        File('lib/db/setelan_platform_repository.dart').readAsStringSync();
    expect(repo, contains("_kunciWhatsApp = 'whatsapp_admin'"));
    expect(repo, isNot(contains("_kunciWhatsApp = 'tautan")));
  });
}
