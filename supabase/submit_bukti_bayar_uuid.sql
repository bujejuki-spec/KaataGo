-- KaataGo — kirim bukti transfer manual bisa jalan lagi.
--
-- Aman diulang.
--
-- ── Yang dilaporkan ──────────────────────────────────────────────────
--
-- "Sudah transfer manual? Kirim bukti" dijawab "Gagal mengirim:
-- Terjadi gangguan sesaat. Coba lagi sebentar lagi." Mencoba lagi
-- tidak menolong: tidak ada yang sesaat di sini.
--
-- ── Sebabnya ─────────────────────────────────────────────────────────
--
-- Sisa migrasi uuid, kelas yang sama dengan sentinel 'kaatago' dulu.
--
-- `billing_invoices.resto_id` sekarang uuid, dan `is_resto_employee`
-- menuntut uuid. Tapi di dalam fungsi ini resto_id masih ditampung
-- variabel bertipe text, lalu dioper apa adanya:
--
--   declare v_resto text;                       <- tertinggal
--   ...
--   is_resto_employee(v_resto, array[...])      <- menuntut uuid
--
-- Postgres tidak punya is_resto_employee(text, text[]), jadi seluruh
-- pemanggilan gagal sebelum satu baris pun tersentuh. Dari aplikasi ia
-- terbaca sebagai galat tanpa pesan, dan pesan cadangan "gangguan
-- sesaat" menamainya sebagai sesuatu yang akan sembuh sendiri --
-- padahal ia tidak pernah berhasil sekali pun sejak migrasi.
--
-- Tidak tersentuh: log_billing_journal juga punya `v_resto text`, dan
-- di sana ia BENAR -- yang ditampungnya nama resto, bukan id-nya.

create or replace function submit_billing_payment(
  p_invoice_id text,
  p_proof_base64 text,
  p_note text default null
)
returns void
language plpgsql
security definer
set search_path to 'public'
as $$
declare
  v_resto uuid;
begin
  select resto_id into v_resto from billing_invoices where id = p_invoice_id;
  if v_resto is null then
    raise exception 'Tagihan tidak ditemukan';
  end if;

  if not (is_super_admin()
          or is_resto_employee(v_resto, array['owner', 'admin', 'finance'])) then
    raise exception 'Tidak berwenang atas tagihan ini';
  end if;

  update billing_invoices
  set status = 'review',
      proof_base64 = coalesce(p_proof_base64, proof_base64),
      paid_note = p_note,
      submitted_at = now(),
      reject_reason = null
  where id = p_invoice_id
    and status in ('unpaid', 'review');
end;
$$;

-- Pembuktian: tidak ada lagi fungsi yang menyimpan resto_id di text
-- lalu mengopernya ke pemeriksa peran.
select q.proname,
       pg_get_functiondef(q.oid) ~ 'v_resto\s+uuid' as sudah_uuid
  from (
    select p.oid, p.proname
      from pg_proc p
      join pg_namespace n on n.oid = p.pronamespace
     where n.nspname = 'public'
       and p.prokind = 'f'
     offset 0
  ) q
 where pg_get_functiondef(q.oid) like '%is_resto_employee(v_resto%'
 order by 1;
