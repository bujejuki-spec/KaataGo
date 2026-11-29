#!/usr/bin/env python3
"""Merakit DDL KaataGo untuk Postgres biasa (Aiven), dari berkas migrasi.

Yang dihasilkan HANYA strukturnya: tabel, kolom, batasan, indeks. Yang
dibuang: kebijakan RLS, fungsi, pemicu, hak akses — semuanya bergantung
pada skema `auth` dan `storage` milik Supabase, yang tidak ada di
Postgres biasa. Dipaksa ikut, berkasnya berhenti di baris pertama yang
menyebut auth.jwt().

Dipisah jadi skrip, bukan ditempel sebagai hasil jadi: berkas migrasinya
masih bertambah, dan DDL yang disalin sekali akan diam-diam berbeda dari
skemanya pada perubahan berikutnya. Jalankan lagi, bukan sunting
hasilnya.

Pakai:
    python3 scripts/ddl_aiven.py > supabase/DDL-AIVEN.sql
"""

import os
import re
import sys

AKAR = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..')
DIR = os.path.join(AKAR, 'supabase')

# Berkas dasar, sebelum bundel migrasi yang tertunda. Urutannya mengikuti
# ketergantungan yang terbaca dari isinya.
AWAL = [
    'schema.sql', 'categories.sql', 'functions.sql', 'order_type.sql',
    'table_number_text.sql', 'order_customer_name.sql',
    'order_cashier_name.sql', 'orders_gl_code.sql', 'restaurant_phone.sql',
    'restaurant_logo.sql', 'restaurant_category.sql', 'restaurant_active.sql',
    'tax_and_service.sql', 'employee_name_nip.sql', 'super_admin.sql',
    'owner_multi_resto.sql', 'finance.sql', 'peran_hr.sql',
    'product_photo_desc.sql', 'product_level_groups.sql', 'gl_journal.sql',
    'petty_cash.sql', 'petty_cash_journal.sql', 'expense_gl_accounts.sql',
    'expense_receipt.sql', 'cash_deposit.sql', 'kitchen_checklist.sql',
    'claim_guest_orders.sql', 'mark_order_paid.sql',
    'customer_browse_resto.sql', 'settings_finance_access.sql',
    'kasir_balance_access.sql', 'tax_rates_finance.sql',
    'journal_integrity.sql', 'rls_hardening.sql',
]

# Yang datang sesudah bundel.
AKHIR = [
    'uam_paket.sql', 'transfer_saldo_cash.sql', 'employee_jejak_audit.sql',
    'menu_paket_segar.sql', 'resto_uuid_employee_resto.sql',
]

# Tidak pernah ikut: bundel gabungan (salinan berkas satuan — ikut
# dimuat berarti tiap tabel dibuat dua kali), operasi data, dan pg_cron
# yang tidak ada di Postgres biasa.
LEWATI = {'JALANKAN-INI.sql', 'seed_awal.sql', 'seed_products.sql',
          'backfill_journal.sql', 'diagnosa_saldo_perusahaan.sql',
          'rejournal.sql', 'cron.sql'}


def urutan():
    """Daftar berkas, urut sesuai ketergantungannya."""
    teks = open(os.path.join(AKAR, 'scripts/gabung_sql.sh')).read()
    m = re.search(r'FILES=\((.*?)\n\)', teks, re.S)
    bundel = [x.strip() for x in m.group(1).split()
              if x.strip() and not x.startswith('#')]

    hasil = []
    for f in AWAL + bundel + AKHIR:
        if f in hasil or f in LEWATI:
            continue
        if os.path.exists(os.path.join(DIR, f)):
            hasil.append(f)
    return hasil


def tanpa_komentar(teks):
    """Membuang komentar -- , tapi tidak yang ada di dalam literal teks.

    Dibuang SEBELUM dipecah per pernyataan, bukan sesudah. Komentar yang
    memuat titik koma — dan di berkas ini banyak, karena penjelasannya
    kalimat utuh — membelah pernyataan di tengah komentarnya, lalu
    prosanya menempel ke pernyataan berikutnya dan membuat pernyataan
    itu tidak lagi dikenali sebagai DDL. Dua tabel sempat hilang begitu
    saja karena ini.
    """
    keluar, i, n = [], 0, len(teks)
    kutip = None  # "'" di dalam literal, atau penanda $$
    while i < n:
        c = teks[i]
        if kutip is None:
            m = re.match(r'\$[A-Za-z_]*\$', teks[i:])
            if m:
                kutip = m.group(0)
                keluar.append(kutip)
                i += len(kutip)
                continue
            if c == "'":
                kutip = "'"
            elif teks.startswith('--', i):
                j = teks.find('\n', i)
                i = n if j < 0 else j
                continue
        elif kutip == "'":
            if c == "'":
                kutip = None
        elif teks.startswith(kutip, i):
            keluar.append(kutip)
            i += len(kutip)
            kutip = None
            continue
        keluar.append(c)
        i += 1
    return ''.join(keluar)


