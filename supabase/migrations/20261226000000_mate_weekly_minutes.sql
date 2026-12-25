-- 최근 7일의 날짜별 집중 분. 보내지 않는 이전 앱의 상태는 비워 둔다.
alter table public.mates add column weekly_focus_minutes jsonb;

-- 다른 사람의 화면이 그대로 읽으므로 7일치 0~1440의 수만 받는다.
create function private.is_week(p_value jsonb) returns boolean
language sql immutable set search_path = '' as $$
  select case when jsonb_typeof(p_value) is distinct from 'array' then false
    when jsonb_array_length(p_value) <> 7 then false
    else not exists (
      select 1 from jsonb_array_elements(p_value) as day
      where case when jsonb_typeof(day) <> 'number' then true
        else (day #>> '{}')::numeric not between 0 and 1440 end)
  end;
$$;
revoke all on function private.is_week(jsonb) from public, anon, authenticated;

create or replace function public.update_my_status(p_status jsonb) returns void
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
    group_focus_date, weekly_focus_minutes, updated_at)
  values (
    v_uid, p.nickname, p.level, p.equipped_avatar_items,
    left(coalesce(p_status ->> 'focusSubject', ''), 200),
    left(coalesce(p_status ->> 'statusMessage', ''), 200),
    left(coalesce(p_status ->> 'category', '기타'), 20),
    coalesce((p_status ->> 'isFocusing')::boolean, false),
    coalesce((p_status ->> 'startTime')::timestamptz, now()),
    least(greatest(coalesce((p_status ->> 'todayFocusMinutes')::integer, 0), 0), 1440),
    case when private.is_week(p_status -> 'weeklyGardenData')
      then p_status -> 'weeklyGardenData' else '[0,0,0,0,0,0,0]'::jsonb end,
    left(coalesce(p_status ->> 'timerState', 'idle'), 20),
    least(greatest(coalesce((p_status ->> 'targetDurationMinutes')::integer, 0), 0), 1440),
    (p_status ->> 'currentSessionStartTime')::timestamptz,
    v_targets,
    case when jsonb_typeof(p_status -> 'groupFocusSeconds') = 'object'
      then p_status -> 'groupFocusSeconds' else '{}'::jsonb end,
    left(p_status ->> 'groupFocusDate', 10),
    case when private.is_week(p_status -> 'weeklyFocusMinutes')
      then p_status -> 'weeklyFocusMinutes' end,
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
    weekly_focus_minutes = excluded.weekly_focus_minutes,
    updated_at = excluded.updated_at;
end $$;
