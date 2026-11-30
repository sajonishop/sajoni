-- =====================================================================
-- সাজনী — আপডেট ২: পেমেন্ট যাচাই, সাইজ/রং অনুযায়ী স্টক, সাইট কন্ট্রোল, Telegram নোটিফিকেশন
-- (আগের sajoni_setup_all.sql চালানোর পরে এটা একবার Run করুন। বারবার চালালেও সমস্যা নেই)
-- =====================================================================

-- ---------- ১) অর্ডারে পেমেন্ট যাচাইয়ের অবস্থা ----------
alter table public.orders add column if not exists pay_status text;
update public.orders set pay_status = case when coalesce(payment_method,'Cash on Delivery') = 'Cash on Delivery' then 'cod' else 'unverified' end
  where pay_status is null;

-- ---------- ২) সাইট কন্ট্রোলের সেটিং (ক্রেতারা দেখতে পায়, তাই গোপন কিছু এখানে নয়) ----------
alter table public.store_settings add column if not exists announce_on boolean not null default true;
alter table public.store_settings add column if not exists announce_text text default '';
alter table public.store_settings add column if not exists whatsapp text default '';
alter table public.store_settings add column if not exists maintenance boolean not null default false;
alter table public.store_settings add column if not exists maintenance_text text default '';
alter table public.store_settings add column if not exists banners jsonb;
insert into public.store_settings(id) values (1) on conflict (id) do nothing;
insert into public.delivery_settings(id) values (1) on conflict (id) do nothing;

-- ---------- ৩) গোপন সেটিং (শুধু অ্যাডমিন): Telegram বট ----------
create table if not exists public.sj_private (
  id int primary key default 1 check (id = 1),
  tg_token text default '',
  tg_chat text default ''
);
insert into public.sj_private(id) values (1) on conflict (id) do nothing;
alter table public.sj_private enable row level security;
drop policy if exists sj_admin_all on public.sj_private;
create policy sj_admin_all on public.sj_private for all to authenticated
  using (public.is_sj_admin()) with check (public.is_sj_admin());

-- ---------- ৪) Telegram-এ বার্তা পাঠানো (pg_net) ----------
create extension if not exists pg_net;

create or replace function public._sj_tg_send(p_text text) returns boolean
language plpgsql security definer set search_path = public, extensions as $$
declare p public.sj_private%rowtype;
begin
  select * into p from public.sj_private where id = 1;
  if coalesce(p.tg_token,'') = '' or coalesce(p.tg_chat,'') = '' then return false; end if;
  perform net.http_post(
    url := 'https://api.telegram.org/bot' || p.tg_token || '/sendMessage',
    body := jsonb_build_object('chat_id', p.tg_chat, 'text', left(p_text, 3500)),
    headers := '{"Content-Type":"application/json"}'::jsonb);
  return true;
end $$;
revoke all on function public._sj_tg_send(text) from public, anon, authenticated;

create or replace function public.sj_notify_order() returns trigger
language plpgsql security definer set search_path = public, extensions as $$
declare it jsonb; ln text := ''; t text;
begin
  begin
    for it in select * from jsonb_array_elements(new.items) loop
      ln := ln || E'• ' || coalesce(it->>'name','') ||
        case when coalesce(it->>'s','') <> '' or coalesce(it->>'c','') <> ''
          then ' (' || trim(coalesce(it->>'s','') || ' ' || coalesce(it->>'c','')) || ')' else '' end ||
        ' × ' || coalesce(it->>'qty','1') || E'\n';
    end loop;
    t := E'🛍 নতুন অর্ডার ' || new.order_number || E'\n👤 ' || coalesce(new.customer_name,'') || ' · ' || coalesce(new.phone,'') ||
         E'\n📍 ' || coalesce(new.district,'') || ', ' || coalesce(new.upazila,'') || E'\n' || ln ||
         E'💰 মোট ৳' || new.total::bigint || ' · ' || coalesce(new.payment_method,'') ||
         case when new.transaction_id is not null then E'\n🔖 TrxID: ' || new.transaction_id || ' (যাচাই বাকি)' else '' end;
    perform public._sj_tg_send(t);
  exception when others then
    null;  -- বার্তা না গেলেও অর্ডার যেন আটকে না যায়
  end;
  return new;
end $$;

drop trigger if exists sj_orders_notify on public.orders;
create trigger sj_orders_notify after insert on public.orders
  for each row execute function public.sj_notify_order();

-- অ্যাডমিন একটা পরীক্ষার বার্তা পাঠিয়ে দেখতে পারবেন
create or replace function public.sj_test_notify() returns boolean
language plpgsql security definer set search_path = public, extensions as $$
begin
  if not public.is_sj_admin() then raise exception 'not allowed'; end if;
  return public._sj_tg_send(E'✅ সাজনী: Telegram নোটিফিকেশন ঠিকমতো কাজ করছে।');
end $$;
grant execute on function public.sj_test_notify() to authenticated;

