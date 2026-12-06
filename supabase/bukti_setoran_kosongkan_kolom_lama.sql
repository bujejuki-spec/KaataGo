-- KaataGo — kosongkan `proof_base64` dan `receipt_proof` di cash_deposits.
--
-- JANGAN DIJALANKAN SEKARANG.
--
-- Prasyaratnya dua, dan keduanya harus benar:
--   1. `bukti_setoran_keluar_dari_cash_deposits.sql` sudah dijalankan.
--   2. Aplikasi yang membaca `BuktiSetoranRepository` sudah terpasang
--      di konsol web DAN di APK yang dipakai orang.
--
-- APK lama membaca `proof_base64` langsung dari barisnya. Mengosongkan
-- kolomnya sebelum APK-nya diganti membuat bukti setoran dan bukti
-- serah terima hilang dari layar Finance orang yang belum memperbarui —
-- dua hal yang dipakai untuk mempertanggungjawabkan uang tunai.
--
-- Di sinilah egressnya benar-benar turun. Langkah sebelumnya cuma
-- menyiapkan tempat.

begin;

-- Penjaga: menolak kalau tabel barunya belum menampung semuanya.
-- Tanpa ini, satu kesalahan urutan menghapus gambar yang belum
-- tersalin ke mana pun.
do $$
declare
  v_lama_bukti int;
  v_lama_terima int;
  v_baru_bukti int;
  v_baru_terima int;
begin
  select count(*) filter (where coalesce(btrim(proof_base64), '') <> ''),
         count(*) filter (where coalesce(btrim(receipt_proof), '') <> '')
    into v_lama_bukti, v_lama_terima
    from cash_deposits;

  select count(*) filter (where coalesce(btrim(base64), '') <> ''),
         count(*) filter (where coalesce(btrim(receipt_base64), '') <> '')
    into v_baru_bukti, v_baru_terima
    from bukti_setoran;

  if v_baru_bukti < v_lama_bukti or v_baru_terima < v_lama_terima then
    raise exception
      'Batal: bukti_setoran belum menampung semuanya (bukti %/%, terima %/%). Jalankan bukti_setoran_keluar_dari_cash_deposits.sql dulu.',
      v_baru_bukti, v_lama_bukti, v_baru_terima, v_lama_terima;
  end if;
end;
$$;

-- Pemicu penandanya sengaja dibiarkan jalan: ia membaca penanda yang
-- sudah true, jadi mengosongkan kolomnya tidak membuat penandanya
-- mundur.
update cash_deposits
   set proof_base64 = null,
       receipt_proof = null
 where proof_base64 is not null
    or receipt_proof is not null;

commit;

select 'berat kolom lama sekarang' as hal,
       pg_size_pretty(sum(coalesce(length(proof_base64), 0)
                        + coalesce(length(receipt_proof), 0))::bigint) as isi
  from cash_deposits
union all
select 'berat di bukti_setoran',
       pg_size_pretty(sum(coalesce(length(base64), 0)
                        + coalesce(length(receipt_base64), 0))::bigint)
  from bukti_setoran
union all
select 'penanda ada_bukti masih utuh', count(*)::text
  from cash_deposits where ada_bukti;
