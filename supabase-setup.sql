-- إعداد قاعدة بيانات الفرات AI المستقلة
-- نفّذ هذا الملف كاملاً في Supabase > SQL Editor > New query ثم Run.
-- لا تضع service_role key في الموقع أو GitHub.

create extension if not exists pgcrypto;

create table if not exists public.admin_users (
  user_id uuid primary key references auth.users(id) on delete cascade,
  created_at timestamptz not null default now()
);

create or replace function public.is_furat_admin()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1 from public.admin_users
    where user_id = auth.uid()
  );
$$;

revoke all on function public.is_furat_admin() from public;
grant execute on function public.is_furat_admin() to authenticated;

create table if not exists public.private_workspaces (
  user_id uuid primary key references auth.users(id) on delete cascade,
  payload jsonb not null default '{}'::jsonb,
  updated_at timestamptz not null default now()
);

create table if not exists public.knowledge_items (
  id text primary key,
  title text not null,
  category text not null default 'أخرى',
  content text not null,
  source text not null default '',
  verification text not null default 'يحتاج إلى تحقق',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

alter table public.admin_users enable row level security;
alter table public.private_workspaces enable row level security;
alter table public.knowledge_items enable row level security;

drop policy if exists "users can read their own admin role" on public.admin_users;
create policy "users can read their own admin role"
on public.admin_users for select to authenticated
using (user_id = auth.uid());

drop policy if exists "users manage only their own workspace" on public.private_workspaces;
create policy "users manage only their own workspace"
on public.private_workspaces for all to authenticated
using (user_id = auth.uid())
with check (user_id = auth.uid());

drop policy if exists "authenticated users read shared knowledge" on public.knowledge_items;
create policy "authenticated users read shared knowledge"
on public.knowledge_items for select to authenticated
using (true);

drop policy if exists "only admin inserts knowledge" on public.knowledge_items;
create policy "only admin inserts knowledge"
on public.knowledge_items for insert to authenticated
with check (public.is_furat_admin());

drop policy if exists "only admin updates knowledge" on public.knowledge_items;
create policy "only admin updates knowledge"
on public.knowledge_items for update to authenticated
using (public.is_furat_admin())
with check (public.is_furat_admin());

drop policy if exists "only admin deletes knowledge" on public.knowledge_items;
create policy "only admin deletes knowledge"
on public.knowledge_items for delete to authenticated
using (public.is_furat_admin());

grant select on public.admin_users to authenticated;
grant select, insert, update, delete on public.private_workspaces to authenticated;
grant select, insert, update, delete on public.knowledge_items to authenticated;

-- بعد إنشاء حسابك وتسجيل الدخول مرة واحدة:
-- اضغط «نسخ معرّف حسابي» في شريط البرنامج.
-- استبدل النص بين علامتي الاقتباس أدناه بمعرّف حسابك الحقيقي ثم نفّذ السطر:
-- insert into public.admin_users(user_id) values ('ضع-معرّف-حسابك-هنا') on conflict do nothing;
