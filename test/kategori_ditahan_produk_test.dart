import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Kategori yang masih dipakai produk tidak boleh bisa dihapus.
///
/// ── Apa yang hilang tanpa penjaga ini ───────────────────────────────
///
/// Dialognya dulu berbunyi: "Produk yang sudah pakai kategori ini tidak
/// ikut terhapus." Jujur tentang akibatnya, lalu tetap melanjutkan.
///
/// Yang tertinggal adalah produk yang kategorinya menunjuk sesuatu yang
/// sudah tidak ada. Produk itu tidak muncul di kelompok mana pun, tidak
/// tersaring di mana pun, dan tidak ada galat apa pun yang memberi
/// tahu. Yang menghapus kategori mengira ia merapikan daftar; yang
/// kehilangan produknya baru tahu saat ada pelanggan menanyakannya.
///
/// ── products.category menyimpan NAMA, bukan id ──────────────────────
///
/// Jadi pencocokannya memakai nama. Ini juga berarti MENGGANTI nama
/// kategori memutus hubungan yang sama diam-diamnya — perkara terpisah
/// yang penjaga ini belum tutup.
void main() {
  final sql = File('supabase/kategori_tidak_dihapus_saat_dipakai.sql')
      .readAsStringSync();

  group('penjaganya ada di server', () {
    test('pemicu sebelum hapus, bukan sesudah', () {
      expect(sql, contains('before delete on categories'),
          reason: 'pemicu sesudah hapus menolak baris yang sudah hilang');
      expect(sql, contains('trg_kategori_ditahan_produk'));
      expect(sql, contains("errcode = '23514'"),
          reason: 'tanpa kode baku, aplikasi tidak bisa membedakan '
              'penolakan ini dari gangguan jaringan');
    });

    test('fungsinya bisa menulis ke tabel ber-RLS', () {
      // security definer + search_path: tanpa keduanya, fungsi pemicu
      // yang membaca tabel ber-RLS menjawab untuk peran yang salah.
      // Lihat TSD 15.9.
      for (final wajib in const [
        'security definer',
        'set search_path to public',
      ]) {
        expect(sql, contains(wajib), reason: '$wajib tidak ada');
      }
    });

    test('berkasnya membuktikan dirinya sendiri', () {
      // Berkas SQL yang melapor "berhasil" tanpa memperlihatkan apa pun
      // sudah menipu sekali di proyek ini: pemicu produk gagal karena
      // tipe kolomnya, dan ketahuan justru di kueri buktinya.
      expect(sql, contains('pemicu_terpasang'),
          reason: 'tidak ada kueri bukti di ujung berkas');
    });
  });

  group('aplikasinya memberi tahu sebelum bertanya', () {
    final layar =
        File('lib/screens/category_management_screen.dart').readAsStringSync();

    test('diperiksa sebelum dialog konfirmasi', () {
      final cek = layar.indexOf('produkPakaiKategori');
      final tanya = layar.indexOf('Hapus kategori?');
      expect(cek, isNot(-1), reason: 'tidak ada pemeriksaan sama sekali');
      expect(cek, lessThan(tanya),
          reason: 'menanyakan "yakin hapus?" lalu menolak sesudah '
              'dijawab ya membuat orang mengira jawabannya yang salah, '
              'bukan permintaannya yang memang tidak bisa dipenuhi');
    });

    test('kalimat lama yang menjanjikan produk yatim sudah hilang', () {
      expect(layar, isNot(contains('tidak ikut terhapus')),
          reason: 'dialognya masih menjanjikan akibat yang sekarang '
              'tidak mungkin terjadi');
    });

    test('tolakan server tetap terlihat', () {
      // Pemeriksaan di atas menjawab 0 saat jaringan buruk, dan produk
      // bisa memakai kategori ini dari HP lain sedetik sebelumnya.
      // Kalau server menolak, orangnya harus tahu.
      final potong = layar.indexOf('deleteCategory(c.id)');
      expect(potong, isNot(-1));
      final sekitar =
          layar.substring((potong - 400).clamp(0, layar.length), layar.length);
      expect(sekitar, contains('catch'),
          reason: 'penghapusan yang ditolak server gagal tanpa suara');
      expect(sekitar, contains('pesanGalat'),
          reason: 'galat mentah dari Postgres tidak bisa dibaca kasir');
    });

    test('pemeriksaan yang gagal tidak mengunci kategori kosong', () {
      final provider =
          File('lib/providers/category_provider.dart').readAsStringSync();
      final i = provider.indexOf('Future<int> produkPakaiKategori');
      expect(i, isNot(-1));
      // clamp: jendela beraksara tetap yang tidak dijaga ujungnya
      // sudah dua kali menjebak hari ini — sekali membuat gelang tak
      // berujung, sekali melewati akhir berkas.
      final badan = provider.substring(i, (i + 700).clamp(0, provider.length));
      expect(badan, contains('return 0'),
          reason: 'gagal memeriksa harus menjawab 0. Menjawab angka '
              'palsu saat jaringan buruk membuat kategori yang '
              'sebenarnya kosong tidak bisa dihapus selamanya, dan '
              'sebabnya tidak kelihatan dari mana pun');
      expect(badan, contains('timeout'),
          reason: 'tanpa batas waktu, tombol Hapus menggantung');
    });
  });
}
