-- =====================================================================
-- সাজনী — নতুন Supabase প্রজেক্টের মূল সেটআপ (টেবিল, নিরাপত্তা, অর্ডার ফাংশন)
-- =====================================================================
create extension if not exists pgcrypto;

-- ---------- অ্যাডমিন চেনার ব্যবস্থা ----------
create table if not exists public.sj_admins (uid uuid primary key);
alter table public.sj_admins enable row level security;

create or replace function public.is_sj_admin() returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.sj_admins where uid = auth.uid())
$$;
grant execute on function public.is_sj_admin() to anon, authenticated;

-- ---------- টেবিল ----------
create table if not exists public.categories (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  slug text not null unique,
  dept text not null default 'clothing',
  hidden boolean not null default false,
  sort_order int,
  created_at timestamptz not null default now()
);

create table if not exists public.products (
  id text primary key default gen_random_uuid()::text,
  name text not null,
  category text,
  price numeric not null default 0,
  discount numeric not null default 0,
  stock int not null default 0,
  active boolean not null default true,
  image text default '',
  images jsonb not null default '[]'::jsonb,
  brand text default '',
  model text default '',
  warranty text default '',
  color text default '',
  connectivity text default '',
  battery_life text default '',
  compatibility text default '',
  description text default '',
  specifications jsonb,
  is_deal boolean not null default false,
  highlights text default '',
  dept text not null default 'clothing',
  colors jsonb,
  size_chart jsonb,
  variants jsonb,
  sale_starts_at timestamptz,
  sale_ends_at timestamptz,
  sort_order int,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists products_active_idx on public.products(active, created_at desc);

create table if not exists public.product_costs (
  product_id text primary key,
  cost numeric not null default 0,
  updated_at timestamptz not null default now()
);

create sequence if not exists public.sj_order_seq start 1001;
create table if not exists public.orders (
  id uuid primary key default gen_random_uuid(),
  order_number text unique,
  customer_name text,
  phone text,
  address text,
  district text,
  upazila text,
  note text,
  items jsonb not null default '[]'::jsonb,
  subtotal numeric not null default 0,
  delivery_charge numeric not null default 0,
  discount_amount numeric not null default 0,
  coupon_code text,
  total numeric not null default 0,
  payment_method text,
  transaction_id text,
  status text not null default 'Pending',
  courier text,
  tracking_no text,
  advance_paid numeric,
  return_charge_paid boolean,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists orders_phone_idx on public.orders(phone, created_at desc);
create index if not exists orders_created_idx on public.orders(created_at desc);

create table if not exists public.coupons (
  id uuid primary key default gen_random_uuid(),
  code text not null unique,
  type text not null default 'percent',
  value numeric not null default 0,
  min_order numeric not null default 0,
  max_uses int,
  used_count int not null default 0,
  starts_at timestamptz,
  expires_at timestamptz,
  show_public boolean not null default true,
  note text,
  active boolean not null default true,
  created_at timestamptz not null default now()
);

create table if not exists public.offers (
  id uuid primary key default gen_random_uuid(),
  title text not null,
  offer_type text,
  description text default '',
  discount_percent numeric default 0,
  combo_price numeric,
  product_ids jsonb not null default '[]'::jsonb,
  starts_at timestamptz,
  ends_at timestamptz,
  active boolean not null default true,
  created_at timestamptz not null default now()
);

create table if not exists public.offer_tiers (
  id uuid primary key default gen_random_uuid(),
  threshold numeric not null,
  kind text not null default 'flat',
  value numeric not null default 0,
  bonus_text text,
  active boolean not null default true,
  created_at timestamptz not null default now()
);

create table if not exists public.delivery_settings (
  id int primary key default 1,
  dhaka_charge numeric not null default 60,
  suburban_charge numeric not null default 100,
  nearby_charge numeric not null default 100,
  outside_charge numeric not null default 130,
  nearby_districts text,
  free_delivery numeric,
  updated_at timestamptz not null default now()
);

create table if not exists public.payment_settings (
  id int primary key default 1,
  cod_enabled boolean not null default true,
  bkash_enabled boolean not null default true,
  nagad_enabled boolean not null default true,
  bkash_number text default '',
  nagad_number text default '',
  updated_at timestamptz not null default now()
);

create table if not exists public.store_settings (
  id int primary key default 1,
  store_name text default 'Sajoni',
  phone text default '',
  email text default '',
  address text default '',
  support_hours text default '',
  theme jsonb,
  cart_theme jsonb,
  size_guide jsonb,
  policies jsonb,
  social jsonb,
  variants_on boolean,
  col_picker boolean,
  show_tracking boolean not null default true,
  updated_at timestamptz not null default now()
);

create table if not exists public.incomplete_orders (
  id uuid primary key default gen_random_uuid(),
  name text,
  phone text not null unique,
  items jsonb not null default '[]'::jsonb,
  total numeric not null default 0,
  contacted boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.blocked_phones (
  id uuid primary key default gen_random_uuid(),
  phone text,
  phone_key text not null unique,
  reason text default '',
  created_at timestamptz not null default now()
);

create table if not exists public.expenses (
  id bigint generated by default as identity primary key,
  day date not null default (now() at time zone 'Asia/Dhaka')::date,
  kind text,
  amount numeric not null default 0,
  note text,
  created_at timestamptz not null default now()
);

-- ---------- নিরাপত্তা (RLS) ----------
alter table public.categories        enable row level security;
alter table public.products          enable row level security;
alter table public.product_costs     enable row level security;
alter table public.orders            enable row level security;
alter table public.coupons           enable row level security;
alter table public.offers            enable row level security;
alter table public.offer_tiers       enable row level security;
alter table public.delivery_settings enable row level security;
alter table public.payment_settings  enable row level security;
alter table public.store_settings    enable row level security;
alter table public.incomplete_orders enable row level security;
alter table public.blocked_phones    enable row level security;
alter table public.expenses          enable row level security;

-- অ্যাডমিন: সব টেবিলে পূর্ণ অধিকার
do $$
declare t text;
begin
  foreach t in array array['categories','products','product_costs','orders','coupons','offers','offer_tiers',
    'delivery_settings','payment_settings','store_settings','incomplete_orders','blocked_phones','expenses','sj_admins']
  loop
    execute format('drop policy if exists sj_admin_all on public.%I', t);
    execute format('create policy sj_admin_all on public.%I for all to authenticated using (public.is_sj_admin()) with check (public.is_sj_admin())', t);
  end loop;
end $$;

-- ক্রেতা (লগইন ছাড়া): শুধু চালু পণ্য ও দোকানের সাধারণ সেটিং দেখতে পারবে
drop policy if exists sj_public_read on public.products;
create policy sj_public_read on public.products for select to anon, authenticated using (active = true);
drop policy if exists sj_public_read on public.delivery_settings;
create policy sj_public_read on public.delivery_settings for select to anon, authenticated using (true);
drop policy if exists sj_public_read on public.payment_settings;
create policy sj_public_read on public.payment_settings for select to anon, authenticated using (true);
drop policy if exists sj_public_read on public.store_settings;
create policy sj_public_read on public.store_settings for select to anon, authenticated using (true);
drop policy if exists sj_public_read on public.categories;
create policy sj_public_read on public.categories for select to anon, authenticated using (hidden = false);

-- ---------- ক্রেতার জন্য ফাংশন ----------
create or replace function public.place_order(
  p_name text, p_phone text, p_district text, p_upazila text, p_address text, p_note text,
  p_items jsonb, p_payment_method text, p_transaction_id text default null, p_coupon text default null
) returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  v_phone text := regexp_replace(coalesce(p_phone,''), '\D', '', 'g');
  v_pay text := coalesce(p_payment_method,'Cash on Delivery');
  it jsonb; pr public.products%rowtype; ds public.delivery_settings%rowtype; cp public.coupons%rowtype;
  q int; unit numeric; d numeric; sub numeric := 0; ch numeric := 0; disc numeric := 0; total numeric;
  arr jsonb := '[]'::jsonb; win boolean; onsale boolean; dl text; v_num text; v_code text;
begin
  if left(v_phone,2) = '88' and length(v_phone) = 13 then v_phone := substr(v_phone,3); end if;
  if v_phone !~ '^01[3-9][0-9]{8}$' then raise exception 'সঠিক ১১ সংখ্যার ফোন নম্বর দিন'; end if;
  if length(trim(coalesce(p_name,''))) < 2 then raise exception 'নাম লিখুন'; end if;
  if length(trim(coalesce(p_address,''))) < 5 then raise exception 'পুরো ঠিকানা লিখুন'; end if;
  if exists (select 1 from public.blocked_phones where phone_key = substr(v_phone,2)) then
    raise exception 'এই নম্বর থেকে এখন অর্ডার নেওয়া যাচ্ছে না, সরাসরি যোগাযোগ করুন';
  end if;
  if (select count(*) from public.orders where phone = v_phone and created_at > now() - interval '10 minutes') >= 5 then
    raise exception 'অনেকবার চেষ্টা হয়েছে, একটু পরে আবার করুন';
  end if;
  if v_pay not in ('Cash on Delivery','bKash','Nagad') then raise exception 'পেমেন্ট পদ্ধতি সঠিক নয়'; end if;
  if v_pay <> 'Cash on Delivery' and length(trim(coalesce(p_transaction_id,''))) < 6 then
    raise exception 'ট্রানজেকশন আইডি দিন';
  end if;
  if p_items is null or jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) < 1 or jsonb_array_length(p_items) > 50 then
    raise exception 'কার্ট খালি';
  end if;

  for it in select * from jsonb_array_elements(p_items) loop
    q := greatest(1, least(20, coalesce(nullif(it->>'qty','')::int, 1)));
    select * into pr from public.products where id = it->>'id' and active = true for update;
    if not found then raise exception 'একটি পণ্য আর পাওয়া যাচ্ছে না, কার্ট নতুন করে সাজান'; end if;
    if pr.stock < q then raise exception '% — স্টকে মাত্র % টি আছে', pr.name, pr.stock; end if;
    win := pr.sale_starts_at is not null or pr.sale_ends_at is not null;
    onsale := (not win) or ((pr.sale_starts_at is null or pr.sale_starts_at <= now()) and (pr.sale_ends_at is null or pr.sale_ends_at > now()));
    d := case when onsale then coalesce(pr.discount,0) else 0 end;
    unit := round(case when d > 0 then greatest(0, pr.price - pr.price * d / 100) else pr.price end);
    update public.products set stock = stock - q, updated_at = now() where id = pr.id;
    sub := sub + unit * q;
    arr := arr || jsonb_build_object('id', pr.id, 'name', pr.name, 'qty', q, 'price', unit, 'image', pr.image);
  end loop;

  select * into ds from public.delivery_settings order by id limit 1;
  dl := lower(trim(coalesce(p_district,'')));
  ch := case
    when dl = 'dhaka' then coalesce(ds.dhaka_charge, 60)
    when dl in ('gazipur','narayanganj','narsingdi','munshiganj','manikganj') then coalesce(ds.nearby_charge, 100)
    else coalesce(ds.outside_charge, 130) end;

  if nullif(trim(coalesce(p_coupon,'')),'') is not null then
    v_code := upper(trim(p_coupon));
    select * into cp from public.coupons
      where code = v_code and active = true
        and (starts_at is null or starts_at <= now()) and (expires_at is null or expires_at > now())
        and (max_uses is null or used_count < max_uses) for update;
    if found and sub >= cp.min_order then
      disc := least(sub, case when cp.type = 'percent' then round(sub * cp.value / 100) else cp.value end);
      update public.coupons set used_count = used_count + 1 where id = cp.id;
    else
      v_code := null;
    end if;
  end if;

  total := sub - disc + ch;
  v_num := 'SJ' || to_char(now() at time zone 'Asia/Dhaka', 'YYMMDD') || lpad(nextval('public.sj_order_seq')::text, 4, '0');
  insert into public.orders(order_number, customer_name, phone, address, district, upazila, note, items,
    subtotal, delivery_charge, discount_amount, coupon_code, total, payment_method, transaction_id, status)
  values (v_num, left(trim(p_name),80), v_phone, left(trim(p_address),300), left(coalesce(p_district,''),60), left(coalesce(p_upazila,''),80),
    left(coalesce(p_note,''),600), arr, sub, ch, disc, v_code, total, v_pay, nullif(left(trim(coalesce(p_transaction_id,'')),40),''), 'Pending');
  delete from public.incomplete_orders where phone = v_phone;
  return jsonb_build_object('order_number', v_num, 'total', total);
end $$;

create or replace function public.public_coupons() returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object('code', code, 'type', type, 'value', value, 'min', min_order) order by created_at desc), '[]'::jsonb)
  from public.coupons
  where active and show_public and (starts_at is null or starts_at <= now()) and (expires_at is null or expires_at > now())
    and (max_uses is null or used_count < max_uses)
