-- KaataGo — DDL untuk PostgreSQL biasa (Aiven).
--
-- DIHASILKAN OLEH scripts/ddl_aiven.py — jangan disunting di sini.
-- Suntingannya akan hilang saat berkas ini dibuat ulang; sunting berkas
-- aslinya di supabase/ lalu jalankan skripnya lagi.
--
-- Isinya HANYA struktur: 62 tabel berikut kolom, batasan, dan
-- indeksnya — 431 pernyataan dari 155 berkas migrasi.
--
-- ⚠️  YANG TIDAK IKUT, dan kenapa.
--
-- 62 pernyataan dibuang karena menyebut skema yang hanya ada di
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



-- ── schema.sql ────────────────────────────────────────────────────────

create extension if not exists pgcrypto;

create table if not exists restaurants (
  id text primary key,
  name text not null,
  address text not null default ''
);

create table if not exists employees (
  email text primary key,
  role text not null check (role in ('admin', 'kasir', 'chef')),
  resto_id uuid not null references restaurants(id),
  active boolean not null default true
);

create table if not exists products (
  id text primary key,
  resto_id uuid not null references restaurants(id),
  name text not null,
  category text not null,
  price integer not null,
  stock integer not null
);

create index if not exists idx_products_resto on products(resto_id);

create table if not exists orders (
  id uuid primary key default gen_random_uuid(),
  resto_id uuid not null references restaurants(id),
  session_id text,
  table_number text,
  source text not null check (source in ('customer', 'kasir')),
  payment_status text not null check (payment_status in ('pending', 'paid', 'expired', 'cancelled')),
  payment_method text,
  kitchen_status text not null default 'waiting'
    check (kitchen_status in ('waiting', 'onProgress', 'done')),
  customer_label text not null,
  total integer not null,
  items jsonb not null,
  created_at timestamptz not null default now()
);

create index if not exists idx_orders_resto on orders(resto_id);

create index if not exists idx_orders_session on orders(session_id);

create index if not exists idx_orders_customer_label on orders(customer_label);

create table if not exists sessions (
  id text primary key,
  resto_id uuid not null references restaurants(id),
  table_number text not null,
  active boolean not null default true,
  last_order_at timestamptz,
  updated_at timestamptz not null default now()
);

create table if not exists settings (
  resto_id uuid primary key references restaurants(id),
  merchant_name text not null default 'Toko Kamu',
  qris_id text not null default '',
  bank_name text not null default '',
  account_number text not null default '',
  account_holder text not null default ''
);

create table if not exists customers (
  email text primary key,
  name text not null,
  phone text,
  photo_base64 text
);

create table if not exists mail_requests (
  id uuid primary key default gen_random_uuid(),
  to_email text not null,
  order_id uuid not null references orders(id),
  resto_id uuid not null,
  status text not null default 'pending' check (status in ('pending', 'sent', 'failed')),
  error text,
  created_at timestamptz not null default now()
);


-- ── categories.sql ────────────────────────────────────────────────────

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


-- ── order_type.sql ────────────────────────────────────────────────────

alter table orders add column if not exists order_type text not null default 'dine_in'
  check (order_type in ('dine_in', 'take_away'));


-- ── table_number_text.sql ─────────────────────────────────────────────

alter table orders alter column table_number type text using table_number::text;

alter table sessions alter column table_number type text using table_number::text;


-- ── order_customer_name.sql ───────────────────────────────────────────

alter table orders add column if not exists customer_name text;


-- ── order_cashier_name.sql ────────────────────────────────────────────

alter table orders add column if not exists cashier_name text;


-- ── orders_gl_code.sql ────────────────────────────────────────────────

alter table orders add column if not exists gl_code text;


-- ── restaurant_phone.sql ──────────────────────────────────────────────

alter table restaurants add column if not exists phone text;


-- ── restaurant_logo.sql ───────────────────────────────────────────────

alter table restaurants add column if not exists logo_base64 text;


-- ── restaurant_category.sql ───────────────────────────────────────────

alter table restaurants add column if not exists category text;


-- ── restaurant_active.sql ─────────────────────────────────────────────

alter table restaurants add column if not exists active boolean not null default true;


-- ── tax_and_service.sql ───────────────────────────────────────────────

alter table restaurants add column if not exists ppn_percent numeric(5,2) not null default 0;

alter table restaurants add column if not exists service_percent numeric(5,2) not null default 0;

alter table products add column if not exists ppn_exempt boolean not null default false;

alter table products add column if not exists service_exempt boolean not null default false;

alter table orders add column if not exists base_amount integer;

alter table orders add column if not exists service_amount integer;

alter table orders add column if not exists ppn_amount integer;

alter table gl_accounts drop constraint if exists gl_accounts_payment_method_check;

alter table gl_accounts add constraint gl_accounts_payment_method_check
  check (
    payment_method in
    ('cash', 'qris', 'qris_static', 'transfer', 'petty_cash',
     'income_aggregate', 'total_balance',
     'ppn', 'service', 'app_fee', 'suspense', 'suspense_petty', 'gateway_fee', 'discount',
     'subscription', 'subscription_discount', 'voucher', 'voucher_redeem',
     'capital', 'cash_variance', 'other_income',
     'cash_pickup', 'company_cash', 'company_bank', 'opening_balance'));


-- ── employee_name_nip.sql ─────────────────────────────────────────────

alter table employees add column if not exists name text;

alter table employees add column if not exists nip text;


-- ── super_admin.sql ───────────────────────────────────────────────────

alter table employees alter column resto_id drop not null;

alter table employees drop constraint if exists employees_role_check;

alter table employees add constraint employees_role_check
  check (role in ('admin', 'kasir', 'chef', 'super_admin', 'finance',
                 'owner', 'hr'));


-- ── owner_multi_resto.sql ─────────────────────────────────────────────

alter table employees drop constraint if exists employees_role_check;

alter table employees add constraint employees_role_check
  check (role in ('admin', 'kasir', 'chef', 'super_admin', 'finance',
                 'owner', 'hr'));

alter table employees drop constraint if exists employees_pkey;

create index if not exists idx_employees_email on employees(email);


-- ── finance.sql ───────────────────────────────────────────────────────

alter table employees drop constraint if exists employees_role_check;

alter table employees add constraint employees_role_check
  check (role in ('admin', 'kasir', 'chef', 'super_admin', 'finance',
                 'owner', 'hr'));

create table if not exists gl_accounts (
  resto_id uuid not null references restaurants(id),
  payment_method text not null check (payment_method in ('cash', 'qris', 'transfer')),
  gl_code text not null,
  gl_name text not null,
  primary key (resto_id, payment_method)
);

create table if not exists expenses (
  id uuid primary key default gen_random_uuid(),
  resto_id uuid not null references restaurants(id),
  amount integer not null check (amount > 0),
  description text not null,
  gl_code text,
  created_by text not null,
  created_at timestamptz not null default now()
);

create index if not exists idx_expenses_resto on expenses(resto_id);


-- ── peran_hr.sql ──────────────────────────────────────────────────────

alter table employees drop constraint if exists employees_role_check;

alter table employees add constraint employees_role_check
  check (role in ('admin', 'kasir', 'chef', 'super_admin', 'finance',
                 'owner', 'hr'));


-- ── product_photo_desc.sql ────────────────────────────────────────────

alter table products add column if not exists description text;

alter table products add column if not exists photo_base64 text;


-- ── product_level_groups.sql ──────────────────────────────────────────

alter table products add column if not exists level_groups text;

alter table products add column if not exists level_prices text;


-- ── gl_journal.sql ────────────────────────────────────────────────────

create table if not exists gl_journal_entries (
  id uuid primary key default gen_random_uuid(),
  resto_id uuid not null references restaurants(id),
  entry_date date not null,
  entry_time time not null,
  gl_code text not null,
  reference_type text not null check (reference_type in
    ('order', 'order_discount', 'expense', 'petty_cash', 'cash_deposit',
     'billing', 'billing_discount', 'voucher', 'capital', 'cash_variance',
     'other_income', 'company_deposit')),
  reference_id text not null,
  amount integer not null check (amount > 0),
  entry_type text not null check (entry_type in ('debit', 'credit')),
  description text,
  created_at timestamptz not null default now()
);

create index if not exists idx_gl_journal_entries_resto on gl_journal_entries(resto_id);

create index if not exists idx_gl_journal_entries_ref on gl_journal_entries(reference_type, reference_id);


-- ── petty_cash.sql ────────────────────────────────────────────────────

create table if not exists petty_cash_entries (
  id uuid primary key default gen_random_uuid(),
  resto_id uuid not null references restaurants(id),
  amount integer not null check (amount > 0),
  source text not null check (source in ('manual', 'income_withdrawal')),
  description text,
  created_by text not null,
  created_at timestamptz not null default now()
);

