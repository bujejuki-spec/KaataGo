// KaataGo — menyegarkan Master Bank dari sumber luar.
//
// ── "Get Latest ke BI" tidak bisa harfiah ────────────────────────────
//
// Bank Indonesia dan OJK TIDAK menyediakan API untuk daftar bank.
// Sumber resminya berkas spreadsheet OJK — "Daftar Alamat Kantor Pusat
// Bank Umum dan Syariah", kolom *Sandi Bank* — yang diunduh orang,
// bukan dipanggil program.
//
// Jadi yang dipanggil di sini adalah sumber yang MENYALIN daftar itu,
// dan alamatnya sengaja dibuat bisa diganti lewat rahasia
// BANK_SOURCE_URL. Kalau suatu hari BI menerbitkan API-nya sendiri,
// yang berubah cuma satu nilai rahasia — bukan aplikasi, bukan fungsi
// ini.
//
// ── Tidak pernah menghapus ───────────────────────────────────────────
//
// Yang tidak ada lagi di sumber DIBIARKAN, tidak dibuang dan tidak
// dimatikan. Sumber pihak ketiga yang sedang rusak, atau yang memakai
// penamaan berbeda, akan terbaca sebagai "bank-bank ini hilang" — dan
// menuruti itu berarti menghapus bank yang masih dipakai rekening
// merchant yang sudah berjalan.
//
// Yang dimatikan hanya lewat tangan orang, di KaataGo Admin.

import { createClient } from "https://esm.sh/@supabase/supabase-js@2.45.4";

const SUMBER_BAWAAN =
  "https://dna-ardhi.github.io/kode-bank-indonesia/v1/banks.json";

const admin = createClient(
  Deno.env.get("SUPABASE_URL")!,
  Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
);

function jawab(body: unknown, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json" },
  });
}

Deno.serve(async (req) => {
  if (req.method !== "POST") return jawab({ error: "POST saja" }, 405);

  // Hanya KaataGo. Ini master lintas-merchant: yang menyegarkannya
  // mengubah daftar milik SEMUA merchant sekaligus.
  const auth = req.headers.get("Authorization") ?? "";
  if (!auth.startsWith("Bearer ")) {
    return jawab({ error: "Tidak punya akses" }, 401);
  }

  const pemanggil = createClient(
    Deno.env.get("SUPABASE_URL")!,
    Deno.env.get("SUPABASE_ANON_KEY")!,
    { global: { headers: { Authorization: auth } } },
  );

  const { data: superAdmin, error: galatPeran } = await pemanggil.rpc(
    "is_super_admin",
  );
  if (galatPeran || superAdmin !== true) {
    return jawab({ error: "Hanya KaataGo Admin" }, 403);
  }

  const sumber = Deno.env.get("BANK_SOURCE_URL") ?? SUMBER_BAWAAN;

  let mentah: unknown;
  try {
    const r = await fetch(sumber, { headers: { Accept: "application/json" } });
    if (!r.ok) {
      return jawab({ error: `Sumbernya menjawab ${r.status}`, sumber }, 502);
    }
    mentah = await r.json();
  } catch (e) {
    return jawab({ error: `Sumbernya tidak bisa dihubungi: ${e}`, sumber }, 502);
  }

  const daftar = Array.isArray(mentah)
    ? mentah
    : (mentah as Record<string, unknown>)?.data;
  if (!Array.isArray(daftar)) {
    return jawab({ error: "Bentuk datanya tidak dikenali", sumber }, 422);
  }

  // Hanya bank. Dompet digital tidak ikut: ini daftar untuk rekening
  // penerimaan merchant, dan e-wallet di dalamnya membuat orang mengira
  // transfer ke sana sudah dilayani.
  const masuk: { nama: string; sandi: string | null; bic: string | null }[] = [];
  for (const b of daftar as Record<string, unknown>[]) {
    if (b?.type && b.type !== "bank") continue;
    const nama = String(b.display_name ?? b.name ?? "").trim();
    if (!nama) continue;
    const sandi = b.bank_code ? String(b.bank_code).trim() : null;
    masuk.push({
      nama,
      sandi: sandi && /^[0-9]{3}$/.test(sandi) ? sandi : null,
      bic: b.bic ? String(b.bic).trim().toUpperCase() : null,
    });
  }
  if (masuk.length === 0) {
    return jawab({ error: "Sumbernya kosong", sumber }, 422);
  }

  const { data: adaSekarang, error: galatBaca } = await admin
    .from("bank_codes")
    .select("id, nama, sandi, bic");
  if (galatBaca) return jawab({ error: galatBaca.message }, 500);

  const peta = new Map<string, { id: string; sandi: string | null; bic: string | null }>();
  for (const r of adaSekarang ?? []) {
    peta.set(String(r.nama).toLowerCase(), {
      id: r.id as string,
      sandi: (r.sandi as string | null) ?? null,
      bic: (r.bic as string | null) ?? null,
    });
  }

  const ditambah: string[] = [];
  const diperbarui: { nama: string; dari: string; jadi: string }[] = [];
  let tetap = 0;

  for (const b of masuk) {
    const lama = peta.get(b.nama.toLowerCase());

    if (!lama) {
      const { error } = await admin.from("bank_codes").insert({
        nama: b.nama,
        sandi: b.sandi,
        bic: b.bic,
      });
      if (!error) ditambah.push(b.nama);
      continue;
    }

    // Sandi yang SUDAH terisi tidak ditimpa jadi kosong. Sumber yang
    // kebetulan tidak memuatnya bukan kabar bahwa sandinya hilang.
    const sandiBaru = b.sandi ?? lama.sandi;
    const bicBaru = b.bic ?? lama.bic;

    if (sandiBaru === lama.sandi && bicBaru === lama.bic) {
      tetap++;
      continue;
    }

    const { error } = await admin
      .from("bank_codes")
      .update({ sandi: sandiBaru, bic: bicBaru })
      .eq("id", lama.id);
    if (!error) {
      diperbarui.push({
        nama: b.nama,
        dari: `${lama.sandi ?? "-"}/${lama.bic ?? "-"}`,
        jadi: `${sandiBaru ?? "-"}/${bicBaru ?? "-"}`,
      });
    }
  }

  // Yang ada di master tapi tidak di sumber: DILAPORKAN, tidak disentuh.
  const namaSumber = new Set(masuk.map((b) => b.nama.toLowerCase()));
  const takAdaDiSumber = (adaSekarang ?? [])
    .map((r) => String(r.nama))
    .filter((n) => !namaSumber.has(n.toLowerCase()));

  return jawab({
    sumber,
    dibaca: masuk.length,
    ditambah,
    diperbarui,
    tetap,
    tak_ada_di_sumber: takAdaDiSumber,
  });
});