$$;

create or replace function public.check_coupon(p_code text) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare c public.coupons%rowtype;
begin
  select * into c from public.coupons where code = upper(trim(coalesce(p_code,''))) and active;
  if not found then raise exception 'কুপন কোডটি সঠিক নয়'; end if;
  if c.starts_at is not null and c.starts_at > now() then raise exception 'এই কুপন এখনো শুরু হয়নি'; end if;
  if c.expires_at is not null and c.expires_at <= now() then raise exception 'কুপনের মেয়াদ শেষ'; end if;
  if c.max_uses is not null and c.used_count >= c.max_uses then raise exception 'কুপনটি আর ব্যবহার করা যাবে না'; end if;
  return jsonb_build_object('code', c.code, 'type', c.type, 'value', c.value, 'min', c.min_order);
end $$;

create or replace function public.track_orders_by_phone(p_phone text) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare v text := regexp_replace(coalesce(p_phone,''), '\D', '', 'g'); show boolean;
begin
  if left(v,2) = '88' and length(v) = 13 then v := substr(v,3); end if;
  if v !~ '^01[3-9][0-9]{8}$' then raise exception 'সঠিক ১১ সংখ্যার ফোন নম্বর দিন'; end if;
  select coalesce((select show_tracking from public.store_settings order by id limit 1), true) into show;
  return coalesce((
    select jsonb_agg(x order by (x->>'created_at') desc) from (
      select jsonb_build_object('order_number', o.order_number, 'status', o.status, 'items', o.items, 'total', o.total,
        'created_at', o.created_at, 'courier', case when show then o.courier end, 'tracking_no', case when show then o.tracking_no end) as x
      from public.orders o where o.phone = v order by o.created_at desc limit 20
    ) s), '[]'::jsonb);