create index if not exists idx_petty_cash_entries_resto on petty_cash_entries(resto_id);


-- ── petty_cash_journal.sql ────────────────────────────────────────────

alter table gl_accounts drop constraint if exists gl_accounts_payment_method_check;

alter table gl_accounts add constraint gl_accounts_payment_method_check
  check (
    payment_method in
    ('cash', 'qris', 'qris_static', 'transfer', 'petty_cash',
     'income_aggregate', 'total_balance',
     'ppn', 'service', 'app_fee', 'suspense', 'suspense_petty', 'gateway_fee', 'discount',
     'subscription', 'subscription_discount', 'voucher', 'voucher_redeem',
     'capital', 'cash_variance', 'other_income',
     'cash_pickup', 'company_cash', 'company_bank', 'opening_balance'));

alter table gl_journal_entries drop constraint if exists gl_journal_entries_reference_type_check;

alter table gl_journal_entries add constraint gl_journal_entries_reference_type_check
  check (
    reference_type in
    ('order', 'order_discount', 'expense', 'petty_cash', 'cash_deposit',
     'billing', 'billing_discount', 'voucher', 'capital', 'cash_variance',
     'other_income', 'company_deposit', 'opening_balance'));


-- ── expense_gl_accounts.sql ───────────────────────────────────────────

create table if not exists expense_gl_accounts (
  id uuid primary key default gen_random_uuid(),
  resto_id uuid not null references restaurants(id),
  gl_code text not null,
  gl_name text not null,
  created_at timestamptz not null default now()
);

create index if not exists idx_expense_gl_accounts_resto on expense_gl_accounts(resto_id);


-- ── expense_receipt.sql ───────────────────────────────────────────────

alter table expenses add column if not exists receipt_base64 text;


-- ── cash_deposit.sql ──────────────────────────────────────────────────

create table if not exists cash_deposits (
  id uuid primary key default gen_random_uuid(),
  resto_id uuid not null references restaurants(id),
  amount integer not null check (amount > 0),
  
  
  
  
  proof_base64 text,
  note text,
  
  
  created_by text not null,
  created_at timestamptz not null default now()
);

create index if not exists idx_cash_deposits_resto on cash_deposits(resto_id);

alter table petty_cash_entries drop constraint if exists petty_cash_entries_source_check;

alter table petty_cash_entries add constraint petty_cash_entries_source_check
  check (source in ('manual', 'income_withdrawal', 'cash_withdrawal'));

alter table gl_journal_entries drop constraint if exists gl_journal_entries_reference_type_check;

alter table gl_journal_entries add constraint gl_journal_entries_reference_type_check
  check (
    reference_type in
    ('order', 'order_discount', 'expense', 'petty_cash', 'cash_deposit',
     'billing', 'billing_discount', 'voucher', 'capital', 'cash_variance',
     'other_income', 'company_deposit', 'opening_balance'));


-- ── kitchen_checklist.sql ─────────────────────────────────────────────

alter table orders add column if not exists items_done jsonb not null default '[]'::jsonb;


-- ── customer_browse_resto.sql ─────────────────────────────────────────

alter table sessions alter column table_number drop not null;


-- ── journal_integrity.sql ─────────────────────────────────────────────

alter table gl_journal_entries add column if not exists gl_name text;

alter table gl_journal_entries add column if not exists is_reversal boolean not null default false;

alter table gl_accounts drop constraint if exists gl_accounts_payment_method_check;

alter table gl_accounts add constraint gl_accounts_payment_method_check
  check (
    payment_method in
    ('cash', 'qris', 'qris_static', 'transfer', 'petty_cash',
     'income_aggregate', 'total_balance',
     'ppn', 'service', 'app_fee', 'suspense', 'suspense_petty', 'gateway_fee', 'discount',
     'subscription', 'subscription_discount', 'voucher', 'voucher_redeem',
     'capital', 'cash_variance', 'other_income',
     'cash_pickup', 'company_cash', 'company_bank', 'opening_balance'));

alter table expense_gl_accounts drop constraint if exists expense_gl_accounts_resto_code_key;

alter table expense_gl_accounts add constraint expense_gl_accounts_resto_code_key
  unique (resto_id, gl_code);

alter table expenses drop constraint if exists expenses_gl_code_fkey;

alter table expenses add constraint expenses_gl_code_fkey
  foreign key (resto_id, gl_code)
  references expense_gl_accounts (resto_id, gl_code)
  on update cascade
  on delete restrict;


-- ── employee_surrogate_key.sql ────────────────────────────────────────

alter table employees add column if not exists id uuid not null default gen_random_uuid();


-- ── promo_banner.sql ──────────────────────────────────────────────────

create table if not exists promo_banners (
  id uuid primary key default gen_random_uuid(),
  resto_id uuid not null references restaurants(id),

  
  
  
  
  image_base64 text not null,

  title text,
  description text,

  
  
  
  active boolean not null default true,

  
  
  sort_order integer not null default 0,

  created_by text,
  created_at timestamptz not null default now()
);

create index if not exists idx_promo_banners_resto
  on promo_banners(resto_id, active, sort_order);


-- ── rilis_setor_petty_inbox.sql ───────────────────────────────────────

alter table cash_deposits add column if not exists status text not null default 'pending';

alter table cash_deposits add column if not exists reviewed_by text;

alter table cash_deposits add column if not exists reviewed_at timestamptz;

alter table cash_deposits add column if not exists review_note text;

alter table cash_deposits drop constraint if exists cash_deposits_status_check;

alter table cash_deposits add constraint cash_deposits_status_check
  check (status in ('pending', 'approved', 'rejected'));

create index if not exists idx_cash_deposits_status on cash_deposits(resto_id, status);

alter table cash_deposits add column if not exists bank_name text;

alter table cash_deposits add column if not exists account_number text;

alter table cash_deposits add column if not exists account_holder text;

alter table petty_cash_entries add column if not exists status text not null default 'approved';

alter table petty_cash_entries add column if not exists requested_by text;

alter table petty_cash_entries add column if not exists reviewed_by text;

alter table petty_cash_entries add column if not exists reviewed_at timestamptz;

alter table petty_cash_entries add column if not exists review_note text;

alter table petty_cash_entries drop constraint if exists petty_cash_entries_status_check;

alter table petty_cash_entries add constraint petty_cash_entries_status_check
  check (status in ('pending', 'approved', 'rejected'));

create index if not exists idx_petty_cash_status on petty_cash_entries(resto_id, status);

alter table gl_accounts drop constraint if exists gl_accounts_payment_method_check;

alter table gl_accounts add constraint gl_accounts_payment_method_check
  check (
    payment_method in
    ('cash', 'qris', 'qris_static', 'transfer', 'petty_cash',
     'income_aggregate', 'total_balance',
     'ppn', 'service', 'app_fee', 'suspense', 'suspense_petty', 'gateway_fee', 'discount',
     'subscription', 'subscription_discount', 'voucher', 'voucher_redeem',
     'capital', 'cash_variance', 'other_income',
     'cash_pickup', 'company_cash', 'company_bank', 'opening_balance'));

create table if not exists app_announcements (
  id uuid primary key default gen_random_uuid(),
  title text not null,
  body text not null,
  
  
  version text,
  download_url text,
  created_by text,
  created_at timestamptz not null default now()
);

create index if not exists idx_announcements_created on app_announcements(created_at desc);

create table if not exists inbox_states (
  email text not null,
  announcement_id uuid not null references app_announcements(id) on delete cascade,
  read_at timestamptz,
  deleted_at timestamptz,
  primary key (email, announcement_id)
);

alter table restaurants add column if not exists latitude double precision;

alter table restaurants add column if not exists longitude double precision;

create table if not exists applied_migrations (
  name text primary key,
  applied_at timestamptz not null default now()
);


-- ── customer_cash_payment.sql ─────────────────────────────────────────

alter table orders add column if not exists cash_received bigint;


-- ── push_notifications.sql ────────────────────────────────────────────

