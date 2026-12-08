import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Tidak ada lubang kosong di bawah pita tagihan.
///
/// ── Yang dilaporkan ──────────────────────────────────────────────────
///
/// Ada jarak kosong setinggi bilah status antara pita "Ada tagihan
/// belum dibayar" dan nama merchant di bawahnya.
///
/// ── Sebabnya ─────────────────────────────────────────────────────────
///
/// Pitanya memakai SafeArea supaya ia sendiri tidak tertimpa bilah
/// status. Tapi SafeArea membuang padding itu HANYA untuk anaknya
/// sendiri, bukan untuk saudaranya di Column yang sama. Layar di bawah
/// pita masih membaca inset yang sama dari MediaQuery dan menyisihkan
/// ruang setinggi bilah status untuk kedua kalinya -- padahal yang ada
/// di atasnya sudah pita, bukan bilah status.
///
/// Tes ini menyusun ulang bentuk itu dalam bentuk paling kecilnya,
/// karena yang dijaga adalah pola susunannya: SafeArea di satu anak
/// Column tidak pernah membebaskan anak yang lain.
void main() {
  testWidgets('layar di bawah pita tidak menyisihkan bilah status lagi',
      (tester) async {
    const insetAtas = 40.0;

    Future<double> atasKonten({required bool dilepas}) async {
      await tester.pumpWidget(MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(
            padding: EdgeInsets.only(top: insetAtas),
          ),
          child: Builder(
            builder: (context) => Column(
              children: [
                const SafeArea(
                  bottom: false,
                  child: SizedBox(height: 30, child: Text('pita')),
                ),
                Expanded(
                  child: dilepas
                      ? MediaQuery.removePadding(
                          context: context,
                          removeTop: true,
                          child: const SafeArea(child: Text('nama merchant')),
                        )
                      : const SafeArea(child: Text('nama merchant')),
                ),
              ],
            ),
          ),
        ),
      ));
      return tester.getRect(find.text('nama merchant')).top;
    }

    final tanpa = await atasKonten(dilepas: false);
    final dengan = await atasKonten(dilepas: true);

    // Tanpa dilepas, kontennya turun sejauh tinggi bilah status -- itu
    // persis lubang yang dilaporkan.
    expect(tanpa - dengan, closeTo(insetAtas, 0.5),
        reason: 'inset atas tidak terhitung dua kali, tesnya tidak menjaga '
            'apa-apa lagi');
  });
}