def pernyataan(teks):
    """Memecah SQL jadi pernyataan, menghormati blok $$…$$.

    Dipecah dengan str.split(';') begitu saja, badan fungsi plpgsql —
    yang penuh titik koma — terbelah jadi puluhan potongan tak berarti,
    dan potongan itulah yang lolos ke keluarannya.
    """
    keluar, kini, i, n = [], [], 0, len(teks)
    penanda = None
    while i < n:
        if penanda is None:
            m = re.match(r'\$[A-Za-z_]*\$', teks[i:])
            if m:
                penanda = m.group(0)
                kini.append(penanda)
                i += len(penanda)
                continue
            if teks[i] == ';':
                keluar.append(''.join(kini))
                kini = []
                i += 1
                continue
        elif teks.startswith(penanda, i):
            kini.append(penanda)
            i += len(penanda)
            penanda = None
            continue
        kini.append(teks[i])
        i += 1
    if ''.join(kini).strip():
        keluar.append(''.join(kini))
    return keluar


# Yang diambil: pernyataan yang benar-benar membentuk tabel.
AMBIL = re.compile(
    r'^\s*(create\s+table|alter\s+table|create\s+(unique\s+)?index|'
    r'create\s+extension|comment\s+on)\b', re.I)

# Yang dibuang walau bentuknya cocok di atas.
BUANG = re.compile(
    r'\b(enable\s+row\s+level\s+security|disable\s+row\s+level\s+security|'
    r'owner\s+to|replica\s+identity)\b', re.I)

# Supabase-saja: menyebut skema yang tidak ada di Postgres biasa.
SUPABASE = re.compile(r'\b(auth|storage|realtime|graphql|vault|cron|net)\.',
                      re.I)


def bersih(p):
    """Merapikan baris kosong berlebih; komentarnya sudah dibuang."""
    return re.sub(r'\n{3,}', '\n\n', p).strip()


def main():
    files = urutan()
    diambil, ditolak = [], 0
    tabel = set()

    for f in files:
        isi = tanpa_komentar(open(os.path.join(DIR, f)).read())
        for p in pernyataan(isi):
            inti = bersih(p)
            if not inti:
                continue
            if not AMBIL.match(inti):
                continue
            if BUANG.search(inti) or SUPABASE.search(inti):
                ditolak += 1
                continue
            # do $$ … $$ yang kebetulan diawali kata kunci di atas tidak
            # pernah cocok, karena ia diawali "do".
            diambil.append((f, p.strip()))
            m = re.search(r'create\s+table(?:\s+if\s+not\s+exists)?\s+(\w+)',
                          inti, re.I)
            if m:
                tabel.add(m.group(1).lower())

    out = sys.stdout
    out.write(KEPALA.format(tabel=len(tabel), pernyataan=len(diambil),
                            berkas=len(files), ditolak=ditolak))
    asal = None
    for f, p in diambil:
        if f != asal:
            out.write('\n\n-- ── %s %s\n' % (f, '─' * max(0, 66 - len(f))))
            asal = f
        out.write('\n%s;\n' % p)
    out.write('\n')
    print('\n-- Tabel: %d · Pernyataan: %d · Berkas: %d · Dilewati: %d'
          % (len(tabel), len(diambil), len(files), ditolak), file=sys.stderr)


KEPALA = '''-- KaataGo — DDL untuk PostgreSQL biasa (Aiven).
--
-- DIHASILKAN OLEH scripts/ddl_aiven.py — jangan disunting di sini.
-- Suntingannya akan hilang saat berkas ini dibuat ulang; sunting berkas
-- aslinya di supabase/ lalu jalankan skripnya lagi.
--
-- Isinya HANYA struktur: {tabel} tabel berikut kolom, batasan, dan
-- indeksnya — {pernyataan} pernyataan dari {berkas} berkas migrasi.
--
-- ⚠️  YANG TIDAK IKUT, dan kenapa.
--
-- {ditolak} pernyataan dibuang karena menyebut skema yang hanya ada di
-- Supabase: `auth`, `storage`, `realtime`, `net`, `cron`. Yang terbuang
-- itu seluruh kebijakan RLS, fungsi, dan pemicunya.
--
-- Artinya di Aiven, basis data ini TIDAK menegakkan siapa boleh membaca
-- apa. Di Supabase, RLS-lah satu-satunya yang menahan satu merchant
-- membaca data merchant lain — aplikasinya bicara langsung ke database
-- lewat PostgREST, tanpa server di tengah. Dipindahkan apa adanya ke
-- sini, siapa pun yang memegang kredensialnya membaca semuanya.
--
-- Jadi sebelum dipakai sungguhan, salah satu harus ada:
--
--   a. Server di tengah yang memegang kredensial database dan memutuskan
--      sendiri siapa boleh apa — aplikasinya tidak lagi menyentuh
--      database langsung; atau
--
--   b. RLS ditulis ulang di sini dengan sumber identitas yang baru,
--      menggantikan auth.jwt() dengan apa pun yang dipakai penggantinya.
--
-- Pemicu, fungsi RPC, dan penyemaian otomatis (level menu, akun GL,
-- baris langganan saat merchant dibuat) juga ikut hilang. Ketiganya
-- dipanggil aplikasi lewat RPC; tanpa itu, merchant baru lahir kosong
-- dan tidak ada galat yang menyebutkannya.
--
-- Urutan pernyataannya mengikuti urutan migrasinya, jadi tabel yang
-- diacu selalu dibuat lebih dulu daripada yang mengacu.

'''

if __name__ == '__main__':
    main()