create table if not exists device_tokens (
  token text primary key,

  
  
  
  email text,
  resto_id uuid references restaurants (id) on delete cascade,
  role text,

  
  
  
  session_id text,

  platform text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists device_tokens_resto_role_idx
  on device_tokens (resto_id, role);

create index if not exists device_tokens_email_idx on device_tokens (email);

create index if not exists device_tokens_session_idx on device_tokens (session_id);

create table if not exists push_outbox (
  id uuid primary key default gen_random_uuid(),
  resto_id uuid,
  event text not null,
  payload jsonb not null,
  created_at timestamptz not null default now(),
  sent_at timestamptz,
  error text,
  attempts int not null default 0
);

create index if not exists push_outbox_pending_idx
  on push_outbox (created_at) where sent_at is null;


-- ── announcement_categories.sql ───────────────────────────────────────

alter table app_announcements
  add column if not exists category text not null default 'update';

alter table app_announcements
  drop constraint if exists app_announcements_category_check;

alter table app_announcements
  add constraint app_announcements_category_check
  check (category in ('update', 'general'));

alter table app_announcements
  add column if not exists resto_id uuid references restaurants (id) on delete cascade;

alter table app_announcements
  add column if not exists image_base64 text;

create index if not exists idx_announcements_category
  on app_announcements (category, created_at desc);

create index if not exists idx_announcements_resto
  on app_announcements (resto_id);


-- ── push_trigger_pg_net.sql ───────────────────────────────────────────

create extension if not exists pg_net with schema extensions;

create table if not exists push_config (
  id int primary key default 1,
  function_url text not null,
  secret text not null,
  constraint push_config_single_row check (id = 1)
);


-- ── payment_gateway.sql ───────────────────────────────────────────────

create table if not exists payment_charges (
  id uuid primary key default gen_random_uuid(),

  order_id uuid not null references orders (id) on delete cascade,
  resto_id uuid references restaurants (id) on delete cascade,

  provider text not null default 'xendit',

  
  
  reference_id text not null unique,

  
  provider_charge_id text,

  
  
  
  qr_string text,

  amount bigint not null,
  status text not null default 'pending',
  expires_at timestamptz,
  paid_at timestamptz,

  
  
  raw jsonb,

  created_at timestamptz not null default now()
);

alter table payment_charges
  drop constraint if exists payment_charges_status_check;

alter table payment_charges add constraint payment_charges_status_check
  check (status in ('pending', 'paid', 'expired', 'failed'));

create index if not exists payment_charges_order_idx on payment_charges (order_id);

create index if not exists payment_charges_status_idx on payment_charges (status, created_at desc);


-- ── gateway_settlement.sql ────────────────────────────────────────────

alter table gl_accounts drop constraint if exists gl_accounts_payment_method_check;

alter table gl_accounts add constraint gl_accounts_payment_method_check
  check (
    payment_method in
    ('cash', 'qris', 'qris_static', 'transfer', 'petty_cash',
     'income_aggregate', 'total_balance',
     'ppn', 'service', 'app_fee', 'suspense', 'suspense_petty', 'gateway_fee', 'discount',
     'subscription', 'subscription_discount', 'voucher', 'voucher_redeem',
     'capital', 'cash_variance', 'other_income',
     'cash_pickup', 'company_cash', 'company_bank', 'opening_balance'));

create table if not exists gateway_settlements (
  id uuid primary key default gen_random_uuid(),
  resto_id uuid not null references restaurants (id) on delete cascade,

  settled_on date not null default (now() at time zone 'Asia/Jakarta')::date,

  gross_amount bigint not null,
  fee_amount bigint not null default 0,
  net_amount bigint not null,

  provider text not null default 'xendit',
  note text,
  created_by text,
  created_at timestamptz not null default now()
);

create index if not exists gateway_settlements_resto_idx
  on gateway_settlements (resto_id, settled_on desc);


-- ── resto_payment_accounts.sql ────────────────────────────────────────

create table if not exists resto_payment_accounts (
  resto_id uuid primary key references restaurants (id) on delete cascade,

  provider text not null default 'xendit',

  
  
  account_id text not null,

  
  
  account_label text,

  active boolean not null default true,
  updated_by text,
  updated_at timestamptz not null default now()
);


-- ── counter_charge.sql ────────────────────────────────────────────────

alter table payment_charges alter column order_id drop not null;


-- ── cash_payment_expiry.sql ───────────────────────────────────────────

create extension if not exists pg_cron with schema extensions;

alter table orders drop constraint if exists orders_payment_status_check;

alter table orders add constraint orders_payment_status_check
  check (payment_status in ('pending', 'paid', 'expired', 'cancelled'));


-- ── level_groups.sql ──────────────────────────────────────────────────

create table if not exists level_groups (
  id text primary key,
  resto_id uuid not null references restaurants (id) on delete cascade,

  
  
  name text not null,

  options jsonb not null default '[]'::jsonb,

  
  
  sort_order integer not null default 0,

  created_at timestamptz not null default now(),
  unique (resto_id, name)
);

create index if not exists idx_level_groups_resto on level_groups (resto_id);


-- ── resto_order_types.sql ─────────────────────────────────────────────

alter table restaurants
  add column if not exists dine_in_enabled boolean not null default true;

alter table restaurants
  add column if not exists take_away_enabled boolean not null default true;

alter table restaurants drop constraint if exists restaurants_order_type_check;

alter table restaurants add constraint restaurants_order_type_check
  check (dine_in_enabled or take_away_enabled);


-- ── product_out_of_stock.sql ──────────────────────────────────────────

alter table products
  add column if not exists out_of_stock boolean not null default false;

alter table products alter column stock drop not null;

alter table products alter column stock set default 0;


-- ── discounts.sql ─────────────────────────────────────────────────────

create table if not exists discounts (
  id text primary key,
  resto_id uuid not null references restaurants (id) on delete cascade,
  name text not null,

  
  
  basis text not null default 'products'
    check (basis in ('products', 'min_purchase')),

  
  kind text not null default 'percent'
    check (kind in ('percent', 'amount')),
  value integer not null check (value > 0),

  
  
  
  
  product_ids jsonb not null default '[]'::jsonb,

  min_purchase bigint not null default 0,

  
  
  
  compare_mode text not null default 'at_least'
    check (compare_mode in ('at_least', 'more_than')),

  
  
  starts_on date,
  ends_on date,

  active boolean not null default true,
  created_by text,
  created_at timestamptz not null default now(),

  
  
  
  constraint discounts_period_check
    check (ends_on is null or starts_on is null or ends_on > starts_on),

  
  
  
  constraint discounts_target_check check (
    (basis = 'products' and jsonb_array_length(product_ids) > 0)
    or (basis = 'min_purchase' and min_purchase > 0)
  ),

  constraint discounts_percent_check
    check (kind <> 'percent' or value between 1 and 100)
);

create index if not exists idx_discounts_resto on discounts (resto_id, active);

alter table orders add column if not exists discount_amount bigint not null default 0;

alter table orders add column if not exists discount_id text;

alter table orders add column if not exists discount_name text;

alter table gl_accounts drop constraint if exists gl_accounts_payment_method_check;

alter table gl_accounts add constraint gl_accounts_payment_method_check
  check (
    payment_method in
    ('cash', 'qris', 'qris_static', 'transfer', 'petty_cash',
     'income_aggregate', 'total_balance',
     'ppn', 'service', 'app_fee', 'suspense', 'suspense_petty', 'gateway_fee', 'discount',
     'subscription', 'subscription_discount', 'voucher', 'voucher_redeem',
     'capital', 'cash_variance', 'other_income',
     'cash_pickup', 'company_cash', 'company_bank', 'opening_balance'));

alter table gl_journal_entries drop constraint if exists gl_journal_entries_reference_type_check;

alter table gl_journal_entries add constraint gl_journal_entries_reference_type_check
  check (
    reference_type in
    ('order', 'order_discount', 'expense', 'petty_cash', 'cash_deposit',
     'billing', 'billing_discount', 'voucher', 'capital', 'cash_variance',
     'other_income', 'company_deposit', 'opening_balance'));


-- ── promo_banner_period.sql ───────────────────────────────────────────

alter table promo_banners add column if not exists starts_on date;

alter table promo_banners add column if not exists ends_on date;

alter table promo_banners drop constraint if exists promo_banners_period_check;

alter table promo_banners add constraint promo_banners_period_check
  check (ends_on is null or starts_on is null or ends_on > starts_on);


-- ── default_gl_accounts.sql ───────────────────────────────────────────

alter table restaurants alter column ppn_percent set default 11;

alter table restaurants alter column service_percent set default 5;


-- ── announcement_audience.sql ─────────────────────────────────────────

alter table app_announcements
  add column if not exists audience text not null default 'all';

alter table app_announcements drop constraint if exists app_announcements_audience_check;

alter table app_announcements add constraint app_announcements_audience_check
  check (audience in ('employees', 'customers', 'all'));


-- ── cancel_order.sql ──────────────────────────────────────────────────

alter table orders drop constraint if exists orders_payment_status_check;

alter table orders add constraint orders_payment_status_check
  check (payment_status in ('pending', 'paid', 'expired', 'cancelled'));


-- ── settled_at_counter.sql ────────────────────────────────────────────

alter table orders add column if not exists settled_by text;

alter table orders add column if not exists settled_at timestamptz;


-- ── discount_min_qty.sql ──────────────────────────────────────────────

alter table discounts add column if not exists min_qty integer not null default 1;

alter table discounts drop constraint if exists discounts_min_qty_check;

alter table discounts add constraint discounts_min_qty_check
  check (min_qty >= 1);


-- ── discount_product_rules.sql ────────────────────────────────────────

alter table discounts add column if not exists product_rules jsonb not null default '[]'::jsonb;


-- ── billing.sql ───────────────────────────────────────────────────────

create extension if not exists pg_cron with schema extensions;

create table if not exists resto_billing (
  resto_id uuid primary key references restaurants (id) on delete cascade,

  
  
  
  monthly_price bigint not null default 0 check (monthly_price >= 0),

  
  
  
  
  billing_day smallint not null default 1
    check (billing_day between 1 and 28),

  
  grace_days smallint not null default 1 check (grace_days >= 0),

  
  
  active boolean not null default true,

  started_on date not null default current_date,
  note text,
  updated_at timestamptz not null default now()
);

create table if not exists billing_invoices (
  id text primary key,
  resto_id uuid not null references restaurants (id) on delete cascade,

  period_start date not null,
  period_end date not null,
  due_date date not null,
  amount bigint not null check (amount >= 0),

  
  
  
  
  status text not null default 'unpaid'
    check (status in ('unpaid', 'review', 'paid', 'waived')),

  proof_base64 text,
  paid_note text,
  submitted_at timestamptz,

  confirmed_by text,
  confirmed_at timestamptz,
  reject_reason text,

  created_at timestamptz not null default now(),

  
  
  
  constraint billing_invoices_period_unique unique (resto_id, period_start)
);

create index if not exists idx_billing_invoices_resto
  on billing_invoices (resto_id, due_date desc);

create index if not exists idx_billing_invoices_open
  on billing_invoices (due_date) where status in ('unpaid', 'review');


-- ── billing_va.sql ────────────────────────────────────────────────────

alter table billing_invoices add column if not exists va_bank text;

alter table billing_invoices add column if not exists va_number text;

alter table billing_invoices add column if not exists va_id text;

alter table billing_invoices add column if not exists va_expires_at timestamptz;

alter table billing_invoices add column if not exists xendit_payment_id text;

alter table billing_invoices add column if not exists paid_via text;

alter table billing_invoices drop constraint if exists billing_invoices_paid_via_check;

alter table billing_invoices add constraint billing_invoices_paid_via_check
  check (paid_via is null or paid_via in ('midtrans_va', 'xendit_va', 'manual', 'waived'));

create index if not exists idx_billing_invoices_va
  on billing_invoices (va_id) where va_id is not null;

create index if not exists idx_billing_invoices_va_number
  on billing_invoices (va_number) where va_number is not null;

alter table billing_invoices drop constraint if exists billing_invoices_va_bank_check;

alter table billing_invoices add constraint billing_invoices_va_bank_check
  check (va_bank is null or va_bank in
    ('BCA', 'BNI', 'BRI', 'MANDIRI', 'PERMATA', 'BSI', 'CIMB'));


-- ── platform_finance.sql ──────────────────────────────────────────────

alter table restaurants add column if not exists is_platform boolean not null default false;

create table if not exists billing_discounts (
  id text primary key,
  name text not null,

  kind text not null default 'percent' check (kind in ('percent', 'amount')),
  value bigint not null check (value > 0),

  
  
  resto_ids jsonb not null default '[]'::jsonb,

  starts_on date,
  ends_on date,
  active boolean not null default true,

  created_by text,
  created_at timestamptz not null default now(),

  constraint billing_discounts_period_check
    check (ends_on is null or starts_on is null or ends_on > starts_on),
  constraint billing_discounts_percent_check
    check (kind <> 'percent' or value between 1 and 100)
);

alter table billing_invoices add column if not exists discount_id text;

alter table billing_invoices add column if not exists discount_name text;

alter table billing_invoices add column if not exists discount_amount bigint not null default 0;

alter table billing_invoices add column if not exists gross_amount bigint;

alter table gl_journal_entries drop constraint if exists gl_journal_entries_reference_type_check;

alter table gl_journal_entries add constraint gl_journal_entries_reference_type_check
  check (
    reference_type in
    ('order', 'order_discount', 'expense', 'petty_cash', 'cash_deposit',
     'billing', 'billing_discount', 'voucher', 'capital', 'cash_variance',
     'other_income', 'company_deposit', 'opening_balance'));


-- ── resto_soft_delete.sql ─────────────────────────────────────────────

alter table restaurants add column if not exists is_deleted boolean not null default false;

alter table restaurants add column if not exists deleted_at timestamptz;

alter table restaurants add column if not exists deleted_by text;

create index if not exists idx_restaurants_hidup
  on restaurants (id) where is_deleted = false;


-- ── product_toppings.sql ──────────────────────────────────────────────

alter table products add column if not exists toppings jsonb not null default '[]'::jsonb;

alter table products add column if not exists max_toppings smallint not null default 0;

alter table products drop constraint if exists products_max_toppings_check;

alter table products add constraint products_max_toppings_check
  check (max_toppings >= 0);


-- ── vouchers.sql ──────────────────────────────────────────────────────

create table if not exists vouchers (
  id text primary key,

  
  
  
  code text not null unique,
  name text not null,

  
  total_amount bigint not null check (total_amount > 0),
  quantity integer not null check (quantity > 0),

  
  
  
  amount bigint not null check (amount > 0),

  expires_on date not null,

  min_purchase bigint not null default 0 check (min_purchase >= 0),

  
  resto_ids jsonb not null default '[]'::jsonb,

  active boolean not null default true,

  
  settled_at timestamptz,

  created_by text,
  created_at timestamptz not null default now()
);

create index if not exists idx_vouchers_kadaluarsa
  on vouchers (expires_on) where settled_at is null;

create table if not exists voucher_claims (
  id text primary key,
  voucher_id text not null references vouchers (id) on delete cascade,

  
  
  customer_label text not null,
  amount bigint not null check (amount > 0),

  
  
  
  status text not null default 'claimed'
    check (status in ('claimed', 'used', 'expired')),

  order_id uuid,
  resto_id uuid references restaurants (id) on delete set null,
  used_at timestamptz,
  expired_at timestamptz,
  created_at timestamptz not null default now(),

  
  
  constraint voucher_claims_sekali unique (voucher_id, customer_label)
);

create index if not exists idx_claims_pemilik
  on voucher_claims (customer_label, status);

create index if not exists idx_claims_voucher
  on voucher_claims (voucher_id);

alter table orders add column if not exists voucher_claim_id text;

alter table orders add column if not exists voucher_code text;

alter table orders add column if not exists voucher_amount bigint not null default 0;

alter table orders add column if not exists voucher_id text;

alter table gl_journal_entries drop constraint if exists gl_journal_entries_reference_type_check;

alter table gl_journal_entries add constraint gl_journal_entries_reference_type_check
  check (
    reference_type in
    ('order', 'order_discount', 'expense', 'petty_cash', 'cash_deposit',
     'billing', 'billing_discount', 'voucher', 'capital', 'cash_variance',
     'other_income', 'company_deposit', 'opening_balance'));


-- ── voucher_payouts.sql ───────────────────────────────────────────────

create table if not exists voucher_payouts (
  id uuid primary key default gen_random_uuid(),

  
  
  
  
  claim_id text not null unique references voucher_claims (id) on delete cascade,

  resto_id uuid not null references restaurants (id) on delete cascade,
  order_id uuid,
  amount bigint not null check (amount > 0),

  
  status text not null default 'pending'
    check (status in ('pending', 'sent', 'failed')),

  
  
  transfer_id text,

  
  
  last_error text,
  attempts integer not null default 0,

  created_at timestamptz not null default now(),
  sent_at timestamptz
);

create index if not exists voucher_payouts_pending_idx
  on voucher_payouts (created_at) where status <> 'sent';

create index if not exists voucher_payouts_resto_idx
  on voucher_payouts (resto_id, created_at desc);

create table if not exists voucher_payout_config (
  id integer primary key default 1 check (id = 1),
  function_url text,
  service_key text,
  updated_at timestamptz not null default now()
);


-- ── voucher_manage.sql ────────────────────────────────────────────────

alter table vouchers add column if not exists banner_base64 text;


-- ── billing_due_day.sql ───────────────────────────────────────────────

alter table resto_billing drop constraint if exists resto_billing_billing_day_check;

alter table resto_billing add constraint resto_billing_billing_day_check
  check (billing_day between 1 and 31);


-- ── balance_topup.sql ─────────────────────────────────────────────────

alter table gl_accounts drop constraint if exists gl_accounts_payment_method_check;

alter table gl_accounts add constraint gl_accounts_payment_method_check
  check (
    payment_method in
    ('cash', 'qris', 'qris_static', 'transfer', 'petty_cash',
     'income_aggregate', 'total_balance',
     'ppn', 'service', 'app_fee', 'suspense', 'suspense_petty', 'gateway_fee', 'discount',
     'subscription', 'subscription_discount', 'voucher', 'voucher_redeem',
     'capital', 'cash_variance', 'other_income',
     'cash_pickup', 'company_cash', 'company_bank', 'opening_balance'));

alter table gl_journal_entries drop constraint if exists gl_journal_entries_reference_type_check;

alter table gl_journal_entries add constraint gl_journal_entries_reference_type_check
  check (
    reference_type in
    ('order', 'order_discount', 'expense', 'petty_cash', 'cash_deposit',
     'billing', 'billing_discount', 'voucher', 'capital', 'cash_variance',
     'other_income', 'company_deposit', 'opening_balance'));

create table if not exists balance_topups (
  id uuid primary key default gen_random_uuid(),
  resto_id uuid not null references restaurants (id) on delete cascade,
  amount bigint not null check (amount > 0),

  
  
  source text not null,
  note text,

  
  proof_base64 text,

  created_by text,
  created_at timestamptz not null default now()
);

create index if not exists balance_topups_resto_idx
  on balance_topups (resto_id, created_at desc);


-- ── voucher_new_customer.sql ──────────────────────────────────────────

alter table vouchers
  add column if not exists new_customers_only boolean not null default false;


-- ── qris_receipt_fields.sql ───────────────────────────────────────────

alter table payment_charges add column if not exists transaction_id text;

alter table payment_charges add column if not exists qr_id text;

alter table payment_charges add column if not exists product_id text;

alter table payment_charges add column if not exists partner_code text;

alter table payment_charges add column if not exists partner_name text;

alter table payment_charges add column if not exists partner_receipt_id text;

alter table payment_charges add column if not exists payment_source text;

alter table payment_charges add column if not exists acquirer_id text;

alter table payment_charges add column if not exists customer_pan text;

alter table payment_charges add column if not exists merchant_pan text;

alter table payment_charges add column if not exists provider_status text;

alter table payment_charges
  add column if not exists provider_status_at timestamptz;

alter table payment_charges add column if not exists failure_reason text;

create index if not exists payment_charges_transaction_idx
  on payment_charges (transaction_id);

create index if not exists payment_charges_partner_receipt_idx
  on payment_charges (partner_receipt_id);


-- ── order_number.sql ──────────────────────────────────────────────────

alter table orders add column if not exists order_no integer;

alter table orders add column if not exists order_date date;

create unique index if not exists orders_no_harian_idx
  on orders (resto_id, order_date, order_no)
  where order_no is not null;

create table if not exists order_counters (
  resto_id uuid not null references restaurants (id) on delete cascade,
  order_date date not null,
  last_no integer not null default 0,
  primary key (resto_id, order_date)
);


-- ── customer_display.sql ──────────────────────────────────────────────

create table if not exists customer_displays (
  resto_id uuid primary key references restaurants (id) on delete cascade,

  
  
  
  status text not null default 'idle'
    check (status in ('idle', 'awaiting', 'paid')),

  amount bigint,
  qr_string text,

  
  
  label text,

  updated_by text,
  updated_at timestamptz not null default now()
);


-- ── resto_facilities.sql ──────────────────────────────────────────────

alter table restaurants
  add column if not exists facilities jsonb not null default '[]'::jsonb;


-- ── merchant_reviews.sql ──────────────────────────────────────────────

alter table restaurants
  add column if not exists opening_hours jsonb not null default '{}'::jsonb;

create table if not exists merchant_reviews (
  id uuid primary key default gen_random_uuid(),
  resto_id uuid not null references restaurants (id) on delete cascade,

  
  
  
  customer_email text not null,

  
  
  
  customer_name text not null,

  rating smallint not null check (rating between 1 and 5),
  comment text,

  
  
  photos jsonb not null default '[]'::jsonb,

  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),

  
  
  
  unique (resto_id, customer_email)
);

