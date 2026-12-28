-- NOVASUN CRM shared workspace storage.
-- Run in Supabase SQL Editor. The app must use Supabase Auth before relying on this table.

create table if not exists public.crm_workspaces (
  id uuid primary key default gen_random_uuid(),
  workspace_name text not null default 'NOVASUN',
  created_at timestamptz not null default now()
);

create table if not exists public.crm_members (
  workspace_id uuid not null references public.crm_workspaces(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  role text not null default 'operator' check (role in ('admin', 'operator')),
  active boolean not null default true,
  created_at timestamptz not null default now(),
  primary key (workspace_id, user_id)
);

create table if not exists public.crm_data (
  workspace_id uuid primary key references public.crm_workspaces(id) on delete cascade,
  payload jsonb not null default '{}'::jsonb,
  revision bigint not null default 1,
  updated_at timestamptz not null default now(),
  updated_by uuid references auth.users(id)
);

alter table public.crm_workspaces enable row level security;
alter table public.crm_members enable row level security;
alter table public.crm_data enable row level security;

-- RLS policies filter rows, but authenticated clients also need SQL privileges
-- on the tables before those policies can be evaluated.
grant usage on schema public to authenticated;
grant select, update on public.crm_workspaces to authenticated;
grant select, insert, update, delete on public.crm_members to authenticated;
grant select, insert, update on public.crm_data to authenticated;

create or replace function public.crm_is_member(target_workspace uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.crm_members m
    where m.workspace_id = target_workspace
      and m.user_id = (select auth.uid())
      and m.active = true
  );
$$;

create or replace function public.crm_is_admin(target_workspace uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.crm_members m
    where m.workspace_id = target_workspace
      and m.user_id = (select auth.uid())
      and m.active = true and m.role = 'admin'
  );
$$;

revoke all on function public.crm_is_member(uuid) from public;
revoke all on function public.crm_is_admin(uuid) from public;
grant execute on function public.crm_is_member(uuid) to authenticated;
grant execute on function public.crm_is_admin(uuid) to authenticated;

drop policy if exists "Members read their workspace" on public.crm_workspaces;
create policy "Members read their workspace" on public.crm_workspaces
  for select to authenticated using (public.crm_is_member(id));
drop policy if exists "Admins update workspace" on public.crm_workspaces;
create policy "Admins update workspace" on public.crm_workspaces
  for update to authenticated using (public.crm_is_admin(id)) with check (public.crm_is_admin(id));

drop policy if exists "Members read workspace roster" on public.crm_members;
create policy "Members read workspace roster" on public.crm_members
  for select to authenticated using (public.crm_is_member(workspace_id));
drop policy if exists "Admins manage workspace roster" on public.crm_members;
create policy "Admins manage workspace roster" on public.crm_members
  for all to authenticated using (public.crm_is_admin(workspace_id)) with check (public.crm_is_admin(workspace_id));

drop policy if exists "Members read CRM data" on public.crm_data;
create policy "Members read CRM data" on public.crm_data
  for select to authenticated using (public.crm_is_member(workspace_id));
drop policy if exists "Members insert CRM data" on public.crm_data;
create policy "Members insert CRM data" on public.crm_data
  for insert to authenticated with check (public.crm_is_member(workspace_id));
drop policy if exists "Members update CRM data" on public.crm_data;
create policy "Members update CRM data" on public.crm_data
  for update to authenticated using (public.crm_is_member(workspace_id)) with check (public.crm_is_member(workspace_id));

-- Create the workspace after the first Auth user exists, then add that user as admin:
-- insert into public.crm_workspaces (workspace_name) values ('NOVASUN') returning id;
-- insert into public.crm_members (workspace_id, user_id, role)
-- values ('<workspace uuid>', '<auth user uuid>', 'admin');
-- Create the initial empty data record:
-- insert into public.crm_data (workspace_id, payload)
-- values ('<workspace uuid>', '{}'::jsonb);
