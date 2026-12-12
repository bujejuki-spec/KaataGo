-- Product categories — run this in Supabase SQL Editor after schema.sql.

create table if not exists categories (
  id text primary key,
  resto_id uuid not null references restaurants(id),
  name text not null
);
create index if not exists idx_categories_resto on categories(resto_id);
-- Satu nama, satu kali, per restoran. Huruf besar-kecil dan spasi di
-- ujung tidak membuatnya jadi nama lain. Lihat
-- kategori_tidak_kembar.sql untuk pemicu yang memberi pesannya.
create unique index if not exists idx_categories_nama_unik
  on categories (resto_id, lower(btrim(name)));

alter table categories enable row level security;
create policy "public read/write categories" on categories for all using (true) with check (true);
