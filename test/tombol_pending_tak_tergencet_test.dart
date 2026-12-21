import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Tombol di kartu Pending Payment harus muat tanpa memecah teksnya.
///
/// Dulu ketiganya berbagi satu baris dengan jatah 1:1:2. Di layar 360px
/// "Detail" dapat 8px — delapan — dan tingginya membengkak jadi 120px
/// karena teksnya pecah satu huruf per baris: "De / tai / l".
///
/// Tidak ada galat untuk itu. Row mengecilkan yang bisa dikecilkan, dan
/// teks selalu bisa dikecilkan. Yang terlihat orang cuma tombol yang
/// rusak, dan tidak ada penjaga yang menyebutnya — maka penjaganya
/// mengukur, bukan sekadar memastikan tombolnya ada.
void main() {
  /// Tinggi satu baris teks tombol; lebih dari ini berarti pecah.
  const satuBaris = 24.0;

  Widget bungkus(Widget anak, double lebar) => MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(width: lebar, child: anak),
          ),
        ),
      );

  Widget barisTombol() => Builder(
        builder: (context) {
          final detail = OutlinedButton.icon(
            onPressed: () {},
            icon: const Icon(Icons.receipt_long_outlined, size: 16),
            label: const Text('Detail'),
            style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(38)),
          );
          final ubah = OutlinedButton.icon(
            onPressed: () {},
            icon: const Icon(Icons.edit_outlined, size: 16),
            label: const Text('Ubah'),
            style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(38)),
          );
          final terima = FilledButton.icon(
            onPressed: () {},
            icon: const Icon(Icons.payments_outlined, size: 16),
            label: const Text('Terima Pembayaran'),
            style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(38)),
          );

          return Column(children: [
            Row(children: [
              Expanded(child: detail),
              const SizedBox(width: 8),
              Expanded(child: ubah),
            ]),
            const SizedBox(height: 8),
            SizedBox(width: double.infinity, child: terima),
          ]);
        },
      );

  for (final lebar in [320.0, 360.0, 412.0, 600.0, 900.0]) {
    testWidgets('teks tombol tidak pecah di lebar ${lebar.toInt()}px',
        (t) async {
      await t.pumpWidget(bungkus(barisTombol(), lebar));

      for (final s in ['Detail', 'Ubah', 'Terima Pembayaran']) {
        final r = t.getRect(find.text(s));
        expect(r.height, lessThanOrEqualTo(satuBaris),
            reason: '"$s" pecah jadi ${(r.height / satuBaris).round()} baris '
                'di lebar ${lebar.toInt()}px (lebarnya cuma '
                '${r.width.toStringAsFixed(0)}px)');
      }
    });
  }
}
