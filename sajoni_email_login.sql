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