end $$;

create or replace function public.save_incomplete(p_name text, p_phone text, p_items jsonb, p_total numeric) returns void
language plpgsql security definer set search_path = public as $$
declare v text := regexp_replace(coalesce(p_phone,''), '\D', '', 'g');
begin
  if left(v,2) = '88' and length(v) = 13 then v := substr(v,3); end if;
  if v !~ '^01[3-9][0-9]{8}$' then return; end if;
  if p_items is null or jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) = 0 then return; end if;
  insert into public.incomplete_orders(name, phone, items, total, updated_at)
  values (left(coalesce(p_name,''),80), v, p_items, coalesce(p_total,0), now())
  on conflict (phone) do update set name = excluded.name, items = excluded.items, total = excluded.total, updated_at = now(), contacted = false;
end $$;

grant execute on function public.place_order(text,text,text,text,text,text,jsonb,text,text,text) to anon, authenticated;
grant execute on function public.public_coupons() to anon, authenticated;
grant execute on function public.check_coupon(text) to anon, authenticated;
grant execute on function public.track_orders_by_phone(text) to anon, authenticated;
grant execute on function public.save_incomplete(text,text,jsonb,numeric) to anon, authenticated;

-- ---------- ছবি রাখার জায়গা ----------
insert into storage.buckets (id, name, public) values ('product images', 'product images', true) on conflict (id) do nothing;
drop policy if exists sj_img_read on storage.objects;
create policy sj_img_read on storage.objects for select to anon, authenticated using (bucket_id = 'product images');
drop policy if exists sj_img_write on storage.objects;
create policy sj_img_write on storage.objects for insert to authenticated with check (bucket_id = 'product images' and public.is_sj_admin());
drop policy if exists sj_img_update on storage.objects;
create policy sj_img_update on storage.objects for update to authenticated using (bucket_id = 'product images' and public.is_sj_admin());
drop policy if exists sj_img_delete on storage.objects;
create policy sj_img_delete on storage.objects for delete to authenticated using (bucket_id = 'product images' and public.is_sj_admin());

