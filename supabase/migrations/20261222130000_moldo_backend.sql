-- 몰두(Moldo) 백엔드 스키마.
--
-- 원칙
-- 1. 쓰기는 모두 아래의 RPC 함수로만 한다. 테이블 직접 쓰기 권한은 주지 않는다.
-- 2. 모든 RPC는 호출자를 auth.uid()로만 식별한다. uid를 인자로 받지 않는다.
-- 3. 다른 사용자의 젬은 직접 바꾸지 않는다. gem_grants에 지급 내역을 쌓고
--    각 사용자의 앱이 수령(ack)한다.

create schema if not exists private;
revoke all on schema private from public, anon, authenticated;
grant usage on schema private to authenticated;

-- ---------------------------------------------------------------------------
-- 테이블
-- ---------------------------------------------------------------------------

create table public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  nickname text not null default '몰두 사용자'
    check (char_length(nickname) between 1 and 30),
  gems integer not null default 0 check (gems >= 0),
  exp integer not null default 0 check (exp >= 0),
  level integer not null default 1 check (level between 1 and 1000),
  streak integer not null default 0 check (streak >= 0),
  last_success_date text,
  equipped_avatar_items jsonb not null default '{}'::jsonb
    check (jsonb_typeof(equipped_avatar_items) = 'object'),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.mates (
  uid uuid primary key references public.profiles (id) on delete cascade,
  nickname text not null default '몰두 사용자',
  avatar_level integer not null default 1,
  equipped_avatar_items jsonb not null default '{}'::jsonb,
  focus_subject text not null default '' check (char_length(focus_subject) <= 200),
  status_message text not null default '' check (char_length(status_message) <= 200),
  category text not null default '기타' check (char_length(category) <= 20),
  is_focusing boolean not null default false,
  start_time timestamptz not null default now(),
  today_focus_minutes integer not null default 0
    check (today_focus_minutes between 0 and 1440),
  weekly_garden_data jsonb not null default '[0,0,0,0,0,0,0]'::jsonb
    check (jsonb_typeof(weekly_garden_data) = 'array'
      and jsonb_array_length(weekly_garden_data) <= 7),
  timer_state text not null default 'idle' check (char_length(timer_state) <= 20),
  target_duration_minutes integer not null default 0
    check (target_duration_minutes between 0 and 1440),
  current_session_start_time timestamptz,
  target_group_ids text[] not null default '{}',
  group_focus_seconds jsonb not null default '{}'::jsonb
    check (jsonb_typeof(group_focus_seconds) = 'object'),
  group_focus_date text,
  updated_at timestamptz not null default now()
);

create table public.groups (
  id text primary key
    default 'g_' || replace(gen_random_uuid()::text, '-', ''),
  name text not null check (char_length(name) between 1 and 100),
  description text not null default '' check (char_length(description) <= 1000),
  category text not null default '기타' check (char_length(category) <= 20),
  is_approval_required boolean not null default false,
  invite_code text not null unique
    default upper(substr(md5(gen_random_uuid()::text), 1, 8)),
  creator_uid uuid not null references public.profiles (id) on delete cascade,
  min_level integer not null default 1 check (min_level between 1 and 1000),
  boss_name text not null default '침대 슬라임 🛌',
  boss_max_hp integer not null default 1000 check (boss_max_hp > 0),
  boss_current_hp integer not null default 1000 check (boss_current_hp >= 0),
  boss_reward_gems integer not null default 100
    check (boss_reward_gems between 0 and 1000),
  boss_spawn_id uuid not null default gen_random_uuid(),
  meet_time text not null default 'none'
    check (meet_time = 'none' or meet_time ~ '^([01][0-9]|2[0-3]):[0-5][0-9]$'),
  penalty_gems integer not null default 10 check (penalty_gems between 0 and 1000),
  meet_days integer[] not null default '{}'
    check (meet_days <@ array[1, 2, 3, 4, 5, 6, 7]),
  target_study_seconds integer not null default 3600
    check (target_study_seconds between 0 and 86400),
  focus_schedules text[] not null default '{}'
    check (coalesce(array_length(focus_schedules, 1), 0) <= 24),
  -- 하위 테이블이 바뀌면 올라간다. 앱은 이 행 하나만 실시간 구독한다.
  revision bigint not null default 0,
  created_at timestamptz not null default now()
);
create index groups_category_created_idx on public.groups (category, created_at desc);
create index groups_created_idx on public.groups (created_at desc);
create index groups_creator_idx on public.groups (creator_uid);

create table public.group_members (
  group_id text not null references public.groups (id) on delete cascade,
  uid uuid not null references public.profiles (id) on delete cascade,
  joined_at timestamptz not null default now(),
  primary key (group_id, uid)
);
create index group_members_uid_idx on public.group_members (uid);

