import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pos_app/utils/field_rules.dart';

/// Tiap medan masukan punya batas panjang.
///
/// ── Kenapa databasenya tidak menjawab ini ───────────────────────────
///
/// Pertanyaan pertama yang wajar: "batasnya berapa menurut kolomnya?"
/// Jawabannya tidak ada. SELURUH kolom teks KaataGo bertipe `text`
/// Postgres, dan `text` tidak punya batas panjang — bukan batas besar,
/// melainkan tidak ada. Jadi medan tanpa batas di aplikasi adalah medan
/// tanpa batas, titik.
///
/// Itu sebabnya kegagalannya tidak pernah muncul sebagai galat simpan.
/// Nama produk 4.000 aksara tersimpan baik-baik. Yang rusak muncul di
/// tempat lain dan jauh belakangan: struk 58 mm yang menggulung
/// sehalaman, baris daftar yang mendorong harganya keluar layar,
/// notifikasi dapur yang isinya satu nama saja.
///
/// ── Yang dikecualikan, dan kenapa ───────────────────────────────────
///
/// Dua macam medan memang tidak perlu batas, dan keduanya punya alasan
/// yang sama: isinya tidak pernah sampai ke database.
///
/// Kotak pencarian menyaring daftar yang sudah ada di memori. Medan
/// baca-saja memajang nilai yang datang dari tempat lain.
///
/// Medan baca-saja dikenali OTOMATIS dari `readOnly: true` /
/// `enabled: false`, bukan ditulis satu per satu — yang berubah jadi
/// bisa diketik otomatis kehilangan pengecualiannya dan harus diberi
/// batas. Kotak pencarian tidak punya penanda seperti itu, jadi ia
/// ditulis.
void main() {
  const kotakCari = <String>[
    'screens/discount_screen.dart::Cari menu',
    'screens/product_list_screen.dart::Cari nama produk atau kategori',
    'screens/restaurant_list_screen.dart::Cari nama merchant atau alamat',
    'screens/support_admin_screen.dart::Cari nama, email, atau judul',
    'screens/voucher_screen.dart::Cari merchant',
    'widgets/product_category_list.dart::Cari menu',
    // Kotak cari yang dipakai bersama; labelnya datang dari pemanggil.
    'widgets/kotak_cari.dart::',
  ];

  test('tiap medan masukan dibatasi panjangnya', () {
    final pembuka = RegExp(r'\b(TextFormField|TextField)\(');
    final tanpaBatas = <String>[];

    for (final f in Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))) {
      final isi = f.readAsStringSync();
      final jalur = f.path.replaceFirst('lib/', '');
      final mulai = pembuka.allMatches(isi).map((m) => m.start).toList();

      for (var i = 0; i < mulai.length; i++) {
        final blok = isi.substring(
            mulai[i], i + 1 < mulai.length ? mulai[i + 1] : isi.length);

        // Sudah dibatasi — lewat pembatas langsung, lewat daftar
        // formatter bersama (nameFormatters dan kawan-kawannya semua
        // memuat LengthLimitingTextInputFormatter), atau lewat
        // maxLength bawaan.
        if (blok.contains('batasPanjang(') ||
            blok.contains('LengthLimitingTextInputFormatter') ||
            blok.contains('Formatters') ||
            blok.contains('maxLength:')) {
          continue;
        }

        // Tidak bisa diketik, jadi tidak ada yang perlu dibatasi.
        if (blok.contains('readOnly: true') ||
            blok.contains('enabled: false')) {
          continue;
        }

        final label = RegExp(
                r"(?:labelText:|requiredLabel\(|hintText:)\s*'([^']{0,45})")
            .firstMatch(blok);
        final nama = (label?.group(1) ?? '').replaceAll('…', '');
        if (kotakCari.contains('$jalur::$nama')) continue;

        tanpaBatas.add('$jalur::$nama');
      }
    }

    expect(tanpaBatas, isEmpty,
        reason: 'medan ini bisa diisi sepanjang apa pun. Databasenya '
            'TIDAK akan menolaknya — semua kolomnya `text` — jadi yang '
            'rusak muncul belakangan di struk, daftar, dan notifikasi. '
            'Pasang inputFormatters: batasPanjang(k...MaxLength), atau '
            'kalau isinya tidak pernah tersimpan, tulis di kotakCari '
            'berikut alasannya:\n  ${tanpaBatas.join('\n  ')}');
  });

  test('pengecualian kotak cari tidak basi', () {
    final basi = <String>[];
    for (final kunci in kotakCari) {
      final f = File('lib/${kunci.split('::')[0]}');
      if (!f.existsSync()) basi.add('$kunci — berkasnya tidak ada lagi');
    }
    expect(basi, isEmpty, reason: basi.join('\n  '));
  });

  test('batasnya berurutan dari yang tersempit', () {
    // Angka yang saling mendahului adalah angka yang disalin tanpa
    // dipikir: nomor meja tidak boleh lebih panjang dari nama, dan
    // catatan tidak boleh lebih pendek dari kode.
    expect(kQtyMaxLength, lessThan(kTableNoMaxLength));
    expect(kTableNoMaxLength, lessThan(kAmountMaxLength));
    expect(kAmountMaxLength, lessThanOrEqualTo(kCodeMaxLength));
    expect(kCodeMaxLength, lessThan(kNameMaxLength));
    expect(kNameMaxLength, lessThan(kAddressMaxLength));
    expect(kAddressMaxLength, lessThan(kNoteMaxLength));
    expect(kNoteMaxLength, lessThanOrEqualTo(kLinkMaxLength));
    expect(kLinkMaxLength, lessThan(kChatMaxLength));
  });
}