-- ---------- প্রাথমিক সেটিং ও ক্যাটাগরি ----------
insert into public.delivery_settings (id, dhaka_charge, suburban_charge, nearby_charge, outside_charge) values (1, 60, 100, 100, 130) on conflict (id) do nothing;
insert into public.payment_settings (id, cod_enabled, bkash_enabled, nagad_enabled, bkash_number, nagad_number) values (1, true, true, true, '01408890447', '01408890447') on conflict (id) do nothing;
insert into public.store_settings (id, store_name, phone) values (1, 'Sajoni', '01320992683') on conflict (id) do nothing;

insert into public.categories (name, slug, dept, sort_order) values
 ('রেডিমেড থ্রিপিস','three','clothing',1),('আনস্টিজ থ্রিপিস','unstitched','clothing',2),('গাউন ও কুর্তি','gown','clothing',3),
 ('লেহেঙ্গা ও পার্টি','lehenga','clothing',4),('ওয়েস্টার্ন ড্রেস','western','clothing',5),('টিশার্ট ও স্কার্ট','tshirt-skirt','clothing',6),
 ('ইনার ও নাইটি','inner','clothing',7),('শাড়ি','saree','clothing',8),('হ্যান্ডপ্রিন্ট শাড়ি','handprint','clothing',9),
 ('ইন্ডিয়ান শাড়ী','indian-saree','clothing',10),('তাঁতের শাড়ী','tant','clothing',11),('বোরকা','borka','clothing',12),
 ('হিজাব ও নিকাব','hijab','clothing',13),('সুন্নাতি ড্রেস','sunnati','clothing',14),('লেডিস হুডি','hoodie','clothing',15),
 ('ভার্সিটি জ্যাকেট','varsity','clothing',16),('লেডিস জ্যাকেট','jacket','clothing',17),('ডেনিম জ্যাকেট','denim','clothing',18),
 ('লেডিস ওভারকোট','overcoat','clothing',19),('লেডিস সুয়েটার','sweater','clothing',20),('সুয়েটশার্ট','sweatshirt','clothing',21),
 ('লেডিস শাল','shawl','clothing',22)
on conflict (slug) do nothing;

-- অর্ডার আসামাত্র অ্যাডমিনে লাইভ দেখাতে (না থাকলে সমস্যা নেই)
do $$ begin
  alter publication supabase_realtime add table public.orders;
exception when others then null; end $$;
-- সাজনী: কাস্টমার অ্যাকাউন্ট + রিভিউ
-- Supabase > SQL Editor-এ পুরোটা পেস্ট করে একবার Run করুন।
-- এটি আপনার admin লগইন বা পুরোনো টেবিলে হাত দেয় না। নতুন টেবিলে সরাসরি অ্যাক্সেস বন্ধ (RLS চালু, কোনো policy নেই),
-- শুধু নিচের ফাংশনগুলো দিয়ে কাজ হয়।

create extension if not exists pgcrypto with schema extensions;

-- ===== কাস্টমার অ্যাকাউন্ট =====
create table if not exists public.customers (
  id uuid primary key default gen_random_uuid(),
  phone text unique not null,
  name text not null,
  pass_hash text not null,
  recovery_hash text,
  addresses jsonb not null default '[]'::jsonb,
  wishlist jsonb not null default '[]'::jsonb,
  created_at timestamptz not null default now()
);
alter table public.customers add column if not exists recovery_hash text;
create table if not exists public.customer_sessions (
  token text primary key,
  customer_id uuid not null references public.customers(id) on delete cascade,
  created_at timestamptz not null default now(),
  expires_at timestamptz not null default now() + interval '90 days'
);
create table if not exists public.customer_login_fails (
  phone text primary key,
  fails int not null default 0,
  last_fail timestamptz not null default now()
);
alter table public.customers enable row level security;
alter table public.customer_sessions enable row level security;
alter table public.customer_login_fails enable row level security;

