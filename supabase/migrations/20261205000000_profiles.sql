-- V: Step 1 (v2, security-reviewed) - profiles, account types, usernames, RLS
-- Safe to run on a fresh Supabase project (SQL Editor). Re-runnable.
--
-- Design:
--   public.profiles        PUBLIC info only. Readable by signed-in users.
--   public.profile_private OWNER-ONLY info (onboarding, last seen). Admins can read.
--   public.admin_users     Who is an admin. Not stored on profiles at all.

-- 1. Extension and type ----------------------------------------------------
create extension if not exists citext with schema extensions;

do $$
begin
  if not exists (
    select 1 from pg_type t
    join pg_namespace n on n.oid = t.typnamespace
    where t.typname = 'account_type' and n.nspname = 'public'
  ) then
    create type public.account_type as enum ('normal', 'official');
  end if;
end
$$;

-- 2. Username validation (single source of truth) ---------------------------
create or replace function public.is_valid_username(p_username text)
returns boolean
language sql
immutable
set search_path = ''
as $$
  select p_username ~ '^[A-Za-z0-9_]{3,20}$'
     and lower(p_username) not in (
       'v', 'admin', 'administrator', 'support', 'help', 'official',
       'moderator', 'mod', 'staff', 'system', 'veil', 'huddle', 'trade'
     );
$$;

-- 3. Tables ------------------------------------------------------------------
create table if not exists public.profiles (
  id           uuid primary key references auth.users (id) on delete cascade,
  username     extensions.citext unique,          -- null until onboarding step 6
  display_name text,
  avatar_url   text,
  bio          text,
  game_tag     text,
  account_type public.account_type not null default 'normal',
  is_verified  boolean not null default false,
  created_at   timestamptz not null default now(),
  updated_at   timestamptz not null default now(),

  constraint username_valid
    check (username is null or public.is_valid_username(username::text)),
  constraint display_name_len check (display_name is null or char_length(display_name) <= 50),
  constraint bio_len          check (bio is null or char_length(bio) <= 160),
  constraint game_tag_len     check (game_tag is null or char_length(game_tag) <= 30)
);

create table if not exists public.profile_private (
  id                   uuid primary key references auth.users (id) on delete cascade,
  onboarding_completed boolean not null default false,
  last_seen_at         timestamptz not null default now()
);

create table if not exists public.admin_users (
  user_id    uuid primary key references auth.users (id) on delete cascade,
  created_at timestamptz not null default now()
);

-- 4. Admin check ---------------------------------------------------------------
create or replace function public.is_admin()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.admin_users where user_id = (select auth.uid())
  );
$$;

revoke execute on function public.is_admin() from public, anon;
grant  execute on function public.is_admin() to authenticated;

-- 5. updated_at trigger ---------------------------------------------------------
create or replace function public.set_updated_at()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

drop trigger if exists profiles_set_updated_at on public.profiles;
create trigger profiles_set_updated_at
  before update on public.profiles
  for each row execute function public.set_updated_at();

-- 6. Auto-create profile rows on sign-up (email, Google, Apple, phone) ----------
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.profiles (id, display_name, avatar_url)
  values (
    new.id,
    left(coalesce(new.raw_user_meta_data ->> 'full_name',
                  new.raw_user_meta_data ->> 'name'), 50),
    coalesce(new.raw_user_meta_data ->> 'avatar_url',
             new.raw_user_meta_data ->> 'picture')
  )
  on conflict (id) do nothing;

  insert into public.profile_private (id)
  values (new.id)
  on conflict (id) do nothing;

  return new;
end;
$$;

-- Only the trigger should ever run this, never an API caller.
revoke execute on function public.handle_new_user() from public, anon, authenticated;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- Backfill for any users that already exist (no-op on a fresh project).
insert into public.profiles (id)
  select id from auth.users on conflict (id) do nothing;
insert into public.profile_private (id)
  select id from auth.users on conflict (id) do nothing;

-- 7. Username availability (callable before login) ------------------------------
-- Note: schema-qualified operator is required because search_path is empty.
create or replace function public.is_username_available(p_username text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select public.is_valid_username(p_username)
     and not exists (
       select 1 from public.profiles
       where username operator(extensions.=) p_username::extensions.citext
     );
$$;

revoke execute on function public.is_username_available(text) from public;
grant  execute on function public.is_username_available(text) to anon, authenticated;

-- 8. Privileges (Supabase grants broad defaults; tighten them) -------------------
revoke all on public.profiles        from anon, authenticated;
revoke all on public.profile_private from anon, authenticated;
revoke all on public.admin_users     from anon, authenticated;

grant select on public.profiles to authenticated;
-- Users may edit ONLY these columns. account_type, is_verified, id are locked.
grant update (username, display_name, avatar_url, bio, game_tag)
  on public.profiles to authenticated;

grant select on public.profile_private to authenticated;
grant update (onboarding_completed, last_seen_at)
  on public.profile_private to authenticated;

grant select on public.admin_users to authenticated;

-- 9. Row Level Security -----------------------------------------------------------
alter table public.profiles        enable row level security;
alter table public.profile_private enable row level security;
alter table public.admin_users     enable row level security;

-- profiles: see finished profiles, plus your own (even before choosing a username)
drop policy if exists "Profiles are viewable by signed-in users" on public.profiles;
drop policy if exists "View completed profiles and your own"     on public.profiles;
drop policy if exists "Users can update their own profile"       on public.profiles;

create policy "View completed profiles and your own"
  on public.profiles for select
  to authenticated
  using (username is not null or (select auth.uid()) = id);

create policy "Users can update their own profile"
  on public.profiles for update
  to authenticated
  using ((select auth.uid()) = id)
  with check ((select auth.uid()) = id);

-- profile_private: owner or admin can read; only owner can update
drop policy if exists "Owner or admin can read private profile" on public.profile_private;
drop policy if exists "Owner can update private profile"        on public.profile_private;

create policy "Owner or admin can read private profile"
  on public.profile_private for select
  to authenticated
  using ((select auth.uid()) = id or public.is_admin());

create policy "Owner can update private profile"
  on public.profile_private for update
  to authenticated
  using ((select auth.uid()) = id)
  with check ((select auth.uid()) = id);

-- admin_users: a user can see only their own row. No write policies at all.
drop policy if exists "Users can see their own admin row" on public.admin_users;

create policy "Users can see their own admin row"
  on public.admin_users for select
  to authenticated
  using ((select auth.uid()) = user_id);

-- No INSERT/DELETE policies anywhere: rows are created by the sign-up trigger
-- and removed by cascade when the auth user is deleted.
--
-- To make yourself admin later (SQL Editor only, never from the app):
--   insert into public.admin_users (user_id) values ('<your-user-uuid>');
