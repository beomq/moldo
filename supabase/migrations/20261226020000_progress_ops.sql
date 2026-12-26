-- 젬, 경험치, 연속일을 값이 아니라 늘어난 만큼 받는다. 산 물건(20261226010000)
-- 뒤에 적용한다.
do $$ begin perform 1 from public.shop_items limit 1; end $$;

-- 상한에 잘린 것을 나중에 찾아 돌려줄 수 있게 요청한 값과 더한 값을 함께 둔다.
create table public.progress_ops (
  uid uuid not null references public.profiles (id) on delete cascade,
  op_id text not null check (char_length(op_id) between 1 and 80),
  earned_day date not null,
  gems_requested integer not null,
  gems_applied integer not null,
  exp_requested integer not null,
  exp_applied integer not null,
  created_at timestamptz not null default now(),
  primary key (uid, op_id)
);
create index progress_ops_day_idx on public.progress_ops (uid, earned_day);

-- 늦게 온 날도 이어 셀 수 있게 집중한 날을 모은다.
create table public.focus_days (
  uid uuid not null references public.profiles (id) on delete cascade,
  day date not null,
  primary key (uid, day)
);

-- 장부를 처음 시작할 때의 값은 계정당 한 번만 받는다. 뒤에 붙는 기기의 옛 값이
-- 그동안 쌓인 것을 덮지 않게 한다.
create table public.progress_ledgers (
  uid uuid primary key references public.profiles (id) on delete cascade,
  op_id text not null check (char_length(op_id) between 1 and 80)
);

create table public.legacy_imports (
  uid uuid primary key references public.profiles (id) on delete cascade,
  result jsonb not null
);

-- lib/timer/reward_engine.dart의 레벨 표와 같아야 한다.
create function private.level_floors() returns integer[]
language sql immutable set search_path = '' as $$
  select array[0, 360, 1200, 3000, 6000];
$$;

create function private.total_exp(p_level integer, p_exp integer) returns integer
language sql immutable set search_path = '' as $$
  select (private.level_floors())[least(greatest(p_level, 1), 5)]
    + case when p_level >= 5 then 0 else greatest(p_exp, 0) end;
$$;

create function private.level_of(p_total integer) returns integer
language sql immutable set search_path = '' as $$
  select count(*)::integer from unnest(private.level_floors()) as floor
  where floor <= greatest(p_total, 0);
$$;

-- 저장된 연속 기록의 날들을 채워 두고, 마지막 날에서 거꾸로 이어진 만큼 센다.
create function private.add_focus_day(p_uid uuid, p_day date) returns void
language plpgsql security definer set search_path = '' as $$
declare
  p public.profiles;
  v_last date;
  v_count integer;
begin
  select * into p from public.profiles where id = p_uid;
  if p.last_success_date is not null and p.streak > 0 then
    insert into public.focus_days (uid, day)
    select p_uid, p.last_success_date::date - n
    from generate_series(0, least(p.streak, 10000) - 1) as n
    on conflict do nothing;
  end if;
  insert into public.focus_days (uid, day) values (p_uid, p_day)
  on conflict do nothing;
  select max(day) into v_last from public.focus_days where uid = p_uid;
  select count(*) into v_count from (
    select day, row_number() over (order by day desc) as n
    from public.focus_days where uid = p_uid
  ) as days where day = v_last - (n - 1)::integer;
  update public.profiles
  set streak = v_count, last_success_date = v_last where id = p_uid;
end $$;

create function private.progress_of(p_uid uuid) returns jsonb
language sql stable set search_path = '' as $$
  select jsonb_build_object(
    'gems', gems, 'exp', exp, 'level', level, 'streak', streak,
    'lastSuccessDate', last_success_date)
  from public.profiles where id = p_uid;
$$;

-- 기기가 가져온 누계와 서버의 것 가운데 큰 쪽을 남긴다. 값의 범위는
-- update_my_profile과 같다.
create function private.raise_progress(
  p_uid uuid, p_gems integer, p_exp integer, p_level integer,
  p_streak integer, p_last_day date
) returns void
language plpgsql security definer set search_path = '' as $$
declare
  p public.profiles;
  v_total integer;