create table public.group_join_requests (
  group_id text not null references public.groups (id) on delete cascade,
  uid uuid not null references public.profiles (id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (group_id, uid)
);
create index group_join_requests_uid_idx on public.group_join_requests (uid);

create table public.group_bans (
  group_id text not null references public.groups (id) on delete cascade,
  uid uuid not null references public.profiles (id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (group_id, uid)
);
create index group_bans_uid_idx on public.group_bans (uid);

create table public.guestbook_messages (
  id uuid primary key default gen_random_uuid(),
  group_id text not null references public.groups (id) on delete cascade,
  uid uuid references public.profiles (id) on delete cascade, -- null이면 시스템 메시지
  nickname text not null,
  message text not null check (char_length(message) between 1 and 500),
  report_count integer not null default 0,
  created_at timestamptz not null default clock_timestamp()
);
create index guestbook_group_created_idx
  on public.guestbook_messages (group_id, created_at desc);
create index guestbook_uid_idx on public.guestbook_messages (uid);

create table public.guestbook_reports (
  message_id uuid not null references public.guestbook_messages (id) on delete cascade,
  uid uuid not null references public.profiles (id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (message_id, uid)
);
create index guestbook_reports_uid_idx on public.guestbook_reports (uid);

create table public.group_attendance (
  group_id text not null references public.groups (id) on delete cascade,
  uid uuid not null references public.profiles (id) on delete cascade,
  day date not null,
  checked_in boolean not null default false,
  is_late boolean not null default false,
  excused boolean not null default false,
  created_at timestamptz not null default now(),
  primary key (group_id, uid, day)
);
create index group_attendance_day_idx on public.group_attendance (group_id, day);
create index group_attendance_uid_idx on public.group_attendance (uid);

create table public.boss_attacks (
  group_id text not null references public.groups (id) on delete cascade,
  uid uuid not null references public.profiles (id) on delete cascade,
  settlement_id text not null check (char_length(settlement_id) between 1 and 200),
  damage integer not null,
  created_at timestamptz not null default now(),
  primary key (group_id, uid, settlement_id)
);
create index boss_attacks_uid_idx on public.boss_attacks (uid);

create table public.group_game_scores (
  group_id text not null references public.groups (id) on delete cascade,
  uid uuid not null references public.profiles (id) on delete cascade,
  game_id text not null check (game_id ~ '^[a-z0-9_]{1,32}$'),
  score integer not null check (score between 0 and 10000000),
  primary key (group_id, uid, game_id)
);
create index group_game_scores_uid_idx on public.group_game_scores (uid);

create table public.gem_grants (
  id bigint generated always as identity primary key,
  uid uuid not null references public.profiles (id) on delete cascade,
  amount integer not null,
  reason text not null,
  source_key text not null,
  created_at timestamptz not null default now(),
  acked_at timestamptz,
  unique (uid, source_key)
);
create index gem_grants_pending_idx on public.gem_grants (uid) where acked_at is null;

-- ---------------------------------------------------------------------------
-- 내부 함수
-- ---------------------------------------------------------------------------

create function private.require_user() returns uuid
language plpgsql stable set search_path = '' as $$
declare v_uid uuid := auth.uid();
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = '28000';
  end if;
  return v_uid;
end $$;

create function private.is_group_member(p_group_id text) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.group_members
    where group_id = p_group_id and uid = (select auth.uid())
  );
$$;

-- 본인, 같은 모임 멤버, 내가 만든 모임의 가입 신청자만 볼 수 있다.
create function private.can_view_mate(p_uid uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select p_uid = (select auth.uid())
    or exists (
      select 1 from public.group_members mine
      join public.group_members theirs on theirs.group_id = mine.group_id
      where mine.uid = (select auth.uid()) and theirs.uid = p_uid
    )
    or exists (
      select 1 from public.group_join_requests r
      join public.groups g on g.id = r.group_id
      where r.uid = p_uid and g.creator_uid = (select auth.uid())
    );
$$;

create function private.require_member(p_group_id text) returns uuid
language plpgsql stable security definer set search_path = '' as $$
declare v_uid uuid := private.require_user();
begin
  if not exists (select 1 from public.groups where id = p_group_id) then
    raise exception 'group_not_found';
  end if;
  if not private.is_group_member(p_group_id) then
    raise exception 'not_member' using errcode = '42501';
  end if;
  return v_uid;
end $$;

create function private.require_creator(p_group_id text) returns uuid
language plpgsql stable security definer set search_path = '' as $$
declare
  v_uid uuid := private.require_user();
  v_creator uuid;
begin
  select creator_uid into v_creator from public.groups where id = p_group_id;
  if v_creator is null then
    raise exception 'group_not_found';
  end if;
  if v_creator <> v_uid then
    raise exception 'not_creator' using errcode = '42501';
  end if;
  return v_uid;
end $$;

create function private.today_kst() returns date
language sql stable set search_path = '' as $$
  select (now() at time zone 'Asia/Seoul')::date;
$$;

create function private.post_system_message(p_group_id text, p_message text)
returns void
language sql security definer set search_path = '' as $$
  insert into public.guestbook_messages (group_id, uid, nickname, message)
  values (p_group_id, null, '🚨 몰두 시스템', left(p_message, 500));
$$;

-- 가입 공통 검사. 이미 멤버면 false, 새로 가입할 수 있으면 true.
create function private.check_can_join(p_group_id text, p_uid uuid) returns boolean
language plpgsql stable security definer set search_path = '' as $$
declare v_min integer; v_level integer;
begin
  select min_level into v_min from public.groups where id = p_group_id;
  if v_min is null then raise exception 'group_not_found'; end if;
  if exists (select 1 from public.group_bans
             where group_id = p_group_id and uid = p_uid) then
    raise exception 'banned' using errcode = '42501';
  end if;
  if exists (select 1 from public.group_members
             where group_id = p_group_id and uid = p_uid) then
    return false;
  end if;
  select level into v_level from public.profiles where id = p_uid;
  if coalesce(v_level, 1) < v_min then
    raise exception 'level_too_low';
  end if;
  return true;
end $$;

create function private.add_member(p_group_id text, p_uid uuid) returns void
language plpgsql security definer set search_path = '' as $$
begin
  insert into public.group_members (group_id, uid) values (p_group_id, p_uid)
  on conflict do nothing;
  delete from public.group_join_requests
  where group_id = p_group_id and uid = p_uid;
end $$;

-- 앱의 MoldoGroup.fromMap과 같은 모양의 JSON.
create function private.group_json(
  g public.groups, p_viewer uuid, p_today date, p_detail boolean
) returns jsonb
language sql stable security definer set search_path = '' as $$
  select jsonb_build_object(
    'groupId', g.id,
    'groupName', g.name,
    'description', g.description,
    'category', g.category,
    'isApprovalRequired', g.is_approval_required,
    'inviteCode', case when exists (
        select 1 from public.group_members m
        where m.group_id = g.id and m.uid = p_viewer
      ) then g.invite_code else '' end,
    'creatorUid', g.creator_uid,
    'members', coalesce((
        select jsonb_agg(m.uid order by m.joined_at, m.uid)
        from public.group_members m where m.group_id = g.id), '[]'::jsonb),
    'waitingMembers', coalesce((
        select jsonb_agg(r.uid order by r.created_at, r.uid)
        from public.group_join_requests r
        where r.group_id = g.id
          and (g.creator_uid = p_viewer or r.uid = p_viewer)), '[]'::jsonb),
    'kickedMembers', coalesce((
        select jsonb_agg(b.uid) from public.group_bans b
        where b.group_id = g.id and b.uid = p_viewer), '[]'::jsonb),
    'createdAt', g.created_at,
    'minLevel', g.min_level,
    'bossName', g.boss_name,
    'bossMaxHp', g.boss_max_hp,
    'bossCurrentHp', g.boss_current_hp,
    'bossRewardGems', g.boss_reward_gems,
    'bossSpawnId', g.boss_spawn_id,
    'meetTime', g.meet_time,
    'penaltyGems', g.penalty_gems,
    'meetDays', to_jsonb(g.meet_days),
    'targetStudySeconds', g.target_study_seconds,
    'focusSchedules', to_jsonb(g.focus_schedules),
    'checkedInDate', p_today,
    'excusedDate', p_today
  ) || case when not p_detail then '{}'::jsonb else jsonb_build_object(
    'checkedInMembers', coalesce((
        select jsonb_agg(a.uid order by a.created_at, a.uid)
        from public.group_attendance a
        where a.group_id = g.id and a.day = p_today and a.checked_in), '[]'::jsonb),
    'excusedMembers', coalesce((
        select jsonb_agg(a.uid order by a.created_at, a.uid)
        from public.group_attendance a
        where a.group_id = g.id and a.day = p_today and a.excused), '[]'::jsonb),
    'guestbook', coalesce((
        select jsonb_agg(jsonb_build_object(
            'id', recent.id,
            'uid', coalesce(recent.uid::text, 'system'),
            'nickname', recent.nickname,
            'message', recent.message,
            'time', recent.created_at,
            'reportCount', recent.report_count) order by recent.created_at)
        from (
          select * from public.guestbook_messages gb
          where gb.group_id = g.id
          order by gb.created_at desc limit 100
        ) recent), '[]'::jsonb),
    'gameScores', coalesce((
        select jsonb_object_agg(s.uid, s.scores)
        from (
          select gs.uid, jsonb_object_agg(gs.game_id, gs.score) as scores
          from public.group_game_scores gs
          where gs.group_id = g.id group by gs.uid
        ) s), '{}'::jsonb)
  ) end;
$$;

-- ---------------------------------------------------------------------------
-- 트리거
-- ---------------------------------------------------------------------------

create function private.touch_group() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  update public.groups set revision = revision + 1
  where id = case when tg_op = 'DELETE' then old.group_id else new.group_id end;
  return null;
end $$;

create trigger touch_group after insert or delete on public.group_members
  for each row execute function private.touch_group();
create trigger touch_group after insert or delete on public.group_join_requests
  for each row execute function private.touch_group();
create trigger touch_group after insert or update or delete on public.guestbook_messages
  for each row execute function private.touch_group();
create trigger touch_group after insert or update on public.group_attendance
  for each row execute function private.touch_group();
create trigger touch_group after insert or update on public.group_game_scores
  for each row execute function private.touch_group();

create function private.handle_new_user() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  m jsonb := coalesce(new.raw_user_meta_data, '{}'::jsonb);
begin
  insert into public.profiles (id, nickname)
  values (new.id, left(coalesce(
    nullif(btrim(m ->> 'nickname'), ''),
    nullif(btrim(m ->> 'full_name'), ''),
    nullif(btrim(m ->> 'name'), ''),
    '몰두 사용자'), 30))
  on conflict (id) do nothing;
  return new;
end $$;

create trigger moldo_on_auth_user_created after insert on auth.users
  for each row execute function private.handle_new_user();

-- 탈퇴한 방장의 모임은 가장 오래된 멤버에게 넘기고, 혼자였으면 삭제한다.
create function private.handle_profile_delete() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  v_group text;
  v_next uuid;
begin
  for v_group in select id from public.groups where creator_uid = old.id loop
    -- 여러 계정이 함께 삭제될 때 이미 지워진 프로필에 넘기지 않도록 profiles와 조인한다.
    select m.uid into v_next from public.group_members m
    join public.profiles p on p.id = m.uid
    where m.group_id = v_group and m.uid <> old.id
    order by m.joined_at, m.uid limit 1;
    if v_next is null then
      delete from public.groups where id = v_group;
    else
      update public.groups set creator_uid = v_next where id = v_group;
    end if;
  end loop;
  return old;
end $$;

create trigger handle_profile_delete before delete on public.profiles
  for each row execute function private.handle_profile_delete();

-- ---------------------------------------------------------------------------
-- RPC: 프로필과 상태
-- ---------------------------------------------------------------------------

create function public.get_my_profile() returns jsonb
language sql stable security definer set search_path = '' as $$
  select jsonb_build_object(
    'nickname', p.nickname, 'gems', p.gems, 'exp', p.exp, 'level', p.level,
    'avatarLevel', p.level, 'streak', p.streak,
    'lastSuccessDate', p.last_success_date,
    'equippedAvatarItems', p.equipped_avatar_items)
  from public.profiles p where p.id = private.require_user();
$$;

create function public.update_my_profile(p_updates jsonb) returns void
language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := private.require_user();
  v_nickname text := nullif(btrim(p_updates ->> 'nickname'), '');
  p public.profiles;
begin
  insert into public.profiles (id) values (v_uid) on conflict (id) do nothing;
  update public.profiles set
    nickname = coalesce(left(v_nickname, 30), nickname),
    gems = coalesce(least(greatest((p_updates ->> 'gems')::integer, 0), 100000000), gems),
    exp = coalesce(greatest((p_updates ->> 'exp')::integer, 0), exp),
    level = coalesce(least(greatest((p_updates ->> 'level')::integer, 1), 1000), level),
    streak = coalesce(greatest((p_updates ->> 'streak')::integer, 0), streak),
    last_success_date = coalesce(left(p_updates ->> 'lastSuccessDate', 40), last_success_date),
    equipped_avatar_items = coalesce(p_updates -> 'equippedAvatarItems', equipped_avatar_items),
    updated_at = now()
  where id = v_uid returning * into p;

  if p_updates ?| array['nickname', 'level', 'equippedAvatarItems'] then
    insert into public.mates (uid, nickname, avatar_level, equipped_avatar_items)
    values (v_uid, p.nickname, p.level, p.equipped_avatar_items)
    on conflict (uid) do update set
      nickname = excluded.nickname,
      avatar_level = excluded.avatar_level,
      equipped_avatar_items = excluded.equipped_avatar_items,
      updated_at = now();
  end if;
end $$;

create function public.update_my_status(p_status jsonb) returns void
language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := private.require_user();
  p public.profiles;
  v_targets text[];
begin
  insert into public.profiles (id) values (v_uid) on conflict (id) do nothing;
  select * into p from public.profiles where id = v_uid;
  select coalesce(array_agg(m.group_id), '{}') into v_targets
  from public.group_members m
  where m.uid = v_uid and m.group_id in (
    select jsonb_array_elements_text(
      case when jsonb_typeof(p_status -> 'targetGroupIds') = 'array'
        then p_status -> 'targetGroupIds' else '[]'::jsonb end));

  insert into public.mates as t (
    uid, nickname, avatar_level, equipped_avatar_items, focus_subject,
    status_message, category, is_focusing, start_time, today_focus_minutes,
    weekly_garden_data, timer_state, target_duration_minutes,
    current_session_start_time, target_group_ids, group_focus_seconds,
    group_focus_date, updated_at)
  values (
    v_uid, p.nickname, p.level, p.equipped_avatar_items,
    left(coalesce(p_status ->> 'focusSubject', ''), 200),
    left(coalesce(p_status ->> 'statusMessage', ''), 200),
    left(coalesce(p_status ->> 'category', '기타'), 20),
    coalesce((p_status ->> 'isFocusing')::boolean, false),
    coalesce((p_status ->> 'startTime')::timestamptz, now()),
    least(greatest(coalesce((p_status ->> 'todayFocusMinutes')::integer, 0), 0), 1440),
    coalesce(p_status -> 'weeklyGardenData', '[0,0,0,0,0,0,0]'::jsonb),
    left(coalesce(p_status ->> 'timerState', 'idle'), 20),
    least(greatest(coalesce((p_status ->> 'targetDurationMinutes')::integer, 0), 0), 1440),
    (p_status ->> 'currentSessionStartTime')::timestamptz,
    v_targets,
    case when jsonb_typeof(p_status -> 'groupFocusSeconds') = 'object'
      then p_status -> 'groupFocusSeconds' else '{}'::jsonb end,
    left(p_status ->> 'groupFocusDate', 10),
    now())
  on conflict (uid) do update set
    nickname = excluded.nickname,
    avatar_level = excluded.avatar_level,
    equipped_avatar_items = excluded.equipped_avatar_items,
    focus_subject = excluded.focus_subject,
    status_message = excluded.status_message,
    category = excluded.category,
    is_focusing = excluded.is_focusing,
    start_time = excluded.start_time,
    today_focus_minutes = excluded.today_focus_minutes,
    weekly_garden_data = excluded.weekly_garden_data,
    timer_state = excluded.timer_state,
    target_duration_minutes = excluded.target_duration_minutes,
    current_session_start_time = excluded.current_session_start_time,
    target_group_ids = excluded.target_group_ids,
    group_focus_seconds = excluded.group_focus_seconds,
    group_focus_date = excluded.group_focus_date,
    updated_at = excluded.updated_at;
end $$;

create function public.delete_my_account() returns void
language plpgsql security definer set search_path = '' as $$
begin
  delete from auth.users where id = private.require_user();
end $$;

-- ---------------------------------------------------------------------------
-- RPC: 젬 지급 내역
-- ---------------------------------------------------------------------------

create function public.pending_gem_grants() returns jsonb
language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(jsonb_build_object(
    'id', id, 'amount', amount, 'reason', reason) order by id), '[]'::jsonb)
  from public.gem_grants
  where uid = private.require_user() and acked_at is null;
$$;

create function public.ack_gem_grants(p_ids bigint[]) returns void
language sql security definer set search_path = '' as $$
  update public.gem_grants set acked_at = now()
  where uid = private.require_user() and id = any (p_ids) and acked_at is null;
$$;

-- ---------------------------------------------------------------------------
-- RPC: 모임 조회
-- ---------------------------------------------------------------------------

create function public.list_groups(
  p_category text default null, p_today date default null, p_limit integer default 100
) returns jsonb
language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(private.group_json(
      g, private.require_user(), coalesce(p_today, private.today_kst()), false)
      order by g.created_at desc), '[]'::jsonb)
  from (
    select * from public.groups
    where p_category is null or category = p_category
    order by created_at desc
    limit least(greatest(coalesce(p_limit, 100), 1), 100)
  ) g;
$$;

create function public.list_my_groups(p_today date default null) returns jsonb
language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(private.group_json(
      g, m.uid, coalesce(p_today, private.today_kst()), false)
      order by m.joined_at desc), '[]'::jsonb)
  from public.group_members m
  join public.groups g on g.id = m.group_id
  where m.uid = private.require_user();