-- রিকভারি কোড: ২৪ অক্ষরের সহজ-পড়া সেট থেকে ৮ অক্ষর (০/O, 1/I বাদ)
create or replace function public._sj_recovery_code()
returns text language plpgsql set search_path = public, extensions as $$
declare alphabet text := 'ABCDEFGHJKMNPQRSTUVWXYZ23456789'; out text := ''; i int; b bytea := gen_random_bytes(8);
begin
  for i in 0..7 loop out := out || substr(alphabet, (get_byte(b, i) % length(alphabet)) + 1, 1); end loop;
  return substr(out,1,4) || '-' || substr(out,5,4);
end $$;

create or replace function public.customer_signup(p_phone text, p_name text, p_password text)
returns jsonb language plpgsql security definer set search_path = public, extensions as $$
declare ph text := regexp_replace(coalesce(p_phone,''), '\D', '', 'g'); v_id uuid; v_tok text; v_rec text;
begin
  if ph ~ '^88' then ph := substr(ph,3); end if;
  if ph !~ '^01[3-9][0-9]{8}$' then raise exception 'সঠিক ১১ সংখ্যার ফোন নম্বর দিন' using errcode='P0001'; end if;
  if length(trim(coalesce(p_name,''))) < 2 then raise exception 'নাম লিখুন' using errcode='P0001'; end if;
  if length(coalesce(p_password,'')) < 6 then raise exception 'পাসওয়ার্ড কমপক্ষে ৬ অক্ষরের দিন' using errcode='P0001'; end if;
  if exists (select 1 from customers where phone = ph) then raise exception 'এই নম্বরে আগেই অ্যাকাউন্ট খোলা আছে। অনুগ্রহ করে লগইন করুন।' using errcode='P0001'; end if;
  v_rec := public._sj_recovery_code();
  insert into customers(phone, name, pass_hash, recovery_hash) values (ph, left(trim(p_name),80), crypt(p_password, gen_salt('bf')), crypt(replace(v_rec,'-',''), gen_salt('bf'))) returning id into v_id;
  v_tok := encode(gen_random_bytes(24), 'hex');
  insert into customer_sessions(token, customer_id) values (v_tok, v_id);
  return jsonb_build_object('token', v_tok, 'name', left(trim(p_name),80), 'phone', ph, 'recovery', v_rec, 'addresses', '[]'::jsonb, 'wishlist', '[]'::jsonb);
end $$;

-- পাসওয়ার্ড ভুলে গেলে: ফোন + রিকভারি কোড + নতুন পাসওয়ার্ড
create or replace function public.customer_reset(p_phone text, p_code text, p_new text)
returns jsonb language plpgsql security definer set search_path = public, extensions as $$
declare ph text := regexp_replace(coalesce(p_phone,''), '\D', '', 'g'); c customers%rowtype; f customer_login_fails%rowtype; v_rec text;
begin
  if ph ~ '^88' then ph := substr(ph,3); end if;
  if length(coalesce(p_new,'')) < 6 then raise exception 'নতুন পাসওয়ার্ড কমপক্ষে ৬ অক্ষরের দিন' using errcode='P0001'; end if;
  select * into f from customer_login_fails where phone = ph;
  if found and f.fails >= 5 and f.last_fail > now() - interval '15 minutes' then
    raise exception 'অনেকবার ভুল হয়েছে, ১৫ মিনিট পর আবার চেষ্টা করুন' using errcode='P0001';
  end if;
  select * into c from customers where phone = ph;
  if not found or c.recovery_hash is null
     or c.recovery_hash <> crypt(upper(regexp_replace(coalesce(p_code,''), '[^A-Za-z0-9]', '', 'g')), c.recovery_hash) then
    insert into customer_login_fails(phone, fails, last_fail) values (ph, 1, now())
      on conflict (phone) do update set fails = case when customer_login_fails.last_fail > now() - interval '15 minutes' then customer_login_fails.fails + 1 else 1 end, last_fail = now();
    raise exception 'ফোন নম্বর বা রিকভারি কোড সঠিক নয়' using errcode='P0001';
  end if;
  v_rec := public._sj_recovery_code();
  update customers set pass_hash = crypt(p_new, gen_salt('bf')), recovery_hash = crypt(replace(v_rec,'-',''), gen_salt('bf')) where id = c.id;
  delete from customer_sessions where customer_id = c.id;
  delete from customer_login_fails where phone = ph;
  return jsonb_build_object('ok', true, 'recovery', v_rec);
end $$;

