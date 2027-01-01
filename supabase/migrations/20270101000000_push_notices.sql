-- 가입 신청과 승인을 휴대폰으로 알린다. 알림 줄은 일이 적히는 트랜잭션에서 함께 적고,
-- 보내는 일은 Edge Function send-push가 뒤에서 한다. 앱에는 두 표를 공개하지 않는다.

create table private.push_devices (
  token text primary key check (char_length(token) between 1 and 4096),
  uid uuid not null references auth.users (id) on delete cascade,
  locale text not null check (locale in ('ko', 'en')),
  -- 이 기기에서 받기로 한 종류
  kinds text[] not null check (kinds <@ array['join_request', 'join_approved']),
  updated_at timestamptz not null default clock_timestamp()
);
create index push_devices_uid_idx on private.push_devices (uid);

create table private.push_notices (
  id bigint generated always as identity primary key,
  kind text not null check (kind in ('join_request', 'join_approved')),
  group_id text not null references public.groups (id) on delete cascade,
  recipient uuid not null references public.profiles (id) on delete cascade,
  actor uuid not null references public.profiles (id) on delete cascade,
  created_at timestamptz not null default now(),
  claimed_at timestamptz
);
create index push_notices_group_idx on private.push_notices (group_id, actor);
create index push_notices_recipient_idx on private.push_notices (recipient, actor);

alter table private.push_devices enable row level security;
alter table private.push_notices enable row level security;
revoke all on table private.push_devices, private.push_notices
  from public, anon, authenticated;

-- 같은 휴대폰에서 계정을 바꾸면 토큰은 마지막에 로그인한 사람의 것이 된다.
create function public.register_push_device(p_token text, p_locale text, p_kinds text[])
returns void
language plpgsql security definer set search_path = '' as $$
declare v_uid uuid := private.require_user();
begin
  -- 두 기기가 함께 등록해도 10대를 넘지 않게 여기서 차례를 기다린다.
  perform 1 from public.profiles where id = v_uid for no key update;
  insert into private.push_devices (token, uid, locale, kinds)
  values (p_token, v_uid, p_locale, p_kinds)
  on conflict (token) do update set
    uid = excluded.uid, locale = excluded.locale, kinds = excluded.kinds,
    updated_at = excluded.updated_at;
  delete from private.push_devices where token in (
    select token from private.push_devices where uid = v_uid
    order by updated_at desc offset 10);
end $$;

create or replace function public.request_join_group(p_group_id text) returns void
language plpgsql security definer set search_path = '' as $$
declare v_uid uuid := private.require_user();
begin
  if private.check_can_join(p_group_id, v_uid) then
    -- 한 사람의 신청이 겹치면 여기서 차례를 기다려, 아래의 수를 빠짐없이 센다.
    perform 1 from public.profiles where id = v_uid for no key update;
    insert into public.group_join_requests (group_id, uid)
    values (p_group_id, v_uid) on conflict do nothing;
    if not found then return; end if;
    -- 거절당하고 거듭 신청해도 한 모임에서 한 시간에 한 번, 같은 방장의 모임을
    -- 모두 합쳐도 세 번까지만 알린다.
    insert into private.push_notices (kind, group_id, recipient, actor)
    select 'join_request', g.id, g.creator_uid, v_uid
    from public.groups g
    where g.id = p_group_id and not exists (
      select 1 from private.push_notices n
      where n.group_id = g.id and n.actor = v_uid and n.kind = 'join_request'
        and n.created_at > now() - interval '1 hour')
    and 3 > (
      select count(*) from private.push_notices n
      where n.recipient = g.creator_uid and n.actor = v_uid and n.kind = 'join_request'
        and n.created_at > now() - interval '1 hour');
  end if;
end $$;

create or replace function public.approve_member(p_group_id text, p_target uuid)
returns void
language plpgsql security definer set search_path = '' as $$
declare v_uid uuid := private.require_creator(p_group_id);
begin
  -- 두 기기에서 함께 눌러도 한쪽만 승인되게 신청 줄을 잡는다.
  perform 1 from public.group_join_requests
  where group_id = p_group_id and uid = p_target for update;
  if not found then
    raise exception 'request_not_found';
  end if;
  perform private.add_member(p_group_id, p_target);
  insert into private.push_notices (kind, group_id, recipient, actor)
  values ('join_approved', p_group_id, p_target, v_uid);
end $$;

-- 신청이나 가입이 끝나면 아직 보내지 않은 그 알림도 없앤다. 남겨 두면 다시 들어온
-- 사람에게 지난 승인이 함께 간다.
create function private.void_push_notices() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  delete from private.push_notices
  where claimed_at is null and group_id = old.group_id and kind = tg_argv[0]
    and old.uid = case kind when 'join_request' then actor else recipient end;
  return null;
end $$;
create trigger void_push_notices after delete on public.group_join_requests
  for each row execute function private.void_push_notices('join_request');
create trigger void_push_notices after delete on public.group_members
  for each row execute function private.void_push_notices('join_approved');
revoke all on function private.void_push_notices() from public, anon, authenticated;

-- 한 시간 안의 아직 보내지 않은 알림을 집어 기기별로 돌려준다. 집은 알림은 다시
-- 나오지 않는다. 신청은 지금도 방장인 사람에게만 알린다.
create function public.claim_push_notices() returns jsonb
language plpgsql security definer set search_path = '' as $$
declare v_messages jsonb;
begin
  delete from private.push_notices where created_at < now() - interval '1 day';
  with claimed as (
    update private.push_notices set claimed_at = now()
    where id in (
      select id from private.push_notices
      where claimed_at is null and created_at > now() - interval '1 hour'
      order by id limit 100 for update skip locked)
    returning *
  )
  select coalesce(jsonb_agg(jsonb_build_object(
    'token', d.token, 'locale', d.locale, 'kind', c.kind, 'recipient', c.recipient,
    'groupId', g.id, 'groupName', g.name, 'actorName', a.nickname) order by c.id),
    '[]'::jsonb)
  into v_messages
  from claimed c
  join public.groups g on g.id = c.group_id
  join public.profiles a on a.id = c.actor
  join private.push_devices d on d.uid = c.recipient and c.kind = any (d.kinds)
  where c.kind <> 'join_request' or g.creator_uid = c.recipient;
  return v_messages;
end $$;

-- FCM이 없어졌다고 답한 기기를 지운다. 앱은 로그아웃할 때 FCM 토큰을 버리므로 여기서
-- 함께 정리된다.
create function public.remove_push_device(p_token text) returns void
language sql security definer set search_path = '' as $$
  delete from private.push_devices where token = p_token;
$$;

revoke all on function public.register_push_device(text, text, text[]) from public, anon;
grant execute on function public.register_push_device(text, text, text[]) to authenticated;
revoke all on function public.claim_push_notices(), public.remove_push_device(text)
  from public, anon, authenticated;
grant execute on function public.claim_push_notices(), public.remove_push_device(text)
  to service_role;
