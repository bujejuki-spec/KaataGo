-- KaataGo — Transfer Saldo Cash: memindahkan uang tunai ke non-tunai.
--
-- Aman diulang.
--
-- ── Kenapa tabel sendiri ─────────────────────────────────────────────
--
-- Uang yang disetor ke rekening bukan pemasukan dan bukan pengeluaran:
-- jumlah uang merchant tidak berubah sepeser pun, cuma tempatnya yang
-- pindah. Mencatatnya sebagai pengeluaran akan membuat total saldonya
-- turun untuk uang yang masih utuh; mencatatnya sebagai pemasukan di
-- sisi bank akan membuatnya naik dua kali.
--
-- Jadi ia dicatat apa adanya — sebagai perpindahan — dan Total Saldo
-- mengurangkannya dari kantong tunai lalu menambahkannya ke kantong
-- non-tunai.
--
-- ── Tanpa persetujuan ────────────────────────────────────────────────
--
-- Tidak ada alur pengajuan di sini: yang memindahkan uang perusahaan
-- memang yang berwenang atasnya. Yang dijaga jejaknya — tiap baris
-- menyebut siapa yang memindahkan dan kapan, dan itu tidak bisa diubah
-- sesudahnya.

begin;

create table if not exists cash_transfers (
  id uuid primary key default gen_random_uuid(),
  resto_id uuid not null references restaurants(id),
  amount integer not null check (amount > 0),

  -- Bukti transfernya OPSIONAL.
  --
  -- Disimpan base64 di barisnya, sama seperti nota pengeluaran dan
  -- bukti setoran — tidak ada bucket baru yang perlu disiapkan dan
  -- dijaga izinnya.
  --
  -- Mewajibkannya berarti pemindahan yang buktinya belum sempat
  -- difoto tidak tercatat sama sekali, dan yang tidak tercatat
  -- membuat saldo tunai terlihat lebih besar daripada isi laci.
  proof_base64 text,

  note text,

  -- Email yang memindahkan. Bukan user_id: yang membaca riwayatnya
  -- mencari orang, dan email adalah yang mereka kenali.
  created_by text not null,
  created_at timestamptz not null default now()
);

create index if not exists cash_transfers_resto_waktu_idx
  on cash_transfers (resto_id, created_at desc);

alter table cash_transfers enable row level security;

-- Yang memegang uangnya yang memindahkannya.
drop policy if exists "cash_transfers: staff read" on cash_transfers;
create policy "cash_transfers: staff read" on cash_transfers
  for select using (
    is_resto_employee(resto_id, array['owner', 'admin', 'finance', 'kasir']));

drop policy if exists "cash_transfers: staff insert" on cash_transfers;
create policy "cash_transfers: staff insert" on cash_transfers
  for insert with check (
    is_resto_employee(resto_id, array['owner', 'admin', 'finance', 'kasir']));

-- Menghapus perpindahan mengubah kedua saldo sekaligus, jadi hanya
-- yang bertanggung jawab atas keduanya yang boleh.
drop policy if exists "cash_transfers: finance delete" on cash_transfers;
create policy "cash_transfers: finance delete" on cash_transfers
  for delete using (
    is_resto_employee(resto_id, array['owner', 'admin', 'finance']));

commit;