create or replace function public.customer_login(p_phone text, p_password text)
returns jsonb language plpgsql security definer set search_path = public, extensions as $$
declare ph text := regexp_replace(coalesce(p_phone,''), '\D', '', 'g'); c customers%rowtype; v_tok text; f customer_login_fails%rowtype;
begin
  if ph ~ '^88' then ph := substr(ph,3); end if;
  select * into f from customer_login_fails where phone = ph;
  if found and f.fails >= 5 and f.last_fail > now() - interval '15 minutes' then
    raise exception 'অনেকবার ভুল হয়েছে, ১৫ মিনিট পর আবার চেষ্টা করুন' using errcode='P0001';
  end if;
  select * into c from customers where phone = ph;
  if not found or c.pass_hash <> crypt(coalesce(p_password,''), c.pass_hash) then
    insert into customer_login_fails(phone, fails, last_fail) values (ph, 1, now())
      on conflict (phone) do update set fails = case when customer_login_fails.last_fail > now() - interval '15 minutes' then customer_login_fails.fails + 1 else 1 end, last_fail = now();
    raise exception 'ফোন নম্বর বা পাসওয়ার্ড সঠিক নয়' using errcode='P0001';
  end if;
  delete from customer_login_fails where phone = ph;
  v_tok := encode(gen_random_bytes(24), 'hex');
  insert into customer_sessions(token, customer_id) values (v_tok, c.id);
  return jsonb_build_object('token', v_tok, 'name', c.name, 'phone', c.phone, 'addresses', c.addresses, 'wishlist', c.wishlist);
end $$;

create or replace function public.customer_me(p_token text)
returns jsonb language plpgsql security definer set search_path = public, extensions as $$
declare c customers%rowtype;
begin
  select cu.* into c from customers cu join customer_sessions s on s.customer_id = cu.id where s.token = p_token and s.expires_at > now();
  if not found then raise exception 'সেশন শেষ, আবার লগইন করুন' using errcode='P0001'; end if;
  return jsonb_build_object('token', p_token, 'name', c.name, 'phone', c.phone, 'addresses', c.addresses, 'wishlist', c.wishlist);
end $$;

create or replace function public.customer_save(p_token text, p_addresses jsonb, p_wishlist jsonb)
returns jsonb language plpgsql security definer set search_path = public, extensions as $$
declare v_id uuid;
begin
  select customer_id into v_id from customer_sessions where token = p_token and expires_at > now();
  if v_id is null then raise exception 'সেশন শেষ, আবার লগইন করুন' using errcode='P0001'; end if;
  update customers set
    addresses = case when jsonb_typeof(p_addresses) = 'array' and jsonb_array_length(p_addresses) <= 10 then p_addresses else addresses end,
    wishlist  = case when jsonb_typeof(p_wishlist)  = 'array' and jsonb_array_length(p_wishlist)  <= 200 then p_wishlist else wishlist end
  where id = v_id;
  return jsonb_build_object('ok', true);
end $$;

create or replace function public.customer_logout(p_token text)
returns jsonb language plpgsql security definer set search_path = public, extensions as $$
begin
  delete from customer_sessions where token = p_token;
  return jsonb_build_object('ok', true);
end $$;

-- ===== রিভিউ ও রেটিং (অনুমোদনের পর দেখায়) =====
create table if not exists public.reviews (
  id uuid primary key default gen_random_uuid(),
  product_id text not null,
  name text not null,
  rating int not null check (rating between 1 and 5),
  body text,
  approved boolean not null default false,
  created_at timestamptz not null default now()
);
create index if not exists reviews_product_idx on public.reviews(product_id, approved);
alter table public.reviews enable row level security;

create or replace function public.product_reviews(p_product text)
returns jsonb language sql security definer set search_path = public as $$
  select jsonb_build_object(
    'count', count(*),
    'avg', coalesce(round(avg(rating)::numeric, 1), 0),
    'dist', jsonb_build_object('1', count(*) filter (where rating=1), '2', count(*) filter (where rating=2), '3', count(*) filter (where rating=3), '4', count(*) filter (where rating=4), '5', count(*) filter (where rating=5)),
    'items', coalesce((select jsonb_agg(x) from (select name, rating, body, created_at from reviews where product_id = p_product and approved order by created_at desc limit 30) x), '[]'::jsonb)
  ) from reviews where product_id = p_product and approved;
$$;

create or replace function public.submit_review(p_product text, p_name text, p_rating int, p_body text)
returns jsonb language plpgsql security definer set search_path = public as $$
begin
  if p_rating is null or p_rating < 1 or p_rating > 5 then raise exception 'স্টার বাছুন' using errcode='P0001'; end if;
  if length(trim(coalesce(p_name,''))) < 2 then raise exception 'নাম লিখুন' using errcode='P0001'; end if;
  if (select count(*) from reviews where created_at > now() - interval '1 minute') > 20 then raise exception 'একটু পরে আবার চেষ্টা করুন' using errcode='P0001'; end if;
  insert into reviews(product_id, name, rating, body) values (left(p_product,80), left(trim(p_name),60), p_rating, left(coalesce(p_body,''),600));
  return jsonb_build_object('ok', true);
end $$;

grant execute on function public.customer_signup(text,text,text), public.customer_reset(text,text,text), public.customer_login(text,text), public.customer_me(text),
  public.customer_save(text,jsonb,jsonb), public.customer_logout(text), public.product_reviews(text), public.submit_review(text,text,int,text) to anon, authenticated;

-- রিভিউ অনুমোদন: Table Editor > reviews > approved কলাম true করুন।

