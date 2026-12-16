import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:xml/xml.dart';

/// Pembaca dan penulis .xlsx secukupnya — satu lembar, sel teks dan
/// angka, tanpa rumus.
///
/// ── Kenapa ditulis sendiri ───────────────────────────────────────────
///
/// Paket `excel` menuntut `archive ^3`, sementara aplikasi ini sudah di
/// ^4 — dan menurunkan archive berarti menyentuh jalur ZIP yang dipakai
/// di tempat lain. .xlsx itu sendiri cuma ZIP berisi XML, jadi
/// `archive` + `xml` sudah cukup.
///
/// Yang SENGAJA tidak didukung: beberapa lembar, rumus, tanggal, sel
/// gabungan, dan gaya. Impor menu tidak memerlukan satu pun dari itu,
/// dan tiap kemampuan tambahan di sini adalah satu bentuk berkas lagi
/// yang harus ditebak maksudnya.
class XlsxRingkas {
  XlsxRingkas._();

  /// Membaca lembar PERTAMA sebuah .xlsx jadi baris-baris teks.
  ///
  /// Sel kosong tetap jadi string kosong pada posisinya, bukan
  /// dilewati: baris yang menyusut saat satu selnya kosong membuat
  /// kolom harga terbaca sebagai kolom kategori.
  static List<List<String>> baca(Uint8List bita) {
    final zip = ZipDecoder().decodeBytes(bita);

    // sharedStrings: Excel menyimpan teks berulang satu kali di sini
    // dan selnya cuma menunjuk nomornya. Dilewatkan, seluruh kolom teks
    // terbaca sebagai angka indeks.
    final kamus = <String>[];
    final ss = _berkas(zip, 'xl/sharedStrings.xml');
    if (ss != null) {
      for (final si in XmlDocument.parse(ss).findAllElements('si')) {
        // Satu <si> bisa pecah jadi beberapa <t> kalau sebagian
        // hurufnya diberi gaya berbeda di tengah sel. Disambung, bukan
        // diambil yang pertama — "Ayam **Geprek**" yang dibold
        // sebagiannya akan terbaca "Ayam " saja.
        kamus.add(si.findAllElements('t').map((t) => t.innerText).join());
      }
    }

    final lembar = _berkas(zip, 'xl/worksheets/sheet1.xml');
    if (lembar == null) return const [];

    final hasil = <int, Map<int, String>>{};
    var kolomTerbanyak = 0;

    for (final row in XmlDocument.parse(lembar).findAllElements('row')) {
      for (final c in row.findElements('c')) {
        final ref = c.getAttribute('r');
        if (ref == null) continue;
        final (baris, kolom) = _posisi(ref);
        final tipe = c.getAttribute('t');

        String nilai;
        if (tipe == 's') {
          final i = int.tryParse(c.getElement('v')?.innerText ?? '');
          nilai = (i != null && i >= 0 && i < kamus.length) ? kamus[i] : '';
        } else if (tipe == 'inlineStr') {
          nilai = c.findAllElements('t').map((t) => t.innerText).join();
        } else {
          nilai = c.getElement('v')?.innerText ?? '';
        }

        hasil.putIfAbsent(baris, () => {})[kolom] = nilai.trim();
        if (kolom + 1 > kolomTerbanyak) kolomTerbanyak = kolom + 1;
      }
    }

    if (hasil.isEmpty) return const [];
    final akhir = hasil.keys.reduce((a, b) => a > b ? a : b);
    return [
      for (var r = 0; r <= akhir; r++)
        [
          for (var k = 0; k < kolomTerbanyak; k++) hasil[r]?[k] ?? '',
        ],
    ];
  }

