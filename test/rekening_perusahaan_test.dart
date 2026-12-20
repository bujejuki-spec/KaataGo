import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pos_app/models/bank_account.dart';
import 'package:pos_app/utils/daftar_bank.dart';

/// Rekening berdiri sendiri, tidak menempel di satu resto.
///
/// Alasan sebenarnya bukan kerapian: sebuah mutasi bank masuk ke
/// REKENING, bukan ke resto. Selama rekeningnya cuma tiga kolom yang
/// menempel di baris settings tiap cabang, tidak ada satu pun tempat
/// untuk menautkan mutasi itu — dan rekonsiliasi mustahil dikerjakan.
void main() {
  const rek = BankAccount(
    id: 'a1',
    bankName: 'BCA',
    accountNumber: '1234567890',
    accountHolder: 'PT Kaata Nusantara',
    label: 'BCA Operasional',
  );

  group('cara membacanya', () {
    // Nomor rekening tidak pernah dihafal siapa pun, dan daftar berisi
    // empat nomor tanpa nama menuntut yang memilihnya membaca digit satu
    // per satu.
    test('sebutan dipakai kalau ada', () {
      expect(rek.tampilan, 'BCA Operasional');
    });

    test('tanpa sebutan, nama banknya yang dipakai', () {
      expect(rek.copyWith(label: '').tampilan, 'BCA');
    });

    test('ringkasnya menyebut ketiganya', () {
      expect(rek.ringkas, contains('BCA'));
      expect(rek.ringkas, contains('1234567890'));
      expect(rek.ringkas, contains('PT Kaata Nusantara'));
    });
  });

  group('bentuk datanya', () {
    // is_primary sifatnya per resto, bukan milik rekeningnya sendiri:
    // rekening yang utama di cabang satu bisa jadi cadangan di cabang
    // lain. Karena itu ia tidak ikut ditulis saat menyimpan rekeningnya.
    test('utama tidak ikut disimpan di baris rekeningnya', () {
      expect(rek.copyWith(isPrimary: true).toMap().containsKey('is_primary'),
          isFalse);
    });

    test('sebutan kosong disimpan sebagai null, bukan string kosong', () {
      expect(rek.copyWith(label: '   ').toMap()['label'], isNull);
    });

    test('dibaca dari join berikut penanda utamanya', () {
      final dari = BankAccount.fromMap({
        'id': 'a1',
        'bank_name': 'BCA',
        'account_number': '1234567890',
        'account_holder': 'PT Kaata',
        'is_primary': true,
      });
      expect(dari.isPrimary, isTrue);
    });
  });

  group('aturannya ditegakkan basis data', () {
    final sql = File('supabase/rekening_perusahaan.sql').readAsStringSync();

    // Nomor yang sama di bank yang sama adalah rekening yang SAMA. Dua
    // barisnya berarti dua tempat menautkan mutasi yang sebenarnya satu.
    test('satu rekening tercatat sekali', () {
      expect(sql,
          contains('create unique index if not exists bank_accounts_unik'));
      expect(sql, contains('(lower(bank_name), account_number)'));
    });

    // Tanpa batas ini, "rekening utama" jadi pertanyaan yang jawabannya
    // bergantung urutan baris.
    test('tepat satu rekening utama per resto', () {
      expect(sql, contains('resto_bank_accounts_satu_utama'));
      expect(sql, contains('where is_primary'));
    });

    // Mengganti nomor rekening berarti mengganti ke mana uang laci
    // pergi, dan itu bukan keputusan yang dibuat sambil melayani antrean.
    test('kasir membaca, tidak menulis', () {
      // Dimulai dari create policy-nya, bukan dari drop di atasnya —
      // baris drop berakhir di titik koma pertama dan memotong blok
      // yang justru mau diperiksa.
      final mulai = sql.indexOf('create policy "bank_accounts: finance write"');
      final blok = sql.substring(mulai, sql.indexOf(';', mulai));
      expect(blok, contains("array['owner', 'finance']"));
      expect(blok, isNot(contains('kasir')));
    });

    // Kolom lama tidak dihapus: aplikasi versi lama membacanya dan tidak
    // tahu apa-apa tentang tabel ini.
    test('kolom lama di settings dipertahankan dulu', () {
      expect(sql, isNot(contains('alter table settings drop column')));
    });
  });

  // Nama bank diketik tangan berarti "BCA", "Bank BCA", dan "bca "
  // adalah tiga bank berbeda bagi basis data — dan keunikan rekening
  // ditentukan pasangan nama bank dan nomornya. Rekening yang sama
  // berakhir sebagai tiga baris, masing-masing dengan mutasi tertaut
  // sebagian, dan tidak ada satu pun galat yang muncul.
  group('bank dipilih dari daftar', () {
    // Daftarnya kini datang dari master di basis data, bukan dari kode.
    // Yang diuji di sini adalah perilaku pencocokannya, dengan master
    // palsu yang dipasang sendiri.
    const master = {'BCA': '014', 'Mandiri': '008', 'BRI': '002'};

    setUp(() => pasangMasterBank(master));
    tearDown(kembalikanMasterBawaan);

    test('tanpa master, daftarnya kosong — tidak ada cadangan di kode', () {
      kembalikanMasterBawaan();
      expect(daftarBank, isEmpty);
    });

    test('master yang terpasang jadi daftarnya', () {
      expect(daftarBank, containsAll(['BCA', 'Mandiri', 'BRI']));
    });

    // Data lama diketik sebelum daftar ini ada. Yang tidak ada di daftar
    // disisipkan apa adanya — kalau tidak, menyunting rekening lama
    // diam-diam mengganti banknya jadi yang pertama di daftar.
    test('nilai lama di luar daftar tetap bisa dipilih', () {
      final pilihan = daftarBankUntuk('Bank Antah Berantah');
      expect(pilihan.first, 'Bank Antah Berantah');
      expect(pilihan.length, master.length + 1);
    });

    test('nilai yang sudah ada tidak digandakan', () {
      expect(daftarBankUntuk('BCA').length, master.length);
    });

    // Bank yang dihapus dari master masih tersimpan di rekening lama.
    // Rekening itu harus tetap bisa disunting tanpa salah pilih bank —
    // inilah yang membuat tombol hapus di KaataGo Admin aman.
    test('bank yang sudah dihapus dari master tetap terpilih', () {
      final pilihan = daftarBankUntuk('Bank Sudah Dihapus');
      expect(bankTerpilih('Bank Sudah Dihapus', pilihan),
          'Bank Sudah Dihapus');
    });

    // "bca" dari data lama harus terpilih sebagai "BCA", bukan tampil
    // sebagai pilihan kedua yang mirip.
    test('besar-kecil huruf diabaikan saat mencocokkan', () {
      expect(bankTerpilih('bca', daftarBank), 'BCA');
      expect(bankTerpilih('  Mandiri  ', daftarBank), 'Mandiri');
      expect(bankTerpilih('', daftarBank), isNull);
    });
  });

  // Yang berdiri di depan kasir adalah pelanggan yang menunggu nomor
  // untuk ditransfer, bukan orang yang sedang memutuskan rekening mana
  // yang dipakai merchant. Pilihan di sana cuma memperlambat, dan
  // membuka jalan bagi uang mendarat di rekening yang tidak dipantau.
  group('layar transfer menyebut satu rekening saja', () {
    final layar =
        File('lib/screens/payment_transfer_screen.dart').readAsStringSync();

    test('yang dipakai rekening utama', () {
      expect(layar, contains('BankAccountRepository().utama('));
      expect(layar, isNot(contains('untukResto')));
    });

    test('tidak ada pemilih rekening di sana', () {
      expect(layar, isNot(contains('DropdownButtonFormField')));
    });

    // Layar pelanggan mengikuti yang sama: rekeningnya disalin ke baris
    // tampilannya dari rekening utama.
    test('layar pelanggan juga memakai yang utama', () {
      final checkout =
          File('lib/screens/checkout_screen.dart').readAsStringSync();
      expect(checkout, contains('BankAccountRepository().utama(restoId)'));
    });
  });
}
