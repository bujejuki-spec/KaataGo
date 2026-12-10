import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pos_app/utils/pesan_galat.dart';

/// Produk yang ditolak server tidak boleh hilang diam-diam.
///
/// ── Yang terjadi ────────────────────────────────────────────────────
///
/// Sate Marwadi punya menu di HP pemiliknya dan NOL produk di server.
/// Pelanggan yang memindai QR-nya melihat menu kosong.
///
/// Server menolak tiap penyimpanan — aturannya cuma mengizinkan admin
/// dan kasir, dan merchant itu cuma punya akun pemilik. Penolakannya
/// sampai ke aplikasi dan berhenti di `debugPrint`. Tidak ada yang
/// membaca log di HP merchant.
///
/// Jadi pemiliknya melihat menunya tersimpan — karena memang
/// tersimpan, di HP-nya — dan baru tahu berminggu-minggu kemudian,
/// lewat pelanggan yang kebingungan.
///
/// ── Dua kegagalan yang sering tertukar ──────────────────────────────
///
/// TIDAK SAMPAI: sinyalnya mati. Memberitahukannya tidak menolong —
/// yang membacanya sudah tahu — dan kirimannya memang pantas dicoba
/// lagi nanti.
///
/// SAMPAI LALU DITOLAK: RLS, kolom wajib, batasan. Mencobanya lagi
/// seribu kali akan ditolak seribu kali.
///
/// Sate Marwadi golongan kedua, dan SINYALNYA PENUH. Itu sebabnya
/// "kirim saja kalau ada sinyal" tidak akan menolongnya sedikit pun,
/// dan kenapa yang dibedakan adalah jawabannya, bukan sinyalnya.
void main() {
  group('membedakan tidak-sampai dari ditolak', () {
    test('kegagalan sambungan dikenali', () {
      for (final g in const [
        'SocketException: Failed host lookup',
        'TimeoutException after 0:00:08.000000',
        'ClientException: Connection closed before full header',
        'HandshakeException: Connection terminated during handshake',
      ]) {
        expect(galatJaringan(g), isTrue, reason: '"$g" bukan penolakan');
      }
    });

    test('penolakan server TIDAK dianggap sambungan', () {
      // Yang salah di sini jauh lebih mahal daripada sebaliknya:
      // penolakan yang disangka gangguan sinyal akan didiamkan, dan
      // itu persis keadaan yang membuat berkas ini ada.
      for (final g in const [
        'PostgrestException(message: new row violates row-level security '
            'policy for table "products", code: 42501)',
        'PostgrestException(message: null value in column "name", '
            'code: 23502)',
        'PostgrestException(message: could not find column, code: PGRST204)',
      ]) {
        expect(galatJaringan(g), isFalse, reason: '"$g" akan didiamkan');
      }
    });

    test('null bukan kegagalan apa pun', () {
      expect(galatJaringan(null), isFalse);
    });
  });

  group('jalur simpannya menunggu jawaban server', () {
    final provider =
        File('lib/providers/product_provider.dart').readAsStringSync();
    final layar =
        File('lib/screens/product_form_screen.dart').readAsStringSync();

    /// Badan sebuah fungsi, dari `async {` sampai kurung kurawal yang
    /// menutupnya — dihitung, bukan ditebak dari panjang teks.
    ///
    /// Mulainya dari `async`, BUKAN dari kurung kurawal pertama
    /// sesudah namanya. Versi pertama tes ini begitu, dan yang
    /// terbaca ternyata daftar parameternya: `addProduct({required
    /// String id, ...})` memakai kurung kurawal juga. Tesnya gagal
    /// dengan menuduh kode yang sebenarnya benar.
    String badan(String kode, String tanda) {
      final nama = kode.indexOf(tanda);
      expect(nama, isNot(-1), reason: '$tanda tidak ada lagi');
      final mulai = kode.indexOf('async {', nama);
      expect(mulai, isNot(-1), reason: '$tanda bukan fungsi async');

      var dalam = 0;
      final mulaiBadan = kode.indexOf('{', mulai);
      for (var i = mulaiBadan; i < kode.length; i++) {
        if (kode[i] == '{') {
          dalam++;
        } else if (kode[i] == '}') {
          dalam--;
          if (dalam == 0) return kode.substring(mulaiBadan, i + 1);
        }
      }
      return kode.substring(mulaiBadan);
    }

    test('produk BARU masuk server dulu, baru HP', () {
      // Kebalikan dari seluruh aplikasi ini, dan disengaja. Produk
      // yang cuma ada di satu HP tidak berguna bagi siapa pun:
      // pelanggan tidak melihatnya, kasir lain tidak melihatnya, dan
      // pemiliknya mengira menunya sudah terpasang.
      //
      // Membalik urutannya mengembalikan keadaan Sate Marwadi —
      // tanpa satu pun galat yang terlihat.
      final isi = badan(provider, 'Future<void> addProduct(');
      final keServer = isi.indexOf('_firestoreRepo');
      final keHp = isi.indexOf('_repo.insert(');

      expect(keServer, isNot(-1),
          reason: 'addProduct tidak mengirim ke server sama sekali');
      expect(keHp, isNot(-1),
          reason: 'salinan lokalnya hilang — kasir '
              'kehilangan menunya saat sinyal mati');
      expect(keServer, lessThan(keHp),
          reason: 'HP ditulis lebih dulu. Kalau server menolaknya '
              'sesudah itu, produknya tetap ada di HP dan tidak '
              'pernah ada di server — persis keadaan Sate Marwadi');
      expect(isi, contains('await _firestoreRepo'),
          reason: 'kirimannya dilepas tanpa ditunggu, jadi '
              'penolakannya kembali hilang tanpa jejak');
    });

    test('ubah produk juga server dulu, baru HP', () {
      // Dulu boleh tanpa sinyal, karena yang diubah sudah ada di
      // server. Tapi itu meninggalkan DUA kebenaran yang berbeda —
      // harga di HP kasir dan harga yang dilihat pelanggan — dan yang
      // menemukannya adalah pelanggan yang membayar lebih mahal
      // daripada yang tertulis di layarnya.
      final isi = badan(provider, 'Future<void> updateProduct(');
      final keServer = isi.indexOf('_firestoreRepo');
      final keHp = isi.indexOf('_repo.update(');

      expect(keServer, isNot(-1));
      expect(keHp, isNot(-1),
          reason: 'salinan lokalnya hilang — kasir kehilangan menunya '
              'saat sinyal mati');
      expect(keServer, lessThan(keHp),
          reason: 'HP ditulis lebih dulu, jadi perubahan yang ditolak '
              'server tetap tertinggal di HP sebagai harga yang '
              'berbeda dari yang dilihat pelanggan');
      expect(isi, contains('await _firestoreRepo'));
    });

    test('tidak ada lagi jalur "tersimpan di HP tapi belum sampai"', () {
      // Jalur itu ada selama penyimpanan masih HP-dulu. Dengan
      // server-dulu ia tidak bisa terjadi lagi, dan kode mati yang
      // menanganinya cuma membingungkan yang membacanya nanti.
      expect(provider, isNot(contains('_salinKeServer')));
      expect(provider, isNot(contains('class TertolakServer')));
      expect(layar, isNot(contains('TertolakServer')),
          reason: 'layarnya masih menangkap pengecualian yang tidak '
              'pernah dilempar lagi');
    });

    test('penyalinan borongan tetap diam', () {
      // Ratusan produk sekaligus. Satu pesan per produk bukan kabar,
      // melainkan dinding pesan yang membuat orang berhenti
      // membacanya — dan keduanya sudah melaporkan hasilnya sendiri.
      expect(badan(provider, 'Future<void> syncAllToFirestore('),
          contains('_salinDiamDiam('));
      expect(provider, contains('void _salinDiamDiam('));
    });

    test('batas waktunya ada di kedua jalur', () {
      // Jaringan yang hidup-segan tidak menjawab dan tidak menolak.
      // Tanpa batas, orangnya menunggu selamanya di layar yang
      // tombolnya sudah mati.
      for (final nama in const [
        'Future<void> addProduct(',
        'Future<void> updateProduct(',
      ]) {
        expect(badan(provider, nama), contains('.timeout('),
            reason: '$nama menunggu server tanpa batas waktu');
      }
    });

    test('layarnya menyalakan lagi tombolnya sesudah gagal', () {
      // Tanpa ini _saving tersangkut di true: tombolnya mati, tidak
      // ada pesan, dan satu-satunya jalan keluar menutup layar — yang
      // membuang semua yang baru diketik.
      final isi = badan(layar, 'Future<void> _save(');
      expect(isi, contains('_saving = false'));
      expect(isi, contains('pesanGalat('),
          reason: 'galatnya ditangkap tapi tidak dikatakan');
    });
  });
}
