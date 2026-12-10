import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pos_app/utils/pesan_galat.dart';

/// Pesan galat mentah tidak boleh sampai ke layar.
///
/// ── Kejadian yang membuat berkas ini ada ────────────────────────────
///
/// Layar Waiters menampilkan ini di tengah layar, kepada pegawai
/// warung:
///
///     Gagal memuat pesanan.
///     RealtimeSubscribeException(status: channelError, details:
///     Exception: Unable to subscribe to changes with given parameters.
///     ... [event: *, schema: public, table: orders, filters:
///     [{"resto_id", "eq", "f0ba76a8-28cd-404d-b714-43713205c81b", ...
///
/// Bocor sekaligus: nama skema dan tabel, bentuk filter yang dipakai,
/// dan UUID merchantnya. Layar pelanggan memakai jalur galat yang sama,
/// jadi siapa pun yang memindai QR di meja bisa melihatnya hanya dengan
/// menunggu jaringannya jelek sebentar.
///
/// Pesan galat mentah adalah PETA: ia menyebutkan tabel apa yang ada,
/// kolom apa yang dipakai menyaring, dan nilai apa yang dicocokkan —
/// tiga hal yang justru harus ditebak kalau mau mencoba menembusnya.
void main() {
  group('kalimatnya tidak pernah memuat isi galatnya', () {
    final galatBocor = [
      Exception('RealtimeSubscribeException(status: channelError, details: '
          'table: orders, filters: [{"resto_id", "eq", '
          '"f0ba76a8-28cd-404d-b714-43713205c81b", false}])'),
      Exception('PostgrestException(message: permission denied for table '
          'employees, code: 42501)'),
      Exception('SocketException: Failed host lookup: '
          "'rqxuwcylaackdoojjycv.supabase.co'"),
      StateError('kolom rahasia_internal tidak ditemukan'),
      'galat berupa teks biasa',
      42,
    ];

    for (final g in galatBocor) {
      final judul = g.toString();
      test(
          '"${judul.length > 28 ? '${judul.substring(0, 28)}...' : judul}" '
          'disaring', () {
        final pesan = pesanGalat(g);

        // Satu dari daftar tetap, bukan olahan dari galatnya —
        // atau kalimat umum berikut kode bakunya.
        expect(pesanGalatSah(pesan), isTrue,
            reason: '"$pesan" bukan kalimat yang boleh muncul di layar');

        // Tidak ada satu pun kata kunci yang boleh ikut keluar.
        for (final rahasia in const [
          'orders',
          'employees',
          'resto_id',
          'f0ba76a8',
          'supabase',
          'schema',
          'filters',
          '42501',
          'Exception',
          'rahasia_internal',
          'public',
        ]) {
          expect(pesan.toLowerCase(), isNot(contains(rahasia.toLowerCase())),
              reason: '"$rahasia" ikut tercetak di layar.');
        }
      });
    }

    test('null pun menghasilkan kalimat, bukan "null"', () {
      expect(pesanGalat(null), isNot(contains('null')));
      expect(kSemuaPesanGalat, contains(pesanGalat(null)));
    });
  });

  group('kode baku ikut, isinya tidak', () {
    // Kalimat umum artinya "tidak satu pun dugaan kami cocok", dan
    // foto layarnya tidak mengandung apa pun yang bisa ditelusuri.
    // Kode SQLSTATE menunjuk golongan sebabnya tanpa menyebut nama
    // tabel, nama kolom, maupun nilai.
    test('SQLSTATE dan PGRST ikut terbawa', () {
      expect(
          pesanGalat('PostgrestException(message: new row violates '
              'check constraint "orders_source_check", code: 23514)'),
          endsWith('(23514)'));
      expect(
          pesanGalat('PostgrestException(message: null value in '
              'column "resto_id", code: 23502)'),
          endsWith('(23502)'));
      expect(
          pesanGalat('PostgrestException(message: could not find the '
              "'app_fee' column, code: PGRST204)"),
          endsWith('(PGRST204)'));
      expect(pesanGalat('code: "23505"'), endsWith('(23505)'));
    });

    test('yang bentuknya tidak dikenali dibuang', () {
      // Isi galat diatur pihak lain. "Apa pun sesudah code:" akan
      // mengembalikan berkas ini ke keadaan yang membuatnya ditulis.
      for (final g in const [
        'StateError: code: rahasia_internal_bocor',
        'code: orders.resto_id',
        'code: 42',
        'code: 1234567890',
        'code: DROP TABLE orders',
      ]) {
        final pesan = pesanGalat(g);
        expect(kSemuaPesanGalat, contains(pesan),
            reason: '"$g" menyelundupkan sesuatu ke layar: "$pesan"');
      }
    });

    test('kode yang sudah punya kalimatnya sendiri tidak ikut', () {
      // 42501 sudah jadi "tidak punya akses". Menempelkan kodenya di
      // situ cuma menambah angka pada kalimat yang sudah jelas.
      final p = pesanGalat('permission denied, code: 42501');
      expect(p, isNot(contains('42501')));
      expect(kSemuaPesanGalat, contains(p));
    });
  });

  group('kalimatnya menyebut langkah berikutnya', () {
    test('jaringan putus menyuruh memeriksa jaringannya', () {
      final p = pesanGalat(Exception('SocketException: Failed host lookup'));
      expect(p, contains('jaringan'));
    });

    test('realtime putus menyuruh memuat ulang', () {
      final p = pesanGalat(
          Exception('RealtimeSubscribeException(status: channelError)'));
      expect(p, contains('muat ulang'));
    });

    test('izin ditolak tidak disebut sebagai gangguan', () {
      // Menyuruh orang "coba lagi" untuk sesuatu yang memang tidak
      // diizinkan membuatnya mencoba berulang-ulang, lalu menyimpulkan
      // aplikasinya rusak.
      final p = pesanGalat(Exception('permission denied, code: 42501'));
      expect(p, contains('akses'));
      expect(p, isNot(contains('Coba lagi sebentar')));
    });

    test('semua kalimatnya memberi langkah, bukan cuma kabar buruk', () {
      for (final p in kSemuaPesanGalat) {
        expect(
            ['coba lagi', 'muat ulang', 'hubungi', 'periksa']
                .any((l) => p.toLowerCase().contains(l)),
            isTrue,
            reason: '"$p" tidak memberi tahu apa yang bisa dilakukan.');
      }
    });
  });

  group('tidak ada lagi galat mentah di seluruh lib/', () {
    test('tidak ada interpolasi galat langsung ke teks', () {
      final tersangka = <String>[];
      final pola =
          RegExp(r"\$\{snapshot\.error\}|\$\{(?:e|err|error|galat)\}(?![\w.])"
              r"|\$(?:e|err|error)(?![\w.])");

      for (final berkas in Directory('lib')
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.dart'))) {
        if (berkas.path.endsWith('pesan_galat.dart')) continue;
        final baris = berkas.readAsStringSync().split('\n');
        for (var i = 0; i < baris.length; i++) {
          final l = baris[i];
          if (!pola.hasMatch(l)) continue;
          // Log pengembang memang harus lengkap — itu yang dipakai
          // mencari sebabnya, dan tidak ada yang membacanya di warung.
          if (l.contains('debugPrint') || RegExp(r'\bprint\(').hasMatch(l)) {
            continue;
          }
          if (!l.contains("'") && !l.contains('"')) continue;
          tersangka.add('${berkas.path}:${i + 1}');
        }
      }

      expect(tersangka, isEmpty,
          reason: 'Galat mentah diinterpolasi ke teks di: '
              '${tersangka.join(", ")}. Pakai pesanGalat().');
    });

    test('penjaga ini benar-benar membaca berkasnya', () {
      // Anti-kosong: tanpa ini, jalur yang salah membuat tes di atas
      // lulus karena tidak memeriksa apa pun.
      final jumlah = Directory('lib')
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.dart'))
          .length;
      expect(jumlah, greaterThan(200));
    });
  });
}
