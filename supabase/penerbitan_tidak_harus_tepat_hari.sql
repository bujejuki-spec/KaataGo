-- Penerbitan terbit PADA ATAU SESUDAH tanggal tagih, bukan tepat pada
-- harinya.
--
-- Syaratnya dulu `billing_day <> hari ini` -- cocok persis, atau
-- lewatkan. Jadi satu hari yang terlewat berarti tagihan bulan itu
-- tidak terbit sama sekali, dan baru muncul sebulan kemudian. Yang
-- bisa membuatnya terlewat bukan hal yang jauh: pg_cron yang tidak
-- jalan, database yang sedang dipelihara, atau -- seperti yang sudah
-- terjadi -- zona waktu yang membuat `hari ini` menunjuk tanggal
-- kemarin selama tujuh jam.
--
-- Dan kegagalannya tidak berbunyi. Tidak ada galat, tidak ada tagihan,
-- tidak ada yang berubah di layar mana pun. Yang menemukannya adalah
-- orang yang membandingkan jumlah tagihan dengan jumlah bulan.
--
-- Pelonggaran ini baru aman SEKARANG. Dengan penagihan berbasis
-- tanggal, menjalankannya dua kali di periode yang sama menagih
-- rentang yang bertumpuk; dengan penanda di pesanan, pesanan yang
-- sudah tertagih tidak bisa ikut lagi. Itu syarat yang harus ada
-- lebih dulu, bukan kebetulan.
--
-- Tapi penanda saja tidak cukup. Tanpa penjaga lain, "pada atau
-- sesudah" berarti setiap hari sesudah tanggal tagih ikut
-- menerbitkan: hari ke-10 menagih transaksi hari ke-10, hari ke-11
-- menagih transaksi hari ke-11, dan merchant menerima tagihan harian.
--
-- Jadi ada `last_generated_on`: periode yang sudah diurus tidak
-- diurus lagi. Ia dicatat walau tidak ada yang terbit -- kalau tidak
-- ada yang bisa ditagih pada tanggal tagih, transaksi sesudahnya
-- memang milik periode berikutnya, bukan alasan menerbitkan tagihan
-- kedua.
--
-- Backfill-nya mengisi `last_generated_on` dengan kemunculan tanggal
-- tagih yang terakhir lewat. Tanpa itu, seluruh merchant terbaca
-- "belum pernah diurus" dan jalanan pertama sesudah ini akan
-- menerbitkan tagihan untuk periode-periode yang sudah lewat --
-- tagihan yang benar jumlahnya, muncul di hari yang tidak ada
-- hubungannya dengan tanggal tagih siapa pun.
--
-- Setelan admin TIDAK dihalangi penjaga ini. Ia permintaan yang
-- disengaja seseorang, bukan jadwal; dan satu-satunya cara
-- menerbitkan tagihan di luar tanggal tagih memang itu.

alter table resto_billing
  add column if not exists last_generated_on date;

update resto_billing b
   set last_generated_on = case
         when hari_ini_wib() >= _billing_day_in_month(b.billing_day,
                                                      hari_ini_wib())
           then _billing_day_in_month(b.billing_day, hari_ini_wib())
         else _billing_day_in_month(
                b.billing_day,
                (date_trunc('month', hari_ini_wib())
                   - interval '1 month')::date)
       end
 where b.last_generated_on is null;

create or replace function generate_billing_invoices()
returns integer
language plpgsql
security definer
set search_path to public
as $function$
declare
  v_count integer := 0;
  b record;
  v_ini date := hari_ini_wib();
  v_periode date;
  v_jumlah bigint;
  v_mulai date;
  v_akhir date;
  v_id text;
  v_pakai_setelan boolean;
  v_terbit boolean;
begin
  for b in
    select * from resto_billing
    where active = true and app_fee_mode <> 'off'
  loop
    v_pakai_setelan := b.next_due_override is not null;

    -- Kemunculan tanggal tagih yang terakhir lewat. Inilah periode
    -- yang sedang dipertanyakan sudah diurus atau belum.
    v_periode := case
      when v_ini >= _billing_day_in_month(b.billing_day, v_ini)
        then _billing_day_in_month(b.billing_day, v_ini)
      else _billing_day_in_month(
             b.billing_day,
             (date_trunc('month', v_ini) - interval '1 month')::date)
    end;

    if v_pakai_setelan then
      continue when b.next_due_override > v_ini;
    else
      -- "Pada atau sesudah", lalu disaring periodenya.
      continue when v_ini < v_periode;
      continue when coalesce(b.last_generated_on, '1970-01-01'::date)
                      >= v_periode;
    end if;

    v_jumlah := app_fee_belum_ditagih(b.resto_id);
    v_terbit := false;
    v_id := null;

    if v_jumlah > 0 then
      select min((o.created_at at time zone 'Asia/Jakarta')::date),
             max((o.created_at at time zone 'Asia/Jakarta')::date)
        into v_mulai, v_akhir
        from orders o
       where o.resto_id = b.resto_id
         and o.payment_status = 'paid'
         and coalesce(o.app_fee_accrued, 0) > 0
         and o.app_fee_invoice_id is null;

      insert into billing_invoices (
        id, resto_id, period_start, period_end, due_date, amount
      ) values (
        _nomor_tagihan(b.resto_id, v_mulai),
        b.resto_id, v_mulai, v_akhir, v_ini + b.term_days, v_jumlah
      )
      on conflict (resto_id, period_start) do nothing
      returning id into v_id;

      if v_id is not null then
        update orders o
           set app_fee_invoice_id = v_id
         where o.resto_id = b.resto_id
           and o.payment_status = 'paid'
           and coalesce(o.app_fee_accrued, 0) > 0
           and o.app_fee_invoice_id is null;

        v_terbit := true;
        v_count := v_count + 1;
      end if;
    end if;

    -- Dicatat walau tidak ada yang terbit: periodenya sudah diurus,
    -- dan transaksi sesudahnya milik periode berikutnya.
    update resto_billing
       set last_generated_on = v_ini,
           next_due_override = case
             when v_pakai_setelan
                  and (v_terbit or b.next_due_override < v_ini)
               then null
             else next_due_override
           end
     where resto_id = b.resto_id;
  end loop;
  return v_count;
end;
$function$;

-- Bukti: siapa yang akan terbit pada jalanan berikutnya, dan kenapa.
select
  r.name,
  b.billing_day as tanggal_tagih,
  b.last_generated_on as terakhir_diurus,
  b.next_due_override as disetel_admin,
  app_fee_belum_ditagih(b.resto_id) as menunggu_ditagih,
  case
    when b.next_due_override is not null
         and b.next_due_override <= hari_ini_wib() then 'ya — setelan admin'
    when coalesce(b.last_generated_on, '1970-01-01'::date)
           >= case
                when hari_ini_wib() >= _billing_day_in_month(b.billing_day,
                                                             hari_ini_wib())
                  then _billing_day_in_month(b.billing_day, hari_ini_wib())
                else _billing_day_in_month(
                       b.billing_day,
                       (date_trunc('month', hari_ini_wib())
                          - interval '1 month')::date)
              end
      then 'tidak — periodenya sudah diurus'
    else 'ya — tanggal tagihnya sudah lewat'
  end as terbit_hari_ini
from resto_billing b
join restaurants r on r.id = b.resto_id
where b.active and b.app_fee_mode <> 'off'
order by r.name;
