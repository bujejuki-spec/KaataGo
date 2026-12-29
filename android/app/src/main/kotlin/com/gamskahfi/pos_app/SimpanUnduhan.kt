package com.gamskahfi.pos_app

import android.content.ContentValues
import android.content.Context
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import java.io.File

/// Menaruh berkas jadi langsung di folder Download milik HP.
///
/// ── Kenapa bukan lembar bagikan ──────────────────────────────────────
///
/// Laporan yang diekspor kasir hampir selalu berakhir di tempat yang
/// sama: folder Download, dibuka lagi lewat aplikasi Berkas. Lembar
/// bagikan menambah satu langkah memilih tujuan untuk keputusan yang
/// sudah diketahui, dan di sebagian HP ia menaruh berkasnya di folder
/// yang tidak pernah ditemukan lagi.
///
/// ── Kenapa MediaStore, bukan menulis path sendiri ────────────────────
///
/// Sejak Android 10 aplikasi tidak lagi boleh menulis ke folder umum
/// dengan path biasa — itu "scoped storage". MediaStore menyediakan
/// jalannya tanpa izin penyimpanan sama sekali: aplikasi menyerahkan
/// isinya, sistem yang menaruh dan mencatatkannya, dan berkasnya
/// langsung terlihat di aplikasi Berkas.
///
/// Di Android 9 ke bawah MediaStore belum punya koleksi Downloads, jadi
/// di sana ia menulis path biasa — dan untuk itulah izin
/// WRITE_EXTERNAL_STORAGE di manifest dibatasi maxSdkVersion 29.
object SimpanUnduhan {

    /// Memulangkan nama berkas yang benar-benar dipakai, atau
    /// melemparkan galat kalau sistemnya menolak.
    ///
    /// Namanya bisa berbeda dari yang diminta: Android menambahkan
    /// "(1)" sendiri daripada menimpa berkas yang sudah ada. Nama itu
    /// yang disebutkan ke orangnya, bukan nama yang diminta, supaya
    /// yang dicarinya di folder Download memang ada.
    fun tulis(context: Context, nama: String, tipe: String, isi: ByteArray): String {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val nilai = ContentValues().apply {
                put(MediaStore.Downloads.DISPLAY_NAME, nama)
                put(MediaStore.Downloads.MIME_TYPE, tipe)
                put(MediaStore.Downloads.IS_PENDING, 1)
            }
            val resolver = context.contentResolver
            val uri = resolver.insert(
                MediaStore.Downloads.EXTERNAL_CONTENT_URI, nilai)
                ?: throw IllegalStateException(
                    "Android menolak membuat berkas di folder Download.")

            try {
                resolver.openOutputStream(uri)?.use { it.write(isi) }
                    ?: throw IllegalStateException(
                        "Berkasnya dibuat tapi tidak bisa ditulis.")
            } catch (e: Exception) {
                // Baris yang tertinggal sebagai IS_PENDING tidak pernah
                // terlihat di aplikasi Berkas dan tidak pernah hilang
                // sendiri — berkas hantu yang memakan ruang.
                resolver.delete(uri, null, null)
                throw e
            }

            resolver.update(uri, ContentValues().apply {
                put(MediaStore.Downloads.IS_PENDING, 0)
            }, null, null)

            return resolver.query(uri,
                arrayOf(MediaStore.Downloads.DISPLAY_NAME),
                null, null, null)?.use { kursor ->
                    if (kursor.moveToFirst()) kursor.getString(0) else nama
                } ?: nama
        }

        val folder = Environment.getExternalStoragePublicDirectory(
            Environment.DIRECTORY_DOWNLOADS)
        folder.mkdirs()

        // Dinamai sendiri di sini: di jalur lama tidak ada yang
        // mengurus tabrakan nama, dan menimpa laporan bulan lalu tanpa
        // bertanya adalah kehilangan data yang tidak terlihat.
        var berkas = File(folder, nama)
        if (berkas.exists()) {
            val titik = nama.lastIndexOf('.')
            val dasar = if (titik > 0) nama.substring(0, titik) else nama
            val ekor = if (titik > 0) nama.substring(titik) else ""
            var n = 1
            while (berkas.exists()) {
                berkas = File(folder, "$dasar ($n)$ekor")
                n++
            }
        }
        berkas.writeBytes(isi)
        return berkas.name
    }
}
