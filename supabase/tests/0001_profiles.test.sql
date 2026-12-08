begin;
create extension if not exists pgtap with schema extensions;
select plan(12);

-- Fixtures: a second campus and one user on each campus.
insert into public.campuses (id, name, email_domains, time_zone, center_lat, center_lng)
values ('00000000-0000-4000-8000-0000000000b1', 'Southport College', array['southport.edu'], 'America/Chicago', 41.88, -87.63);

insert into auth.users (id, email, email_confirmed_at)
values
  ('00000000-0000-4000-8000-0000000000a1', 'tess@northlake.edu', now()),
  ('00000000-0000-4000-8000-0000000000a2', 'uri@northlake.edu', now()),
  ('00000000-0000-4000-8000-0000000000a3', 'sky@southport.edu', now());

insert into public.profiles (id, campus_id, role, first_name, last_initial, verification)
select u.id, public.campus_for_email(u.email), 'student', initcap(split_part(u.email, '@', 1)), 'T', 'student'
from auth.users u
where u.id in ('00000000-0000-4000-8000-0000000000a2', '00000000-0000-4000-8000-0000000000a3');

-- Sign-up domain rules
select throws_ok(
  $$insert into auth.users (id, email) values (gen_random_uuid(), 'x@gmail.com')$$,
  'P0001',
  null,
  'test_signup_rejects_non_campus_domain'
);

select lives_ok(
  $$insert into auth.users (id, email) values (gen_random_uuid(), 'new.student@mail.northlake.edu')$$,
  'test_signup_allows_campus_subdomain'
);

select is(
  public.hook_before_user_created('{"user": {"email": "x@gmail.com"}}'::jsonb) -> 'error' ->> 'http_code',
  '403',
  'test_hook_rejects_non_campus_domain'
);

select is(
  public.hook_before_user_created('{"user": {"email": "ava@northlake.edu"}}'::jsonb),
  '{}'::jsonb,
  'test_hook_allows_campus_domain'
);

-- complete_profile derives the campus from the verified email
set local role authenticated;
set local request.jwt.claims to '{"sub": "00000000-0000-4000-8000-0000000000a1", "role": "authenticated"}';

select is(
  (select campus_id from public.complete_profile('Tess', 'q', 2027)),
  (select id from public.campuses where 'northlake.edu' = any (email_domains)),
  'test_complete_profile_uses_email_campus'
);

select is(
  (select verification::text || '/' || last_initial from public.profiles where id = '00000000-0000-4000-8000-0000000000a1'),
  'student/Q',
  'test_complete_profile_marks_student_verified'
);

-- Campus-scoped reads
select is(
  (select count(*) from public.profiles where id = '00000000-0000-4000-8000-0000000000a3'),
  0::bigint,
  'test_profile_read_scoped_to_campus'
);

select is(
  (select count(*) from public.profiles where id = '00000000-0000-4000-8000-0000000000a2'),
  1::bigint,
  'test_profile_read_same_campus'
);

-- Updates: own row, safe columns only
update public.profiles set first_name = 'Hacked' where id = '00000000-0000-4000-8000-0000000000a2';
update public.profiles set first_name = 'Tessa' where id = '00000000-0000-4000-8000-0000000000a1';

reset role;
select is(
  (select first_name from public.profiles where id = '00000000-0000-4000-8000-0000000000a2'),
  'Uri',
  'test_profile_update_own_only'
);

select is(
  (select first_name from public.profiles where id = '00000000-0000-4000-8000-0000000000a1'),
  'Tessa',
  'test_profile_update_own_name'
);

set local role authenticated;
select throws_ok(
  $$update public.profiles set verification = 'community' where id = '00000000-0000-4000-8000-0000000000a1'$$,
  '42501',
  null,
  'test_profile_cannot_self_verify'
);

reset role;
set local role anon;
select throws_ok(
  $$select count(*) from public.profiles$$,
  '42501',
  null,
  'test_anon_cannot_read_profiles'
);

reset role;
select * from finish();
rollback;
