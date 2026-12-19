import 'package:flutter/material.dart';

import '../theme.dart';
import 'kotak_cari.dart';

/// Pemilih dari daftar panjang, dengan kotak cari.
///
/// Dropdown biasa menuntut orang menggulir sampai menemukan — lima
/// puluhan bank berarti menggulir sambil membaca satu per satu, dan
/// yang dicari biasanya sudah diketahui namanya sejak awal.
///
/// Bentuknya tetap [FormField] supaya ia ikut `validator` dan
/// `autovalidateMode` milik Form yang memuatnya, persis seperti
/// dropdown yang digantikannya.
class PemilihCari extends FormField<String> {
  PemilihCari({
    super.key,
    required List<String> pilihan,
    required String judul,
    required Widget label,
    String? nilai,
    required ValueChanged<String?> onPilih,
    String? Function(String)? keterangan,
    super.validator,
    String petunjukCari = 'Ketik untuk mencari',
  }) : super(
          initialValue: nilai,
          builder: (state) {
            final context = state.context;
            return InkWell(
              onTap: () async {
                final dipilih = await showDialog<String>(
                  context: context,
                  // Dialognya dibuka di navigator yang SAMA dengan yang
                  // menutupnya. Lihat catatan di
                  // dialog_di_navigator_test.dart.
                  useRootNavigator: false,
                  builder: (_) => _DialogCari(
                    pilihan: pilihan,
                    judul: judul,
                    terpilih: state.value,
                    petunjuk: petunjukCari,
                    keterangan: keterangan,
                  ),
                );
                if (dipilih == null) return;
                state.didChange(dipilih);
                onPilih(dipilih);
              },
              child: InputDecorator(
                decoration: InputDecoration(
                  label: label,
                  errorText: state.errorText,
                  suffixIcon: const Icon(Icons.search),
                ),
                isEmpty: state.value == null || state.value!.isEmpty,
                child: Text(state.value ?? '', overflow: TextOverflow.ellipsis),
              ),
            );
          },
        );
}

class _DialogCari extends StatefulWidget {
  const _DialogCari({
    required this.pilihan,
    required this.judul,
    required this.terpilih,
    required this.petunjuk,
    this.keterangan,
  });

  final List<String> pilihan;
  final String judul;
  final String? terpilih;
  final String petunjuk;

  /// Baris kecil di bawah namanya — kode bank, misalnya. Ikut dicari.
  final String? Function(String)? keterangan;

  @override
  State<_DialogCari> createState() => _DialogCariState();
}

class _DialogCariState extends State<_DialogCari> {
  final _kendali = TextEditingController();
  String _cari = '';

  @override
  void dispose() {
    _kendali.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final kata = _cari.trim().toLowerCase();
    // Tanpa kata cari, urutan aslinya DIPERTAHANKAN — tidak diurutkan
    // sama sekali.
    //
    // `List.sort` di Dart tidak stabil: pembanding yang mengembalikan 0
    // untuk semua pasangan tidak berarti "biarkan apa adanya", ia
    // berarti sort bebas mengacaknya. Daftar bank disusun tangan dengan
    // bank besar di atas supaya yang mencari BCA tidak menggulir
    // melewati belasan bank daerah — dan mengurutkannya dengan
    // pembanding nol justru membuang susunan itu.
    // Keterangannya ikut dicari: mengetik "014" menemukan BCA, karena
    // sebagian orang hafal kodenya dan bukan namanya.
    bool muat(String b) =>
        b.toLowerCase().contains(kata) ||
        (widget.keterangan?.call(b)?.toLowerCase().contains(kata) ?? false);
    final cocok = widget.pilihan.where(muat).toList();
    if (kata.isNotEmpty) {
      // Yang diawali kata carinya didahulukan: mengetik "bca" harus
      // menaruh "BCA" di baris pertama, bukan di bawah bank lain yang
      // kebetulan memuat huruf-huruf itu di tengah namanya.
      //
      // Urutan di dalam masing-masing kelompok tetap urutan aslinya,
      // karena indeksnya ikut jadi penentu — bukan diserahkan ke sort
      // yang tidak stabil.
      final awal = <String>[];
      final tengah = <String>[];
      for (final b in cocok) {
        (b.toLowerCase().startsWith(kata) ? awal : tengah).add(b);
      }
      cocok
        ..clear()
        ..addAll(awal)
        ..addAll(tengah);
    }

    return AlertDialog(
      title: Text(widget.judul),
      content: SizedBox(
        width: 380,
        height: 420,
        child: Column(
          children: [
            // Kotak cari bersama, bukan TextField sendiri: batas
            // panjang, ikon, dan tombol hapusnya sudah diurus di sana.
            KotakCari(
              controller: _kendali,
              petunjuk: widget.petunjuk,
              onUbah: (v) => setState(() => _cari = v),
              padding: const EdgeInsets.only(bottom: 8),
            ),
            Expanded(
              child: cocok.isEmpty
                  ? Center(
                      child: Text(
                        'Tidak ada yang cocok dengan "${_cari.trim()}".',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: KaataTheme.mutedOf(context)),
                      ),
                    )
                  : ListView.builder(
                      itemCount: cocok.length,
                      itemBuilder: (_, i) {
                        final b = cocok[i];
                        final ini = b == widget.terpilih;
                        return ListTile(
                          dense: true,
                          title: Text(b),
                          subtitle: () {
                            final k = widget.keterangan?.call(b);
                            return (k == null || k.isEmpty) ? null : Text(k);
                          }(),
                          trailing: ini
                              ? Icon(Icons.check,
                                  color: KaataTheme.brandOf(context))
                              : null,
                          onTap: () => Navigator.pop(context, b),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
      // Hanya "Batal": memilih terjadi dengan mengetuk barisnya, jadi
      // tombol "Pilih" di bawah tidak punya pekerjaan.
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Batal'),
        ),
      ],
      actionsAlignment: MainAxisAlignment.center,
    );
  }
}
