import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/category_provider.dart';
import '../utils/akses_menu.dart';
import '../widgets/dialog_actions.dart';
import '../utils/pesan_galat.dart';
import '../utils/field_rules.dart';
import '../widgets/responsive.dart';
import '../widgets/required_label.dart';

/// Tab content (inside Kelola Produk) for managing the list of product
/// categories — added/deleted here, then picked from a dropdown on the
/// product form instead of free-typed each time.
class CategoryManagementScreen extends StatelessWidget {
  const CategoryManagementScreen({super.key});

  Future<void> _addCategory(BuildContext context) async {
    final controller = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      // Dialognya dibuka di navigator yang SAMA dengan yang
      // menutupnya. Lihat catatan di dialog_di_navigator_test.dart.
      useRootNavigator: false,
      builder: (_) => AlertDialog(
        title: const Text('Tambah Kategori'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: InputDecoration(label: requiredLabel('Nama Kategori')),
          inputFormatters: nameFormatters,
          textCapitalization: TextCapitalization.words,
        ),
        actionsAlignment: MainAxisAlignment.center,
        actions: [
          DialogActions(
            confirmLabel: 'Tambah',
            onConfirm: () {
              final value = controller.text.trim();
              Navigator.pop(context, value.isEmpty ? null : value);
            },
            onCancel: () => Navigator.pop(context),
          ),
        ],
      ),
    );
    if (name == null || !context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await context.read<CategoryProvider>().addCategory(name);
      // Keberhasilan ikut bersuara.
      //
      // Sebelumnya hanya kegagalan yang bersuara — kembar dan galat
      // keduanya memunculkan snackbar, sedangkan berhasil diam. Di
      // layar yang dibuka dari form produk, orang menambah kategori
      // lalu kembali tanpa pernah diberi tahu bahwa ia tersimpan.
      messenger.showSnackBar(
        SnackBar(content: Text('Kategori "$name" ditambahkan')),
      );
    } on KategoriKembar {
      // Satu-satunya penolakan yang kalimatnya menyebut sebabnya.
      // Lihat catatan di KategoriKembar.
      messenger.showSnackBar(
        const SnackBar(content: Text(KategoriKembar.pesan)),
      );
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(pesanGalat(e))));
    }
  }

  @override
  Widget build(BuildContext context) {
    return berdasarkanAkses(
        context,
        'Kategori',
        Scaffold(
          body: Consumer<CategoryProvider>(
            builder: (context, provider, _) {
              final categories = provider.categories;
              if (categories.isEmpty) {
                return const Center(
                  child: Text(
                      'Belum ada kategori.\nTambah dulu lewat tombol +.',
                      textAlign: TextAlign.center),
                );
              }
              // Kartu, sama seperti tab Level di sebelahnya.
              //
              // Ketiganya — Produk, Kategori, Level — adalah daftar yang
              // isinya dikelola dengan cara yang sama, dan sampai sekarang
              // hanya Level yang terlihat begitu. Di layar lebar bedanya
              // makin kentara: baris polos membentang dari tepi ke tepi
              // tanpa apa pun yang menandai di mana satu item berakhir.
              return ResponsiveCenter(
                child: ListView.builder(
                  padding:
                      const EdgeInsets.fromLTRB(16, 12, 16, kFabSafeBottom),
                  itemCount: categories.length,
                  itemBuilder: (context, index) {
                    final c = categories[index];
                    return Card(
                      margin: const EdgeInsets.only(bottom: 10),
                      child: ListTile(
                        title: Text(c.name,
                            style:
                                const TextStyle(fontWeight: FontWeight.w600)),
                        trailing: IconButton(
                          icon: const Icon(Icons.delete_outline),
                          onPressed: () async {
                            // Diperiksa SEBELUM dialognya muncul.
                            // Menanyakan "yakin hapus?" lalu menolak
                            // sesudah dijawab ya membuat orang mengira
                            // jawabannya yang salah, bukan permintaannya
                            // yang memang tidak bisa dipenuhi.
                            final dipakai =
                                await provider.produkPakaiKategori(c.name);
                            if (!context.mounted) return;
                            if (dipakai > 0) {
                              await showDialog<void>(
                                context: context,
                                useRootNavigator: false,
                                builder: (_) => AlertDialog(
                                  title: const Text('Kategori masih dipakai'),
                                  content: Text(
                                      '"${c.name}" dipakai $dipakai produk. '
                                      'Pindahkan produk itu ke kategori lain '
                                      'dulu, baru kategori ini bisa dihapus.'),
                                  actions: [
                                    TextButton(
                                      onPressed: () => Navigator.pop(context),
                                      child: const Text('Mengerti'),
                                    ),
                                  ],
                                  actionsAlignment: MainAxisAlignment.center,
                                ),
                              );
                              return;
                            }
                            final confirm = await showDialog<bool>(
                              context: context,
                              // Dialognya dibuka di navigator yang SAMA dengan yang
                              // menutupnya. Lihat catatan di dialog_di_navigator_test.dart.
                              useRootNavigator: false,
                              builder: (_) => AlertDialog(
                                title: const Text('Hapus kategori?'),
                                content: Text(
                                    'Hapus "${c.name}"? Tidak ada produk yang memakainya.'),
                                actions: [
                                  DialogActions(
                                    confirmLabel: 'Hapus',
                                    destructive: true,
                                    onConfirm: () =>
                                        Navigator.pop(context, true),
                                  ),
                                ],
                                actionsAlignment: MainAxisAlignment.center,
                              ),
                            );
                            if (confirm == true) {
                              try {
                                await provider.deleteCategory(c.id);
                              } catch (e) {
                                if (!context.mounted) return;
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(content: Text(pesanGalat(e))),
                                );
                              }
                            }
                          },
                        ),
                      ),
                    );
                  },
                ),
              );
            },
          ),
          floatingActionButton: !bolehUbahDiSini(context)
              ? null
              : FloatingActionButton(
                  onPressed: () => _addCategory(context),
                  child: const Icon(Icons.add),
                ),
        ));
  }
}