-- ---------- ৫) অর্ডার ফাংশন: সাইজ/রং স্টক, ফ্রি ডেলিভারি, TrxID যাচাই ----------
create or replace function public.place_order(
  p_name text, p_phone text, p_district text, p_upazila text, p_address text, p_note text,
  p_items jsonb, p_payment_method text, p_transaction_id text default null, p_coupon text default null
) returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  v_phone text := regexp_replace(coalesce(p_phone,''), '\D', '', 'g');
  v_pay text := coalesce(p_payment_method,'Cash on Delivery');
  v_trx text := nullif(upper(left(trim(coalesce(p_transaction_id,'')),40)),'');
  it jsonb; pr public.products%rowtype; ds public.delivery_settings%rowtype; cp public.coupons%rowtype;
  q int; unit numeric; d numeric; sub numeric := 0; ch numeric := 0; disc numeric := 0; total numeric;
  arr jsonb := '[]'::jsonb; win boolean; onsale boolean; dl text; v_num text; v_code text;
  vs jsonb; nvs jsonb; vv jsonb; matched boolean; vsz text; vcl text; vstk int;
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
  if v_pay <> 'Cash on Delivery' then
    if v_trx is null or length(v_trx) < 6 then raise exception 'ট্রানজেকশন আইডি দিন'; end if;
    if exists (select 1 from public.orders where upper(transaction_id) = v_trx) then
      raise exception 'এই ট্রানজেকশন আইডি আগে ব্যবহার হয়েছে, সঠিক আইডি দিন';
    end if;
  end if;
  if p_items is null or jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) < 1 or jsonb_array_length(p_items) > 50 then
    raise exception 'কার্ট খালি';
  end if;

  for it in select * from jsonb_array_elements(p_items) loop
    q := greatest(1, least(20, coalesce(nullif(it->>'qty','')::int, 1)));
    vsz := coalesce(it->>'s',''); vcl := coalesce(it->>'c','');
    select * into pr from public.products where id = it->>'id' and active = true for update;
    if not found then raise exception 'একটি পণ্য আর পাওয়া যাচ্ছে না, কার্ট নতুন করে সাজান'; end if;

    -- সাইজ/রং অনুযায়ী স্টক (পণ্যে ভ্যারিয়েন্ট থাকলে)
    vs := case when jsonb_typeof(pr.variants) = 'array' then pr.variants else '[]'::jsonb end;
    matched := false; nvs := '[]'::jsonb;
    if jsonb_array_length(vs) > 0 then
      for vv in select value from jsonb_array_elements(vs) loop
        if not matched and coalesce(vv->>'s','') = vsz and coalesce(vv->>'c','') = vcl then
          vstk := coalesce(nullif(vv->>'stock','')::numeric, 0)::int;
          if vstk < q then
            raise exception '% (%) — স্টকে মাত্র % টি আছে', pr.name, trim(vsz || ' ' || vcl), vstk;
          end if;
          vv := jsonb_set(vv, '{stock}', to_jsonb(vstk - q));
          matched := true;
        end if;
        nvs := nvs || jsonb_build_array(vv);
      end loop;
    end if;
    if not matched and pr.stock < q then raise exception '% — স্টকে মাত্র % টি আছে', pr.name, pr.stock; end if;

    win := pr.sale_starts_at is not null or pr.sale_ends_at is not null;
    onsale := (not win) or ((pr.sale_starts_at is null or pr.sale_starts_at <= now()) and (pr.sale_ends_at is null or pr.sale_ends_at > now()));
    d := case when onsale then coalesce(pr.discount,0) else 0 end;
    unit := round(case when d > 0 then greatest(0, pr.price - pr.price * d / 100) else pr.price end);

    if matched then
      update public.products set variants = nvs,
        stock = (select coalesce(sum(coalesce(nullif(x->>'stock','')::numeric,0)),0)::int from jsonb_array_elements(nvs) x),
        updated_at = now() where id = pr.id;
    else
      update public.products set stock = stock - q, updated_at = now() where id = pr.id;
    end if;
    sub := sub + unit * q;
    arr := arr || jsonb_build_object('id', pr.id, 'name', pr.name, 'qty', q, 'price', unit, 'image', pr.image, 's', vsz, 'c', vcl);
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

  if coalesce(ds.free_delivery, 0) > 0 and (sub - disc) >= ds.free_delivery then ch := 0; end if;

  total := sub - disc + ch;
  v_num := 'SJ' || to_char(now() at time zone 'Asia/Dhaka', 'YYMMDD') || lpad(nextval('public.sj_order_seq')::text, 4, '0');
  insert into public.orders(order_number, customer_name, phone, address, district, upazila, note, items,
    subtotal, delivery_charge, discount_amount, coupon_code, total, payment_method, transaction_id, status, pay_status)
  values (v_num, left(trim(p_name),80), v_phone, left(trim(p_address),300), left(coalesce(p_district,''),60), left(coalesce(p_upazila,''),80),
    left(coalesce(p_note,''),600), arr, sub, ch, disc, v_code, total, v_pay, v_trx, 'Pending',
    case when v_pay = 'Cash on Delivery' then 'cod' else 'unverified' end);
  delete from public.incomplete_orders where phone = v_phone;
  return jsonb_build_object('order_number', v_num, 'total', total);
end $$;
grant execute on function public.place_order(text,text,text,text,text,text,jsonb,text,text,text) to anon, authenticated;