create index if not exists merchant_reviews_resto_idx
  on merchant_reviews (resto_id, created_at desc);


-- ── review_prompt.sql ─────────────────────────────────────────────────

create table if not exists review_prompts (
  order_id uuid primary key references orders (id) on delete cascade,
  sent_at timestamptz not null default now()
);


-- ── order_cancel_kitchen.sql ──────────────────────────────────────────

alter table orders drop constraint if exists orders_kitchen_status_check;

alter table orders add constraint orders_kitchen_status_check
  check (kitchen_status in ('waiting', 'onProgress', 'done', 'cancelled'));


-- ── product_badges_reviews.sql ────────────────────────────────────────

alter table products
  add column if not exists badges jsonb not null default '[]'::jsonb;

create table if not exists product_reviews (
  id uuid primary key default gen_random_uuid(),
  resto_id uuid not null references restaurants (id) on delete cascade,
  product_id text not null references products (id) on delete cascade,

  
  
  customer_email text not null,
  customer_name text not null,

  rating smallint not null check (rating between 1 and 5),
  comment text,

  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),

  
  
  unique (product_id, customer_email)
);

create index if not exists product_reviews_product_idx
  on product_reviews (product_id, created_at desc);

create index if not exists product_reviews_resto_idx
  on product_reviews (resto_id);


