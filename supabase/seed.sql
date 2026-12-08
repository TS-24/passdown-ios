-- Dev seed: one campus, its pickup areas, and verified test students.
-- Every test user signs in with an email code read from the local mail server (localhost:54324).

insert into public.campuses (id, name, email_domains, time_zone, center_lat, center_lng)
values ('11111111-1111-4111-8111-111111111111', 'Northlake University', array['northlake.edu'], 'America/New_York', 42.3601, -71.0942);

insert into public.campus_areas (id, campus_id, name, lat, lng)
values
  ('22222222-2222-4222-8222-000000000001', '11111111-1111-4111-8111-111111111111', 'North Campus', 42.3650, -71.0950),
  ('22222222-2222-4222-8222-000000000002', '11111111-1111-4111-8111-111111111111', 'West Dorms', 42.3595, -71.1010),
  ('22222222-2222-4222-8222-000000000003', '11111111-1111-4111-8111-111111111111', 'East Quad', 42.3600, -71.0880),
  ('22222222-2222-4222-8222-000000000004', '11111111-1111-4111-8111-111111111111', 'Student Union', 42.3590, -71.0940);

with seed_users (id, email, first_name, last_initial, class_year) as (
  values
    ('33333333-3333-4333-8333-000000000001'::uuid, 'jordan@northlake.edu', 'Jordan', 'M', 2027),
    ('33333333-3333-4333-8333-000000000002'::uuid, 'marcus@northlake.edu', 'Marcus', 'T', 2028),
    ('33333333-3333-4333-8333-000000000003'::uuid, 'sam@northlake.edu', 'Sam', 'R', 2026),
    ('33333333-3333-4333-8333-000000000004'::uuid, 'chris@northlake.edu', 'Chris', 'P', 2027),
    ('33333333-3333-4333-8333-000000000005'::uuid, 'priya@northlake.edu', 'Priya', 'S', 2029),
    ('33333333-3333-4333-8333-000000000006'::uuid, 'noah@northlake.edu', 'Noah', 'K', 2028),
    ('33333333-3333-4333-8333-000000000007'::uuid, 'ella@northlake.edu', 'Ella', 'W', 2026),
    ('33333333-3333-4333-8333-000000000008'::uuid, 'ava@northlake.edu', 'Ava', 'L', 2026)
),
new_users as (
  insert into auth.users (
    instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
    raw_app_meta_data, raw_user_meta_data, created_at, updated_at,
    confirmation_token, recovery_token, email_change_token_new, email_change
  )
  select
    '00000000-0000-0000-0000-000000000000', id, 'authenticated', 'authenticated', email,
    -- Local-only password so Debug UI tests can sign in as a seeded user (see UITestSupport.swift).
    extensions.crypt('passdown-dev-password', extensions.gen_salt('bf')), now(),
    '{"provider": "email", "providers": ["email"]}', '{}', now(), now(),
    '', '', '', ''
  from seed_users
  returning id, email
),
new_identities as (
  insert into auth.identities (id, user_id, provider_id, provider, identity_data, last_sign_in_at, created_at, updated_at)
  select gen_random_uuid(), id, id::text, 'email',
         jsonb_build_object('sub', id::text, 'email', email, 'email_verified', true),
         now(), now(), now()
  from new_users
  returning user_id
)
insert into public.profiles (id, campus_id, role, first_name, last_initial, class_year, verification)
select s.id, '11111111-1111-4111-8111-111111111111', 'student', s.first_name, s.last_initial, s.class_year, 'student'
from seed_users s
join new_identities i on i.user_id = s.id;
