-- Campuses, campus areas, and student profiles.

create type public.profile_role as enum ('student', 'community');
create type public.verification_status as enum ('student', 'community', 'pending', 'failed', 'unverified');

create table public.campuses (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  -- Lowercase domains; subdomains of a listed domain also count (mail.northlake.edu).
  email_domains text[] not null check (cardinality(email_domains) > 0),
  time_zone text not null,
  center_lat double precision not null,
  center_lng double precision not null
);

create table public.campus_areas (
  id uuid primary key default gen_random_uuid(),
  campus_id uuid not null references public.campuses (id) on delete cascade,
  name text not null,
  lat double precision not null,
  lng double precision not null,
  unique (campus_id, name)
);

create table public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  campus_id uuid not null references public.campuses (id),
  role public.profile_role not null default 'student',
  first_name text not null check (char_length(btrim(first_name)) between 1 and 30),
  last_initial text not null check (last_initial ~ '^[A-Z]$'),
  class_year int check (class_year between 2000 and 2100),
  verification public.verification_status not null default 'unverified',
  created_at timestamptz not null default now()
);

create index profiles_campus_id_idx on public.profiles (campus_id);
create index campus_areas_campus_id_idx on public.campus_areas (campus_id);

create function public.campus_for_email(email text)
returns uuid
language sql
stable
security definer
set search_path = ''
as $$
  select c.id
  from public.campuses c, unnest(c.email_domains) as domain
  where lower(split_part(email, '@', 2)) = domain
     or lower(split_part(email, '@', 2)) like '%.' || domain
  limit 1
$$;

-- Auth hook: reject sign-ups whose email isn't a campus address before any code is sent.
-- Phone sign-ups (community members) have no email and pass through.
create function public.hook_before_user_created(event jsonb)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  email text := event -> 'user' ->> 'email';
begin
  if coalesce(email, '') = '' or public.campus_for_email(email) is not null then
    return '{}'::jsonb;
  end if;
  return jsonb_build_object(
    'error', jsonb_build_object('http_code', 403, 'message', 'domain_not_allowed')
  );
end;
$$;

-- Defense in depth: the same rule for any insert that bypasses the hook.
create function public.enforce_campus_email()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if coalesce(new.email, '') <> '' and public.campus_for_email(new.email) is null then
    raise exception 'domain_not_allowed' using errcode = 'P0001';
  end if;
  return new;
end;
$$;

create trigger enforce_campus_email
  before insert on auth.users
  for each row execute function public.enforce_campus_email();

-- Creates or updates the caller's student profile. The campus always comes from the
-- verified email, never from the client.
create function public.complete_profile(first_name text, last_initial text, class_year int default null)
returns public.profiles
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_variable
declare
  caller uuid := auth.uid();
  caller_email text;
  caller_campus uuid;
  result public.profiles;
begin
  if caller is null then
    raise exception 'not_authenticated' using errcode = '28000';
  end if;

  select u.email into caller_email
  from auth.users u
  where u.id = caller and u.email_confirmed_at is not null;

  caller_campus := public.campus_for_email(caller_email);
  if caller_campus is null then
    raise exception 'domain_not_allowed' using errcode = 'P0001';
  end if;

  insert into public.profiles as p (id, campus_id, role, first_name, last_initial, class_year, verification)
  values (caller, caller_campus, 'student', btrim(first_name), upper(btrim(last_initial)), class_year, 'student')
  on conflict (id) do update
    set first_name = excluded.first_name,
        last_initial = excluded.last_initial,
        class_year = excluded.class_year
  returning p.* into result;

  return result;
end;
$$;

-- The caller's campus, read without RLS so profile policies don't recurse.
create function public.current_campus_id()
returns uuid
language sql
stable
security definer
set search_path = ''
as $$
  select campus_id from public.profiles where id = auth.uid()
$$;

-- Access rules ---------------------------------------------------------------

alter table public.campuses enable row level security;
alter table public.campus_areas enable row level security;
alter table public.profiles enable row level security;

revoke all on public.campuses, public.campus_areas, public.profiles from anon, authenticated;
grant select on public.campuses, public.campus_areas to authenticated;
grant select on public.profiles to authenticated;
-- Only display fields are editable; campus, role, and verification change through RPCs.
grant update (first_name, last_initial, class_year) on public.profiles to authenticated;

create policy "Signed-in users read campuses"
  on public.campuses for select to authenticated
  using (true);

create policy "Signed-in users read their campus areas"
  on public.campus_areas for select to authenticated
  using (campus_id = (select public.current_campus_id()));

create policy "Users read profiles on their campus"
  on public.profiles for select to authenticated
  using (id = (select auth.uid()) or campus_id = (select public.current_campus_id()));

create policy "Users update their own profile"
  on public.profiles for update to authenticated
  using (id = (select auth.uid()))
  with check (id = (select auth.uid()));

revoke execute on function public.campus_for_email(text) from public, anon, authenticated;
revoke execute on function public.current_campus_id() from public, anon;
revoke execute on function public.enforce_campus_email() from public, anon, authenticated;
revoke execute on function public.complete_profile(text, text, int) from public, anon;
grant execute on function public.complete_profile(text, text, int) to authenticated;

revoke execute on function public.hook_before_user_created(jsonb) from public, anon, authenticated;
grant execute on function public.hook_before_user_created(jsonb) to supabase_auth_admin;
grant execute on function public.campus_for_email(text) to supabase_auth_admin;
grant usage on schema public to supabase_auth_admin;