-- ── cashier_shift.sql ─────────────────────────────────────────────────

create table if not exists cashier_shifts (
  id uuid primary key default gen_random_uuid(),
  resto_id uuid not null references restaurants (id) on delete cascade,

  
  
  
  employee_email text not null,
  employee_name text,

  opened_at timestamptz not null default now(),

  
  
  opening_cash bigint not null default 0 check (opening_cash >= 0),

  closed_at timestamptz,

  
  counted_cash bigint check (counted_cash >= 0),

  
  
  
  expected_cash bigint,

  
  
  
  
  
  difference bigint,

  note text,

  closed_by text,

  created_at timestamptz not null default now()
);

create index if not exists cashier_shifts_resto_idx
  on cashier_shifts (resto_id, opened_at desc);

create unique index if not exists cashier_shifts_satu_terbuka
  on cashier_shifts (resto_id)
  where closed_at is null;


-- ── product_review_per_order.sql ──────────────────────────────────────

alter table product_reviews
  add column if not exists order_id uuid references orders (id) on delete cascade;

alter table product_reviews
  drop constraint if exists product_reviews_product_id_customer_email_key;

create unique index if not exists product_reviews_order_menu_orang
  on product_reviews (order_id, product_id, customer_email);

create unique index if not exists product_reviews_lama_satu_per_menu
  on product_reviews (product_id, customer_email)
  where order_id is null;

create index if not exists product_reviews_order_idx
  on product_reviews (order_id);


-- ── cash_variance.sql ─────────────────────────────────────────────────

alter table gl_accounts drop constraint if exists gl_accounts_payment_method_check;

alter table gl_accounts add constraint gl_accounts_payment_method_check
  check (
    payment_method in
    ('cash', 'qris', 'qris_static', 'transfer', 'petty_cash',
     'income_aggregate', 'total_balance',
     'ppn', 'service', 'app_fee', 'suspense', 'suspense_petty', 'gateway_fee', 'discount',
     'subscription', 'subscription_discount', 'voucher', 'voucher_redeem',
     'capital', 'cash_variance', 'other_income',
     'cash_pickup', 'company_cash', 'company_bank', 'opening_balance'));

alter table gl_journal_entries drop constraint if exists gl_journal_entries_reference_type_check;

alter table gl_journal_entries add constraint gl_journal_entries_reference_type_check
  check (
    reference_type in
    ('order', 'order_discount', 'expense', 'petty_cash', 'cash_deposit',
     'billing', 'billing_discount', 'voucher', 'capital', 'cash_variance',
     'other_income', 'company_deposit', 'opening_balance'));

create table if not exists cash_variances (
  id uuid primary key default gen_random_uuid(),
  resto_id uuid not null references restaurants (id) on delete cascade,

  
  shift_id uuid not null unique
    references cashier_shifts (id) on delete cascade,

  
  
  
  employee_email text not null,
  employee_name text,

  
  amount bigint not null check (amount > 0),

  status text not null default 'open' check (status in ('open', 'settled')),

  note text,

  created_at timestamptz not null default now(),
  settled_at timestamptz,
  settled_by text,
  settle_note text
);

create index if not exists cash_variances_resto_idx
  on cash_variances (resto_id, status, created_at desc);


-- ── cash_variance_lebih.sql ───────────────────────────────────────────

