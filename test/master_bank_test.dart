import 'package:flutter_test/flutter_test.dart';
import 'package:pos_app/utils/daftar_bank.dart';

/// Master Bank pindah ke basis data, dan daftar bawaan jadi cadangan.
///
/// Yang dijaga di sini bukan isinya, melainkan SATU hal: daftar yang
/// sudah bekerja tidak boleh hilang karena pembacaan yang gagal.
/// Droplist bank yang kosong di layar rekening berarti merchant tidak
/// bisa menerima pembayaran sama sekali.
void main() {
  setUp(kembalikanMasterBawaan);
  tearDown(kembalikanMasterBawaan);

  group('Master Bank', () {
    test('tanpa master, daftarnya KOSONG — tidak ada cadangan di kode', () {
      // Keputusan sadar: satu-satunya sumber adalah master di basis
      // data. Daftar bawaan di kode dibuang supaya tidak ada dua
      // kebenaran yang bisa berselisih diam-diam.
      expect(daftarBank, isEmpty);
      expect(kodeBank('BCA'), isNull);
    });

    test('master yang terbaca jadi daftarnya', () {
      pasangMasterBank({'BCA': '014', 'Bank Imajiner': '999'});
      expect(daftarBank, ['BCA', 'Bank Imajiner']);
      expect(kodeBank('Bank Imajiner'), '999');
      expect(kodeBank('bca'), '014', reason: 'besar-kecil huruf diabaikan');
    });

    test('master kosong berarti kosong, bukan diam-diam diisi', () {
      pasangMasterBank({'BCA': '014'});
      // Dikosongkan dari KaataGo Admin, biasanya tepat sebelum Get
      // Latest. Keadaannya tercermin apa adanya; yang menyembunyikannya
      // cuma membuat layar rekening berbohong.
      pasangMasterBank({});
      expect(daftarBank, isEmpty);
    });

    test('bank boleh ada di daftar tanpa sandi', () {
      // Sandi cuma keterangan "Kode 014" di bawah namanya. Memaksanya
      // ada berarti bank yang sah tidak bisa ditawarkan hanya karena
      // satu kolom keterangan belum terisi.
      pasangMasterBank({'Bank Baru': null});
      expect(daftarBank, contains('Bank Baru'));
      expect(kodeBank('Bank Baru'), isNull);
    });

    test('sandi kembar diterima — SMBC dan Jenius sama-sama 213', () {
      pasangMasterBank({'SMBC': '213', 'Jenius': '213'});
      expect(kodeBank('SMBC'), '213');
      expect(kodeBank('Jenius'), '213');
    });

    test('nilai tersimpan yang tidak ada di master tetap disisipkan', () {
      // Yang membuat tombol hapus di KaataGo Admin aman: bank yang
      // dihapus masih tersimpan di rekening lama, dan rekening itu
      // harus tetap bisa disunting tanpa diam-diam ganti bank.
      pasangMasterBank({'BCA': '014'});
      expect(daftarBankUntuk('Bank Sudah Dihapus').first,
          'Bank Sudah Dihapus');
    });

    test('master kosong pun tidak menelan nilai tersimpan', () {
      expect(daftarBankUntuk('BCA'), ['BCA']);
    });
  });
}
