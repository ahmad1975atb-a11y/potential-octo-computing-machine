-- Furat AI: per-user daily AI request quota
-- Run once in Supabase SQL Editor. Safe to run more than once.
create table if not exists public.furat_ai_usage_daily (
  user_id uuid not null references auth.users(id) on delete cascade,
  usage_day date not null default (timezone('utc', now())::date),
  request_count integer not null default 0 check (request_count >= 0),
  primary key (user_id, usage_day)
);

alter table public.furat_ai_usage_daily enable row level security;
revoke all on table public.furat_ai_usage_daily from anon, authenticated;

create or replace function public.furat_consume_ai_quota(
  p_user_id uuid,
  p_daily_limit integer default 60
)
returns boolean
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  new_count integer;
begin
  if p_user_id is null or p_daily_limit < 1 or p_daily_limit > 500 then
    return false;
  end if;

  insert into public.furat_ai_usage_daily(user_id, usage_day, request_count)
  values (p_user_id, timezone('utc', now())::date, 1)
  on conflict (user_id, usage_day)
  do update set request_count = public.furat_ai_usage_daily.request_count + 1
  where public.furat_ai_usage_daily.request_count < p_daily_limit
  returning request_count into new_count;

  return new_count is not null;
end;
$$;

revoke all on function public.furat_consume_ai_quota(uuid, integer) from public, anon, authenticated;
grant execute on function public.furat_consume_ai_quota(uuid, integer) to service_role;
