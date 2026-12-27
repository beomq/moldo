-- 하루 목표가 없거나 15분보다 짧은 모임은 제때 출석해도 젬을 주지 않는다. 지금
-- 스토어의 앱도 그대로 부를 수 있게 인자는 바꾸지 않는다.
create or replace function public.check_in_group(p_group_id text, p_day date, p_is_late boolean)
returns integer
language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := private.require_member(p_group_id);
  v_joined date;
  v_penalty integer;
  v_has_reward boolean;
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

  -- lib/timer/reward_engine.dart의 minimumTargetSeconds와 같아야 한다.
  select penalty_gems, target_study_seconds >= 900 into v_penalty, v_has_reward
  from public.groups where id = p_group_id;
  select nickname into v_nickname from public.profiles where id = v_uid;
  v_amount := case
    when not p_is_late then case when v_has_reward then 5 else 0 end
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
    when not p_is_late then v_nickname || ' 님이 오늘 모임방에 출석 완료! 🌱'
      || case when v_has_reward then ' (출석 보상 💎5 지급)' else '' end
    when v_excused then v_nickname || ' 님이 늦게 출석했습니다. 사전 신청으로 벌금은 면제됩니다.'
    else v_nickname || ' 님이 모임에 지각하여 벌금 💎' || v_penalty || ' 차감되었습니다. 😭' end);
  return v_amount;
end $$;