alter table cash_variances
  add column if not exists kind text not null default 'kurang';

alter table cash_variances drop constraint if exists cash_variances_kind_check;

alter table cash_variances add constraint cash_variances_kind_check
  check (kind in ('kurang', 'lebih'));

alter table cash_variances
  add column if not exists resolution text;

alter table cash_variances drop constraint if exists cash_variances_resolution_check;

alter table cash_variances add constraint cash_variances_resolution_check
  check (resolution is null
         or resolution in ('dibayar', 'input_penjualan', 'pendapatan'));

alter table gl_accounts drop constraint if exists gl_accounts_payment_method_check;

alter table gl_accounts add constraint gl_accounts_payment_method_check
  check (
    payment_method in
    ('cash', 'qris', 'qris_static', 'transfer', 'petty_cash',
     'income_aggregate', 'total_balance',
     'ppn', 'service', 'app_fee', 'suspense', 'suspense_petty', 'gateway_fee', 'discount',
     'subscription', 'subscription_discount', 'voucher', 'voucher_redeem',
     'capital', 'cash_variance', 'other_income',
     'cash_pickup', 'company_cash', 'company_bank', 'opening_balance'));

alter table cash_variances
  add column if not exists settle_method text;

alter table cash_variances drop constraint if exists cash_variances_settle_method_check;

alter table cash_variances add constraint cash_variances_settle_method_check
  check (settle_method is null or settle_method in ('cash', 'transfer'));


-- ── foto_menu_storage.sql ─────────────────────────────────────────────

alter table products
  add column if not exists photo_url text;


-- ── merchant_email.sql ────────────────────────────────────────────────

alter table restaurants add column if not exists email text;


-- ── tagihan_ikut_tanggal.sql ──────────────────────────────────────────

alter table billing_invoices drop constraint if exists billing_invoices_status_check;

alter table billing_invoices add constraint billing_invoices_status_check
  check (status in ('unpaid', 'review', 'paid', 'waived', 'cancelled'));


-- ── qris_statis.sql ───────────────────────────────────────────────────

alter table settings add column if not exists allow_cash boolean not null default true;

alter table settings add column if not exists allow_qris boolean not null default true;

alter table settings add column if not exists allow_qris_static boolean not null default false;

alter table settings add column if not exists allow_transfer boolean not null default true;

alter table settings add column if not exists qris_static_url text;

alter table settings add column if not exists qris_static_payload text;

alter table settings drop constraint if exists settings_metode_aktif_check;

alter table settings add constraint settings_metode_aktif_check
  check (allow_cash or allow_qris or allow_qris_static or allow_transfer);

alter table settings drop constraint if exists settings_qris_static_check;

-- Base64 ikut diterima. Gambarnya pindah dari Supabase Storage ke
-- base64, dan sejak itu `qris_static_url` SELALU null — aturan yang
-- cuma menerima url membuat saklarnya tidak pernah bisa menyala, dan QR
-- yang baru diunggah terlihat lenyap. Lihat qris_statis_tanpa_url.sql.
alter table settings add constraint settings_qris_static_check
  check (
    (not allow_qris_static)
    or qris_static_url is not null
    or qris_static_base64 is not null
  );

alter table gl_accounts drop constraint if exists gl_accounts_payment_method_check;

alter table gl_accounts add constraint gl_accounts_payment_method_check
  check (
    payment_method in
    ('cash', 'qris', 'qris_static', 'transfer', 'petty_cash',
     'income_aggregate', 'total_balance',
     'ppn', 'service', 'app_fee', 'suspense', 'suspense_petty', 'gateway_fee', 'discount',
     'subscription', 'subscription_discount', 'voucher', 'voucher_redeem',
     'capital', 'cash_variance', 'other_income',
     'cash_pickup', 'company_cash', 'company_bank', 'opening_balance'));


-- ── tutup_buku_harian.sql ─────────────────────────────────────────────

create table if not exists daily_settlements (
  id uuid primary key default gen_random_uuid(),
  resto_id uuid not null references restaurants (id) on delete cascade,

  
  
  
  settled_on date not null,

  
  cash_expected bigint not null default 0,
  qris_expected bigint not null default 0,
  qris_static_expected bigint not null default 0,
  transfer_expected bigint not null default 0,

  
  
  
  
  
  
  
  
  
  cash_counted bigint not null default 0,
  qris_settled bigint not null default 0,
  qris_static_settled bigint not null default 0,
  transfer_settled bigint not null default 0,

  
  
  gateway_fee bigint not null default 0,

  status text not null default 'open'
    check (status in ('open', 'settled')),

  note text,
  settled_by text,
  settled_at timestamptz,
  created_at timestamptz not null default now(),

  
  
  unique (resto_id, settled_on)
);

create index if not exists daily_settlements_resto_idx
  on daily_settlements (resto_id, settled_on desc);


-- ── rekening_perusahaan.sql ───────────────────────────────────────────