-- ===== আপনার (দোকানদারের) জন্য: কোনো ক্রেতার পাসওয়ার্ড রিসেট =====
-- SQL Editor-এ চালান (শুধু আপনি পারবেন, সাইট থেকে নয়):
--   update public.customers set pass_hash = crypt('নতুন-পাসওয়ার্ড', gen_salt('bf')) where phone = '01XXXXXXXXX';
--   delete from public.customer_sessions where customer_id = (select id from public.customers where phone = '01XXXXXXXXX');
-- সাজনী: ইমেইল দিয়ে লগইন + ইমেইলে কোড পাঠিয়ে পাসওয়ার্ড রিসেট
-- আগে sajoni_accounts_reviews.sql চালিয়ে থাকলে, এরপর এই ফাইলটা SQL Editor-এ পুরোটা পেস্ট করে একবার Run করুন।

alter table public.customers add column if not exists email text;
create unique index if not exists customers_email_uq on public.customers (lower(email)) where email is not null;

create table if not exists public.customer_otps (
  customer_id uuid primary key references public.customers(id) on delete cascade,
  code_hash text not null,
  expires_at timestamptz not null,
  tries int not null default 0,
  sent_count int not null default 1,
  window_start timestamptz not null default now()
);
alter table public.customer_otps enable row level security;

-- পুরোনো রিকভারি-কোড ফাংশন বাদ
drop function if exists public.customer_reset(text,text,text);
drop function if exists public.customer_signup(text,text,text);
drop function if exists public._sj_recovery_code();

-- ফোন নম্বর বা ইমেইল থেকে কাস্টমার খোঁজা
create or replace function public._sj_find(p_ident text)
returns public.customers language plpgsql security definer set search_path = public, extensions as $$
declare c customers%rowtype; ident text := trim(coalesce(p_ident,'')); ph text;
begin
  if position('@' in ident) > 0 then
    select * into c from customers where lower(email) = lower(ident);
  else
    ph := regexp_replace(ident, '\D', '', 'g'); if ph ~ '^88' then ph := substr(ph,3); end if;
    select * into c from customers where phone = ph;
  end if;
  return c;
end $$;
revoke all on function public._sj_find(text) from public, anon, authenticated;

create or replace function public.customer_signup(p_phone text, p_name text, p_password text, p_email text default null)
returns jsonb language plpgsql security definer set search_path = public, extensions as $$
declare ph text := regexp_replace(coalesce(p_phone,''), '\D', '', 'g'); v_id uuid; v_tok text; em text := nullif(lower(trim(coalesce(p_email,''))), '');
begin
  if ph ~ '^88' then ph := substr(ph,3); end if;
  if ph !~ '^01[3-9][0-9]{8}$' then raise exception 'সঠিক ১১ সংখ্যার ফোন নম্বর দিন' using errcode='P0001'; end if;
  if length(trim(coalesce(p_name,''))) < 2 then raise exception 'নাম লিখুন' using errcode='P0001'; end if;
  if length(coalesce(p_password,'')) < 6 then raise exception 'পাসওয়ার্ড কমপক্ষে ৬ অক্ষরের দিন' using errcode='P0001'; end if;
  if em is not null and em !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' then raise exception 'সঠিক ইমেইল দিন' using errcode='P0001'; end if;
  if exists (select 1 from customers where phone = ph) then raise exception 'এই নম্বরে আগেই অ্যাকাউন্ট খোলা আছে। অনুগ্রহ করে লগইন করুন।' using errcode='P0001'; end if;
  if em is not null and exists (select 1 from customers where lower(email) = em) then raise exception 'এই ইমেইলে আগেই অ্যাকাউন্ট খোলা আছে। অনুগ্রহ করে লগইন করুন।' using errcode='P0001'; end if;
  insert into customers(phone, name, email, pass_hash) values (ph, left(trim(p_name),80), em, crypt(p_password, gen_salt('bf'))) returning id into v_id;
  v_tok := encode(gen_random_bytes(24), 'hex');
  insert into customer_sessions(token, customer_id) values (v_tok, v_id);
  return jsonb_build_object('token', v_tok, 'name', left(trim(p_name),80), 'phone', ph, 'email', em, 'addresses', '[]'::jsonb, 'wishlist', '[]'::jsonb);
end $$;

