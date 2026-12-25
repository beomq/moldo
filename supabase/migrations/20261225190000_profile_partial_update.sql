-- 보내지 않은 값은 그대로 둔다. greatest()는 NULL을 건너뛰므로, 빈 값인지를 먼저 본다.
create or replace function public.update_my_profile(p_updates jsonb) returns void
language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := private.require_user();
  v_nickname text := nullif(btrim(p_updates ->> 'nickname'), '');
  p public.profiles;
begin
  insert into public.profiles (id) values (v_uid) on conflict (id) do nothing;
  update public.profiles set
    nickname = coalesce(left(v_nickname, 30), nickname),
    gems = least(greatest(coalesce((p_updates ->> 'gems')::integer, gems), 0), 100000000),
    exp = greatest(coalesce((p_updates ->> 'exp')::integer, exp), 0),
    level = least(greatest(coalesce((p_updates ->> 'level')::integer, level), 1), 1000),
    streak = greatest(coalesce((p_updates ->> 'streak')::integer, streak), 0),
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
