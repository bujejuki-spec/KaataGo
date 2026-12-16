import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:permission_handler/permission_handler.dart';

import '../widgets/app_toast.dart';
import '../widgets/dialog_actions.dart';
import 'pesan_galat.dart';

/// Asks where the photo should come from, then returns it.
///
/// Both places that attach proof to a money movement — nota pengeluaran
/// and bukti setoran — want exactly this: camera first because the paper
/// is usually right there, gallery for a transfer receipt already saved
/// on the phone.
///
/// Sized at 900px/70%: big enough that printed numbers stay readable,
/// small enough that the base64 blob doesn't bloat the row it's stored
/// in. Product photos use the same approach at a smaller size, since
/// those never need to be legible as text.
///
/// Returns null when the sheet is dismissed, the picker is cancelled, or
/// camera permission is refused — every one of those is the user saying
/// "not now", so the caller just carries on without a photo.
///
/// Mengembalikan BYTE, bukan `File`.
///
/// `File` datang dari `dart:io`, dan di konsol web ia cuma tempelan yang
/// melempar galat begitu disentuh: `picked.path` di sana bukan jalur
/// berkas melainkan alamat blob. Akibatnya melampirkan bukti setoran,
/// nota, banner, atau foto pengaduan tidak pernah bisa dilakukan dari
/// peramban — dan tidak ada pesan yang menjelaskannya.
///
/// Byte tidak punya masalah itu di mana pun, dan semua pemakainya toh
/// berakhir memanggil `readAsBytes()` sendiri.
Future<Uint8List?> pickProofPhoto(BuildContext context) async {
  final source = await showModalBottomSheet<ImageSource>(
    context: context,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (_) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 8),
          ListTile(
            leading: const Icon(Icons.photo_camera_outlined),
            title: const Text('Ambil Foto'),
            onTap: () => Navigator.pop(context, ImageSource.camera),
          ),
          ListTile(
            leading: const Icon(Icons.photo_library_outlined),
            title: const Text('Pilih dari Galeri'),
            onTap: () => Navigator.pop(context, ImageSource.gallery),
          ),
          const SizedBox(height: 8),
        ],
      ),
    ),
  );
  if (source == null || !context.mounted) return null;

  // mobile_scanner declares android.permission.CAMERA, which makes
  // Android refuse the capture intent outright unless it's been granted
  // — and image_picker never asks for it. Finance and Kasir have no
  // reason to have opened the QR scanner that would have.
  //
  // Dilewati di web: izin kamera di peramban diminta peramban itu
  // sendiri saat kameranya benar-benar dibuka, dan permission_handler
  // tidak punya jawaban untuk platform ini.
  if (source == ImageSource.camera && !kIsWeb) {
    final status = await Permission.camera.request();
    if (!context.mounted) return null;
    if (!status.isGranted) {
      if (status.isPermanentlyDenied) {
        // Dialog, bukan pesan singkat: izin yang diblokir permanen hanya
        // bisa dipulihkan lewat Setelan, jadi tombol pintasnya harus
        // tetap ada — dan pemilih ini dipanggil dari dalam dialog, di
        // mana pesan singkat berisi tombol akan tertutup.
        await showDialog<void>(
          context: context,
          // Dialognya dibuka di navigator yang SAMA dengan yang
          // menutupnya. Lihat catatan di dialog_di_navigator_test.dart.
          useRootNavigator: false,
          builder: (dialogContext) => AlertDialog(
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            icon: const Icon(Icons.no_photography_outlined,
                size: 38, color: Colors.orange),
            title: const Text('Izin Kamera Diblokir'),
            content: const Text(
              'Aktifkan izin kamera lewat Setelan HP, atau pilih gambar dari '
              'galeri saja.',
              textAlign: TextAlign.center,
            ),
            actionsAlignment: MainAxisAlignment.center,
            actions: [
              DialogActions(
                confirmLabel: 'Buka Setelan',
                onConfirm: () {
                  Navigator.pop(dialogContext);
                  openAppSettings();
                },
                onCancel: () => Navigator.pop(dialogContext),
                cancelLabel: 'Nanti',
              ),
            ],
          ),
        );
      } else {
        showAppToast(context, 'Izin kamera ditolak. Pakai galeri saja.',
            isError: true);
      }
      return null;
    }
  }

  try {
    final picked = await ImagePicker().pickImage(
      source: source,
      maxWidth: 900,
      imageQuality: 70,
    );
    return picked == null ? null : await picked.readAsBytes();
  } catch (e) {
    if (!context.mounted) return null;
    showAppToast(context, 'Gagal mengambil gambar: ${pesanGalat(e)}',
        isError: true);
    return null;
  }
}
