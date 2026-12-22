-- 탈퇴할 때 네이버, 애플과의 연결을 끊는 데 쓰는 토큰.
-- 앱에는 공개하지 않고 Edge Function(service_role)만 읽고 쓴다.

create table private.provider_tokens (
  uid uuid not null references auth.users (id) on delete cascade,
  provider text not null check (provider in ('naver', 'apple')),
  token text not null check (char_length(token) between 1 and 4096),
  updated_at timestamptz not null default now(),
  primary key (uid, provider)
);
alter table private.provider_tokens enable row level security;
revoke all on table private.provider_tokens from public, anon, authenticated;

create function public.save_provider_token(p_uid uuid, p_provider text, p_token text)
returns void language sql security definer set search_path = '' as $$
  insert into private.provider_tokens (uid, provider, token)
  values (p_uid, p_provider, p_token)
  on conflict (uid, provider) do update
    set token = excluded.token, updated_at = now();
$$;

create function public.get_provider_tokens(p_uid uuid) returns jsonb
language sql stable security definer set search_path = '' as $$
  select coalesce(
    jsonb_agg(jsonb_build_object('provider', provider, 'token', token) order by provider),
    '[]'::jsonb)
  from private.provider_tokens where uid = p_uid;
$$;

revoke all on function public.save_provider_token(uuid, text, text)
  from public, anon, authenticated;
revoke all on function public.get_provider_tokens(uuid)
  from public, anon, authenticated;
grant execute on function public.save_provider_token(uuid, text, text) to service_role;
grant execute on function public.get_provider_tokens(uuid) to service_role;
