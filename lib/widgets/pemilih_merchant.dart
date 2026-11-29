import 'package:flutter/material.dart';

import '../models/restaurant.dart';
import '../theme.dart';
import '../utils/lebar_web.dart';
import 'kotak_cari.dart';
import 'required_label.dart';

/// Kolom pemilih merchant yang bisa DICARI.
///
/// ── Kenapa bukan dropdown biasa ──────────────────────────────────────
///
/// Dropdown menampilkan seluruh merchant sebagai satu gulungan panjang.
/// Dengan belasan merchant itu masih bisa dibaca; dengan ratusan — yang
/// memang jadi tujuan KaataGo — menemukan satu nama berarti menggulir
/// melewati semuanya, tanpa satu pun cara mempersempitnya.
///
/// Bentuknya tetap seperti kolom isian lain di formulirnya: label yang
/// sama, garis yang sama, tanda wajib yang sama. Yang berbeda cuma apa
/// yang terjadi saat diketuk.
class PemilihMerchant extends StatelessWidget {
  final String label;
  final List<Restaurant> pilihan;
  final String? terpilih;
  final ValueChanged<String?>? onPilih;

  const PemilihMerchant({
    super.key,
    required this.label,
    required this.pilihan,
    required this.terpilih,
    required this.onPilih,
  });

  String? _namaTerpilih() {
    for (final r in pilihan) {
      if (r.id == terpilih) return r.name;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final nama = _namaTerpilih();
    final muted = KaataTheme.mutedOf(context);
    final mati = onPilih == null;

    return InkWell(
      borderRadius: BorderRadius.circular(6),
      onTap: mati
          ? null
          : () async {
              final hasil = await _pilih(context);
              if (hasil != null) onPilih!(hasil);
            },
      child: InputDecorator(
        decoration: InputDecoration(
          label: requiredLabel(label),
          // Tanda kosongnya dibiarkan ke validator formulirnya, sama
          // seperti kolom lain — bukan pesan sendiri yang berbunyi
          // berbeda untuk hal yang sama.
          enabled: !mati,
        ),
        isEmpty: nama == null,
        child: Row(
          children: [
            Expanded(
              child: Text(
                nama ?? '',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            Icon(Icons.arrow_drop_down, color: mati ? muted : null),
          ],
        ),
      ),
    );
  }

  Future<String?> _pilih(BuildContext context) => showDialog<String>(
        context: context,
        // Dialognya dibuka di navigator yang SAMA dengan yang
        // menutupnya. Lihat catatan di dialog_di_navigator_test.dart.
        useRootNavigator: false,
        builder: (_) => _DialogPilihMerchant(
          pilihan: pilihan,
          terpilih: terpilih,
        ),
      );
}

class _DialogPilihMerchant extends StatefulWidget {
  final List<Restaurant> pilihan;
  final String? terpilih;

  const _DialogPilihMerchant({required this.pilihan, required this.terpilih});

  @override
  State<_DialogPilihMerchant> createState() => _DialogPilihMerchantState();
}

class _DialogPilihMerchantState extends State<_DialogPilihMerchant> {
  final _cari = TextEditingController();
  String _kata = '';

  @override
  void dispose() {
    _cari.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cocok = [
      for (final r in widget.pilihan)
        if (cocokCari(_kata, [r.name, r.id])) r,
    ];

    return Dialog(
      insetPadding: insetDialogWeb(context),
      child: SizedBox(
        width: 420,
        // Tingginya dipatok supaya kotak carinya tidak ikut bergerak
        // saat daftarnya menyusut: kolom yang berpindah tempat di
        // tengah pengetikan membuat orang kehilangan tempat menulis.
        height: 460,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 4),
              child: Row(
                children: [
                  const Expanded(
                    child: Text('Pilih Merchant',
                        style: TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 16)),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, size: 20),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),
            KotakCari(
              controller: _cari,
              petunjuk: 'Cari nama merchant',
              onUbah: (v) => setState(() => _kata = v),
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 10),
            ),
            Expanded(
              child: cocok.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          'Tidak ada merchant bernama "${_cari.text.trim()}".',
                          textAlign: TextAlign.center,
                          style:
                              TextStyle(color: KaataTheme.mutedOf(context)),
                        ),
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.only(bottom: 12),
                      itemCount: cocok.length,
                      itemBuilder: (context, i) {
                        final r = cocok[i];
                        final ini = r.id == widget.terpilih;
                        return ListTile(
                          leading: Icon(
                            ini
                                ? Icons.radio_button_checked
                                : Icons.storefront_outlined,
                            color: ini ? KaataTheme.brandOf(context) : null,
                          ),
                          title: Text(r.name),
                          selected: ini,
                          onTap: () => Navigator.pop(context, r.id),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