$$;

create function public.get_group(p_group_id text, p_today date default null)
returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  v_uid uuid := private.require_member(p_group_id);
  g public.groups;
begin
  select * into g from public.groups where id = p_group_id;
  return private.group_json(g, v_uid, coalesce(p_today, private.today_kst()), true);
end $$;

-- ---------------------------------------------------------------------------
-- RPC: 모임 가입과 관리
-- ---------------------------------------------------------------------------

create function public.create_group(p_group jsonb) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := private.require_user();
  g public.groups;
begin
  insert into public.groups (
    name, description, category, is_approval_required, creator_uid, min_level,
    meet_time, penalty_gems, meet_days, target_study_seconds, focus_schedules)
  values (
    btrim(p_group ->> 'groupName'),
    coalesce(p_group ->> 'description', ''),
    coalesce(p_group ->> 'category', '기타'),
    coalesce((p_group ->> 'isApprovalRequired')::boolean, false),
    v_uid,
    coalesce((p_group ->> 'minLevel')::integer, 1),
    coalesce(p_group ->> 'meetTime', 'none'),
    coalesce((p_group ->> 'penaltyGems')::integer, 10),
    array(select jsonb_array_elements_text(
      coalesce(p_group -> 'meetDays', '[]'::jsonb))::integer),
    coalesce((p_group ->> 'targetStudySeconds')::integer, 3600),
    array(select jsonb_array_elements_text(
      coalesce(p_group -> 'focusSchedules', '[]'::jsonb))))
  returning * into g;
  perform private.add_member(g.id, v_uid);
  return private.group_json(g, v_uid, private.today_kst(), true);