begin
  select * into p from public.profiles where id = p_uid;
  v_total := greatest(
    private.total_exp(p.level, p.exp),
    private.total_exp(coalesce(p_level, 1), coalesce(p_exp, 0)));
  update public.profiles set
    gems = greatest(gems, least(greatest(coalesce(p_gems, 0), 0), 100000000)),
    level = private.level_of(v_total),
    exp = case when private.level_of(v_total) >= 5 then 0
      else v_total - (private.level_floors())[private.level_of(v_total)] end,
    streak = case
      when p_last_day is null then streak
      when last_success_date is null or p_last_day > last_success_date::date
        then greatest(coalesce(p_streak, 0), 0)
      -- 같은 날까지의 기록이면 더 긴 쪽이 맞다.
      when p_last_day = last_success_date::date
        then greatest(streak, coalesce(p_streak, 0))
      else streak end,
    last_success_date = greatest(last_success_date::date, p_last_day)
  where id = p_uid;
end $$;

-- 증감을 받는 앱은 레벨을 따로 보내지 않으므로 모임에 보이는 값도 여기서 맞춘다.
create function private.show_level() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  update public.mates set avatar_level = new.level, updated_at = now()
  where uid = new.id;
  return null;
end $$;
create trigger show_level after update of level on public.profiles
  for each row when (new.level is distinct from old.level)
  execute function private.show_level();

create function public.apply_progress(
  p_op_id text, p_gems integer, p_exp integer, p_earned_day date,
  p_focus_day date default null
) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := private.require_user();
  v_today date := private.today_kst();
  v_day date;
  p public.profiles;
  v_gems integer;
  v_exp integer;
  v_total integer;
begin
  if p_gems < 0 or p_exp < 0 or p_earned_day is null then
    raise exception 'invalid_input';
  end if;
  insert into public.profiles (id) values (v_uid) on conflict (id) do nothing;
  select * into p from public.profiles where id = v_uid for update;
  if exists (select 1 from public.progress_ops
             where uid = v_uid and op_id = p_op_id) then
    return private.progress_of(v_uid);
  end if;
  -- 상한은 도착한 날이 아니라 번 날로 센다.
  v_day := least(greatest(p_earned_day, v_today - 90), v_today + 1);
  select least(p_gems, greatest(5000 - coalesce(sum(gems_applied), 0), 0)),
         least(p_exp, greatest(240 - coalesce(sum(exp_applied), 0), 0))
  into v_gems, v_exp
  from public.progress_ops where uid = v_uid and earned_day = v_day;
  insert into public.progress_ops (
    uid, op_id, earned_day, gems_requested, gems_applied,
    exp_requested, exp_applied)
  values (v_uid, p_op_id, v_day, p_gems, v_gems, p_exp, v_exp);
  v_total := private.total_exp(p.level, p.exp) + v_exp;
  update public.profiles set
    gems = least(p.gems + v_gems, 100000000),
    level = case when v_exp = 0 then level else private.level_of(v_total) end,
    exp = case when v_exp = 0 then exp
      when private.level_of(v_total) >= 5 then 0
      else v_total - (private.level_floors())[private.level_of(v_total)] end
  where id = v_uid;
  if p_focus_day is not null then
    perform private.add_focus_day(
      v_uid, least(greatest(p_focus_day, v_today - 90), v_today + 1));
  end if;
  return private.progress_of(v_uid);
end $$;

-- 같은 시작을 다시 보내면 first가 true다.
create function public.start_progress_ledger(
  p_op_id text, p_gems integer, p_exp integer, p_level integer,
  p_streak integer default null, p_last_day date default null
) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := private.require_user();
  v_op text;
begin
  insert into public.profiles (id) values (v_uid) on conflict (id) do nothing;
  perform 1 from public.profiles where id = v_uid for update;
  select op_id into v_op from public.progress_ledgers where uid = v_uid;
  if v_op is null then
    perform private.raise_progress(
      v_uid, p_gems, p_exp, p_level, p_streak, p_last_day);
    insert into public.progress_ledgers (uid, op_id) values (v_uid, p_op_id);
    v_op := p_op_id;
  end if;
  return private.progress_of(v_uid)
    || jsonb_build_object('first', v_op = p_op_id);
end $$;

-- 지급을 처리했다는 표시와 잔액 더하기를 한 번에 한다. 옛 ack_gem_grants가 먼저
-- 표시한 지급은 여기서 더하지 않는다.
create function public.ack_and_apply_grants(p_ids bigint[]) returns integer
language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := private.require_user();
  v_sum integer;
  v_gems integer;
