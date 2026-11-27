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
