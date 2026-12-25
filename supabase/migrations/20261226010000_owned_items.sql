-- 산 장식과 테마를 계정에 남긴다. 값은 앱의 목록과 같아야 한다.
create table public.shop_items (
  item_id text primary key,
  price integer not null check (price >= 0)
);

insert into public.shop_items (item_id, price) values
  ('back_flame', 500), ('back_halo', 400), ('back_wings', 800),
  ('neck_bowtie', 200), ('neck_scarf', 300),
  ('head_beanie', 200), ('head_crown', 600), ('head_flower', 150),
  ('head_headphone', 400), ('head_sprout', 150), ('head_wizard_hat', 700),
  ('face_blush', 100), ('face_glasses', 200), ('face_sunglasses', 300),
  ('cyber', 300), ('forest', 500), ('cosmic', 800);

create table public.owned_items (
  uid uuid not null references public.profiles (id) on delete cascade,
  item_id text not null references public.shop_items (item_id),
  primary key (uid, item_id)
);

-- 응답을 받지 못해 다시 보낸 구매를 알아보는 기록.
create table public.item_purchases (
  uid uuid not null references public.profiles (id) on delete cascade,
  op_id text not null check (char_length(op_id) between 1 and 64),
  item_id text not null references public.shop_items (item_id),
  primary key (uid, op_id)
);

create function private.owned_items_of(p_uid uuid) returns jsonb
language sql stable set search_path = '' as $$
  select coalesce(jsonb_agg(item_id order by item_id), '[]'::jsonb)
  from public.owned_items where uid = p_uid;
$$;

create function public.buy_item(p_op_id text, p_item_id text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := private.require_user();
  v_price integer;
  v_gems integer;
  v_status text := 'bought';
begin
  select price into v_price from public.shop_items where item_id = p_item_id;
  if v_price is null then
    raise exception 'unknown_item';
  end if;
  insert into public.profiles (id) values (v_uid) on conflict (id) do nothing;
  -- 같은 계정의 구매가 겹치면 이 행에서 차례를 기다린다.
  select gems into v_gems from public.profiles where id = v_uid for update;
  if not exists (select 1 from public.item_purchases
                 where uid = v_uid and op_id = p_op_id)
     and not exists (select 1 from public.owned_items
                     where uid = v_uid and item_id = p_item_id) then
    if v_gems < v_price then
      v_status := 'insufficient_gems';
    else
      v_gems := v_gems - v_price;
      update public.profiles set gems = v_gems where id = v_uid;
      insert into public.owned_items (uid, item_id) values (v_uid, p_item_id);
      insert into public.item_purchases (uid, op_id, item_id)
      values (v_uid, p_op_id, p_item_id);
    end if;
  end if;
  return jsonb_build_object(
    'status', v_status, 'gems', v_gems,
    'items', private.owned_items_of(v_uid));
end $$;

-- 이 버전 전에 기기에서 산 것을 합친다. 빼지 않고, 모르는 이름은 버린다.
create function public.keep_items(p_items text[]) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare v_uid uuid := private.require_user();
begin
  insert into public.profiles (id) values (v_uid) on conflict (id) do nothing;
  insert into public.owned_items (uid, item_id)
  select v_uid, item_id from public.shop_items where item_id = any (p_items)
  on conflict do nothing;
  return private.owned_items_of(v_uid);
end $$;

alter table public.shop_items enable row level security;
alter table public.owned_items enable row level security;
alter table public.item_purchases enable row level security;
revoke all on table public.shop_items, public.owned_items, public.item_purchases
  from public, anon, authenticated;
revoke all on function private.owned_items_of(uuid) from public, anon, authenticated;
revoke all on function public.buy_item(text, text), public.keep_items(text[])
  from public, anon;
grant execute on function public.buy_item(text, text), public.keep_items(text[])
  to authenticated;