begin
  select gems into v_gems from public.profiles where id = v_uid for update;
  with taken as (
    update public.gem_grants set acked_at = now()
    where uid = v_uid and id = any (p_ids) and acked_at is null
    returning amount
  )
  select coalesce(sum(amount), 0) into v_sum from taken;
  update public.profiles set gems = greatest(gems + v_sum, 0)
  where id = v_uid returning gems into v_gems;
  return v_gems;
end $$;

-- 옛 계정의 기록을 계정당 한 번만 옮긴다.
create function public.import_legacy_progress(
  p_gems integer, p_exp integer, p_level integer, p_streak integer,
  p_last_day date default null
) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := private.require_user();
  v_result jsonb;
begin
  insert into public.profiles (id) values (v_uid) on conflict (id) do nothing;
  perform 1 from public.profiles where id = v_uid for update;
  select result into v_result from public.legacy_imports where uid = v_uid;
  if v_result is not null then
    return v_result;
  end if;
  perform private.raise_progress(
    v_uid, p_gems, p_exp, p_level, p_streak, p_last_day);
  v_result := private.progress_of(v_uid);
  insert into public.legacy_imports (uid, result) values (v_uid, v_result);
  return v_result;
end $$;

create or replace function public.update_my_profile(p_updates jsonb) returns void
language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := private.require_user();
  v_nickname text := nullif(btrim(p_updates ->> 'nickname'), '');
  v_updates jsonb := p_updates;
  p public.profiles;
begin
  insert into public.profiles (id) values (v_uid) on conflict (id) do nothing;
  -- 옮긴 계정은 증분으로만 바뀐다. 장부 시작과 겹치지 않게 행을 먼저 잠근다.
  perform 1 from public.profiles where id = v_uid for update;
  if exists (select 1 from public.progress_ledgers where uid = v_uid)
     or exists (select 1 from public.progress_ops where uid = v_uid) then
    v_updates := p_updates - 'gems' - 'exp' - 'level';
  end if;
  update public.profiles set
    nickname = coalesce(left(v_nickname, 30), nickname),
    gems = least(greatest(coalesce((v_updates ->> 'gems')::integer, gems), 0), 100000000),
    exp = greatest(coalesce((v_updates ->> 'exp')::integer, exp), 0),
    level = least(greatest(coalesce((v_updates ->> 'level')::integer, level), 1), 1000),
    streak = greatest(coalesce((v_updates ->> 'streak')::integer, streak), 0),
    last_success_date = coalesce(left(v_updates ->> 'lastSuccessDate', 40), last_success_date),
    equipped_avatar_items = coalesce(v_updates -> 'equippedAvatarItems', equipped_avatar_items),
    updated_at = now()
  where id = v_uid returning * into p;

  if v_updates ?| array['nickname', 'level', 'equippedAvatarItems'] then
    insert into public.mates (uid, nickname, avatar_level, equipped_avatar_items)
    values (v_uid, p.nickname, p.level, p.equipped_avatar_items)
    on conflict (uid) do update set
      nickname = excluded.nickname,
      avatar_level = excluded.avatar_level,
      equipped_avatar_items = excluded.equipped_avatar_items,
      updated_at = now();
  end if;
end $$;

alter table public.progress_ops enable row level security;
alter table public.focus_days enable row level security;
alter table public.legacy_imports enable row level security;
alter table public.progress_ledgers enable row level security;
revoke all on table public.progress_ops, public.focus_days, public.legacy_imports,
  public.progress_ledgers
  from public, anon, authenticated;
revoke all on function private.level_floors(), private.total_exp(integer, integer),
  private.level_of(integer), private.add_focus_day(uuid, date),
  private.progress_of(uuid),
  private.raise_progress(uuid, integer, integer, integer, integer, date),
  private.show_level() from public, anon, authenticated;
revoke all on function
  public.start_progress_ledger(text, integer, integer, integer, integer, date),
  public.apply_progress(text, integer, integer, date, date),
  public.ack_and_apply_grants(bigint[]),
  public.import_legacy_progress(integer, integer, integer, integer, date)
  from public, anon;
grant execute on function
  public.start_progress_ledger(text, integer, integer, integer, integer, date),
  public.apply_progress(text, integer, integer, date, date),
  public.ack_and_apply_grants(bigint[]),
  public.import_legacy_progress(integer, integer, integer, integer, date)
  to authenticated;