end $$;

create function public.join_group(p_group_id text) returns void
language plpgsql security definer set search_path = '' as $$
declare v_uid uuid := private.require_user();
begin
  if private.check_can_join(p_group_id, v_uid) then
    if (select is_approval_required from public.groups where id = p_group_id) then
      raise exception 'approval_required';
    end if;
    perform private.add_member(p_group_id, v_uid);
  end if;
end $$;

create function public.request_join_group(p_group_id text) returns void
language plpgsql security definer set search_path = '' as $$
declare v_uid uuid := private.require_user();
begin
  if private.check_can_join(p_group_id, v_uid) then
    insert into public.group_join_requests (group_id, uid)
    values (p_group_id, v_uid) on conflict do nothing;
  end if;
end $$;

create function public.join_group_by_code(p_group_id text, p_code text) returns boolean
language plpgsql security definer set search_path = '' as $$
declare v_uid uuid := private.require_user();
begin
  if not exists (select 1 from public.groups
                 where id = p_group_id and invite_code = upper(btrim(p_code))) then
    return false;
  end if;
  if private.check_can_join(p_group_id, v_uid) then
    perform private.add_member(p_group_id, v_uid);
  end if;
  return true;
end $$;

create function public.approve_member(p_group_id text, p_target uuid) returns void
language plpgsql security definer set search_path = '' as $$
begin
  perform private.require_creator(p_group_id);
  if not exists (select 1 from public.group_join_requests
                 where group_id = p_group_id and uid = p_target) then
    raise exception 'request_not_found';
  end if;
  perform private.add_member(p_group_id, p_target);
