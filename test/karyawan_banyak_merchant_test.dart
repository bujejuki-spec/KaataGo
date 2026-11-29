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

  test('formulir menyunting SELURUH merchant-nya, bukan satu', () {
    // Formulir yang hanya menampilkan satu memaksa orang membukanya
    // sekali per merchant — tanpa pernah menunjukkan bahwa yang
    // lainnya ada.
    expect(layar, contains('final List<Employee> penempatan;'));
    expect(layar, contains('late List<_Penempatan> _baris;'));
    expect(layar, contains('for (var i = 0; i < _baris.length; i++)'));
  });

  test('kotaknya bernomor: Merchant, Merchant 2, dan seterusnya', () {
    expect(layar, contains("i == 0 ? 'Merchant' : 'Merchant \${i + 1}'"));
  });

  test('merchant pertama tidak punya tombol hapus', () {
    // Orang tanpa satu pun merchant tidak bisa masuk ke mana pun, dan
    // barisnya tinggal sebagai data yang tidak berguna.
    expect(layar, contains('if (i > 0)'));
    expect(layar, contains('_baris.removeAt(i)'));
  });

  test('peran dan status aktif milik ORANGNYA, satu kali', () {
    // Dua kotak peran yang hampir selalu diisi sama cuma dua
    // kesempatan mengisinya berbeda tanpa sengaja.
    expect(layar, contains('late String _role;'));
    expect(layar, contains('late bool _active;'));
    expect(layar, contains('role: _role,'));
    expect(layar, contains('active: _active,'));
  });

  test('tombol tambah merchant ada, dan hilang saat habis', () {
    // Tombol yang membuka dropdown kosong cuma menjanjikan sesuatu
    // yang tidak ada.
    expect(layar, contains('widget.restaurants.length > _baris.length'));
    expect(layar, contains('_baris.add(_Penempatan())'));
  });

  test('yang dihapus dari layar ikut dihapus dari basis data', () {
    // Tanpa ini, menghapus sebuah baris cuma menghilangkannya dari
    // layar — dan orangnya tetap terdaftar di merchant itu.
    expect(layar, contains('late final Set<String> _idAwal;'));
    expect(layar, contains('if (id.isNotEmpty && !tersisa.contains(id))'));
  });

  test('dua penempatan di merchant yang sama dicegah', () {
    // Baris kembar yang tidak berarti apa-apa — dan yang menghapus
    // salah satunya nanti akan mengira orangnya sudah keluar.
    expect(layar, contains('List<Restaurant> _pilihanUntuk('));
    expect(layar, contains('if (!dipakai.contains(r.id) || r.id == b.restoId) r'));
  });

  test('Hapus di daftar mencabut SELURUH penempatannya', () {
    // Barisnya mewakili orang. Mencabut satu saja akan membuat orangnya
    // tetap muncul sesudah "Hapus" ditekan, dan yang melihatnya menekan
    // Hapus lagi.
    expect(layar, contains('for (final x in milikDia) {'));
    expect(layar, contains('akan dikeluarkan dari '));
  });

  test('sisi merchant tidak ikut dikumpulkan', () {
    // Di sana isinya cuma satu resto, jadi mengumpulkannya tidak
    // mengubah apa pun — tapi barisnya tetap boleh menyebut
    // merchantnya.
    expect(layar, contains('_semuaMerchant ? _satuPerEmail(_employees) : _employees'));
  });
}
