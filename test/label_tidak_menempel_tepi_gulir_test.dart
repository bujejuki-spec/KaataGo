import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Medan berlabel tidak boleh jadi anak pertama area bergulir tanpa
/// jarak atas.
///
/// ── Apa yang terlihat ───────────────────────────────────────────────
///
/// Label "Biaya Layanan Aplikasi" terpotong rata tengah — separuh
/// tinggi hurufnya hilang. Terbacanya bukan sebagai "ada isi di atas
/// sana", melainkan sebagai tulisan yang rusak.
///
/// ── Kenapa justru label, dan justru yang paling atas ────────────────
///
/// Label mengambang digambar di tepi ATAS kotak medannya. Kalau medan
/// itu anak pertama sebuah area bergulir tanpa jarak atas, labelnya
/// persis menempel di tepi potong — jadi pergeseran beberapa piksel
/// saja, yang pada gulungan mana pun wajar, sudah cukup memotongnya.
///
/// Yang memicu pergeseran itu hampir selalu keyboard: dialog yang tadi
/// muat jadi lebih tinggi daripada ruang tersisa, isinya naik, dan
/// yang pertama kena adalah barisan paling atas.
///
/// Jarak delapan piksel tidak menghentikan gulungan — tidak ada yang
/// bisa. Yang berubah: dalam keadaan diam labelnya utuh, dan yang
/// terpotong saat tergulir adalah ruang kosong, bukan huruf.
///
/// ── Kenapa penjaring pertama meleset ────────────────────────────────
///
/// Versi pertamanya cuma mencari TextField dan TextFormField, dan
/// menemukan tiga tempat. "Biaya Layanan Aplikasi" adalah
/// DropdownButtonFormField, jadi ia lolos — bersama dua tempat lain.
///
/// Penjaring yang cuma mengenal sebagian bentuk akan melaporkan
/// "sudah bersih" pada yang separuh. Itu lebih buruk daripada tidak
/// ada penjaring: ia menghentikan pencarian.
void main() {
  /// Semua bentuk yang menggambar label mengambang.
  const medan = <String>[
    'TextFormField',
    'TextField',
    'DropdownButtonFormField',
    'InputDecorator',
  ];

  /// Widget yang menggambar sesuatu LEBIH DULU, jadi medannya bukan
  /// yang menempel di tepi.
  const lain = <String>[
    'Text',
    'Icon',
    'SizedBox',
    'Padding',
    'Card',
    'Row',
    'Image',
    'Container',
    'Center',
    'Align',
    'Wrap',
    'Divider',
    'Switch',
    'SwitchListTile',
    'ListTile',
    'Checkbox',
    'ElevatedButton',
    'FilledButton',
    'OutlinedButton',
    'TextButton',
    'Chip',
    'Material',
    'InkWell',
    'GestureDetector',
    'Expanded',
    'Flexible',
    'Spacer',
    'Opacity',
    'AspectRatio',
    'ClipRRect',
    'DecoratedBox',
    'Table',
    'Stack',
    'Positioned',
  ];

  test('tiap area bergulir yang dimulai medan berlabel punya jarak atas', () {
    final gulir = RegExp(r'\b(SingleChildScrollView|ListView)\(');
    final polaMedan = RegExp('\\b(${medan.join('|')})\\b');
    final polaLain = RegExp('\\b(${lain.join('|')})\\w*\\(');
    final menempel = <String>[];

    for (final f in Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))) {
      final isi = f.readAsStringSync();

      for (final m in gulir.allMatches(isi)) {
        final jendela =
            isi.substring(m.end, (m.end + 900).clamp(0, isi.length));

        // Argumen area bergulirnya sendiri berhenti di child/children.
        var potong = jendela.indexOf('child:');
        if (potong < 0) potong = jendela.indexOf('children:');
        final arg = potong >= 0 ? jendela.substring(0, potong) : jendela;
        if (arg.contains('padding:')) continue;

        final sisa = potong >= 0 ? jendela.substring(potong) : '';
        final md = polaMedan.firstMatch(sisa);
        if (md == null) continue;
        final ln = polaLain.firstMatch(sisa);

        // Toleransi 30 aksara: di antara `child:` dan medannya biasa
        // ada Column/Form yang tidak menggambar apa pun sendiri.
        if (ln == null || md.start <= ln.start + 30) {
          final baris = isi.substring(0, m.start).split('\n').length;
          menempel.add('${f.path.replaceFirst('lib/', '')}:$baris '
              '(${md.group(1)})');
        }
      }
    }

    expect(menempel, isEmpty,
        reason: 'label mengambang di sini menempel persis di tepi '
            'potong area bergulirnya, jadi pergeseran beberapa piksel '
            'memotongnya rata tengah. Tambahkan '
            'padding: const EdgeInsets.only(top: 8):\n  '
            '${menempel.join('\n  ')}');
  });

  test('penjaring ini mengenal dropdown, bukan cuma TextField', () {
    // Anti-kemunduran untuk penjaringnya sendiri. Versi pertamanya
    // melaporkan "sudah bersih" sementara separuh tempatnya belum
    // tersentuh, karena ia tidak mengenal bentuk yang dipakai di
    // situ.
    expect(medan, contains('DropdownButtonFormField'));
    expect(medan, contains('InputDecorator'));
    expect(medan.length, greaterThanOrEqualTo(4));
  });

  test('keenamnya punya batang gulir, bukan cuma jarak atas', () {
    // Jarak atas menyelesaikan keadaan DIAM. Yang di foto adalah
    // keadaan tergulir, dan di sana tidak ada jarak berapa pun yang
    // menolong — semua yang lewat tepi atas memang terpotong.
    //
    // Yang bisa diubah cuma bagaimana potongan itu TERBACA. Tanpa
    // tanda apa pun bahwa isinya sedang tergulir, huruf yang
    // terpenggal di tepi terbaca sebagai tulisan rusak; dengan batang
    // gulir, ia terbaca sebagai "ada isi di atas sana".
    final tanpaBatang = <String>[];

    for (final f in Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))) {
      final isi = f.readAsStringSync();
      if (!isi.contains('EdgeInsets.only(top: 8)')) continue;
      if (!isi.contains('SingleChildScrollView')) continue;

      // Jarak atas yang dipasang untuk label mengambang selalu
      // bertetangga dengan catatannya; yang lain bukan urusan tes ini.
      if (!isi.contains('Jarak atas untuk label') &&
          !isi.contains('Batang gulirnya')) {
        continue;
      }
      if (!isi.contains('Scrollbar(')) {
        tanpaBatang.add(f.path.replaceFirst('lib/', ''));
      }
    }

    expect(tanpaBatang, isEmpty,
        reason: 'area bergulir ini diberi jarak atas tapi tidak diberi '
            'batang gulir, jadi saat tergulir labelnya tetap terbaca '
            'sebagai tulisan rusak:\n  ${tanpaBatang.join('\n  ')}');
  });

  test('penjaganya benar-benar membaca berkasnya', () {
    final jumlah = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))
        .length;
    expect(jumlah, greaterThan(200));
  });
}