  /// Menulis satu lembar .xlsx dari baris-baris teks.
  ///
  /// Semuanya ditulis sebagai `inlineStr`, termasuk angka. Templat ini
  /// dibuka orang untuk DIISI, bukan dihitung — dan harga yang ditulis
  /// sebagai angka akan diformat Excel jadi "68.700,00" di berkas yang
  /// kemudian dibaca kembali oleh aplikasi ini.
  static Uint8List tulis(List<List<String>> baris, {String nama = 'Menu'}) {
    final b = StringBuffer()
      ..write('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>')
      ..write('<worksheet xmlns="http://schemas.openxmlformats.org/'
          'spreadsheetml/2006/main"><sheetData>');
    for (var r = 0; r < baris.length; r++) {
      b.write('<row r="${r + 1}">');
      for (var k = 0; k < baris[r].length; k++) {
        final isi = baris[r][k];
        if (isi.isEmpty) continue;
        b.write('<c r="${_huruf(k)}${r + 1}" t="inlineStr"><is><t>'
            '${_aman(isi)}</t></is></c>');
      }
      b.write('</row>');
    }
    b.write('</sheetData></worksheet>');

    final arsip = Archive();
    void tambah(String jalur, String isi) => arsip
        .addFile(ArchiveFile(jalur, utf8.encode(isi).length, utf8.encode(isi)));

    tambah(
        '[Content_Types].xml',
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
            '<Types xmlns="http://schemas.openxmlformats.org/package/2006/'
            'content-types">'
            '<Default Extension="rels" ContentType="application/'
            'vnd.openxmlformats-package.relationships+xml"/>'
            '<Default Extension="xml" ContentType="application/xml"/>'
            '<Override PartName="/xl/workbook.xml" ContentType="application/'
            'vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>'
            '<Override PartName="/xl/worksheets/sheet1.xml" '
            'ContentType="application/vnd.openxmlformats-officedocument.'
            'spreadsheetml.worksheet+xml"/>'
            '</Types>');
    tambah(
        '_rels/.rels',
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
            '<Relationships xmlns="http://schemas.openxmlformats.org/package/'
            '2006/relationships"><Relationship Id="rId1" Type="http://'
            'schemas.openxmlformats.org/officeDocument/2006/relationships/'
            'officeDocument" Target="xl/workbook.xml"/></Relationships>');
    tambah(
        'xl/workbook.xml',
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
            '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/'
            '2006/main" xmlns:r="http://schemas.openxmlformats.org/'
            'officeDocument/2006/relationships"><sheets>'
            '<sheet name="${_aman(nama)}" sheetId="1" r:id="rId1"/>'
            '</sheets></workbook>');
    tambah(
        'xl/_rels/workbook.xml.rels',
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
            '<Relationships xmlns="http://schemas.openxmlformats.org/package/'
            '2006/relationships"><Relationship Id="rId1" Type="http://'
            'schemas.openxmlformats.org/officeDocument/2006/relationships/'
            'worksheet" Target="worksheets/sheet1.xml"/></Relationships>');
    tambah('xl/worksheets/sheet1.xml', b.toString());

    return Uint8List.fromList(ZipEncoder().encode(arsip));
  }

  static String? _berkas(Archive zip, String jalur) {
    for (final f in zip.files) {
      if (f.name == jalur) return utf8.decode(f.content as List<int>);
    }
    return null;
  }

  /// "C12" → (baris 11, kolom 2). Keduanya nol-berbasis.
  static (int, int) _posisi(String ref) {
    var kolom = 0;
    var i = 0;
    while (i < ref.length) {
      final c = ref.codeUnitAt(i);
      if (c < 65 || c > 90) break;
      kolom = kolom * 26 + (c - 64);
      i++;
    }
    final baris = int.tryParse(ref.substring(i)) ?? 1;
    return (baris - 1, kolom - 1);
  }

  /// 0 → "A", 26 → "AA".
  static String _huruf(int kolom) {
    var n = kolom + 1;
    final s = StringBuffer();
    while (n > 0) {
      final sisa = (n - 1) % 26;
      s.write(String.fromCharCode(65 + sisa));
      n = (n - 1) ~/ 26;
    }
    return String.fromCharCodes(s.toString().codeUnits.reversed);
  }

  /// Nama menu yang memuat `&` akan menghasilkan XML yang tidak bisa
  /// dibuka Excel sama sekali — "Roti Bakar & Milkshake" adalah nama
  /// merchant yang sungguhan ada.
  static String _aman(String s) => s
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;');
}