create table if not exists bank_accounts (
  id uuid primary key default gen_random_uuid(),

  bank_name text not null,
  account_number text not null,
  account_holder text not null,

  
  
  
  
  label text,

  active boolean not null default true,

  created_by text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create unique index if not exists bank_accounts_unik
  on bank_accounts (lower(bank_name), account_number);

create table if not exists resto_bank_accounts (
  resto_id uuid not null references restaurants (id) on delete cascade,
  bank_account_id uuid not null references bank_accounts (id) on delete cascade,

  
  
  
  
  
  is_primary boolean not null default false,

  created_at timestamptz not null default now(),
  primary key (resto_id, bank_account_id)
);

create unique index if not exists resto_bank_accounts_satu_utama
  on resto_bank_accounts (resto_id)
  where is_primary;

create index if not exists resto_bank_accounts_rekening_idx
  on resto_bank_accounts (bank_account_id);


-- ── setor_dan_pickup.sql ──────────────────────────────────────────────

alter table cash_deposits
  add column if not exists bank_account_id uuid references bank_accounts (id);

alter table cash_deposits
  add column if not exists method text not null default 'setor';

alter table cash_deposits drop constraint if exists cash_deposits_method_check;

alter table cash_deposits add constraint cash_deposits_method_check
  check (method in ('setor', 'pickup'));

alter table cash_deposits add column if not exists picked_up_by text;

alter table cash_deposits add column if not exists seal_number text;

alter table cash_deposits drop constraint if exists cash_deposits_pickup_check;

alter table cash_deposits add constraint cash_deposits_pickup_check
  check (method <> 'pickup'
         or coalesce(btrim(picked_up_by), '') <> '');

create index if not exists cash_deposits_rekening_idx
  on cash_deposits (bank_account_id);


-- ── mutasi_bank.sql ───────────────────────────────────────────────────

create table if not exists bank_mutations (
  id uuid primary key default gen_random_uuid(),

  
  
  
  bank_account_id uuid not null references bank_accounts (id) on delete cascade,

  mutated_on date not null,

  
  
  
  
  amount bigint not null check (amount > 0),
  direction text not null check (direction in ('in', 'out')),

  description text,

  
  
  
  reference text,

  
  
  
  
  
  
  
  
  
  matched_kind text
    check (matched_kind is null
           or matched_kind in ('deposit', 'order', 'gateway', 'other')),
  matched_id text,
  matched_by text,
  matched_at timestamptz,

  note text,
  created_by text,
  created_at timestamptz not null default now(),

  
  constraint bank_mutations_match_check
    check (matched_kind is null
           or matched_kind = 'other'
           or coalesce(btrim(matched_id), '') <> '')
);

create unique index if not exists bank_mutations_acuan_unik
  on bank_mutations (bank_account_id, reference)
  where reference is not null and btrim(reference) <> '';

create unique index if not exists bank_mutations_sasaran_unik
  on bank_mutations (matched_kind, matched_id)
  where matched_kind is not null and matched_kind <> 'other';

create index if not exists bank_mutations_rekening_idx
  on bank_mutations (bank_account_id, mutated_on desc);

create index if not exists bank_mutations_belum_cocok_idx
  on bank_mutations (bank_account_id, mutated_on desc)
  where matched_kind is null;


-- ── cara_tagih.sql ────────────────────────────────────────────────────

alter table resto_billing
  add column if not exists payment_method text not null default 'va';

alter table resto_billing drop constraint if exists resto_billing_payment_method_check;

alter table resto_billing add constraint resto_billing_payment_method_check
  check (payment_method in ('va', 'transfer'));


-- ── terima_cash_pickup.sql ────────────────────────────────────────────

alter table gl_accounts drop constraint if exists gl_accounts_payment_method_check;

alter table gl_accounts add constraint gl_accounts_payment_method_check
  check (
    payment_method in
    ('cash', 'qris', 'qris_static', 'transfer', 'petty_cash',
     'income_aggregate', 'total_balance',
     'ppn', 'service', 'app_fee', 'suspense', 'suspense_petty', 'gateway_fee', 'discount',
     'subscription', 'subscription_discount', 'voucher', 'voucher_redeem',
     'capital', 'cash_variance', 'other_income',
     'cash_pickup', 'company_cash', 'company_bank', 'opening_balance'));

alter table cash_deposits add column if not exists received_at timestamptz;

alter table cash_deposits add column if not exists received_by text;

alter table cash_deposits add column if not exists received_by_name text;

alter table cash_deposits add column if not exists received_amount bigint;

alter table cash_deposits add column if not exists received_seal text;

alter table cash_deposits add column if not exists receipt_proof text;


-- ── uam_menu.sql ──────────────────────────────────────────────────────

create table if not exists menu_access (
  resto_id uuid not null references restaurants (id) on delete cascade,

  
  
  
  
  
  role text not null,

  
  menu_key text not null,

  
  level text not null default 'edit',

  updated_by text,
  updated_at timestamptz not null default now(),

  primary key (resto_id, role, menu_key)
);

alter table menu_access drop constraint if exists menu_access_role_check;

alter table menu_access add constraint menu_access_role_check
  check (role in ('owner', 'admin', 'finance', 'kasir', 'chef'));

alter table menu_access drop constraint if exists menu_access_level_check;

alter table menu_access add constraint menu_access_level_check
  check (level in ('none', 'view', 'edit'));


-- ── layar_pelanggan_rinci.sql ─────────────────────────────────────────

alter table customer_displays add column if not exists payment_method text;

alter table customer_displays add column if not exists items jsonb;

alter table customer_displays add column if not exists qr_image_url text;

alter table customer_displays add column if not exists bank_name text;

alter table customer_displays add column if not exists account_number text;

alter table customer_displays add column if not exists account_holder text;


-- ── saldo_perusahaan.sql ──────────────────────────────────────────────

alter table gl_accounts drop constraint if exists gl_accounts_payment_method_check;

alter table gl_accounts add constraint gl_accounts_payment_method_check
  check (
    payment_method in
    ('cash', 'qris', 'qris_static', 'transfer', 'petty_cash',
     'income_aggregate', 'total_balance',
     'ppn', 'service', 'app_fee', 'suspense', 'suspense_petty', 'gateway_fee', 'discount',
     'subscription', 'subscription_discount', 'voucher', 'voucher_redeem',
     'capital', 'cash_variance', 'other_income',
     'cash_pickup', 'company_cash', 'company_bank', 'opening_balance'));

alter table expenses
  add column if not exists fund_source text not null default 'petty';

alter table expenses drop constraint if exists expenses_fund_source_check;

alter table expenses add constraint expenses_fund_source_check
  check (fund_source in ('petty', 'cash', 'bank'));

create table if not exists company_deposits (
  id uuid primary key default gen_random_uuid(),
  resto_id uuid not null references restaurants (id) on delete cascade,
  amount bigint not null check (amount > 0),

  
  
  
  bank_account_id uuid references bank_accounts (id),

  note text,
  proof_base64 text,

  created_by text,
  created_at timestamptz not null default now()
);

create index if not exists company_deposits_resto_idx
  on company_deposits (resto_id, created_at desc);

alter table gl_journal_entries drop constraint if exists gl_journal_entries_reference_type_check;

alter table gl_journal_entries add constraint gl_journal_entries_reference_type_check
  check (
    reference_type in
    ('order', 'order_discount', 'expense', 'petty_cash', 'cash_deposit',
     'billing', 'billing_discount', 'voucher', 'capital', 'cash_variance',
     'other_income', 'company_deposit', 'opening_balance'));


-- ── jurnal_bank_terjadwal.sql ─────────────────────────────────────────

create extension if not exists pg_cron with schema extensions;

alter table balance_topups
  add column if not exists destination text not null default 'bank';

alter table balance_topups drop constraint if exists balance_topups_destination_check;

alter table balance_topups add constraint balance_topups_destination_check
  check (destination in ('cash', 'bank'));


-- ── saldo_awal.sql ────────────────────────────────────────────────────

alter table gl_accounts drop constraint if exists gl_accounts_payment_method_check;

alter table gl_accounts add constraint gl_accounts_payment_method_check
  check (
    payment_method in
    ('cash', 'qris', 'qris_static', 'transfer', 'petty_cash',
     'income_aggregate', 'total_balance',
     'ppn', 'service', 'app_fee', 'suspense', 'suspense_petty', 'gateway_fee', 'discount',
     'subscription', 'subscription_discount', 'voucher', 'voucher_redeem',
     'capital', 'cash_variance', 'other_income',
     'cash_pickup', 'company_cash', 'company_bank', 'opening_balance'));

alter table gl_journal_entries drop constraint if exists gl_journal_entries_reference_type_check;

alter table gl_journal_entries add constraint gl_journal_entries_reference_type_check
  check (
    reference_type in
    ('order', 'order_discount', 'expense', 'petty_cash', 'cash_deposit',
     'billing', 'billing_discount', 'voucher', 'capital', 'cash_variance',
     'other_income', 'company_deposit', 'opening_balance'));


-- ── layar_pelanggan_rincian_biaya.sql ─────────────────────────────────

alter table customer_displays add column if not exists breakdown jsonb;


-- ── absensi_payroll.sql ───────────────────────────────────────────────

create table if not exists employee_faces (
  resto_id uuid not null references restaurants (id) on delete cascade,
  employee_email text not null,

  
  
  
  embedding double precision[] not null,

  
  
  
  model text not null default 'mobilefacenet-192',

  
  foto_url text,

  registered_at timestamptz not null default now(),

  
  
  reset_count integer not null default 0,

  primary key (resto_id, employee_email)
);

create table if not exists attendance (
  id uuid primary key default gen_random_uuid(),
  resto_id uuid not null references restaurants (id) on delete cascade,
  employee_email text not null,

  
  
  
  tanggal date not null,

  
  status text not null default 'hadir'
    check (status in ('hadir', 'izin', 'sakit', 'cuti', 'alpa')),

  masuk_at timestamptz,
  masuk_lat double precision,
  masuk_lng double precision,
  masuk_jarak_m integer,
  masuk_skor double precision,
  masuk_foto_url text,

  pulang_at timestamptz,
  pulang_lat double precision,
  pulang_lng double precision,
  pulang_jarak_m integer,
  pulang_skor double precision,
  pulang_foto_url text,

  
  alasan text,
  bukti_url text,

  
  
  
  
  
  
  
  potong_gaji boolean not null default false,

  diputuskan_oleh text,
  created_at timestamptz not null default now(),

  
  
  
  unique (resto_id, employee_email, tanggal)
);

create index if not exists idx_attendance_resto_tgl
  on attendance (resto_id, tanggal);

create table if not exists payroll_settings (
  resto_id uuid primary key references restaurants (id) on delete cascade,

  
  
  tanggal_gajian integer not null default 25
    check (tanggal_gajian between 1 and 28),

  
  
  
  
  hari_kerja_periode integer not null default 25
    check (hari_kerja_periode between 1 and 31),

  
  
  bpjs_kesehatan_persen numeric(5, 2) not null default 0
    check (bpjs_kesehatan_persen >= 0 and bpjs_kesehatan_persen <= 100),
  bpjs_tk_persen numeric(5, 2) not null default 0
    check (bpjs_tk_persen >= 0 and bpjs_tk_persen <= 100),

  
  
  
  
  
  radius_absen_m integer not null default 150
    check (radius_absen_m between 20 and 5000),

  updated_at timestamptz not null default now(),
  updated_by text
);

create table if not exists employee_payroll (
  resto_id uuid not null references restaurants (id) on delete cascade,
  employee_email text not null,

  gaji_pokok bigint not null default 0 check (gaji_pokok >= 0),

  
  tunjangan bigint not null default 0 check (tunjangan >= 0),

  bank_name text,
  account_number text,
  account_holder text,

  updated_at timestamptz not null default now(),
  updated_by text,

  primary key (resto_id, employee_email)
);

create table if not exists employee_face_resets (
  id uuid primary key default gen_random_uuid(),
  resto_id uuid not null,
  employee_email text not null,
  oleh text,
  created_at timestamptz not null default now()
);


-- ── paket_langganan.sql ───────────────────────────────────────────────

create table if not exists paket_langganan (
  kode text primary key check (kode in ('basic', 'premium')),
  nama text not null,
  harga_bulanan bigint not null check (harga_bulanan >= 0),
  keterangan text,
  urutan smallint not null default 0,
  updated_at timestamptz not null default now(),
  updated_by text
);

alter table resto_billing add column if not exists paket text;

alter table resto_billing drop constraint if exists resto_billing_paket_check;

alter table resto_billing add constraint resto_billing_paket_check
  check (paket is null or paket in ('basic', 'premium'));

alter table resto_billing add column if not exists trial_until date;

alter table resto_billing add column if not exists trial_days integer;

alter table menu_access add column if not exists sumber text not null
  default 'manual';

alter table menu_access drop constraint if exists menu_access_sumber_check;

alter table menu_access add constraint menu_access_sumber_check
  check (sumber in ('manual', 'paket', 'bawaan'));

create table if not exists subscription_requests (
  id uuid primary key default gen_random_uuid(),
  resto_id uuid not null references restaurants (id) on delete cascade,

  paket text not null check (paket in ('basic', 'premium')),

  
  
  
  
  
  
  harga bigint not null check (harga >= 0),

  
  
  
  status text not null default 'verifikasi'
    check (status in ('verifikasi', 'selesai', 'ditolak')),

  
  
  
  bukti_url text not null,

  catatan text,

  diajukan_oleh text,
  diajukan_at timestamptz not null default now(),

  diputuskan_oleh text,
  diputuskan_at timestamptz,
  alasan_tolak text
);

create index if not exists idx_subscription_requests_status
  on subscription_requests (status, diajukan_at desc);

create index if not exists idx_subscription_requests_resto
  on subscription_requests (resto_id, diajukan_at desc);

create unique index if not exists idx_subscription_requests_satu_aktif
  on subscription_requests (resto_id) where status = 'verifikasi';

alter table app_announcements add column if not exists resto_id uuid;


-- ── paket_trial_rapi.sql ──────────────────────────────────────────────

alter table resto_billing add column if not exists trial_paket text;

alter table resto_billing drop constraint if exists resto_billing_trial_paket_check;

alter table resto_billing add constraint resto_billing_trial_paket_check
  check (trial_paket is null or trial_paket in ('basic', 'premium'));


-- ── wajah_geometri.sql ────────────────────────────────────────────────

alter table attendance add column if not exists masuk_ragu boolean
  not null default false;

alter table attendance add column if not exists pulang_ragu boolean
  not null default false;


-- ── wajah_facenet.sql ─────────────────────────────────────────────────

alter table employee_faces
  add column if not exists setuju_versi text,
  add column if not exists setuju_at timestamptz;


-- ── hentikan_langganan.sql ────────────────────────────────────────────

alter table resto_billing
  add column if not exists dihentikan_at timestamptz,
  add column if not exists aktif_sampai date,
  add column if not exists alasan_berhenti text;


-- ── setelan_platform.sql ──────────────────────────────────────────────

create table if not exists setelan_platform (
  kunci text primary key,
  nilai text not null,
  updated_at timestamptz not null default now(),
  updated_by text
);

alter table setelan_platform drop constraint if exists setelan_platform_tautan_https;

alter table setelan_platform add constraint setelan_platform_tautan_https
  check (kunci not like 'tautan_%' or nilai ~ '^https://[^\s]+$');


-- ── bukti_bayar_qris_statis.sql ───────────────────────────────────────

alter table orders add column if not exists bukti_bayar_url text;


-- ── gambar_base64.sql ─────────────────────────────────────────────────

alter table orders add column if not exists bukti_bayar_base64 text;

alter table subscription_requests add column if not exists bukti_base64 text;

alter table subscription_requests alter column bukti_url drop not null;

alter table attendance
  add column if not exists masuk_foto_base64 text,
  add column if not exists pulang_foto_base64 text,
  add column if not exists bukti_base64 text;

alter table employee_faces add column if not exists foto_base64 text;

alter table settings add column if not exists qris_static_base64 text;

create table if not exists product_photos (
  product_id text primary key,
  resto_id uuid not null,
  base64 text not null,
  updated_at timestamptz not null default now()
);

create index if not exists product_photos_resto_idx
  on product_photos (resto_id);


-- ── support_tickets.sql ───────────────────────────────────────────────

create table if not exists support_tickets (
  id uuid primary key default gen_random_uuid(),

  
  
  reporter_email text not null,
  reporter_name text,

  
  
  
  reporter_kind text not null default 'customer'
    check (reporter_kind in ('customer', 'merchant')),

  
  resto_id uuid references restaurants (id) on delete set null,

  subject text not null,

  
  
  
  
  status text not null default 'open'
    check (status in ('open', 'on_progress', 'confirm_customer', 'closed')),

  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),

  
  
  last_message_at timestamptz,
  last_message_body text,
  last_message_from_admin boolean not null default false,

  
  
  
  reporter_read_at timestamptz,
  admin_read_at timestamptz,

  closed_at timestamptz,
  closed_by text,

  
  
  
  auto_closed boolean not null default false
);