end $$;

create function public.reject_member(p_group_id text, p_target uuid) returns void
language plpgsql security definer set search_path = '' as $$
begin
  perform private.require_creator(p_group_id);
  delete from public.group_join_requests
  where group_id = p_group_id and uid = p_target;
end $$;

create function public.kick_member(p_group_id text, p_target uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare v_uid uuid := private.require_creator(p_group_id);
begin
  if p_target = v_uid then raise exception 'cannot_kick_self'; end if;
  insert into public.group_bans (group_id, uid) values (p_group_id, p_target)
  on conflict do nothing;
  delete from public.group_members where group_id = p_group_id and uid = p_target;
  delete from public.group_join_requests
  where group_id = p_group_id and uid = p_target;
end $$;

create function public.leave_group(p_group_id text) returns void
language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := private.require_user();
  v_creator uuid;
begin
  select creator_uid into v_creator from public.groups where id = p_group_id for update;
  if v_creator is null then return; end if;
  if v_creator = v_uid then
    if exists (select 1 from public.group_members
               where group_id = p_group_id and uid <> v_uid) then
      raise exception 'creator_must_delegate';
    end if;
    delete from public.groups where id = p_group_id;
    return;
  end if;
  delete from public.group_members where group_id = p_group_id and uid = v_uid;
end $$;

create function public.delegate_creator(p_group_id text, p_target uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := private.require_creator(p_group_id);
  v_nickname text;
begin
  if not exists (select 1 from public.group_members
                 where group_id = p_group_id and uid = p_target) then
    raise exception 'target_not_member';
  end if;
  update public.groups set creator_uid = p_target where id = p_group_id;
  select nickname into v_nickname from public.profiles where id = v_uid;
  perform private.post_system_message(p_group_id,
    '모임장이 ' || v_nickname || ' 님에서 새로운 메이트로 위임되었습니다. 👑');
end $$;

create function public.delete_group(p_group_id text) returns void
language plpgsql security definer set search_path = '' as $$
begin
  perform private.require_creator(p_group_id);
  delete from public.groups where id = p_group_id;
end $$;

create function public.update_group_settings(p_group_id text, p_updates jsonb)
returns void
language plpgsql security definer set search_path = '' as $$
begin
  perform private.require_creator(p_group_id);
  update public.groups set
    name = coalesce(btrim(p_updates ->> 'groupName'), name),
    description = coalesce(p_updates ->> 'description', description),
    meet_time = coalesce(p_updates ->> 'meetTime', meet_time),
    penalty_gems = coalesce((p_updates ->> 'penaltyGems')::integer, penalty_gems),
    meet_days = case when p_updates ? 'meetDays' then
      array(select jsonb_array_elements_text(p_updates -> 'meetDays')::integer)
      else meet_days end,
    target_study_seconds = coalesce(
      (p_updates ->> 'targetStudySeconds')::integer, target_study_seconds),
    focus_schedules = case when p_updates ? 'focusSchedules' then
      array(select jsonb_array_elements_text(p_updates -> 'focusSchedules'))
      else focus_schedules end
  where id = p_group_id;
end $$;

-- ---------------------------------------------------------------------------
-- RPC: 모임 활동
-- ---------------------------------------------------------------------------

create function public.post_guestbook(p_group_id text, p_message text) returns void
language plpgsql security definer set search_path = '' as $$
declare v_uid uuid := private.require_member(p_group_id);
begin
  insert into public.guestbook_messages (group_id, uid, nickname, message)
  select p_group_id, v_uid, nickname, btrim(p_message)
  from public.profiles where id = v_uid;
end $$;

create function public.report_guestbook(p_message_id uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare
  v_group text;
  v_uid uuid;
begin
  select group_id into v_group from public.guestbook_messages where id = p_message_id;
  if v_group is null then raise exception 'message_not_found'; end if;
  v_uid := private.require_member(v_group);
  insert into public.guestbook_reports (message_id, uid)
  values (p_message_id, v_uid) on conflict do nothing;
  if found then
    update public.guestbook_messages set report_count = report_count + 1
    where id = p_message_id;
  end if;
end $$;

create function public.check_in_group(p_group_id text, p_day date, p_is_late boolean)
returns integer
language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := private.require_member(p_group_id);
  v_joined date;
  v_penalty integer;
  v_nickname text;
  v_excused boolean;
  v_amount integer;
begin
  select (joined_at at time zone 'Asia/Seoul')::date into v_joined
  from public.group_members where group_id = p_group_id and uid = v_uid;
  -- 오프라인 동안 밀린 출석은 2주까지 받는다. 기기 시간대 차이로 하루 여유를 둔다.
  if p_day > private.today_kst() + 1 or p_day < private.today_kst() - 14
     or p_day < v_joined - 1 then
    raise exception 'invalid_day';
  end if;

  insert into public.group_attendance as a (group_id, uid, day, checked_in, is_late)
  values (p_group_id, v_uid, p_day, true, p_is_late)
  on conflict (group_id, uid, day) do update
    set checked_in = true, is_late = excluded.is_late
    where not a.checked_in
  returning a.excused into v_excused;
  if not found then return 0; end if;

  select penalty_gems into v_penalty from public.groups where id = p_group_id;
  select nickname into v_nickname from public.profiles where id = v_uid;
  v_amount := case
    when not p_is_late then 5
    when v_excused then 0
    else -v_penalty end;

  if v_amount <> 0 then
    insert into public.gem_grants (uid, amount, reason, source_key)
    values (v_uid, v_amount,
      case when v_amount > 0 then 'attendance' else 'late_penalty' end,
      'attendance:' || p_group_id || ':' || p_day)
    on conflict (uid, source_key) do nothing;
  end if;

  perform private.post_system_message(p_group_id, case
    when not p_is_late then v_nickname || ' 님이 오늘 모임방에 출석 완료! 🌱 (출석 보상 💎5 지급)'
    when v_excused then v_nickname || ' 님이 늦게 출석했습니다. 사전 신청으로 벌금은 면제됩니다.'
    else v_nickname || ' 님이 모임에 지각하여 벌금 💎' || v_penalty || ' 차감되었습니다. 😭' end);
  return v_amount;
end $$;

create function public.excuse_from_group(p_group_id text, p_day date) returns void
language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := private.require_member(p_group_id);
  v_nickname text;
begin
  if abs(p_day - private.today_kst()) > 1 then raise exception 'invalid_day'; end if;
  insert into public.group_attendance as a (group_id, uid, day, excused)
  values (p_group_id, v_uid, p_day, true)
  on conflict (group_id, uid, day) do update set excused = true
    where not a.excused and not a.checked_in;
  if not found then return; end if;
  select nickname into v_nickname from public.profiles where id = v_uid;
  perform private.post_system_message(p_group_id, v_nickname ||
    ' 메이트가 부득이한 사정으로 사전 불참을 신청했습니다. 오늘 지각 젬 차감이 면제됩니다. ✈️');
end $$;

create function public.attack_boss(
  p_group_id text, p_damage integer, p_settlement_id text
) returns void
language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := private.require_member(p_group_id);
  v_damage integer := least(greatest(p_damage, 0), 1440);
  g public.groups;
begin
  select * into g from public.groups where id = p_group_id for update;
  insert into public.boss_attacks (group_id, uid, settlement_id, damage)
  values (p_group_id, v_uid, p_settlement_id, v_damage) on conflict do nothing;
  if not found or g.boss_current_hp = 0 or v_damage = 0 then return; end if;

  update public.groups
  set boss_current_hp = greatest(0, boss_current_hp - v_damage)
  where id = p_group_id returning * into g;

  if g.boss_current_hp = 0 then
    insert into public.gem_grants (uid, amount, reason, source_key)
    select uid, g.boss_reward_gems, 'boss_clear', 'boss:' || g.boss_spawn_id
    from public.group_members where group_id = p_group_id
    on conflict (uid, source_key) do nothing;
  end if;
end $$;

create function public.reset_boss(p_group_id text) returns void
language plpgsql security definer set search_path = '' as $$
declare v_hp integer := 1000 + floor(random() * 10)::integer * 100;
begin
  perform private.require_creator(p_group_id);
  update public.groups set
    boss_name = (array['유튜브 마왕 📱', '침대 슬라임 🛌', '웹툰 정령 💻',
      '인스타 골렘 📸', '게으름 드래곤 🐉'])[1 + floor(random() * 5)::integer],
    boss_max_hp = v_hp,
    boss_current_hp = v_hp,
    boss_reward_gems = 100 + floor(random() * 3)::integer * 50,
    boss_spawn_id = gen_random_uuid()
  where id = p_group_id and boss_current_hp = 0;
  if not found then raise exception 'boss_still_alive'; end if;
end $$;

create function public.report_game_score(
  p_group_id text, p_game_id text, p_score integer
) returns void
language plpgsql security definer set search_path = '' as $$
declare v_uid uuid := private.require_member(p_group_id);
begin
  insert into public.group_game_scores as s (group_id, uid, game_id, score)
  values (p_group_id, v_uid, p_game_id, p_score)
  on conflict (group_id, uid, game_id) do update set score = excluded.score
    where excluded.score > s.score;
end $$;

-- ---------------------------------------------------------------------------
-- 권한
-- ---------------------------------------------------------------------------

do $$
declare t text; f regprocedure;
begin
  foreach t in array array[
    'profiles', 'mates', 'groups', 'group_members', 'group_join_requests',
    'group_bans', 'guestbook_messages', 'guestbook_reports', 'group_attendance',
    'boss_attacks', 'group_game_scores', 'gem_grants'
  ] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on table public.%I from public, anon, authenticated', t);
  end loop;

  for f in select p.oid::regprocedure from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'private' loop
    execute format('revoke all on function %s from public, anon, authenticated', f);
  end loop;

  for f in select p.oid::regprocedure from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public' and p.proname = any (array[
      'get_my_profile', 'update_my_profile', 'update_my_status', 'delete_my_account',
      'pending_gem_grants', 'ack_gem_grants', 'list_groups', 'list_my_groups',
      'get_group', 'create_group', 'join_group', 'request_join_group',
      'join_group_by_code', 'approve_member', 'reject_member', 'kick_member',
      'leave_group', 'delegate_creator', 'delete_group', 'update_group_settings',
      'post_guestbook', 'report_guestbook', 'check_in_group', 'excuse_from_group',
      'attack_boss', 'reset_boss', 'report_game_score'
    ]) loop
    execute format('revoke all on function %s from public, anon', f);
    execute format('grant execute on function %s to authenticated', f);
  end loop;
end $$;

grant execute on function private.is_group_member(text) to authenticated;
grant execute on function private.can_view_mate(uuid) to authenticated;

-- 실시간 구독에 필요한 두 테이블만 읽기를 허용한다.
grant select on table public.mates, public.groups to authenticated;

create policy "같은 모임의 상태만 조회" on public.mates
  for select to authenticated using (private.can_view_mate(uid));
create policy "가입한 모임만 조회" on public.groups
  for select to authenticated using (private.is_group_member(id));

alter publication supabase_realtime add table public.mates, public.groups;

