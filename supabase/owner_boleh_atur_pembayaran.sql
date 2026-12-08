-- KaataGo — owner boleh mengatur metode pembayaran restonya sendiri.
--
-- Aman diulang.
--
-- ── Yang dilaporkan ──────────────────────────────────────────────────
--
-- Owner menyalakan "Transfer" di Pengaturan Pembayaran, dan dijawab
-- "Akun ini tidak punya akses ke data tersebut."
--
-- ── Sebabnya ─────────────────────────────────────────────────────────
--
-- Kebijakan tulis tabel `settings` menyebut dua peran: admin dan
-- finance. `owner` tidak termasuk — padahal ia peran tertinggi di
-- restonya, peran yang paling banyak dipakai, dan satu-satunya yang
-- pasti ada di tiap merchant. Merchant yang belum mengangkat admin
-- tidak punya SATU PUN akun yang boleh mengubah cara restonya dibayar.
--
-- Pesan galatnya benar dan menyesatkan sekaligus: aksesnya memang
-- tidak ada, tapi yang kurang bukan hak akunnya, melainkan satu kata
-- di kebijakannya.
--
-- ── Yang TIDAK diperbaiki di sini ────────────────────────────────────
--
-- Ada 22 kebijakan tulis di 12 tabel lain yang juga melewatkan owner.
-- Sebagiannya mungkin memang disengaja — "finance review" untuk setoran
-- kas, misalnya, memisahkan yang menyetor dari yang memeriksa, dan
-- memasukkan owner ke sana menghapus pemisahan itu.
--
-- Jadi yang dibuka di sini cuma yang jelas: pengaturan restonya
-- sendiri. Sisanya keputusan yang bukan milik berkas ini.

alter policy "settings: admin or finance insert"
  on settings
  with check (
    is_resto_employee(resto_id, array['owner', 'admin', 'finance'])
  );

alter policy "settings: admin or finance update"
  on settings
  using (
    is_resto_employee(resto_id, array['owner', 'admin', 'finance'])
  )
  with check (
    is_resto_employee(resto_id, array['owner', 'admin', 'finance'])
  );

-- Pembuktian: ketiganya harus menyebut owner.
select policyname, cmd,
       (coalesce(qual, '') || coalesce(with_check, '')) like '%owner%'
         as owner_boleh
  from pg_policies
 where tablename = 'settings'
 order by cmd;
