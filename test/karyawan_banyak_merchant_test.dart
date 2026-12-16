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
  });

  test('satu baris per orang datang dari datanya, bukan dari layar', () {
    // Dulu di sini ada penyaring baris kembar (_satuPerEmail), karena
    // satu orang memang punya satu baris employees PER MERCHANT. Sejak
    // penempatannya pindah ke employee_resto, orangnya satu baris —
    // jadi tidak ada lagi yang perlu dirapikan.
    //
    // Penyaringnya sengaja dibuang, bukan dibiarkan menganggur: kalau
    // suatu saat ada dua baris beremail sama, itu kerusakan data yang
    // harus terlihat, bukan dirapikan diam-diam sampai tidak ada yang
    // tahu.
    expect(layar, isNot(contains('_satuPerEmail')));
    expect(layar, contains('for (final e in _employees)'));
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

  test('merchant yang dihapus dari layar ikut dicabut di basis data', () {
    // Tanpa ini, menghapus sebuah baris cuma menghilangkannya dari
    // layar — dan orangnya tetap terdaftar di merchant itu.
    //
    // Penyamaannya pindah ke repositori: layar mengirim daftar
    // merchant yang TERSISA, dan repositori yang mencabut selisihnya.
    // Ditinggal di layar, tiap pemanggil baru harus mengingat sendiri
    // untuk mencabut — dan yang lupa meninggalkan akses yang mengira
    // sudah dicabut.
    final repo = File('lib/db/employee_repository.dart').readAsStringSync();
    expect(repo, contains('Future<void> setPenempatan('));
    expect(repo, contains("update({'is_delete': 1}).eq('uuid', e.value)"));
    expect(layar, contains('restoIds: _role == \'super_admin\''));
  });

  test('dua penempatan di merchant yang sama dicegah', () {
    // Baris kembar yang tidak berarti apa-apa — dan yang menghapus
    // salah satunya nanti akan mengira orangnya sudah keluar.
    expect(layar, contains('List<Restaurant> _pilihanUntuk('));
    expect(
        layar, contains('if (!dipakai.contains(r.id) || r.id == b.restoId) r'));
  });

  test('Hapus di daftar mencabut SELURUH penempatannya', () {
    // Barisnya mewakili orang. Mencabut satu saja akan membuat orangnya
    // tetap muncul sesudah "Hapus" ditekan, dan yang melihatnya menekan
    // Hapus lagi.
    // Satu panggilan hapus mencabut orangnya berikut seluruh
    // penempatannya — bukan satu baris penempatan.
    final repo = File('lib/db/employee_repository.dart').readAsStringSync();
    expect(
        repo.replaceAll(RegExp(r'\s+'), ' '),
        contains(
            "from('employee_resto') .update({'is_delete': 1}).eq('employee_uuid', id)"));
    expect(layar, contains('akan dikeluarkan dari '));
  });

  test('sisi merchant tidak ikut dikumpulkan', () {
    // Di sana isinya cuma satu resto, jadi mengumpulkannya tidak
    // mengubah apa pun — tapi barisnya tetap boleh menyebut
    // merchantnya.
    // Sisi merchant menyaring menurut penempatannya, sisi KaataGo
    // Admin menampilkan semuanya — keduanya dari daftar orang yang
    // sama, tanpa pengumpulan apa pun di tengah.
    expect(layar, contains('e.restoIds.contains(aktif)'));
  });
}
