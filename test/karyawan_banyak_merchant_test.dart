import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Satu orang bisa bekerja di beberapa merchant.
///
/// Datanya satu baris per (email, resto), jadi orang itu punya beberapa
/// baris yang terlihat kembar: nama, email, dan perannya sama persis.
/// Yang mengubah salah satunya mengira yang lain baris orang lain.
void main() {
  final layar =
      File('lib/screens/employee_management_screen.dart').readAsStringSync();

  test('dikumpulkan lewat email, bukan nama', () {
    // Dua orang bisa bernama sama, dan satu orang bisa berganti nama di
    // salah satu merchant tanpa yang lain ikut.
    expect(layar, contains('_merchantPerEmail'));
    expect(layar, contains('e.email.toLowerCase()'));
    expect(layar, contains('List<Employee> _satuPerEmail('));
  });

  test('yang aktif didahulukan saat barisnya dipilih', () {
    // Menampilkan "nonaktif" untuk orang yang masih bekerja di merchant
    // lain adalah keterangan yang salah.
    expect(layar, contains('if (ada == null || (!ada.active && e.active))'));
  });

  test('merchantnya benar-benar DIGAMBAR, bukan cuma dioper', () {
    // Sebelum ini `restoName` dioper ke barisnya lalu tidak pernah
    // dipakai — daftarnya sama sekali tidak menyebutkan siapa bekerja
    // di mana, dan penjaganya cuma memeriksa parameternya dioper.
    expect(layar, contains('final List<String> merchants;'));
    expect(layar, contains('for (final m in merchants)'));
    expect(layar, isNot(contains('final String restoName;')));
  });

  test('formulir menyebut seluruh merchantnya saat mengedit', () {
    expect(layar, contains('final List<String> merchantLain;'));
    expect(layar, contains('widget.merchantLain.length > 1'));
    expect(layar, contains("'Bekerja di \${widget.merchantLain.length} merchant'"));
  });

  test('ganti merchant MENAMBAH penempatan, bukan memindahkan', () {
    // Memperbarui baris lamanya akan mengeluarkan orang itu dari
    // merchant tempat ia masih bekerja — tanpa diminta, dan tanpa
    // terlihat sampai ada yang mencarinya di daftar merchant lama.
    expect(layar, contains('final pindahMerchant ='));
    expect(layar, contains("id: pindahMerchant ? '' : (lama?.id ?? '')"));
  });

  test('sisi merchant tidak ikut dikumpulkan', () {
    // Di sana isinya cuma satu resto, jadi mengumpulkannya tidak
    // mengubah apa pun — tapi barisnya tetap boleh menyebut
    // merchantnya.
    expect(layar, contains('_semuaMerchant ? _satuPerEmail(_employees) : _employees'));
  });
}
