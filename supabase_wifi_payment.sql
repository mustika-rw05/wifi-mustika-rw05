-- WIFI PAYMENT: skema dan keamanan Supabase
-- Jalankan di SQL Editor. Tidak memakai Secret Key di browser.

create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  role text not null default 'admin' check (role in ('admin'))
);
create table if not exists public.customers (
  id text primary key, code text not null unique, name text not null,
  category text not null default 'REGULER' check (category in ('REGULER','FASUM')),
  plan text not null default '200 Mbps', price numeric(14,2) not null default 100000,
  admin_fee numeric(14,2) not null default 5000, phone text, active boolean not null default true,
  address text, rt text, installation_date date, installation_note text, created_at timestamptz not null default now()
);
create table if not exists public.bills (
  id text primary key, code text not null unique,
  customer_id text not null references public.customers(id),
  period text not null, due date not null, tariff numeric(14,2) not null default 100000,
  admin_fee numeric(14,2) not null default 5000, amount numeric(14,2) not null default 105000,
  status text not null default 'Belum bayar' check(status in ('Belum bayar','Lunas')),
  created_at timestamptz not null default now(), unique(customer_id,period)
);
create table if not exists public.payments (
  id text primary key, code text not null unique,
  bill_id text not null references public.bills(id),
  customer_id text not null references public.customers(id),
  period text not null, date date not null, method text not null,
  amount numeric(14,2) not null, note text, created_at timestamptz not null default now()
);
create table if not exists public.app_settings (
  id integer primary key default 1 check(id=1), name text, phone text, address text,
  updated_at timestamptz not null default now()
);

-- Penyesuaian aman untuk tabel customers yang sudah ada.
alter table public.customers add column if not exists category text not null default 'REGULER';
-- ID lama berawalan F otomatis diklasifikasikan sebagai FASUM.
update public.customers set category='FASUM' where upper(code) like 'F%' and category<>'FASUM';
update public.customers set category='REGULER' where category is null or category not in ('REGULER','FASUM');
do $$ begin
  if not exists (select 1 from pg_constraint where conname='customers_category_check' and conrelid='public.customers'::regclass) then
    alter table public.customers add constraint customers_category_check check (category in ('REGULER','FASUM'));
  end if;
end $$;
alter table public.customers add column if not exists plan text not null default '200 Mbps';
alter table public.customers add column if not exists price numeric(14,2) not null default 100000;
alter table public.customers add column if not exists admin_fee numeric(14,2) not null default 5000;
alter table public.customers add column if not exists phone text;
alter table public.customers add column if not exists active boolean not null default true;
alter table public.customers add column if not exists address text;
alter table public.customers add column if not exists rt text;
alter table public.customers add column if not exists installation_date date;
alter table public.customers add column if not exists installation_note text;
-- FASUM selalu gratis; riwayat tagihan/pembayaran lama tidak dihapus.
update public.customers set price=0, admin_fee=0 where category='FASUM';
alter table public.bills add column if not exists tariff numeric(14,2) not null default 100000;
alter table public.bills add column if not exists admin_fee numeric(14,2) not null default 5000;
alter table public.bills add column if not exists amount numeric(14,2) not null default 105000;
alter table public.bills add column if not exists status text not null default 'Belum bayar';
alter table public.payments add column if not exists note text;

alter table public.profiles enable row level security;
alter table public.customers enable row level security;
alter table public.bills enable row level security;
alter table public.payments enable row level security;
alter table public.app_settings enable row level security;

create or replace function public.is_admin()
returns boolean language sql security definer set search_path=''
stable as $$
  select exists(select 1 from public.profiles p where p.id=(select auth.uid()) and p.role='admin');
$$;

drop policy if exists "Admin read own profile" on public.profiles;
create policy "Admin read own profile" on public.profiles
for select to authenticated using (id=(select auth.uid()) and public.is_admin());

drop policy if exists "Admin manage customers" on public.customers;
create policy "Admin manage customers" on public.customers
for all to authenticated using (public.is_admin()) with check (public.is_admin());
drop policy if exists "Admin manage bills" on public.bills;
create policy "Admin manage bills" on public.bills
for all to authenticated using (public.is_admin()) with check (public.is_admin());
drop policy if exists "Admin manage payments" on public.payments;
create policy "Admin manage payments" on public.payments
for all to authenticated using (public.is_admin()) with check (public.is_admin());
drop policy if exists "Admin manage settings" on public.app_settings;
create policy "Admin manage settings" on public.app_settings
for all to authenticated using (public.is_admin()) with check (public.is_admin());

revoke all on public.profiles,public.customers,public.bills,public.payments,public.app_settings from anon;
grant select on public.profiles to authenticated;
grant select,insert,update,delete on public.customers,public.bills,public.payments,public.app_settings to authenticated;
insert into public.app_settings(id) values(1) on conflict(id) do nothing;
