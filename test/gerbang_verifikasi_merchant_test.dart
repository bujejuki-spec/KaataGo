import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:pos_app/models/billing.dart';

/// Warung yang belum diverifikasi KaataGo Admin tidak bisa dipakai.
///
/// ── Yang diminta ─────────────────────────────────────────────────────
///
/// "Warung yang belum dikasih package basic/premium oleh KaataGo Admin
/// tidak bisa akses ke aplikasi juga, kasih tulisannya 'Merchant anda
/// masih dalam proses Verifikasi…' terus kasih button chat WA dan
/// KaataGo Support."
///
/// Paket sudah dibuang sejak itu ("saya gamau ada paket2an kaya gitu"),
/// dan permintaan di atas ditinggalkan apa adanya sebagai catatan asal
/// usulnya. Yang TETAP dari permintaan itu: layarnya, kalimatnya, dan
/// dua tombol menghubunginya. Yang BERUBAH: penandanya bukan lagi
/// paket, melainkan kolom `diverifikasi` yang dicentang KaataGo Admin.
void main() {
  group('keadaan belum diverifikasi', () {
    test('belum dicentang', () {
      const s = BillingState(active: true);
      expect(s.belumDiverifikasi, isTrue);
    });

    test('sudah dicentang', () {
      const s = BillingState(active: true, diverifikasi: true);
      expect(s.belumDiverifikasi, isFalse);
    });

    test('paket TIDAK lagi membebaskan', () {
      // Inti perubahannya, dan sebabnya layak dicatat: dulu syaratnya
      // `paket == null && trialSampai == null`. Paket dibuang, kolomnya
      // berhenti diisi KaataGo Admin — dan syarat itu jadi selalu benar,
      // sehingga SETIAP merchant tertahan di layar verifikasi selamanya
      // meski tagihannya sudah disetel lengkap.
      //
      // Gerbang yang syaratnya tidak pernah bisa dipenuhi lagi adalah
      // pintu tertutup tanpa kunci yang cocok — hal yang layar ini
      // sendiri dibuat untuk menghindarinya.
      const berpaket = BillingState(active: true, paket: 'premium');
      expect(berpaket.belumDiverifikasi, isTrue);
    });

    test('masa percobaan TIDAK lagi membebaskan', () {
      // Merchant yang sedang mencoba pun dicentang KaataGo Admin —
      // memberi masa percobaan DAN mencentangnya adalah satu tindakan
      // yang sama di layar yang sama.
      final s = BillingState(
        active: true,
        trialSampai: DateTime.now().add(const Duration(days: 7)),
      );
      expect(s.belumDiverifikasi, isTrue);
    });

    test('keadaan tenang tidak pernah menghadang', () {
      // Dipakai saat pemeriksaannya gagal — luring, atau gangguan
      // sesaat. Menghadang di sana berarti warung yang sudah berjalan
      // ikut terkunci tiap kali sinyalnya buruk.
      expect(BillingState.tenang.belumDiverifikasi, isTrue,
          reason: 'Kalau ini berubah, periksa gerbangnya: ia hanya boleh '
              'menghadang SESUDAH pemeriksaan berhasil.');
    });

    test('dibaca dari kembalian server', () {
      final s = BillingState.fromMap({
        'locked': false,
        'active': true,
        'diverifikasi': true,
      });
      expect(s.belumDiverifikasi, isFalse);

      final belum = BillingState.fromMap({'locked': false, 'active': true});
      expect(belum.belumDiverifikasi, isTrue);
    });
  });

  group('gerbangnya', () {
    final gate = File('lib/widgets/billing_gate.dart').readAsStringSync();

    test('hanya menghadang sesudah pemeriksaan selesai', () {
      // `_state` bawaannya `tenang`, yang belumDiverifikasi-nya true.
      // Tanpa penjaga ini, seluruh aplikasi menampilkan layar verifikasi
      // selama sepersekian detik pertama — dan selamanya kalau
      // jaringannya mati.
      expect(gate, contains('if (!_sudahMemeriksa) return widget.child;'));
      final i = gate.indexOf('if (!_sudahMemeriksa) return widget.child;');
      final j = gate.indexOf('_state.belumDiverifikasi');
      expect(i, lessThan(j), reason: 'Hadangannya mendahului pemeriksaan.');
    });

    test('mendahului gerbang tagihan', () {
      // Merchant yang belum diverifikasi tidak punya tagihan sama
      // sekali, jadi gerbang tagihan melewatkannya begitu saja.
      expect(gate.indexOf('_state.belumDiverifikasi'),
          lessThan(gate.indexOf('if (_state.locked)')));
    });

    test('kalimatnya persis seperti yang diminta', () {
      expect(
          gate.replaceAll(RegExp(r"'\s*\n\s*'"), ''),
          contains('Merchant anda masih dalam proses Verifikasi, silahkan '
              'hubungi KaataGo Admin, terima kasih.'));
    });

    test('dua tombol menghubungi, dan keduanya nyata', () {
      expect(gate, contains('bukaWhatsAppKaataGo('));
      expect(gate, contains('Chat WhatsApp KaataGo Admin'));
      expect(gate, contains('SupportFab(sebagaiBaris: true)'));
    });

    test('tiket yang dikirim dari sini bisa dibuka lagi', () {
      // Versi pertama layar ini mendorong langsung ke formulir tiket
      // baru. Tiketnya terkirim dan dibalas, tapi merchantnya tidak
      // punya satu pun jalan untuk membuka percakapannya lagi: beranda
      // yang biasanya memuat tombol Support justru layar INILAH yang
      // menggantikannya. Sesudah tiketnya terkirim dia kembali ke sini,
      // dan tidak ada apa pun yang berubah.
      //
      // Yang dia lihat: pengaduannya hilang. Yang sebenarnya terjadi:
      // balasannya ada, di tempat yang pintunya tidak pernah dipasang.
      // Dan karena yang membalas tidak tahu pesannya tidak terbaca,
      // keduanya menunggu satu sama lain.
      final layar = gate.substring(gate.indexOf('class _LayarVerifikasi'),
          gate.indexOf('class _LayarTerkunci'));

      // Jalan buntunya tidak boleh kembali: formulir tiket baru yang
      // didorong langsung dari layar ini, tanpa pintu untuk kembali ke
      // percakapannya.
      expect(layar, isNot(contains('SupportNewTicketScreen(')),
          reason: 'Layar verifikasi mendorong langsung ke formulir tiket '
              'baru lagi. Tiketnya akan terkirim dan dibalas, tapi '
              'merchantnya tidak punya jalan untuk membacanya.');

      // Yang dipakai pintu Support yang sama dengan di beranda — ia
      // membawa daftar tiketnya dan penanda belum dibaca.
      expect(layar, contains('_KotakSupport()'));
    });

    test('pintu Support-nya memang yang membawa daftar tiket', () {
      // Anti-kosong: tanpa ini, SupportFab yang suatu hari berhenti
      // menampilkan daftar tiket membuat tes di atas tetap lulus
      // sementara jalan buntunya kembali dengan bentuk lain.
      final fab = File('lib/widgets/support_fab.dart').readAsStringSync();
      expect(fab, contains('SupportTicketListScreen()'));
      expect(fab, contains('_repo.milikSaya()'));
      expect(fab, contains('if (_belumDibaca > 0)'));
    });

    test('tidak ada tombol yang menjanjikan penyelesaian sendiri', () {
      // Paketnya disetel KaataGo. Tombol "Pilih Paket" di sini adalah
      // pintu tertutup tanpa kunci yang cocok — hal yang sudah pernah
      // terjadi di aplikasi ini.
      final layar = gate.substring(gate.indexOf('class _LayarVerifikasi'),
          gate.indexOf('class _LayarTerkunci'));
      expect(layar, isNot(contains('BillingScreen(')));
      expect(layar, isNot(contains('Pilih Paket')));
    });

    test('merchant lain yang dia pegang tetap bisa dibuka', () {
      // Tanpa ini, satu merchant baru yang belum diverifikasi mengunci
      // orangnya dari cabang yang sudah berjalan.
      final layar = gate.substring(gate.indexOf('class _LayarVerifikasi'),
          gate.indexOf('class _LayarTerkunci'));
      expect(layar, contains('_JalanKeluarMerchant()'));
      expect(layar, contains('Keluar'));
    });

    test('Super Admin tidak pernah kena', () {
      // Dialah yang menyetel paketnya.
      expect(gate, contains('auth.isSuperAdmin'));
    });
  });

  group('servernya membawa dua kolom itu', () {
    final sql =
        File('supabase/penanggung_biaya_layanan.sql').readAsStringSync();

    test('paket dan trial_until ikut di resto_billing_state', () {
      final blok = sql.substring(sql.indexOf('function resto_billing_state'));
      expect(blok, contains('  paket text,'));
      expect(blok, contains('  trial_until date,'));
      expect(blok, contains('    s.paket,'));
      expect(blok, contains('    s.trial_until,'));
    });

    test('mentah, tanpa kesimpulan', () {
      // Kolom yang sudah berisi kesimpulan "belum diverifikasi" tidak
      // bisa dipakai untuk pertanyaan lain.
      expect(sql, isNot(contains('belum_diverifikasi')));
    });
  });
}
