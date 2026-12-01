# Bundel yang sudah dipensiunkan

Berkas di sini adalah gabungan migrasi dari rilis-rilis lama. Semuanya
**sudah pernah dijalankan** dan tidak boleh dijalankan lagi.

Alasannya bukan sekadar mubazir. Tiap bundel memuat salinan fungsi
seperti keadaannya saat bundel itu dibuat — dan beberapa di antaranya
sudah diganti berkas migrasi yang lebih baru. Menjalankan ulang salah
satunya **mengembalikan fungsi itu ke versi lama**, tanpa satu pun galat:
`GABUNGAN-GAMBAR-BASE64.sql`, misalnya, membawa `_menu_semua` versi
sebelum Total Saldo, Transfer Saldo Cash, dan Pengeluaran dikenal — dan
menjalankannya membuat paket Basic berhenti menutup ketiganya.

Yang dipakai sekarang satu saja: `supabase/JALANKAN-INI.sql`, yang
dirakit `scripts/gabung_sql.sh` dari berkas aslinya setiap kali ada
migrasi baru.

Disimpan, bukan dihapus: ia catatan apa yang pernah dijalankan di basis
data produksi, dan itu satu-satunya cara menjelaskan keadaan yang
ditemukan di sana nanti.
