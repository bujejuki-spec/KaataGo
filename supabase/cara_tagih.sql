-- KaataGo — cara penagihan biaya aplikasi: boleh lebih dari satu.
--
-- Dulu satu nilai di payment_method: 'va' ATAU 'transfer'. Masalahnya
-- bukan di KaataGo Admin, melainkan di sisi merchant — tombol minta VA
-- di sana hanya memeriksa nominalnya, sama sekali tidak melihat setelan
-- admin. Jadi merchant yang disetel 'transfer' tetap melihat kedua
-- cara, dan setelan itu praktis tidak berpengaruh.
--
-- Sekarang daftar, dan sisi merchant menampilkan persis isinya.
--
-- Jalankan sekali:
--   supabase db query --linked -f supabase/cara_tagih.sql

begin;

alter table resto_billing
  add column if not exists cara_tagih text[] not null default array['va'];

-- Diisi dari payment_method yang lama, bukan dibiarkan memakai bawaan.
--
-- Merchant yang selama ini disetel 'transfer' tidak boleh tiba-tiba
-- ditagih lewat VA hanya karena kolomnya berganti bentuk — dan
-- sebaliknya. Hanya baris yang belum pernah disentuh yang diisi.
update resto_billing
set cara_tagih = case
      when payment_method = 'transfer' then array['transfer']
      else array['va']
    end
where cara_tagih = array['va']
  and payment_method is distinct from 'va';

-- Dua penjaga, dan yang pertama yang paling penting.
--
-- Daftar KOSONG berarti merchant punya tagihan tanpa satu pun cara
-- membayarnya: jatuh temponya tetap berjalan, dendanya tetap jalan, dan
-- tidak ada satu pun tombol di layarnya. Itu keadaan yang tidak boleh
-- bisa disimpan, bukan sekadar yang dihindari layar.
do $$
begin
  if not exists (
    select 1 from pg_constraint where conname = 'resto_billing_cara_tagih_tidak_kosong'
  ) then
    alter table resto_billing add constraint resto_billing_cara_tagih_tidak_kosong
      -- cardinality, BUKAN array_length.
      --
      -- array_length(x, 1) mengembalikan NULL untuk array kosong, dan
      -- CHECK yang berbunyi NULL dianggap LOLOS. Penjaga ini sempat
      -- ditulis begitu dan tidak menolak apa pun — ketahuan hanya
      -- karena dicoba sungguhan ke database, bukan dibaca ulang.
      check (cardinality(cara_tagih) >= 1);
  end if;

  if not exists (
    select 1 from pg_constraint where conname = 'resto_billing_cara_tagih_sah'
  ) then
    alter table resto_billing add constraint resto_billing_cara_tagih_sah
      check (cara_tagih <@ array['va', 'transfer']);
  end if;
end $$;

comment on column resto_billing.cara_tagih is
  'Cara bayar biaya aplikasi yang ditampilkan ke merchant: va, transfer, '
  'atau keduanya. Minimal satu.';

-- payment_method TIDAK dibuang.
--
-- Ia masih dibaca kode lama sampai semua pemakainya berpindah, dan
-- membuang kolom yang masih dibaca berarti galat yang muncul di layar
-- merchant, bukan di sini.

commit;