create index if not exists support_tickets_reporter_idx
  on support_tickets (reporter_email, created_at desc);

create index if not exists support_tickets_status_idx
  on support_tickets (status, last_message_at desc);

create table if not exists support_messages (
  id uuid primary key default gen_random_uuid(),
  ticket_id uuid not null references support_tickets (id) on delete cascade,

  sender_email text not null,
  sender_name text,

  
  
  
  from_admin boolean not null default false,

  body text not null,

  
  
  
  photo_base64 text,

  
  
  
  is_system boolean not null default false,

  created_at timestamptz not null default now()
);

create index if not exists support_messages_ticket_idx
  on support_messages (ticket_id, created_at);


-- ── support_auto_reply.sql ────────────────────────────────────────────

alter table support_tickets
  add column if not exists last_reporter_at timestamptz,
  add column if not exists last_admin_at timestamptz;


-- ── support_pesan_kembar.sql ──────────────────────────────────────────

create unique index if not exists support_messages_tanpa_kembar
  on support_messages (
    ticket_id,
    sender_email,
    md5(body),
    date_trunc('second', timezone('UTC', created_at)));

create unique index if not exists support_messages_satu_sapaan
  on support_messages (ticket_id)
  where sender_email = 'system:greeting';


-- ── uam_paket.sql ─────────────────────────────────────────────────────

create table if not exists paket_menu_access (
  
  paket text not null,

  
  
  
  
  menu_key text not null,

  
  level text not null default 'edit',

  updated_by text,
  updated_at timestamptz not null default now(),

  primary key (paket, menu_key)
);

alter table paket_menu_access drop constraint if exists paket_menu_access_paket_check;

alter table paket_menu_access add constraint paket_menu_access_paket_check
  check (paket in ('basic', 'premium'));

alter table paket_menu_access drop constraint if exists paket_menu_access_level_check;

alter table paket_menu_access add constraint paket_menu_access_level_check
  check (level in ('none', 'view', 'edit'));


-- ── transfer_saldo_cash.sql ───────────────────────────────────────────

create table if not exists cash_transfers (
  id uuid primary key default gen_random_uuid(),
  resto_id uuid not null references restaurants(id),
  amount integer not null check (amount > 0),

  
  
  
  
  
  
  
  
  
  proof_base64 text,

  note text,

  
  
  created_by text not null,
  created_at timestamptz not null default now()
);

create index if not exists cash_transfers_resto_waktu_idx
  on cash_transfers (resto_id, created_at desc);


-- ── employee_jejak_audit.sql ──────────────────────────────────────────

alter table employees
  add column if not exists created_date timestamptz not null default now(),
  add column if not exists updated_date timestamptz not null default now(),
  add column if not exists last_login timestamptz,
  add column if not exists is_delete smallint not null default 0;

create index if not exists idx_employees_hidup
  on employees (resto_id) where is_delete = 0;


-- ── resto_uuid_employee_resto.sql ─────────────────────────────────────

alter table restaurants alter column id type uuid using id::uuid;

alter table restaurants alter column id set default gen_random_uuid();

alter table employees drop column if exists resto_id;

create unique index if not exists employees_email_uidx
  on employees (email) where is_delete = 0;

create table if not exists employee_resto (
  uuid uuid primary key default gen_random_uuid(),
  employee_uuid uuid not null references employees (id) on delete cascade,
  resto_uuid uuid not null references restaurants (id) on delete cascade,
  created_date timestamptz not null default now(),
  updated_date timestamptz not null default now(),
  
  
  
  is_delete smallint not null default 0 check (is_delete in (0, 1))
);

create unique index if not exists employee_resto_uidx
  on employee_resto (employee_uuid, resto_uuid) where is_delete = 0;

create index if not exists idx_employee_resto_resto
  on employee_resto (resto_uuid) where is_delete = 0;

create index if not exists idx_employee_resto_employee
  on employee_resto (employee_uuid) where is_delete = 0;

