import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Produk tidak boleh lenyap di tengah pesanan yang sedang berjalan.
///
/// ── Apa yang rusak, dan apa yang tidak ──────────────────────────────
///
/// Menghapus produk TIDAK merusak riwayat. Pesanan menyimpan nama dan
/// harga produknya sendiri di dalam kolom `items`, bukan rujukan ke
/// barisnya — jadi struk bulan lalu tetap terbaca utuh sesudah
/// produknya dihapus hari ini. Itu memang yang diharapkan orang yang
/// menghapus menu yang sudah tidak dijual.
///
/// Yang rusak adalah pesanan yang SEDANG berjalan. Dapur masih
/// memasaknya, kasir masih menagihnya, pelanggan masih menunggunya —
/// dan menunya baru saja lenyap dari daftar.
///
/// ── Kenapa penjaganya di server ─────────────────────────────────────
///
/// Hapus produk bisa dari dua tempat: tekan-lama di baris daftar, dan
/// tombol di layar Edit Produk. Pemeriksaan yang ditulis di aplikasi
/// harus ditulis dua kali — dan yang ketiga, kapan pun ia dibuat, akan
/// lupa.
///
/// Pemicu di server berlaku untuk semua jalan masuk, termasuk yang
/// belum ada. Pemeriksaan di aplikasi tetap ada, tapi tugasnya BUKAN
/// menjaga: tugasnya mengatakan berapa, sebelum orangnya menjawab
/// "ya" pada pertanyaan yang sudah pasti ditolak.
void main() {
  final sql =
      File('supabase/produk_tidak_dihapus_saat_dipesan.sql').readAsStringSync();

  group('penjaganya di server', () {
    test('pemicunya sebelum hapus, per baris', () {
      expect(sql, contains('before delete on products'),
          reason: 'after delete tidak bisa membatalkan apa pun — '
              'produknya sudah hilang saat pemicunya jalan');
      expect(sql, contains('for each row'));
    });

    test('yang boleh cuma selesai dan batal', () {
      // Persis dua keadaan. Menambah keadaan ketiga ke daftar ini
      // berarti membolehkan penghapusan di tengah pesanan.
      expect(sql, contains("not in ('done', 'cancelled')"));
      expect(sql, contains("payment_status = 'pending'"),
          reason: 'pesanan yang belum dibayar juga menahan: uangnya '
              'belum masuk, jadi urusannya belum selesai meski '
              'dapurnya sudah');
    });

    test('mencarinya di dalam items, bukan di kolom tersendiri', () {
      // Produk tidak punya kolom di orders. Satu-satunya jejaknya ada
      // di dalam larik JSON items.
      expect(sql, contains('jsonb_array_elements'));
      expect(sql, contains("e->>'productId'"));
    });

    test('fungsinya security definer dengan search_path terkunci', () {
      // Yang menghapus produk adalah pemilik atau kasir, dan kebijakan
      // baca orders tidak selalu memperlihatkan SELURUH pesanan
      // kepadanya. Pemeriksaan yang cuma melihat sebagian akan
      // meloloskan penghapusan yang seharusnya ditahan.
      expect(
          'security definer'.allMatches(sql).length, greaterThanOrEqualTo(2));
      expect("set search_path to public".allMatches(sql).length,
          greaterThanOrEqualTo(2));
    });

    test('kodenya bisa ditelusuri dari foto layar', () {
      // pesanGalat menyembunyikan isi galatnya, jadi kalimat 'Produk
      // masih dipakai N pesanan' tidak pernah sampai ke layar. Yang
      // sampai adalah kodenya.
      expect(sql, contains("errcode = '23514'"));
    });

    test('buktinya ikut, bukan cuma perubahannya', () {
      expect(sql, contains('pemicu_terpasang'));
      expect(sql, contains('produk_tertahan'));
    });
  });

  group('aplikasinya bertanya lebih dulu', () {
    final layar =
        File('lib/screens/product_form_screen.dart').readAsStringSync();
    final daftar =
        File('lib/screens/product_list_screen.dart').readAsStringSync();
    final provider =
        File('lib/providers/product_provider.dart').readAsStringSync();

    test('kedua jalan masuk memeriksanya', () {
      // Dua tempat, dan keduanya harus bertanya. Yang satu lupa
      // berarti separuh orang tetap menekan tombol merah untuk
      // ditolak sesudahnya.
      for (final (nama, kode) in [
        ('layar Edit Produk', layar),
        ('daftar produk', daftar),
      ]) {
        expect(kode, contains('pesananBerjalanUntuk('),
            reason: '$nama menghapus tanpa bertanya lebih dulu');
      }
    });

    test('pertanyaannya sebelum dialog, bukan sesudah', () {
      final mulai = layar.indexOf('Future<void> _hapus(');
      final isi = layar.substring(mulai, layar.indexOf('\n  }', mulai));
      expect(isi.indexOf('pesananBerjalanUntuk('),
          lessThan(isi.indexOf('showDialog<bool>')),
          reason: 'orangnya sudah menjawab "ya" sebelum diberi tahu '
              'bahwa jawabannya tidak berlaku');
    });

    test('gagal bertanya tidak menahan penghapusan', () {
      // Yang menjawab pertanyaan ini sesungguhnya adalah pemicu di
      // server. Menahan karena pertanyaannya tidak terjawab cuma
      // membuat orang yang offline tidak bisa membereskan menunya,
      // tanpa tahu sebabnya.
      final mulai = provider.indexOf('Future<int> pesananBerjalanUntuk(');
      final isi = provider.substring(mulai, provider.indexOf('\n  }', mulai));
      expect(isi, contains('return 0;'));
      expect(isi, contains('.timeout('));
    });

    test('menghapus juga server dulu, baru HP', () {
      // Kalau HP dihapus lebih dulu, penahanan di server meninggalkan
      // keadaan yang paling buruk dari keduanya: produknya lenyap
      // dari layar kasir dan tetap ada di server, jadi pelanggan
      // masih bisa memesan apa yang kasirnya sudah tidak lihat.
      final mulai = provider.indexOf('Future<void> deleteProduct(');
      final isi = provider.substring(mulai, provider.indexOf('\n  }', mulai));
      expect(isi.indexOf('_firestoreRepo.delete('),
          lessThan(isi.indexOf('_repo.delete(')),
          reason: 'HP dihapus lebih dulu');
    });
  });
}