-- লগইন: p_phone-এ ফোন নম্বর অথবা ইমেইল দুটোই চলবে
create or replace function public.customer_login(p_phone text, p_password text)
returns jsonb language plpgsql security definer set search_path = public, extensions as $$
declare c customers%rowtype; v_tok text; f customer_login_fails%rowtype; k text;
begin
  k := case when position('@' in coalesce(p_phone,'')) > 0 then 'e:' || lower(trim(p_phone)) else regexp_replace(coalesce(p_phone,''), '\D', '', 'g') end;
  select * into f from customer_login_fails where phone = k;
  if found and f.fails >= 5 and f.last_fail > now() - interval '15 minutes' then
    raise exception 'অনেকবার ভুল হয়েছে, ১৫ মিনিট পর আবার চেষ্টা করুন' using errcode='P0001';
  end if;
  c := public._sj_find(p_phone);
  if c.id is null or c.pass_hash <> crypt(coalesce(p_password,''), c.pass_hash) then
    insert into customer_login_fails(phone, fails, last_fail) values (k, 1, now())
      on conflict (phone) do update set fails = case when customer_login_fails.last_fail > now() - interval '15 minutes' then customer_login_fails.fails + 1 else 1 end, last_fail = now();
    raise exception 'ফোন/ইমেইল বা পাসওয়ার্ড সঠিক নয়' using errcode='P0001';
  end if;
  delete from customer_login_fails where phone = k;
  v_tok := encode(gen_random_bytes(24), 'hex');
  insert into customer_sessions(token, customer_id) values (v_tok, c.id);
  return jsonb_build_object('token', v_tok, 'name', c.name, 'phone', c.phone, 'email', c.email, 'addresses', c.addresses, 'wishlist', c.wishlist);
end $$;

-- কোড তৈরি (শুধু Edge Function ডাকতে পারবে, ব্রাউজার নয়)
create or replace function public._sj_make_otp(p_ident text)
returns jsonb language plpgsql security definer set search_path = public, extensions as $$
declare c customers%rowtype; o customer_otps%rowtype; code text;
begin
  c := public._sj_find(p_ident);
  if c.id is null or c.email is null then return null; end if;
  select * into o from customer_otps where customer_id = c.id;
  if found and o.window_start > now() - interval '15 minutes' and o.sent_count >= 3 then return null; end if;
  code := lpad((('x' || encode(gen_random_bytes(4),'hex'))::bit(32)::bigint % 1000000)::text, 6, '0');
  insert into customer_otps(customer_id, code_hash, expires_at, tries, sent_count, window_start)
    values (c.id, crypt(code, gen_salt('bf')), now() + interval '10 minutes', 0, 1, now())
    on conflict (customer_id) do update set code_hash = excluded.code_hash, expires_at = excluded.expires_at, tries = 0,
      sent_count = case when customer_otps.window_start > now() - interval '15 minutes' then customer_otps.sent_count + 1 else 1 end,
      window_start = case when customer_otps.window_start > now() - interval '15 minutes' then customer_otps.window_start else now() end;
  return jsonb_build_object('email', c.email, 'name', c.name, 'code', code);
end $$;
revoke all on function public._sj_make_otp(text) from public, anon, authenticated;
grant execute on function public._sj_make_otp(text) to service_role;

-- কোড বসিয়ে নতুন পাসওয়ার্ড
create or replace function public.customer_reset(p_ident text, p_code text, p_new text)
returns jsonb language plpgsql security definer set search_path = public, extensions as $$
declare c customers%rowtype; o customer_otps%rowtype; bad text := 'কোডটি সঠিক নয় বা মেয়াদ শেষ। আবার কোড নিন।';
begin
  if length(coalesce(p_new,'')) < 6 then raise exception 'নতুন পাসওয়ার্ড কমপক্ষে ৬ অক্ষরের দিন' using errcode='P0001'; end if;
  c := public._sj_find(p_ident);
  if c.id is null then raise exception '%', bad using errcode='P0001'; end if;
  select * into o from customer_otps where customer_id = c.id;
  if not found or o.expires_at < now() or o.tries >= 5 then raise exception '%', bad using errcode='P0001'; end if;
  if o.code_hash <> crypt(regexp_replace(coalesce(p_code,''), '\D', '', 'g'), o.code_hash) then
    update customer_otps set tries = tries + 1 where customer_id = c.id;
    raise exception '%', bad using errcode='P0001';
  end if;
  update customers set pass_hash = crypt(p_new, gen_salt('bf')) where id = c.id;
  delete from customer_sessions where customer_id = c.id;
  delete from customer_otps where customer_id = c.id;
  return jsonb_build_object('ok', true);
end $$;

grant execute on function public.customer_signup(text,text,text,text), public.customer_login(text,text), public.customer_reset(text,text,text) to anon, authenticated;

-- আপনার জন্য: ইমেইল ছাড়া ক্রেতার পাসওয়ার্ড হাতে রিসেট (শুধু SQL Editor-এ):
--   update public.customers set pass_hash = crypt('নতুন-পাসওয়ার্ড', gen_salt('bf')) where phone = '01XXXXXXXXX';
--   delete from public.customer_sessions where customer_id = (select id from public.customers where phone = '01XXXXXXXXX');
-- =====================================================================
-- সাজনী — অ্যাডমিনকে রিভিউ দেখার/অনুমোদনের অধিকার + প্রথম অ্যাডমিন নিবন্ধন
-- (এটা সবার শেষে চলবে। আগে Authentication > Users থেকে অ্যাডমিন ইউজার বানাতে হবে)
-- =====================================================================
drop policy if exists sj_admin_all on public.reviews;
create policy sj_admin_all on public.reviews for all to authenticated
  using (public.is_sj_admin()) with check (public.is_sj_admin());

-- প্রথম (একমাত্র) Auth ইউজারকে অ্যাডমিন বানানো
insert into public.sj_admins (uid)
select id from auth.users order by created_at asc limit 1
on conflict do nothing;
